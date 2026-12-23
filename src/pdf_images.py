#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Images -> one PDF, one image per page, in the order given.

JPEG photos are placed in the PDF as they are (no re-compression, no quality loss).
Other formats are stored losslessly when that is small (logos, screenshots) and as
a high-quality JPEG otherwise. HEIC photos are read through macOS's own `sips`.
"""
import io
import os
import subprocess
import tempfile
import zlib

import pdf_compress  # noqa: F401  (puts the bundled pypdf on sys.path)
from PIL import Image, ImageOps
from pdf_pages import stem_of, unique_path, write_pdf
from pypdf import PdfWriter
from pypdf.generic import DictionaryObject, NameObject, NumberObject, StreamObject

IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".heic", ".heif", ".tif", ".tiff", ".webp", ".bmp", ".gif"}
PAGE_LONG_SIDE = 842.0  # points: the long side of A4
JPEG_QUALITY = 90

Image.MAX_IMAGE_PIXELS = None


def _open(path):
    """Returns (PIL image upright, original JPEG bytes or None)."""
    if os.path.splitext(path)[1].lower() in (".heic", ".heif"):
        handle, converted = tempfile.mkstemp(suffix=".jpg", prefix="pdftools-")
        os.close(handle)
        try:
            subprocess.run(
                ["/usr/bin/sips", "-s", "format", "jpeg", "-s", "formatOptions", "90", path, "--out", converted],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True,
            )
            with open(converted, "rb") as fh:
                data = fh.read()
        finally:
            if os.path.exists(converted):
                os.remove(converted)
        image = Image.open(io.BytesIO(data))
        image.load()
        return image, data

    with open(path, "rb") as fh:
        data = fh.read()
    image = Image.open(io.BytesIO(data))
    image.load()
    upright = ImageOps.exif_transpose(image)
    untouched = upright is image or upright.size == image.size and image.getexif().get(0x0112, 1) in (None, 1)
    is_plain_jpeg = image.format == "JPEG" and image.mode in ("RGB", "L") and untouched
    return upright, (data if is_plain_jpeg else None)


def _encode(image, jpeg_bytes):
    """Returns (stream bytes, pdf filter name, colour space name, upright image)."""
    if jpeg_bytes is not None:
        return jpeg_bytes, "/DCTDecode", "/DeviceRGB" if image.mode == "RGB" else "/DeviceGray", image

    if image.mode in ("RGBA", "LA", "P") or "transparency" in image.info:
        rgba = image.convert("RGBA")
        background = Image.new("RGB", rgba.size, (255, 255, 255))  # transparent areas become white paper
        background.paste(rgba, mask=rgba.split()[3])
        image = background
    elif image.mode not in ("RGB", "L"):
        image = image.convert("RGB")

    buffer = io.BytesIO()
    image.save(buffer, "JPEG", quality=JPEG_QUALITY, optimize=True)
    lossless = zlib.compress(image.tobytes(), 9)
    colorspace = "/DeviceRGB" if image.mode == "RGB" else "/DeviceGray"
    if len(lossless) <= buffer.tell():
        return lossless, "/FlateDecode", colorspace, image
    return buffer.getvalue(), "/DCTDecode", colorspace, image


def images_to_pdf(paths, progress=None):
    """Build one PDF from the images. Returns the new file's path."""
    if not paths:
        raise ValueError("ما فيه صور")
    writer = PdfWriter()
    for done, path in enumerate(paths, 1):
        try:
            image, jpeg_bytes = _open(path)
        except Exception:
            raise ValueError("تعذّر فتح الصورة: %s" % os.path.basename(path))
        data, filter_name, colorspace, image = _encode(image, jpeg_bytes)

        scale = PAGE_LONG_SIDE / float(max(image.size))
        width, height = image.width * scale, image.height * scale
        page = writer.add_blank_page(width, height)

        picture = StreamObject()
        picture._data = data
        for key, value in (
            ("/Type", NameObject("/XObject")),
            ("/Subtype", NameObject("/Image")),
            ("/Width", NumberObject(image.width)),
            ("/Height", NumberObject(image.height)),
            ("/BitsPerComponent", NumberObject(8)),
            ("/ColorSpace", NameObject(colorspace)),
            ("/Filter", NameObject(filter_name)),
        ):
            picture[NameObject(key)] = value
        content = StreamObject()
        content._data = ("q %.3f 0 0 %.3f 0 0 cm /Im0 Do Q" % (width, height)).encode()
        page[NameObject("/Resources")] = DictionaryObject(
            {NameObject("/XObject"): DictionaryObject({NameObject("/Im0"): writer._add_object(picture)})}
        )
        page[NameObject("/Contents")] = writer._add_object(content)
        if progress:
            progress(done, len(paths) + 1)

    out = unique_path(os.path.dirname(os.path.abspath(paths[0])), stem_of(paths[0]), ".pdf")
    write_pdf(writer, out)
    if progress:
        progress(len(paths) + 1, len(paths) + 1)
    return out
