"""Builds every Jhamgat brand asset from one source: source/jhamgat-symbol-master.svg + the two fonts.

Outputs
  brand/source/   editable SVGs (symbol, app-icon tile, full logo, reverse logo; text as outlines + an
                  editable-text variant)
  brand/png/      transparent PNG exports
  mobile/android/app/src/main/res/  adaptive launcher icon (foreground/background/monochrome),
                  legacy launcher PNGs, native splash drawables
  mobile/assets/brand/  symbol image + fonts used by the Flutter splash

Run:  python brand/tools/build_brand.py   (needs: fonttools, uharfbuzz, rsvg-convert on PATH)
"""
import os
import re
import subprocess
from pathlib import Path

import uharfbuzz as hb
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[2]
BRAND = ROOT / 'brand'
RES = ROOT / 'mobile/android/app/src/main/res'
FLUTTER_ASSETS = ROOT / 'mobile/assets/brand'

# ---------------------------------------------------------------- brand tokens
TEAL = '#08685D'      # deep teal: icon background, splash background
CREAM = '#FCF7EF'     # people + J; wordmark on teal
MINT = '#8BEAC4'      # heads; tagline on teal
INK = '#182225'       # wordmark on light backgrounds
TEAL_DARK = '#024241' # tagline on light backgrounds
WORDMARK_FONT = BRAND / 'fonts/Fredoka-JhamgatWordmark.ttf'
TAGLINE_FONT = BRAND / 'fonts/Quicksand-Bold.ttf'
TILE_RADIUS = 0.211   # corner radius / tile size, measured from the approved logo

# Splash composition (from the approved mockup), relative to the symbol height.
SPLASH_SYMBOL_DP = 140          # also the native splash icon size, so the hand-off is pixel-identical
SPLASH_WORDMARK_W = 1.58
SPLASH_TAGLINE_W = 1.07
SPLASH_GAP_1 = 0.11            # symbol bottom -> wordmark top
SPLASH_GAP_2 = 0.06            # wordmark baseline area -> tagline top

# ---------------------------------------------------------------- symbol
master = (BRAND / 'source/jhamgat-symbol-master.svg').read_text()
SW, SH = map(float, re.search(r'viewBox="0 0 ([\d.]+) ([\d.]+)"', master).groups())
PEOPLE = re.search(r'id="people-j"[^>]* d="([^"]+)"', master).group(1)
HEADS = re.search(r'id="heads"[^>]* d="([^"]+)"', master).group(1)


def symbol_group(x, y, h, people=CREAM, heads=MINT):
    """SVG group drawing the symbol with its bounding box at (x, y) and height h."""
    k = h / SH
    return (f'<g transform="translate({x:.3f} {y:.3f}) scale({k:.6f})">'
            f'<path fill="{people}" d="{PEOPLE}"/><path fill="{heads}" d="{HEADS}"/></g>')


# ---------------------------------------------------------------- text as outlines
def text_outline(text, font_path, target_w, fill, cx, top):
    """Shapes `text` with HarfBuzz (kerning), returns (svg_path_element, ink_height) with the ink box
    exactly `target_w` wide, horizontally centred on cx and with its ink top at `top`."""
    blob = hb.Blob.from_file_path(str(font_path))
    hbfont = hb.Font(hb.Face(blob))
    buf = hb.Buffer(); buf.add_str(text); buf.guess_segment_properties()
    hb.shape(hbfont, buf, {'kern': True, 'liga': True})
    tt = TTFont(str(font_path)); gs = tt.getGlyphSet(); order = tt.getGlyphOrder()
    placed, x = [], 0
    for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
        placed.append((order[info.codepoint], x + pos.x_offset, pos.y_offset)); x += pos.x_advance
    bp = BoundsPen(gs)
    for name, gx, gy in placed:
        gs[name].draw(TransformPen(bp, (1, 0, 0, 1, gx, gy)))
    xmin, ymin, xmax, ymax = bp.bounds
    s = target_w / (xmax - xmin)
    # font units (y up) -> svg (y down): x' = (x - xmin)*s + left ; y' = (ymax - y)*s + top
    left = cx - target_w / 2
    sp = SVGPathPen(gs)
    for name, gx, gy in placed:
        gs[name].draw(TransformPen(sp, (s, 0, 0, -s, (gx - xmin) * s + left, (ymax - gy) * s + top)))
    return f'<path fill="{fill}" d="{sp.getCommands()}"/>', (ymax - ymin) * s


