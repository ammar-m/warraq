#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Draws the app icon and writes it as an .iconset folder (build.sh turns it into .icns).

Usage: python3 tools/make_icon.py <output.iconset>
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

S = 2048  # drawn at double size, then scaled down for smooth edges
RED = (238, 66, 56)
ORANGE = (255, 138, 61)


def gradient(size, start, end):
    """Diagonal two-colour gradient."""
    mid = tuple((a + b) // 2 for a, b in zip(start, end))
    tiny = Image.new("RGB", (2, 2))
    tiny.putdata([start, mid, mid, end])
    return tiny.resize((size, size), Image.BILINEAR)


def rounded_mask(size, box, radius):
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius=radius, fill=255)
    return mask


def bold_font(size):
    for path in (
        "/System/Library/Fonts/SFNSRounded.ttf",
        "/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
    ):
        try:
            font = ImageFont.truetype(path, size)
            try:
                font.set_variation_by_name("Heavy")
            except Exception:
                pass
            return font
        except Exception:
            continue
    return None


def draw_icon():
    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    # Rounded tile, inset the way macOS icons are.
    tile_box = (200, 200, S - 200, S - 200)
    tile_mask = rounded_mask(S, tile_box, 370)
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 90), (0, 24), tile_mask)
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(36)))
    canvas.paste(gradient(S, RED, ORANGE), (0, 0), tile_mask)

    # White sheet of paper with a soft shadow.
    sheet_box = (640, 480, 1408, 1500)
    sheet_mask = rounded_mask(S, sheet_box, 96)
    sheet_shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sheet_shadow.paste((120, 20, 0, 110), (0, 30), sheet_mask)
    sheet_shadow = sheet_shadow.filter(ImageFilter.GaussianBlur(40))
    clipped = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    clipped.paste(sheet_shadow, (0, 0), tile_mask)
    canvas = Image.alpha_composite(canvas, clipped)
    canvas.paste((255, 255, 255, 255), (0, 0), sheet_mask)

    draw = ImageDraw.Draw(canvas)

    # "PDF" tag at the top of the sheet.
    font = bold_font(150)
    tag_box = (720, 560, 1090, 760)
    tag = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    tag.paste(gradient(S, RED, ORANGE), (0, 0), rounded_mask(S, tag_box, 52))
    canvas.alpha_composite(tag)
    draw = ImageDraw.Draw(canvas)
    if font is not None:
        draw.text(((tag_box[0] + tag_box[2]) / 2, (tag_box[1] + tag_box[3]) / 2), "PDF", font=font, fill="white", anchor="mm")

    # Two arrows squeezing toward a line: "compress".
    cx, cy = 1024, 1130
    width = 64

    def chevron(tip_y, direction):
        arm = 150
        points = [(cx - arm, tip_y - direction * arm), (cx, tip_y), (cx + arm, tip_y - direction * arm)]
        draw.line(points, fill=RED, width=width, joint="curve")
        for x, y in (points[0], points[2]):
            draw.ellipse((x - width / 2, y - width / 2, x + width / 2, y + width / 2), fill=RED)

    chevron(cy - 70, 1)  # pointing down
    chevron(cy + 70, -1)  # pointing up
    draw.rounded_rectangle((cx - 250, cy - 22, cx + 250, cy + 22), radius=22, fill=ORANGE)
    return canvas


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    icon = draw_icon()
    for points in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            pixels = points * scale
            name = "icon_%dx%d%s.png" % (points, points, "@2x" if scale == 2 else "")
            icon.resize((pixels, pixels), Image.LANCZOS).save(os.path.join(out, name))


if __name__ == "__main__":
    main()
