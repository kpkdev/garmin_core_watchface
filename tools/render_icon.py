#!/usr/bin/env python3
"""Render the launcher icon from the glyph table: the dot-matrix time with
the 12 o'clock triangle and 3/9 ticks. No wordmark or third-party branding.

Usage: render_icon.py [size_px] [out.png]
"""
import os
import sys

from PIL import Image, ImageDraw

sys.argv = sys.argv[:3]  # render_mockup reads an optional theme from argv[3]
import render_mockup as M  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))


def main():
    size = int(sys.argv[1]) if len(sys.argv) > 1 else 218
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(
        HERE, "..", "resources", "drawables", "launcher_icon.png")
    ss = 4  # supersample, then downscale for clean edges
    s = size * ss
    img = Image.new("RGB", (s, s), M.BG)
    d = ImageDraw.Draw(img)
    cx = s / 2

    my, mw, mh = s * 0.07, s / 13, s / 10
    d.polygon([(cx - mw / 2, my), (cx + mw / 2, my), (cx, my + mh)], fill=M.MARK)
    r1, r2 = s * 0.455, s * 0.41
    th = s / 45
    d.rectangle([cx + r2, cx - th / 2, cx + r1, cx + th / 2], fill=M.MARK)
    d.rectangle([cx - r1, cx - th / 2, cx - r2, cx + th / 2], fill=M.MARK)

    txt = "10:09"
    cell = 0.62 * s / M.text_width(txt, 1)
    M.draw_text_centered(d, cx, s * 0.50, s, cell, M.DIGIT, 1.0, txt)

    img = img.resize((size, size), Image.LANCZOS)
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, size - 1, size - 1], fill=255)
    outimg = Image.new("RGB", (size, size), (0, 0, 0))
    outimg.paste(img, (0, 0), mask)
    outimg.save(out)
    print("wrote", out)


if __name__ == "__main__":
    main()