def text_metrics(text, font_path):
    blob = hb.Blob.from_file_path(str(font_path)); f = hb.Font(hb.Face(blob))
    buf = hb.Buffer(); buf.add_str(text); buf.guess_segment_properties(); hb.shape(f, buf, {'kern': True})
    return sum(p.x_advance for p in buf.glyph_positions), f.face.upem


def svg_doc(w, h, body, title, bg=None):
    rect = f'<rect width="{w}" height="{h}" fill="{bg}"/>' if bg else ''
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w:.0f} {h:.0f}" width="{w:.0f}" height="{h:.0f}">'
            f'<title>{title.replace("&", "&amp;")}</title>{rect}{body}</svg>\n')


def write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True); path.write_text(content); return path


def png(svg_path, out, w=None, h=None, bg=None):
    out.parent.mkdir(parents=True, exist_ok=True)
    cmd = ['rsvg-convert', str(svg_path), '-o', str(out)]
    if w: cmd += ['-w', str(w)]
    if h: cmd += ['-h', str(h)]
    if bg: cmd += ['-b', bg]
    subprocess.run(cmd, check=True)


# ---------------------------------------------------------------- brand kit SVGs
SRC = BRAND / 'source'
# 1. Symbol only, transparent, with clear space of 10% around it. Use on deep teal.
pad = 0.10 * SH
sym_svg = write(SRC / 'jhamgat-symbol.svg',
                svg_doc(SW + 2 * pad, SH + 2 * pad, symbol_group(pad, pad, SH), 'Jhamgat symbol'))

# 2. App-icon tile (approved composition): symbol on the deep-teal rounded square.
T = 1000.0
sym_h_in_tile = 0.786 * T              # approved: symbol is 78.6% of the tile height
sym_w_in_tile = sym_h_in_tile * SW / SH
tile_body = (f'<rect width="{T}" height="{T}" rx="{TILE_RADIUS * T}" fill="{TEAL}"/>'
             + symbol_group((T - sym_w_in_tile) / 2, (T - sym_h_in_tile) / 2 + 0.011 * T, sym_h_in_tile))
tile_svg = write(SRC / 'jhamgat-app-icon.svg', svg_doc(T, T, tile_body, 'Jhamgat app icon'))

# 3. Full logo for light backgrounds, matching the approved artwork's proportions (1254 px canvas).
C = 1254.0
k = C / 1254.0
logo_body = (f'<rect x="{322 * k}" y="{173 * k}" width="{609 * k}" height="{617 * k}" rx="{TILE_RADIUS * 609 * k}" fill="{TEAL}"/>'
             + symbol_group(322 * k + (609 - 609 * 0.786 * SW / SH) / 2 * k, 173 * k + (617 - 617 * 0.786) / 2 * k + 7 * k, 617 * 0.786 * k))
wm, wm_h = text_outline('Jhamgat', WORDMARK_FONT, 944 * k, INK, C / 2, 841 * k)
tg, tg_h = text_outline('Split Bills & Plan', TAGLINE_FONT, 659 * k, TEAL_DARK, C / 2, 1067 * k)
logo_svg = write(SRC / 'jhamgat-logo.svg', svg_doc(C, C, logo_body + wm + tg, 'Jhamgat — Split Bills & Plan'))

# 4. Reverse logo (splash lockup): symbol without tile, cream wordmark, mint tagline, on deep teal.
h = 1000.0
canvas_w = 2200.0
y = 300.0
rev = symbol_group((canvas_w - h * SW / SH) / 2, y, h)
y += h + SPLASH_GAP_1 * h
wm_r, wm_rh = text_outline('Jhamgat', WORDMARK_FONT, SPLASH_WORDMARK_W * h, CREAM, canvas_w / 2, y)
y += wm_rh + SPLASH_GAP_2 * h
tg_r, tg_rh = text_outline('Split Bills & Plan', TAGLINE_FONT, SPLASH_TAGLINE_W * h, MINT, canvas_w / 2, y)
canvas_h = y + tg_rh + 300
rev_svg = write(SRC / 'jhamgat-logo-reverse.svg', svg_doc(canvas_w, canvas_h, rev + wm_r + tg_r, 'Jhamgat — reverse', bg=TEAL))
rev_t_svg = write(SRC / 'jhamgat-logo-reverse-transparent.svg',
                  svg_doc(canvas_w, canvas_h, rev + wm_r + tg_r, 'Jhamgat — reverse (transparent)'))

