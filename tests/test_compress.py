#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""End-to-end check: build a sample PDF with big images, compress it at every
level, and confirm the result is smaller with pages and text intact.

Run:  /usr/bin/python3 -B tests/test_compress.py
"""
import io
import os
import random
import shutil
import sys
import tempfile
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

import pdf_compress  # noqa: E402  (also puts vendor/ on sys.path)
from PIL import Image, ImageDraw, ImageFilter  # noqa: E402
from pypdf import PdfReader, PdfWriter  # noqa: E402
from pypdf.generic import (  # noqa: E402
    ArrayObject,
    ByteStringObject,
    DictionaryObject,
    NameObject,
    NumberObject,
    StreamObject,
)

TEXT = "Selectable text stays as text"


def photo(w, h):
    """A noisy, photo-like image (flat test images would compress unrealistically well)."""
    rnd = random.Random(1)
    small = Image.frombytes("RGB", (w // 8, h // 8), bytes(rnd.getrandbits(8) for _ in range((w // 8) * (h // 8) * 3)))
    img = small.resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
    draw = ImageDraw.Draw(img)
    for i in range(12):
        draw.ellipse([i * w // 12, h // 3, i * w // 12 + w // 14, h // 3 + w // 14], fill=(20 * i, 255 - 20 * i, 120))
    return img


def make_sample(path):
    writer = PdfWriter()

    def stream(data, entries):
        s = StreamObject()
        s._data = data
        for key, value in entries.items():
            s[NameObject(key)] = value
        return writer._add_object(s)

    def image_dict(w, h, colorspace, filter_name):
        return {
            "/Type": NameObject("/XObject"),
            "/Subtype": NameObject("/Image"),
            "/Width": NumberObject(w),
            "/Height": NumberObject(h),
            "/BitsPerComponent": NumberObject(8),
            "/ColorSpace": colorspace,
            "/Filter": NameObject(filter_name),
        }

    def add_page(images):
        page = writer.add_blank_page(595, 842)
        xobjects = DictionaryObject()
        ops = []
        for i, (ref, (x, y, w, h)) in enumerate(images):
            xobjects[NameObject("/Im%d" % i)] = ref
            ops.append("q %d 0 0 %d %d %d cm /Im%d Do Q" % (w, h, x, y, i))
        font = DictionaryObject(
            {
                NameObject("/Type"): NameObject("/Font"),
                NameObject("/Subtype"): NameObject("/Type1"),
                NameObject("/BaseFont"): NameObject("/Helvetica"),
            }
        )
        page[NameObject("/Resources")] = DictionaryObject(
            {NameObject("/XObject"): xobjects, NameObject("/Font"): DictionaryObject({NameObject("/F1"): font})}
        )
        ops.append("BT /F1 28 Tf 60 790 Td (%s) Tj ET" % TEXT)
        page[NameObject("/Contents")] = stream("\n".join(ops).encode(), {})

    # 1) large colour JPEG
    buf = io.BytesIO()
    photo(3600, 2400).save(buf, "JPEG", quality=95)
    jpeg = stream(buf.getvalue(), image_dict(3600, 2400, NameObject("/DeviceRGB"), "/DCTDecode"))

    # 2) lossless photo with a transparency mask
    mask = Image.new("L", (2400, 2400), 0)
    ImageDraw.Draw(mask).ellipse([100, 100, 2300, 2300], fill=255)
    mask_ref = stream(zlib.compress(mask.tobytes()), image_dict(2400, 2400, NameObject("/DeviceGray"), "/FlateDecode"))
    entries = image_dict(2400, 2400, NameObject("/DeviceRGB"), "/FlateDecode")
    entries["/SMask"] = mask_ref
    lossless = stream(zlib.compress(photo(2400, 2400).tobytes()), entries)

    # 3) flat palette graphic (logo-like): must never become a JPEG
    flat = Image.new("P", (1200, 600), 0)
    draw = ImageDraw.Draw(flat)
    for i in range(6):
        draw.rectangle([i * 200, 0, i * 200 + 199, 599], fill=i)
    palette = bytes([255, 255, 255, 220, 30, 30, 30, 160, 60, 30, 60, 200, 250, 200, 0, 20, 20, 20])
    indexed = ArrayObject([NameObject("/Indexed"), NameObject("/DeviceRGB"), NumberObject(5), ByteStringObject(palette)])
    logo = stream(zlib.compress(flat.tobytes()), image_dict(1200, 600, indexed, "/FlateDecode"))

    # 4) full-page grey scan
    buf = io.BytesIO()
    photo(2480, 3508).convert("L").save(buf, "JPEG", quality=92)
    scan = stream(buf.getvalue(), image_dict(2480, 3508, NameObject("/DeviceGray"), "/DCTDecode"))

    add_page([(jpeg, (40, 400, 515, 343))])
    add_page([(lossless, (100, 300, 400, 400)), (logo, (100, 80, 400, 200))])
    add_page([(scan, (0, 0, 595, 842))])
    with open(path, "wb") as fh:
        writer.write(fh)


def main():
    work = tempfile.mkdtemp(prefix="pdfcompress-test-")
    try:
        sample = os.path.join(work, "sample.pdf")
        make_sample(sample)
        previous = os.path.getsize(sample)
        print("sample: %s" % pdf_compress.human(previous))
        for level in ("light", "medium", "strong"):
            out, old, new, changed, total = pdf_compress.compress_pdf(sample, level)
            assert out is not None, "%s: nothing was compressed" % level
            assert new < previous, "%s: not smaller than the lighter level" % level
            assert changed >= 3 and total == 4, "%s: changed %d of %d" % (level, changed, total)
            reader = PdfReader(out)
            assert len(reader.pages) == 3, "%s: page count changed" % level
            for page in reader.pages:
                assert TEXT in page.extract_text(), "%s: text was lost" % level
            logo = reader.pages[1]["/Resources"]["/XObject"]["/Im1"].get_object()
            assert logo["/Filter"] != "/DCTDecode", "%s: flat graphic became a JPEG" % level
            print("%-6s ok: %s (%d of %d images)" % (level, pdf_compress.human(new), changed, total))
            previous = new

        untouched = os.path.join(work, "again.pdf")
        shutil.copy(out, untouched)
        result = pdf_compress.compress_pdf(untouched, "strong")
        assert result[0] is None, "an already-compressed file should be left alone"
        print("recompress ok: already-small file left alone")
        print("ALL PASSED")
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
