#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Draws the Warraq logo: a sheet of paper with a folded corner and the letter "و".

Usage:
    python3 tools/make_icon.py <output.iconset>     # app icon sizes (build.sh makes the .icns)
    python3 tools/make_icon.py --logo <file.png>    # one 512 px PNG for the README
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

S = 2048  # drawn at double size, then scaled down for smooth edges
RED = (238, 66, 56)
ORANGE = (255, 138, 61)
PAPER = (255, 255, 255)
FOLD = (255, 214, 196)

ARABIC_FONTS = (
    "/System/Library/Fonts/SFArabicRounded.ttf",
    "/System/Library/Fonts/SFArabic.ttf",
    "/System/Library/Fonts/GeezaPro.ttc",
    "/System/Library/Fonts/Supplemental/Arial Unicode.ttf",
)


def gradient(size, start, end):
    """Diagonal two-colour gradient."""
    mid = tuple((a + b) // 2 for a, b in zip(start, end))
    tiny = Image.new("RGB", (2, 2))
    tiny.putdata([start, mid, mid, end])
    return tiny.resize((size, size), Image.BILINEAR)


def arabic_font(size):
    for path in ARABIC_FONTS:
        try:
            font = ImageFont.truetype(path, size)
        except Exception:
            continue
        for weight in ("Black", "Heavy", "Bold"):
            try:
                font.set_variation_by_name(weight)
                break
            except Exception:
                continue
        return font
    return None


def draw_icon():
    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    # Rounded tile, inset the way macOS icons are.
    tile_mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(tile_mask).rounded_rectangle((200, 200, S - 200, S - 200), radius=370, fill=255)
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 90), (0, 24), tile_mask)
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(36)))
    canvas.paste(gradient(S, RED, ORANGE), (0, 0), tile_mask)

    # Sheet of paper with the top-right corner folded down.
    left, top, right, bottom = 600, 440, 1448, 1560
    fold = 250
    radius = 90
    sheet_mask = Image.new("L", (S, S), 0)
    mask_draw = ImageDraw.Draw(sheet_mask)
    mask_draw.rounded_rectangle((left, top, right, bottom), radius=radius, fill=255)
    mask_draw.polygon([(right - fold, top), (right, top), (right, top + fold)], fill=0)  # cut the corner off

    sheet_shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sheet_shadow.paste((120, 20, 0, 120), (0, 34), sheet_mask)
    clipped = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    clipped.paste(sheet_shadow.filter(ImageFilter.GaussianBlur(42)), (0, 0), tile_mask)
    canvas = Image.alpha_composite(canvas, clipped)
    canvas.paste(PAPER + (255,), (0, 0), sheet_mask)

    # The folded flap.
    flap = Image.new("L", (S, S), 0)
    ImageDraw.Draw(flap).polygon([(right - fold, top), (right, top + fold), (right - fold, top + fold)], fill=255)
    corner = Image.new("L", (S, S), 0)
    ImageDraw.Draw(corner).rounded_rectangle((right - fold - 200, top - 200, right - fold + fold, top + fold), radius=70, fill=255)
    flap = Image.composite(flap, Image.new("L", (S, S), 0), corner)
    canvas.paste(FOLD + (255,), (0, 0), flap)

    # The letter و (first letter of ورّاق), in the tile's own gradient.
    font = arabic_font(900)
    if font is not None:
        letter_mask = Image.new("L", (S, S), 0)
        ImageDraw.Draw(letter_mask).text(((left + right) / 2, (top + bottom) / 2 + 20), "و", font=font, fill=255, anchor="mm")
        canvas.paste(gradient(S, RED, ORANGE), (0, 0), letter_mask)
    else:  # no Arabic font on this Mac: three text lines instead
        draw = ImageDraw.Draw(canvas)
        for row, width in enumerate((520, 600, 380)):
            y = 900 + row * 150
            draw.rounded_rectangle((right - 120 - width, y, right - 120, y + 60), radius=30, fill=RED)
    return canvas


def main():
    icon = draw_icon()
    if len(sys.argv) == 3 and sys.argv[1] == "--logo":
        icon.resize((512, 512), Image.LANCZOS).save(sys.argv[2])
        return
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for points in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            pixels = points * scale
            name = "icon_%dx%d%s.png" % (points, points, "@2x" if scale == 2 else "")
            icon.resize((pixels, pixels), Image.LANCZOS).save(os.path.join(out, name))


if __name__ == "__main__":
    main()