# 5. Editable-text variant of the full logo (needs the two fonts installed).
edit_body = (logo_body
             + f'<text x="{C / 2}" y="{841 * k + 0.73 * 198 * k}" text-anchor="middle" font-family="Fredoka" font-weight="700" '
               f'font-stretch="110%" font-size="{198 * k * 1.06:.1f}" fill="{INK}">Jhamgat</text>'
             + f'<text x="{C / 2}" y="{1067 * k + 0.78 * 74 * k}" text-anchor="middle" font-family="Quicksand" font-weight="700" '
               f'font-size="{74 * k * 1.12:.1f}" fill="{TEAL_DARK}">Split Bills &amp; Plan</text>')
write(SRC / 'jhamgat-logo-editable-text.svg', svg_doc(C, C, edit_body, 'Jhamgat logo (editable text: Fredoka Bold 110% width, Quicksand Bold)'))

# ---------------------------------------------------------------- PNG exports
P = BRAND / 'png'
png(sym_svg, P / 'jhamgat-symbol-1024.png', h=1024)
png(tile_svg, P / 'jhamgat-app-icon-1024.png', w=1024)
png(logo_svg, P / 'jhamgat-logo-2048.png', w=2048)
png(rev_svg, P / 'jhamgat-logo-reverse-2048.png', w=2048)
png(rev_t_svg, P / 'jhamgat-logo-reverse-transparent-2048.png', w=2048)
# Play Store listing icon: full-bleed square (Google applies its own mask), 512 x 512.
play = write(Path('/tmp/jhamgat-play.svg'), svg_doc(512, 512, symbol_group((512 - 300 * SW / SH) / 2, (512 - 300) / 2, 300), 'Play icon', bg=TEAL))
png(play, P / 'jhamgat-play-store-512.png', w=512)


# ---------------------------------------------------------------- Android: vector drawables
def vd_group(x, y, h, people, heads):
    k = h / SH
    return (f'    <group android:translateX="{x:.4f}" android:translateY="{y:.4f}" android:scaleX="{k:.6f}" android:scaleY="{k:.6f}">\n'
            f'        <path android:fillColor="{people}" android:pathData="{PEOPLE}"/>\n'
            f'        <path android:fillColor="{heads}" android:pathData="{HEADS}"/>\n'
            f'    </group>\n')


def vector(w_dp, h_dp, vw, vh, body, comment):
    return ('<?xml version="1.0" encoding="utf-8"?>\n'
            f'<!-- {comment} Generated by brand/tools/build_brand.py; edit the master SVG, not this file. -->\n'
            '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
            f'    android:width="{w_dp}dp" android:height="{h_dp}dp"\n'
            f'    android:viewportWidth="{vw}" android:viewportHeight="{vh}">\n{body}</vector>\n')


# Adaptive icon foreground: 108x108dp canvas, only the inner 72dp is visible and the safe zone is a
# 66dp circle. A 48dp-high symbol keeps every point inside that circle (bbox half-diagonal 31.0dp).
FG_H = 48.0
fg_x = (108 - FG_H * SW / SH) / 2
fg_y = (108 - FG_H) / 2 + 0.5   # approved artwork sits the symbol 1% low for optical balance
write(RES / 'drawable/ic_launcher_foreground.xml',
      vector(108, 108, 108, 108, vd_group(fg_x, fg_y, FG_H, CREAM, MINT), 'Adaptive icon foreground: Jhamgat symbol.'))
# Android 13 themed icon: same shape, single colour (the system tints it).
write(RES / 'drawable/ic_launcher_monochrome.xml',
      vector(108, 108, 108, 108, vd_group(fg_x, fg_y, FG_H, '#FFFFFFFF', '#FFFFFFFF'), 'Themed (monochrome) icon layer.'))

