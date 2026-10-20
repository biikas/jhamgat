"""Correct Devanagari text images: HarfBuzz shaping + font outlines, rasterised with rsvg-convert."""
import io
import subprocess

import uharfbuzz as hb
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTCollection
from PIL import Image

FONT = "/System/Library/Fonts/Kohinoor.ttc"
_tt, _hb, _cache = {}, {}, {}


def _fonts(index):
    if index not in _tt:
        _tt[index] = TTCollection(FONT).fonts[index]
        blob = hb.Blob.from_file_path(FONT)
        _hb[index] = hb.Font(hb.Face(blob, index))
    return _tt[index], _hb[index]


def _is_deva(ch):
    return 0x0900 <= ord(ch) <= 0x097F


def _runs(text):
    """Split into (run, is_devanagari); spaces and punctuation stay with the run they're in."""
    runs, cur, cur_d = [], "", None
    for ch in text:
        d = _is_deva(ch) if ch.isalpha() or _is_deva(ch) else cur_d
        if cur and d != cur_d and d is not None:
            runs.append((cur, bool(cur_d)))
            cur = ""
        cur += ch
        if d is not None:
            cur_d = d
    if cur:
        runs.append((cur, bool(cur_d)))
    return runs


def text_img(text, size, fill=(255, 255, 255), index=3, shadow=False):
    key = (text, size, fill, index, shadow)
    if key in _cache:
        return _cache[key]
    tt, font = _fonts(index)
    upem = tt["head"].unitsPerEm
    order = tt.getGlyphOrder()
    gs = tt.getGlyphSet()
    s = size / upem
    asc, desc = tt["hhea"].ascent, tt["hhea"].descent
    pen = SVGPathPen(gs)
    x = 0
    # Shape Devanagari and Latin runs separately, so "QR स्क्यान" gets proper conjuncts.
    for run, deva_run in _runs(text):
        buf = hb.Buffer()
        buf.add_str(run)
        buf.direction = "ltr"
        buf.script = "Deva" if deva_run else "Latn"
        buf.language = "ne" if deva_run else "en"
        hb.shape(font, buf, {"kern": True, "liga": True})
        for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
            g = order[info.codepoint]
            tp = TransformPen(pen, (1, 0, 0, 1, x + pos.x_offset, pos.y_offset))
            gs[g].draw(tp)
            x += pos.x_advance
    pad = 0.25 * upem
    w_units, h_units = x + 2 * pad, asc - desc + 2 * pad
    W, H = int(w_units * s) + 2, int(h_units * s) + 2
    color = "#%02x%02x%02x" % fill
    path = pen.getCommands()
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {w_units} {h_units}">'
           f'<g transform="translate({pad},{pad + asc}) scale(1,-1)"><path d="{path}" fill="{color}"/></g></svg>')
    png = subprocess.run(["rsvg-convert", "-f", "png"], input=svg.encode(), capture_output=True, check=True).stdout
    im = Image.open(io.BytesIO(png)).convert("RGBA")
    if shadow:
        from PIL import ImageFilter
        a = im.getchannel("A")
        sh = Image.new("RGBA", im.size, (0, 0, 0, 0))
        sh.putalpha(a.point(lambda v: int(v * 0.55)))
        sh = sh.filter(ImageFilter.GaussianBlur(max(3, size // 14)))
        out = Image.new("RGBA", im.size, (0, 0, 0, 0))
        out.alpha_composite(sh, (0, 0))
        out.alpha_composite(im, (0, 0))
        im = out
    _cache[key] = im
    return im
