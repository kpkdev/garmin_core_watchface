#!/usr/bin/env python3
"""Generate source/GlyphData.mc from the dot-matrix glyph table.

tools/glyphs.json is the source of truth for the face's hand-drawn
dot-matrix glyphs. Edit a glyph there, then run this script to rewrite
source/GlyphData.mc (also used by tools/render_mockup.py).

Grid convention: rows 0..9 top->bottom, cap height occupies rows 1..7,
baseline = row 8 top edge. Columns left->right, bit 0 = leftmost column.
Each glyph is [width, [row0..row9]].
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))


def main():
    with open(os.path.join(HERE, "glyphs.json")) as f:
        table = json.load(f)["glyphs"]

    lines = []
    lines.append("import Toybox.Lang;")
    lines.append("// Generated from tools/glyphs.json by tools/gen_glyphs.py - do not edit.")
    lines.append("// Each glyph: [width, row0..row9]; rows are 10-row grid bitmasks,")
    lines.append("// cap height occupies rows 1..7, bit 0 = leftmost column.")
    lines.append("class GlyphData {")
    lines.append("    hidden var _g;")
    lines.append("")
    lines.append("    function initialize() {")
    lines.append("        _g = {")
    for ch, (w, rows) in table.items():
        if ord(ch) > 127:
            continue  # Monkey C source is ASCII-only; unknown chars render blank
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
    mc = os.path.join(HERE, "..", "source", "GlyphData.mc")
    with open(mc, "w") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote", mc)


if __name__ == "__main__":
    main()
