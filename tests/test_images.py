#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Checks images -> PDF.   Run:  /usr/bin/python3 -B tests/test_images.py"""
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

import pdf_images  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402
from pypdf import PdfReader  # noqa: E402


def main():
    work = tempfile.mkdtemp(prefix="pdfimages-test-")
    try:
        # a landscape JPEG photo
        photo = os.path.join(work, "photo.jpg")
        Image.effect_noise((1200, 800), 60).convert("RGB").save(photo, "JPEG", quality=85)
        # a flat PNG with transparency (logo-like), portrait
        logo = os.path.join(work, "logo.png")
        picture = Image.new("RGBA", (400, 600), (0, 0, 0, 0))
        ImageDraw.Draw(picture).ellipse([50, 150, 350, 450], fill=(220, 30, 30, 255))
        picture.save(logo)
        # a JPEG taken sideways: EXIF says "rotate 90 degrees"
        sideways = os.path.join(work, "sideways.jpg")
        shot = Image.effect_noise((900, 600), 60).convert("RGB")
        exif = shot.getexif()
        exif[0x0112] = 6
        shot.save(sideways, "JPEG", quality=85, exif=exif)
        # an iPhone-style HEIC, made with macOS's own converter
        heic = os.path.join(work, "phone.heic")
        made_heic = subprocess.run(
            ["/usr/bin/sips", "-s", "format", "heic", photo, "--out", heic],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        ).returncode == 0 and os.path.exists(heic)

        sources = [photo, logo, sideways] + ([heic] if made_heic else [])
        out = pdf_images.images_to_pdf(sources)
        assert os.path.basename(out) == "photo.pdf", out
        reader = PdfReader(out)
        assert len(reader.pages) == len(sources)

        def info(index):
            page = reader.pages[index]
            image = page["/Resources"]["/XObject"]["/Im0"]
            return float(page.mediabox.width), float(page.mediabox.height), image

        width, height, image = info(0)
        assert width > height and abs(width - 842) < 1, (width, height)
        assert image["/Filter"] == "/DCTDecode" and image._data == open(photo, "rb").read(), "JPEG must be embedded untouched"

        width, height, image = info(1)
        assert height > width and image["/Filter"] == "/FlateDecode", "flat PNG should stay lossless"

        width, height, image = info(2)
        assert height > width and (image["/Width"], image["/Height"]) == (600, 900), "EXIF rotation must be applied"

        if made_heic:
            width, height, image = info(3)
            assert width > height and image["/Width"] == 1200
            print("heic ok")
        else:
            print("heic skipped (sips could not write HEIC here)")

        try:
            pdf_images.images_to_pdf([os.path.join(work, "missing.jpg")])
        except ValueError:
            pass
        else:
            raise AssertionError("a missing image should fail")
        assert os.path.basename(pdf_images.images_to_pdf([photo])) == "photo-2.pdf"  # never overwrites
        print("ALL PASSED")
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
