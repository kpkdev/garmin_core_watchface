#!/usr/bin/env python3
"""Render a preview of the Suunto-style watch face using the glyph table
extracted from Suunto.ttf (tools/glyphs.json), so the preview matches what
the Monkey C face draws.

Usage: render_mockup.py [size_px] [out.png]
"""
import json
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
G = json.load(open(os.path.join(HERE, "glyphs.json")))
GLYPHS = G["glyphs"]

BG = (13, 15, 13)
DIGIT = (216, 221, 208)
GREY = (168, 174, 165)
LIME = (190, 202, 86)
WORDMARK = (226, 229, 222)
MARK = (214, 218, 210)

THEME = sys.argv[3] if len(sys.argv) > 3 else "normal"
# stealth palettes: all text in one muted colour (red sampled from the
# Suunto Core reference photo; green matched to the same muted weight)
STEALTH_COLORS = {"stealth": (232, 67, 60), "stealthgreen": (58, 208, 94)}
STEALTH = THEME in STEALTH_COLORS
if STEALTH:
    C = STEALTH_COLORS[THEME]
    DIGIT = GREY = MARK = C


def glyph(ch):
    if ch == " ":
        return (2, [0] * 10)
    return GLYPHS.get(ch, GLYPHS.get("?") or GLYPHS[" "])


def text_width(s, cell):
    w = sum(glyph(c)[0] for c in s) + (len(s) - 1)
    return w * cell


def draw_text(d, cx, ytop, s, cell, color, center=True, grow=0.0):
    total = text_width(s, cell)
    x = cx - total / 2 if center else cx
    e = cell * grow
    for ch in s:
        w, rows = glyph(ch)
        for r in range(10):
            m = rows[r]
            if not m:
                continue
            for c in range(w):
                if m >> c & 1:
                    d.rectangle([x + c * cell - e, ytop + r * cell - e,
                                 x + c * cell + cell - 1 + e,
                                 ytop + r * cell + cell - 1 + e],
                                fill=color)
        x += (w + 1) * cell
    return total


def draw_text_centered(d, cx, cy, s, cell, color, max_frac=1.0, text="", grow=0.0):
    """Same placement rule as the watch face: ink centred on cy."""
    if text_width(text, cell) > max_frac * s:
        cell = max_frac * s / text_width(text, 1)
    ytop = cy - 4.5 * cell
    return draw_text(d, cx, ytop, text, cell, color, grow=grow)


def draw_text_left(d, x, cy, s, cell, color, text="", grow=0.0):
    ytop = cy - 4.5 * cell
    return draw_text(d, x, ytop, text, cell, color, center=False, grow=grow)


def main():
    size = int(sys.argv[1]) if len(sys.argv) > 1 else 454
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "mockup_face.png")
    s = size
    img = Image.new("RGB", (s, s), BG)
    d = ImageDraw.Draw(img)
    cx = s / 2

    # top triangle marker
    my, mw, mh = s * 0.058, s / 32, s / 22
    d.polygon([(cx - mw / 2, my), (cx + mw / 2, my), (cx, my + mh)], fill=MARK)
    # side ticks at 3 and 9 o'clock
    r1, r2 = s * 0.4475, s * 0.4275
    th = max(2, s / 120)
    d.rectangle([cx + r2, cx - th / 2, cx + r1, cx + th / 2], fill=MARK)
    d.rectangle([cx - r1, cx - th / 2, cx - r2, cx + th / 2], fill=MARK)

    # date band
    draw_text_centered(d, cx, s * 0.244, s, s * 0.0145, DIGIT, 0.84, "Wed 15.7")

    # time band
    cell = s * 0.0330
    if text_width("19:36", cell) > 0.90 * s:
        cell = 0.90 * s / text_width("19:36", 1)
    draw_text_centered(d, cx, s * 0.456, s, cell, DIGIT, 1.0, "19:36")

    # complication row: value + label
    comps = [("432", "ALT"), ("1013", "BAR"), ("8642", "STP"), ("72", "HR")]
    xs = [cx - s * 0.28, cx - s * 0.095, cx + s * 0.095, cx + s * 0.28]
    for (val, lab), x in zip(comps, xs):
        draw_text_centered(d, x, s * 0.614, s, s * 0.0100, GREY, 0.16, lab, 0.10)
        draw_text_centered(d, x, s * 0.704, s, s * 0.0085, DIGIT, 0.16, val)

    # second-time-zone band
    draw_text_centered(d, cx + s * 0.050, s * 0.8015, s, s * 0.0130, DIGIT, 0.55, "14:24")
    draw_text_left(d, cx - s * 0.300, s * 0.8015, s, s * 0.0100, GREY, "UTC+2", 0.10)

    # Garmin wordmark: bitmap in normal mode, glyph-font wordmark in stealth
    wm_path = None if STEALTH else os.path.join(HERE, "..", "..", "garmin_wordmark_pale.png")
    wm = None
    if wm_path and os.path.exists(wm_path):
        wm = Image.open(wm_path).convert("RGBA")
        tw = int(s * 0.24)
        wm = wm.resize((tw, max(1, int(tw * wm.height / wm.width))), Image.LANCZOS)
    if STEALTH:
        draw_text_centered(d, cx, s * 0.895, s, s * 0.0085, MARK, 0.40, "GARMIN")
    elif wm is not None:
        img.paste(wm, (int(cx - wm.width / 2), int(s * 0.895 - wm.height / 2)), wm)
    else:
        d.rectangle([cx - s * 0.09, s * 0.885, cx + s * 0.09, s * 0.885 + s * 0.018],
                    fill=WORDMARK)

    # circular mask
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, s - 1, s - 1], fill=255)
    outimg = Image.new("RGB", (s, s), (0, 0, 0))
    outimg.paste(img, (0, 0), mask)
    outimg.save(out)
    print("wrote", out)


if __name__ == "__main__":
    main()