adaptive = ('<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@color/ic_launcher_background"/>\n'
            '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>\n'
            '    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>\n'
            '</adaptive-icon>\n')
write(RES / 'mipmap-anydpi-v26/ic_launcher.xml', adaptive)
write(RES / 'mipmap-anydpi-v26/ic_launcher_round.xml', adaptive)

colors = ('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
          f'    <color name="ic_launcher_background">{TEAL}</color>\n'
          f'    <color name="splash_background">{TEAL}</color>\n'
          '    <color name="app_background">#F7F8FA</color>\n'
          '</resources>\n')
write(RES / 'values/colors.xml', colors)

# Native splash symbol. Android 12+: the icon canvas is 288dp and only a 192dp circle shows; the symbol
# at SPLASH_SYMBOL_DP high fits inside it. Pre-12: the same drawable is centred in the launch background.
SP = SPLASH_SYMBOL_DP
write(RES / 'drawable/splash_icon.xml',
      vector(288, 288, 288, 288, vd_group((288 - SP * SW / SH) / 2, (288 - SP) / 2, SP, CREAM, MINT),
             'Android 12+ splash icon (288dp canvas, content inside the 192dp circle).'))
sp_w = round(SP * SW / SH, 3)
write(RES / 'drawable/splash_symbol.xml',
      vector(sp_w, SP, round(SW, 2), round(SH, 2),
             f'    <path android:fillColor="{CREAM}" android:pathData="{PEOPLE}"/>\n'
             f'    <path android:fillColor="{MINT}" android:pathData="{HEADS}"/>\n',
             'Pre-Android-12 launch screen symbol.'))
launch = ('<?xml version="1.0" encoding="utf-8"?>\n'
          '<!-- Native launch screen (Android 7-11). Matches the first Flutter frame exactly: same teal, same symbol\n'
          f'     at {SP}dp high, centred, so there is no visible hand-off. -->\n'
          '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
          '    <item android:drawable="@color/splash_background"/>\n'
          f'    <item android:gravity="center" android:width="{sp_w}dp" android:height="{SP}dp" android:drawable="@drawable/splash_symbol"/>\n'
          '</layer-list>\n')
write(RES / 'drawable/launch_background.xml', launch)
write(RES / 'drawable-v21/launch_background.xml', launch)

# Legacy launcher PNGs (Android 7.x, before adaptive icons). Square: rounded tile; round: circle.
legacy_sq = write(Path('/tmp/jhamgat-legacy.svg'), svg_doc(48, 48,
                  f'<rect x="2" y="2" width="44" height="44" rx="{TILE_RADIUS * 44:.2f}" fill="{TEAL}"/>'
                  + symbol_group((48 - 29 * SW / SH) / 2, (48 - 29) / 2 + 0.3, 29), 'legacy'))
legacy_rd = write(Path('/tmp/jhamgat-legacy-round.svg'), svg_doc(48, 48,
                  f'<circle cx="24" cy="24" r="22" fill="{TEAL}"/>'
                  + symbol_group((48 - 26 * SW / SH) / 2, (48 - 26) / 2 + 0.3, 26), 'legacy round'))
for density, px in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    png(legacy_sq, RES / f'mipmap-{density}/ic_launcher.png', w=px)
    png(legacy_rd, RES / f'mipmap-{density}/ic_launcher_round.png', w=px)

# ---------------------------------------------------------------- Flutter splash assets
FLUTTER_ASSETS.mkdir(parents=True, exist_ok=True)
png(sym_svg if False else write(Path('/tmp/jhamgat-symbol-tight.svg'), svg_doc(SW, SH, symbol_group(0, 0, SH), 'tight')),
    FLUTTER_ASSETS / 'symbol.png', h=SP * 4)   # 4x the on-screen size: crisp on xxxhdpi
for f in (WORDMARK_FONT, TAGLINE_FONT):
    (FLUTTER_ASSETS / f.name).write_bytes(f.read_bytes())

print('Brand kit and Android resources generated.')
for p in sorted((BRAND / 'source').glob('*.svg')) + sorted((BRAND / 'png').glob('*.png')):
    print(f'  {p.relative_to(ROOT)}  ({os.path.getsize(p)//1024} KB)')
