#!/usr/bin/env python3
"""Extract segment-grid glyph shapes from Suunto.ttf.

Renders every supported character from the Suunto LCD font, rasterises it on a
fixed baseline grid (10 rows: 7 cap rows + ascender headroom + descender room)
and emits:
  * ../source/GlyphData.mc   - Monkey C glyph table (used by the watch face)
  * glyphs.json              - same table for tools/render_mockup.py

Grid convention: rows 0..9 top->bottom, cap height occupies rows 1..7,
baseline = row 8 top edge. Columns left->right, bit 0 = leftmost column.
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONT_PATH = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "Suunto.ttf")

CHARS = (
    "0123456789"
    "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    "abcdefghijklmnopqrstuvwxyz"
    " .,:-+%/" + "'" + '"' + "\u00b0"
)

ROWS = 10          # grid rows: 0..9, cap height sits in rows 1..7
CAP_ROWS = 7       # cap height spans 7 grid rows
FONT_SIZE = 200    # render size for extraction (cap height ~ CAP_ROWS px-ish)

# extra glyphs not present (or not clean) in the TTF, drawn by hand on the
# same 10-row grid: bit 0 = leftmost column.
MANUAL = {
    # degree sign: small 2x2 ring top-right of cap height
    "\u00b0": [
        3, [0, 0b010, 0b101, 0b010, 0, 0, 0, 0, 0, 0],
    ],
    # apostrophe / quote: two ticks at cap height
    "'": [1, [0, 0b1, 0b1, 0, 0, 0, 0, 0, 0, 0]],
    '"': [3, [0, 0b101, 0b101, 0, 0, 0, 0, 0, 0, 0]],
}


def glyph_grid(font, ch):
    cap_h = -font.getbbox("H", anchor="ls")[1]  # cap height in px
    win_h = int(round(cap_h * 1.5))
    win_top = -int(round(cap_h * 1.2))          # relative to baseline
    pad = 4
    img = Image.new("L", (cap_h * 2 + 2 * pad, win_h + 2 * pad), 0)
    d = ImageDraw.Draw(img)
    d.text((pad, pad - win_top), ch, fill=255, font=font, anchor="ls")
    # ink bbox
    bbox = img.getbbox()
    if bbox is None:
        return 2, [0] * ROWS                    # space / missing glyph
    x0, y0, x1, y1 = bbox
    cols = max(1, int(round((x1 - x0) / cap_h * CAP_ROWS)))
    cols = min(cols, 10)
    baseline_y = pad - win_top  # baseline row in image pixel coords
    rows = [0] * ROWS
    for r in range(ROWS):
        # grid row r covers [win_top + r*win_h/ROWS, win_top + (r+1)*win_h/ROWS)
        ry0 = baseline_y + win_top + r * win_h / ROWS
        ry1 = ry0 + win_h / ROWS
        mask = 0
        for c in range(cols):
            cx0 = x0 + c * (x1 - x0) / cols
            cx1 = cx0 + (x1 - x0) / cols
            box = img.crop((int(cx0), int(max(0, ry0)), int(cx1) + 1, int(max(0, ry1))))
            if box.size[0] == 0 or box.size[1] == 0:
                continue
            hist = box.histogram()
            total = box.size[0] * box.size[1]
            ink = total - hist[0]
            if ink * 2 > total:                 # >50% coverage
                mask |= 1 << c
        rows[r] = mask
    return cols, rows


def main():
    font = ImageFont.truetype(FONT_PATH, FONT_SIZE)
    table = {}
    for ch in CHARS:
        if ch == " ":
            table[ch] = [2, [0] * ROWS]
            continue
        if ch in MANUAL:
            table[ch] = MANUAL[ch]
            continue
        cols, rows = glyph_grid(font, ch)
        table[ch] = [cols, rows]

    # sanity report
    for ch in CHARS:
        w, rows = table[ch]
        ink = sum(bin(r).count("1") for r in rows)
        if ch != " " and ink == 0:
            print("WARNING: empty glyph", repr(ch))

    out_json = os.path.join(HERE, "glyphs.json")
    with open(out_json, "w") as f:
        json.dump({"rows": ROWS, "cap_rows": CAP_ROWS, "glyphs": table}, f)

    mc = os.path.join(HERE, "..", "source", "GlyphData.mc")
    lines = []
    lines.append("import Toybox.Lang;")
    lines.append("// Auto-generated from Suunto.ttf by tools/gen_glyphs.py - do not edit.")
    lines.append("// Each glyph: [width, row0..row9]; rows are 10-row grid bitmasks,")
    lines.append("// cap height occupies rows 1..7, bit 0 = leftmost column.")
    lines.append("class GlyphData {")
    lines.append("    hidden var _g;")
    lines.append("")
    lines.append("    function initialize() {")
    lines.append("        _g = {")
    for ch in CHARS:
        if ord(ch) > 127:
            continue  # Monkey C source is ASCII-only; unknown chars render blank
        w, rows = table[ch]
        key = ch if ch not in ('"', "\\") else "\\" + ch
        key = '"' + key + '"'
        rows_lit = ",".join(str(r) for r in rows)
        lines.append(f'            {key} => [{w}, {rows_lit}],')
    lines[-1] = lines[-1].rstrip(",")
    lines.append("        };")
    lines.append("    }")
    lines.append("")
    lines.append("    function glyph(ch as String) as Array<Number> or Null {")
    lines.append("        var v = _g[ch];")
    lines.append("        if (v == null) {")
    lines.append("            return null;")
    lines.append("        }")
    lines.append("        return v as Array<Number>;")
    lines.append("    }")
    lines.append("}")
    with open(mc, "w") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote", out_json, "and", mc)


if __name__ == "__main__":
    main()
