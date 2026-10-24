"""Jhamgat avatars: 50+ original, Nepal-inspired profile pictures (flat vector, drawn in code).

Run: python3 make_avatars.py   ->  svg/*.svg, ../../mobile/assets/avatars/*.png (384 px) and sheet.png (preview)
Each avatar is a 512x512 square that also reads well cropped to a circle (keep the subject inside r=230).
Keys are stable: the app stores nothing but the uploaded PNG, so renaming a key only changes the gallery.
"""
import os
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
SVG_DIR = os.path.join(HERE, "svg")
PNG_DIR = os.path.join(HERE, "..", "..", "mobile", "assets", "avatars")

SKIN = ["#F2C6A0", "#E3A982", "#C98B62", "#9E6B47"]
INK = "#2B2118"
RED = "#D7263D"
CRIMSON = "#B3122E"
BLUE = "#1F4AA8"


def bg(c1, c2, extra=""):
    return f'''<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{c1}"/><stop offset="1" stop-color="{c2}"/></linearGradient></defs>
<rect width="512" height="512" fill="url(#g)"/>
<circle cx="420" cy="90" r="120" fill="#fff" opacity=".10"/><circle cx="70" cy="460" r="110" fill="#fff" opacity=".08"/>{extra}'''


def svg(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">{body}</svg>'


# ------------------------------------------------------------------ people: one friendly face, many outfits

def eyes(y=262, closed=False, glasses=False, x1=212, x2=300):
    if closed:
        e = f'<path d="M{x1-14} {y} q14 10 28 0 M{x2-14} {y} q14 10 28 0" stroke="{INK}" stroke-width="7" fill="none" stroke-linecap="round"/>'
    else:
        e = (f'<ellipse cx="{x1}" cy="{y}" rx="11" ry="13" fill="{INK}"/><ellipse cx="{x2}" cy="{y}" rx="11" ry="13" fill="{INK}"/>'
             f'<circle cx="{x1+4}" cy="{y-5}" r="4" fill="#fff"/><circle cx="{x2+4}" cy="{y-5}" r="4" fill="#fff"/>')
    if glasses:
        e += (f'<circle cx="{x1}" cy="{y}" r="27" fill="#fff" fill-opacity=".18" stroke="{INK}" stroke-width="7"/>'
              f'<circle cx="{x2}" cy="{y}" r="27" fill="#fff" fill-opacity=".18" stroke="{INK}" stroke-width="7"/>'
              f'<path d="M{x1+27} {y} h34" stroke="{INK}" stroke-width="7"/>')
    return e


def face(skin, smile="big", cheeks=True, y=0, tika=False, bindi=False, phuli=False, mustache=None, beard=None, eyes_kw=None):
    s = f'<g transform="translate(0 {y})">'
    s += f'<rect x="226" y="320" width="60" height="60" rx="20" fill="{skin}"/>'  # neck
    s += f'<ellipse cx="146" cy="268" rx="20" ry="28" fill="{skin}"/><ellipse cx="366" cy="268" rx="20" ry="28" fill="{skin}"/>'  # ears
    s += f'<ellipse cx="256" cy="262" rx="112" ry="120" fill="{skin}"/>'
    if beard:
        s += f'<path d="M150 270 q8 150 106 156 q98 -6 106 -156 q-30 70 -106 72 q-76 -2 -106 -72z" fill="{beard}"/>'
    s += eyes(**(eyes_kw or {}))
    if cheeks:
        s += '<ellipse cx="185" cy="305" rx="22" ry="13" fill="#FF7A7A" opacity=".35"/><ellipse cx="327" cy="305" rx="22" ry="13" fill="#FF7A7A" opacity=".35"/>'
    s += f'<path d="M248 280 q8 14 16 0" stroke="{INK}" stroke-opacity=".35" stroke-width="5" fill="none" stroke-linecap="round"/>'  # nose
    if mustache:
        s += f'<path d="M206 318 q50 -26 100 0 q-22 14 -50 6 q-28 8 -50 -6z" fill="{mustache}"/>'
    if smile == "big":
        s += f'<path d="M216 322 q40 46 80 0 z" fill="#7A2230"/><path d="M228 330 q28 18 56 0" fill="#FF8C8C"/>'
    elif smile == "soft":
        s += f'<path d="M222 326 q34 26 68 0" stroke="{INK}" stroke-width="8" fill="none" stroke-linecap="round"/>'
    elif smile == "o":
        s += f'<ellipse cx="256" cy="332" rx="14" ry="17" fill="#7A2230"/>'
    if tika:
        s += f'<ellipse cx="256" cy="200" rx="16" ry="24" fill="{RED}"/><circle cx="252" cy="190" r="4" fill="#fff" opacity=".6"/>'
        s += '<circle cx="246" cy="214" r="3" fill="#F7E7A1"/><circle cx="262" cy="206" r="3" fill="#F7E7A1"/>'  # rice grains
    if bindi:
        s += f'<circle cx="256" cy="210" r="9" fill="{CRIMSON}"/>'
    if phuli:
        s += '<circle cx="272" cy="292" r="7" fill="#F5C542" stroke="#B8860B" stroke-width="2"/>'
    return s + '</g>'


def body(color, collar=None, skin=None):
    s = f'<path d="M86 512 q10 -120 170 -130 q160 10 170 130z" fill="{color}"/>'
    if collar:
        s += f'<path d="M216 384 l40 46 l40 -46" fill="none" stroke="{collar}" stroke-width="12" stroke-linejoin="round"/>'
    return s


def hair(kind, color=INK):
    return {
        "short": f'<path d="M144 250 q-6 -128 112 -132 q120 2 114 132 q-18 -64 -60 -74 q-20 26 -66 22 q-58 -6 -78 -10 q-14 26 -22 62z" fill="{color}"/>',
        "side": f'<path d="M140 262 q-6 -140 118 -144 q122 4 116 140 q-30 -80 -110 -84 q-60 4 -84 40 q-26 26 -40 48z" fill="{color}"/>',
        "long": f'<path d="M132 300 q-26 -186 124 -186 q150 0 124 186 q8 120 -20 170 l-30 -130 q-30 -110 -74 -120 q-44 10 -74 120 l-30 130 q-28 -50 -20 -170z" fill="{color}"/>'
                f'<path d="M150 236 q50 -80 106 -82 q56 2 106 82 q-50 -36 -106 -38 q-56 2 -106 38z" fill="{color}"/>',
        "bun": f'<circle cx="256" cy="118" r="44" fill="{color}"/><path d="M140 270 q-10 -148 116 -148 q126 0 116 148 q-14 -86 -116 -92 q-102 6 -116 92z" fill="{color}"/>',
        "braid": f'<path d="M140 270 q-10 -150 116 -150 q126 0 116 150 q-14 -86 -116 -92 q-102 6 -116 92z" fill="{color}"/>'
                 f'<g fill="{color}"><circle cx="372" cy="330" r="20"/><circle cx="378" cy="368" r="18"/><circle cx="382" cy="402" r="16"/><circle cx="384" cy="432" r="14"/></g>'
                 f'<circle cx="384" cy="452" r="9" fill="{RED}"/>',
        "white": f'<path d="M144 256 q-4 -130 112 -132 q118 2 112 132 q-22 -70 -112 -74 q-90 4 -112 74z" fill="#EDEDED"/>',
        "curly": f'<g fill="{color}">' + "".join(f'<circle cx="{x}" cy="{y}" r="34"/>' for x, y in
                                                 [(170, 200), (210, 160), (256, 146), (302, 160), (342, 200), (150, 244), (362, 244)]) + '</g>',
    }[kind]


def dhaka_topi(y=0, base="#F4F1EA"):
    # Dhaka fabric: geometric rows of diamonds in red, black and orange.
    pat = ""
    for row, col in enumerate([RED, INK, "#F28C28"]):
        for i in range(7):
            x = 160 + i * 32 + (row % 2) * 16
            yy = 128 + row * 22 + y
            pat += f'<path d="M{x} {yy} l10 -9 l10 9 l-10 9z" fill="{col}"/>'
    return (f'<path d="M144 {200+y} q0 -86 112 -96 q112 10 112 96 q-112 -26 -224 0z" fill="{base}"/>'
            f'<clipPath id="tp"><path d="M144 {200+y} q0 -86 112 -96 q112 10 112 96 q-112 -26 -224 0z"/></clipPath>'
            f'<g clip-path="url(#tp)">{pat}</g>'
            f'<path d="M144 {200+y} q112 -26 224 0" stroke="#000" stroke-opacity=".15" stroke-width="6" fill="none"/>')


def person(key, bgc, skin, parts_back="", parts_front="", face_kw=None, clothes="#2F6BFF", collar=None, hair_kind="short", hair_color=INK):
    s = bg(*bgc) + parts_back + body(clothes, collar)
    if hair_kind in ("long", "braid"):
        s += hair(hair_kind, hair_color)
    s += face(skin, **(face_kw or {}))
    if hair_kind and hair_kind not in ("long", "braid"):
        s += hair(hair_kind, hair_color)
    elif hair_kind in ("long", "braid"):
        s += f'<path d="M150 236 q50 -84 106 -86 q56 2 106 86 q-50 -36 -106 -38 q-56 2 -106 38z" fill="{hair_color}"/>'
    return svg(s + parts_front)


def pote(y=410):
    # Green glass-bead necklace worn by married women, with a gold tilhari.
    beads = "".join(f'<circle cx="{256 + 92 * __import__("math").cos(a / 10)}" cy="{y - 40 + 52 * __import__("math").sin(a / 10)}" r="7" fill="#1E9E5A"/>'
                    for a in range(2, 30))
    return beads + f'<rect x="244" y="{y+4}" width="24" height="40" rx="8" fill="#F5C542" stroke="#B8860B" stroke-width="3"/>'


PEOPLE = {}

PEOPLE["dhaka-topi-dai"] = person("dhaka", ("#2F6BFF", "#7A5AF8"), SKIN[1], clothes="#1E2A44", collar="#F4F1EA",
                                  face_kw={"tika": True, "mustache": INK}, hair_kind="short",
                                  parts_front=dhaka_topi())
PEOPLE["hajurba"] = person("hajurba", ("#F5A300", "#FF6B3D"), SKIN[2], clothes="#E9E4D8", collar="#9C8F7A",
                           face_kw={"smile": "soft", "mustache": "#F2F2F2", "eyes_kw": {"glasses": True}, "tika": True},
                           hair_kind="white", parts_front=dhaka_topi(base="#2B2B2B"))
PEOPLE["hajurama"] = person("hajurama", ("#E6399B", "#FF8A00"), SKIN[2], clothes=CRIMSON,
                            face_kw={"smile": "soft", "tika": True, "phuli": True, "eyes_kw": {"glasses": True}},
                            hair_kind="bun", hair_color="#E8E8E8",
                            parts_front='<path d="M86 512 q10 -120 170 -130 q30 2 50 8 l-120 122z" fill="#F7E7A1" opacity=".9"/>')
PEOPLE["teej-didi"] = person("teej", ("#12B76A", "#0A8F78"), SKIN[0], clothes=RED,
                             face_kw={"bindi": True, "phuli": True}, hair_kind="long",
                             parts_front=pote() + '<path d="M86 512 q10 -120 170 -130 l-50 130z" fill="#F5C542" opacity=".55"/>')
PEOPLE["newari-didi"] = person("newari", ("#7A1F2B", "#C2410C"), SKIN[1], clothes=INK,
                               face_kw={"tika": True, "smile": "soft"}, hair_kind="bun",
                               parts_front=f'<path d="M86 512 q10 -120 170 -130 q160 10 170 130z" fill="none" stroke="{RED}" stroke-width="14"/>'
                                           '<path d="M150 440 l212 -40" stroke="#F5C542" stroke-width="10"/>')
PEOPLE["tharu-baini"] = person("tharu", ("#0BA5EC", "#12B76A"), SKIN[3], clothes="#F4F1EA",
                               face_kw={"bindi": True}, hair_kind="braid",
                               parts_front='<path d="M150 236 q0 -110 106 -116 q106 6 106 116 q-50 -60 -106 -62 q-56 2 -106 62z" fill="#FFFFFF"/>'
                                           + "".join(f'<circle cx="{x}" cy="402" r="9" fill="#C0C7D1" stroke="#8A94A6" stroke-width="2"/>' for x in range(196, 330, 22)))
PEOPLE["sherpa-dai"] = person("sherpa", ("#93C5FD", "#2563EB"), SKIN[2], clothes="#DC2626", collar="#FDE68A",
                              face_kw={"smile": "big"}, hair_kind=None,
                              parts_back='<path d="M0 420 L150 250 L230 330 L320 210 L512 420 V512 H0z" fill="#fff" opacity=".55"/>',
                              parts_front='<path d="M140 220 q0 -110 116 -110 q116 0 116 110z" fill="#F59E0B"/>'
                                          '<path d="M140 212 h232 v26 h-232z" fill="#B45309"/><circle cx="256" cy="98" r="22" fill="#FDE68A"/>'
                                          '<g transform="translate(0 -40)"><rect x="176" y="222" width="70" height="40" rx="18" fill="#1F2937"/><rect x="266" y="222" width="70" height="40" rx="18" fill="#1F2937"/>'
                                          '<rect x="186" y="230" width="50" height="22" rx="10" fill="#60A5FA"/><rect x="276" y="230" width="50" height="22" rx="10" fill="#60A5FA"/></g>')
PEOPLE["gurkha"] = person("gurkha", ("#365314", "#65A30D"), SKIN[1], clothes="#3F6212", collar="#1A2E05",
                          face_kw={"smile": "soft", "mustache": INK}, hair_kind="short",
                          parts_front='<path d="M110 196 q146 -40 292 0 l-20 18 q-126 -30 -252 0z" fill="#4D5B2C"/>'
                                      '<path d="M170 196 q86 -110 172 0z" fill="#566534"/><path d="M110 196 q60 -10 70 -40 q10 30 0 46z" fill="#4D5B2C"/>'
                                      '<g transform="translate(300 156) rotate(20)"><path d="M0 0 q24 6 40 24 q-28 -6 -46 -4z" fill="#E5E7EB"/><rect x="-14" y="-4" width="16" height="8" rx="3" fill="#78350F"/></g>')
PEOPLE["sadhu-baba"] = person("sadhu", ("#F97316", "#FACC15"), SKIN[2], clothes="#EA580C",
                              face_kw={"smile": "soft", "beard": "#D1D5DB", "eyes_kw": {"closed": True}},
                              hair_kind=None,
                              parts_front='<path d="M150 230 q0 -140 106 -140 q106 0 106 140 q-20 -70 -106 -74 q-86 4 -106 74z" fill="#9CA3AF"/>'
                                          '<circle cx="256" cy="94" r="36" fill="#9CA3AF"/>'
                                          '<path d="M226 196 h60 M226 208 h60 M226 220 h60" stroke="#fff" stroke-width="6" stroke-linecap="round"/><circle cx="256" cy="208" r="8" fill="#DC2626"/>'
                                          + "".join(f'<circle cx="{256 + 70 * __import__("math").cos(a / 6)}" cy="{420 + 40 * __import__("math").sin(a / 6)}" r="8" fill="#7C2D12"/>' for a in range(0, 19)))
PEOPLE["kumari"] = person("kumari", ("#B91C1C", "#F59E0B"), SKIN[0], clothes=CRIMSON,
                          face_kw={"smile": "soft"}, hair_kind="bun",
                          parts_front='<path d="M178 250 q-30 -10 -34 4 M334 250 q30 -10 34 4" stroke="#111" stroke-width="7" fill="none"/>'
                                      '<ellipse cx="256" cy="200" rx="9" ry="16" fill="#111"/><path d="M244 200 q12 -14 24 0 q-12 14 -24 0z" fill="#fff"/><circle cx="256" cy="200" r="4" fill="#111"/>'
                                      '<path d="M160 160 l30 -50 l20 40 l46 -60 l46 60 l20 -40 l30 50z" fill="#F5C542" stroke="#B8860B" stroke-width="4"/>'
                                      '<circle cx="256" cy="120" r="10" fill="#DC2626"/>')
PEOPLE["momo-chef"] = person("chef", ("#FB7185", "#F97316"), SKIN[1], clothes="#FFFFFF", collar="#E11D48",
                             face_kw={"smile": "big", "mustache": INK}, hair_kind="short",
                             parts_front='<path d="M170 170 h172 v34 h-172z" fill="#fff" stroke="#E5E7EB" stroke-width="4"/>'
                                         '<circle cx="200" cy="140" r="40" fill="#fff"/><circle cx="256" cy="118" r="50" fill="#fff"/><circle cx="312" cy="140" r="40" fill="#fff"/>'
                                         '<g transform="translate(330 400)"><path d="M0 30 q0 -40 40 -40 q40 0 40 40z" fill="#FDF2E9" stroke="#D6B89C" stroke-width="4"/>'
                                         '<path d="M14 0 q26 -26 52 0" stroke="#D6B89C" stroke-width="4" fill="none"/></g>')
PEOPLE["trekker"] = person("trekker", ("#0EA5E9", "#22C55E"), SKIN[1], clothes="#F59E0B",
                           face_kw={"smile": "big"}, hair_kind="side",
                           parts_back='<path d="M0 400 L120 280 L200 350 L300 230 L512 430 V512 H0z" fill="#fff" opacity=".4"/>',
                           parts_front='<path d="M150 190 q106 -60 212 0 l40 6 l-60 10 q-90 -30 -192 0z" fill="#0F766E"/>'
                                       '<path d="M150 412 l20 100 M362 412 l-20 100" stroke="#1F2937" stroke-width="18"/>')
PEOPLE["student"] = person("student", ("#6366F1", "#06B6D4"), SKIN[0], clothes="#E5E7EB", collar=BLUE,
                           face_kw={"smile": "soft", "eyes_kw": {"glasses": True}}, hair_kind="side",
                           parts_front=f'<path d="M248 392 l8 -8 l8 8 l-8 70z" fill="{BLUE}"/>')
PEOPLE["cricket-fan"] = person("cricket", ("#1D4ED8", "#DC2626"), SKIN[1], clothes="#2563EB", collar="#DC2626",
                               face_kw={"smile": "big"}, hair_kind="short",
                               parts_front='<g transform="translate(176 282) scale(.22)"><path d="M0 0 L100 60 L30 60 L100 120 L0 120z" fill="#DC143C" stroke="#003893" stroke-width="10"/></g>'
                                           '<g transform="translate(318 282) scale(.22)"><path d="M0 0 L100 60 L30 60 L100 120 L0 120z" fill="#DC143C" stroke="#003893" stroke-width="10"/></g>'
                                           '<text x="256" y="480" font-family="Arial" font-weight="900" font-size="54" fill="#fff" text-anchor="middle">NEP</text>')
PEOPLE["footballer"] = person("football", ("#16A34A", "#84CC16"), SKIN[3], clothes="#DC2626", collar="#fff",
                              face_kw={"smile": "big"}, hair_kind="curly",
                              parts_front='<g transform="translate(360 400)"><circle r="44" fill="#fff" stroke="#111" stroke-width="4"/>'
                                          '<path d="M0 -18 l17 12 l-6 20 h-22 l-6 -20z" fill="#111"/></g>')
PEOPLE["rapper"] = person("rapper", ("#111827", "#7C3AED"), SKIN[2], clothes="#7C3AED",
                          face_kw={"smile": "soft"}, hair_kind=None,
                          parts_front='<path d="M146 200 q0 -96 110 -96 q110 0 110 96z" fill="#F43F5E"/><path d="M146 190 h-44 q-6 18 10 26 h34z" fill="#E11D48"/>'
                                      '<path d="M128 262 q0 -150 128 -150 q128 0 128 150" stroke="#111827" stroke-width="16" fill="none"/>'
                                      '<rect x="108" y="238" width="40" height="70" rx="16" fill="#111827"/><rect x="364" y="238" width="40" height="70" rx="16" fill="#111827"/>'
                                      '<path d="M206 400 q50 40 100 0" stroke="#F5C542" stroke-width="8" fill="none"/>')
PEOPLE["madal-player"] = person("madal", ("#B45309", "#F59E0B"), SKIN[2], clothes="#F4F1EA", collar=RED,
                                face_kw={"smile": "big", "eyes_kw": {"closed": True}}, hair_kind=None,
                                parts_front=dhaka_topi() + '<g transform="translate(256 452)"><rect x="-120" y="-40" width="240" height="80" rx="40" fill="#92400E"/>'
                                            '<ellipse cx="-120" cy="0" rx="22" ry="40" fill="#FDE68A" stroke="#78350F" stroke-width="5"/>'
                                            '<ellipse cx="120" cy="0" rx="22" ry="40" fill="#FDE68A" stroke="#78350F" stroke-width="5"/>'
                                            '<path d="M-100 -36 L100 36 M-100 36 L100 -36" stroke="#FDE68A" stroke-width="4" opacity=".7"/></g>')
PEOPLE["gaine-sarangi"] = person("gaine", ("#0F766E", "#14B8A6"), SKIN[3], clothes="#F4F1EA", collar="#0F766E",
                                 face_kw={"smile": "soft", "mustache": INK}, hair_kind="short",
                                 parts_front=dhaka_topi(base="#E5E7EB") + '<g transform="translate(360 330) rotate(18)"><path d="M-30 0 q30 -30 60 0 q14 70 -30 120 q-44 -50 -30 -120z" fill="#92400E"/>'
                                             '<rect x="-8" y="-110" width="16" height="114" rx="6" fill="#78350F"/><path d="M-4 -100 v200 M4 -100 v200" stroke="#FDE68A" stroke-width="2"/></g>')
PEOPLE["paraglider"] = person("para", ("#38BDF8", "#818CF8"), SKIN[0], clothes="#F97316",
                              face_kw={"smile": "big"}, hair_kind=None,
                              parts_back='<path d="M40 150 q216 -150 432 0 q-216 -60 -432 0z" fill="#F43F5E"/><path d="M40 150 L200 360 M472 150 L312 360" stroke="#fff" stroke-width="3"/>',
                              parts_front='<path d="M140 250 q0 -130 116 -130 q116 0 116 130 l-20 4 q-10 -100 -96 -104 q-86 4 -96 104z" fill="#FACC15"/>'
                                          '<path d="M190 340 l20 30 M322 340 l-20 30" stroke="#111" stroke-width="8"/>')
PEOPLE["deusi-crew"] = person("deusi", ("#7C2D12", "#F59E0B"), SKIN[1], clothes="#FDE68A", collar="#F97316",
                              face_kw={"smile": "o", "tika": True}, hair_kind="short",
                              parts_front=''.join(f'<circle cx="{256 + 120 * __import__("math").cos(a / 7)}" cy="{386 + 30 * __import__("math").sin(a / 7)}" r="15" fill="{["#F97316", "#FACC15"][a % 2]}"/>' for a in range(0, 22))
                                          + '<g transform="translate(400 120)"><path d="M0 40 q-40 -30 0 -40 q40 10 0 40z" fill="#FDE68A"/><circle cy="40" r="6" fill="#F97316"/></g>')
PEOPLE["tea-picker"] = person("tea", ("#15803D", "#4ADE80"), SKIN[2], clothes="#BE185D",
                              face_kw={"smile": "big", "bindi": True}, hair_kind="long",
                              parts_back='<path d="M100 120 h312 l-30 200 h-252z" fill="#A16207"/>'
                                         + "".join(f'<path d="M{x} 130 l12 -40 l12 40z" fill="#22C55E"/>' for x in range(120, 400, 28))
                                         + '<path d="M100 120 h312 M110 170 h292 M118 220 h276" stroke="#713F12" stroke-width="6"/>',
                              parts_front='<path d="M120 300 L170 120 M392 300 L342 120" stroke="#713F12" stroke-width="10"/>')
PEOPLE["kite-kid"] = person("kite", ("#60A5FA", "#A78BFA"), SKIN[1], clothes="#22C55E",
                            face_kw={"smile": "big"}, hair_kind="side",
                            parts_back='<g transform="translate(400 110) rotate(45)"><path d="M0 -60 L44 0 L0 60 L-44 0z" fill="#F43F5E"/><path d="M0 -60 V60 M-44 0 H44" stroke="#fff" stroke-width="4"/></g>'
                                       '<path d="M400 170 q-60 120 -80 220" stroke="#fff" stroke-width="3" fill="none"/>',
                            parts_front='<g transform="translate(320 420)"><ellipse rx="34" ry="26" fill="#F5C542"/><rect x="-6" y="-26" width="12" height="52" fill="#B45309"/></g>')
PEOPLE["lakhe"] = svg(bg("#7F1D1D", "#EF4444") +
                      '<g transform="translate(256 270)">'
                      + "".join(f'<path d="M0 0 L{200 * __import__("math").cos(a / 9 * 3.14159)} {-200 * __import__("math").sin(a / 9 * 3.14159) - 10} L{180 * __import__("math").cos((a + .5) / 9 * 3.14159)} {-170 * __import__("math").sin((a + .5) / 9 * 3.14159)}z" fill="#111"/>' for a in range(-1, 11))
                      + '<ellipse rx="140" ry="150" fill="#DC2626"/>'
                      '<path d="M-110 -40 q50 -50 90 -10 M110 -40 q-50 -50 -90 -10" stroke="#111" stroke-width="14" fill="none"/>'
                      '<circle cx="-56" cy="-4" r="30" fill="#fff"/><circle cx="56" cy="-4" r="30" fill="#fff"/><circle cx="-56" cy="-4" r="14" fill="#111"/><circle cx="56" cy="-4" r="14" fill="#111"/>'
                      '<ellipse cy="40" rx="30" ry="22" fill="#991B1B"/>'
                      '<path d="M-80 80 q80 60 160 0 v20 q-80 50 -160 0z" fill="#fff"/><path d="M-60 86 l10 30 l10 -24 l10 28 l10 -26 l10 28 l10 -26 l10 28 l10 -26 l10 30 l10 -40" fill="#fff"/>'
                      '<circle cy="-90" r="14" fill="#F5C542"/><path d="M-140 -60 q-20 -60 20 -90 M140 -60 q20 -60 -20 -90" stroke="#F5C542" stroke-width="10" fill="none"/></g>')
PEOPLE["bus-conductor"] = person("conductor", ("#EAB308", "#F97316"), SKIN[2], clothes="#0EA5E9", collar="#fff",
                                 face_kw={"smile": "o"}, hair_kind=None,
                                 parts_front='<path d="M146 210 q0 -100 110 -100 q110 0 110 100z" fill="#1E3A8A"/><path d="M146 206 h-50 q-4 20 14 26 h36z" fill="#1E40AF"/>'
                                             '<g transform="translate(110 360) rotate(-20)"><rect width="90" height="60" rx="14" fill="#fff"/><text x="45" y="40" font-family="Arial" font-weight="900" font-size="26" text-anchor="middle" fill="#DC2626">दाइ!</text></g>')


# ------------------------------------------------------------------ animals

ANIMALS = {}
ANIMALS["red-panda"] = svg(bg("#FDBA74", "#C2410C") + '''
<g transform="translate(256 290)">
<path d="M-150 -90 q-20 -90 70 -70z M150 -90 q20 -90 -70 -70z" fill="#7C2D12"/><path d="M-130 -100 q-8 -50 40 -46z M130 -100 q8 -50 -40 -46z" fill="#FDE68A"/>
<ellipse rx="170" ry="140" fill="#C2410C"/>
<path d="M-150 30 q40 -90 100 -60 q30 40 0 110 q-70 20 -100 -50z M150 30 q-40 -90 -100 -60 q-30 40 0 110 q70 20 100 -50z" fill="#fff"/>
<path d="M-60 -70 q-30 -10 -40 20 M60 -70 q30 -10 40 20" stroke="#fff" stroke-width="20" stroke-linecap="round"/>
<ellipse cx="-60" cy="10" rx="18" ry="22" fill="#2B2118"/><ellipse cx="60" cy="10" rx="18" ry="22" fill="#2B2118"/><circle cx="-54" cy="2" r="6" fill="#fff"/><circle cx="66" cy="2" r="6" fill="#fff"/>
<ellipse cy="60" rx="24" ry="16" fill="#2B2118"/><path d="M-20 90 q20 18 40 0" stroke="#2B2118" stroke-width="7" fill="none" stroke-linecap="round"/>
<path d="M-60 76 v40 M60 76 v40" stroke="#7C2D12" stroke-width="0"/></g>''')
ANIMALS["rhino"] = svg(bg("#86EFAC", "#15803D") + '''
<g transform="translate(256 300)">
<ellipse cx="-110" cy="-110" rx="30" ry="40" fill="#6B7280"/><ellipse cx="110" cy="-110" rx="30" ry="40" fill="#6B7280"/>
<path d="M-150 -60 q0 -90 150 -90 q150 0 150 90 v80 q0 120 -150 130 q-150 -10 -150 -130z" fill="#9CA3AF"/>
<path d="M-150 0 q20 30 0 60 M150 0 q-20 30 0 60" stroke="#6B7280" stroke-width="10" fill="none"/>
<path d="M-30 30 q-10 -90 30 -170 q40 80 30 170z" fill="#F3F4F6" stroke="#D1D5DB" stroke-width="5"/>
<circle cx="-80" cy="-30" r="14" fill="#1F2937"/><circle cx="80" cy="-30" r="14" fill="#1F2937"/><circle cx="-76" cy="-35" r="5" fill="#fff"/><circle cx="84" cy="-35" r="5" fill="#fff"/>
<ellipse cy="110" rx="80" ry="40" fill="#6B7280"/><ellipse cx="-30" cy="104" rx="10" ry="14" fill="#374151"/><ellipse cx="30" cy="104" rx="10" ry="14" fill="#374151"/></g>''')
ANIMALS["bengal-tiger"] = svg(bg("#FDE047", "#EA580C") + '''
<g transform="translate(256 280)">
<circle cx="-120" cy="-120" r="40" fill="#F97316"/><circle cx="120" cy="-120" r="40" fill="#F97316"/><circle cx="-120" cy="-120" r="20" fill="#FDE68A"/><circle cx="120" cy="-120" r="20" fill="#FDE68A"/>
<ellipse rx="170" ry="155" fill="#F97316"/>
<path d="M-40 -150 l20 50 l20 -50 M40 -150 l-10 40 M-170 -20 l60 10 M-170 30 l60 0 M170 -20 l-60 10 M170 30 l-60 0" stroke="#1F2937" stroke-width="14" stroke-linecap="round"/>
<ellipse cy="70" rx="110" ry="80" fill="#FFF7ED"/>
<ellipse cx="-60" cy="-20" rx="18" ry="22" fill="#14532D"/><ellipse cx="60" cy="-20" rx="18" ry="22" fill="#14532D"/><circle cx="-54" cy="-28" r="6" fill="#fff"/><circle cx="66" cy="-28" r="6" fill="#fff"/>
<path d="M-26 34 h52 l-26 26z" fill="#BE185D"/><path d="M0 60 v20 M0 80 q-30 20 -50 0 M0 80 q30 20 50 0" stroke="#1F2937" stroke-width="7" fill="none" stroke-linecap="round"/></g>''')
ANIMALS["yak"] = svg(bg("#BAE6FD", "#0369A1") + '''
<path d="M0 420 L140 300 L230 360 L330 260 L512 430 V512 H0z" fill="#fff" opacity=".6"/>
<g transform="translate(256 290)">
<path d="M-90 -110 q-110 -10 -120 -110 q60 70 130 60z M90 -110 q110 -10 120 -110 q-60 70 -130 60z" fill="#F5F5F4" stroke="#A8A29E" stroke-width="5"/>
<path d="M-150 -80 q0 -90 150 -90 q150 0 150 90 q20 110 -30 190 q-40 50 -120 50 q-80 0 -120 -50 q-50 -80 -30 -190z" fill="#44403C"/>
<path d="M-90 -150 q90 -40 180 0 q-40 40 -90 30 q-50 10 -90 -30z" fill="#292524"/>
<ellipse cy="100" rx="80" ry="60" fill="#78716C"/><ellipse cx="-30" cy="96" rx="10" ry="14" fill="#1C1917"/><ellipse cx="30" cy="96" rx="10" ry="14" fill="#1C1917"/>
<circle cx="-70" cy="-10" r="15" fill="#fff"/><circle cx="70" cy="-10" r="15" fill="#fff"/><circle cx="-66" cy="-8" r="8" fill="#1C1917"/><circle cx="74" cy="-8" r="8" fill="#1C1917"/>
<path d="M-60 160 q60 30 120 0" stroke="#DC2626" stroke-width="10" fill="none"/><circle cy="182" r="14" fill="#F5C542"/></g>''')
ANIMALS["danfe"] = svg(bg("#22D3EE", "#7C3AED") + '''
<g transform="translate(256 280)">
<path d="M-40 -150 q-10 -50 10 -70 M0 -160 q0 -60 20 -70 M30 -150 q20 -50 40 -60" stroke="#16A34A" stroke-width="8" stroke-linecap="round"/>
<circle cx="-30" cy="-220" r="12" fill="#22C55E"/><circle cx="20" cy="-232" r="12" fill="#22C55E"/><circle cx="70" cy="-212" r="12" fill="#22C55E"/>
<path d="M-110 200 q-40 -200 110 -340 q150 140 110 340z" fill="#0E7490"/>
<path d="M-100 40 q100 -120 200 0 q-30 160 -100 160 q-70 0 -100 -160z" fill="#7C3AED"/>
<path d="M-80 -60 q80 -110 160 0 q-20 60 -80 70 q-60 -10 -80 -70z" fill="#16A34A"/>
<path d="M-40 -50 q40 -40 80 0 q-40 20 -80 0z" fill="#22D3EE"/>
<circle cx="-14" cy="-40" r="9" fill="#111"/><circle cx="-11" cy="-43" r="3" fill="#fff"/>
<path d="M20 -36 l50 10 l-50 14z" fill="#E7E5E4"/>
<path d="M-70 90 q70 40 140 0 M-80 140 q80 40 160 0" stroke="#F97316" stroke-width="12" fill="none" stroke-linecap="round"/></g>''')
ANIMALS["snow-leopard"] = svg(bg("#E0F2FE", "#64748B") + '''
<g transform="translate(256 280)">
<circle cx="-115" cy="-115" r="34" fill="#E5E7EB"/><circle cx="115" cy="-115" r="34" fill="#E5E7EB"/><circle cx="-115" cy="-115" r="16" fill="#9CA3AF"/><circle cx="115" cy="-115" r="16" fill="#9CA3AF"/>
<ellipse rx="165" ry="150" fill="#F3F4F6"/>
<g fill="none" stroke="#4B5563" stroke-width="9"><circle cx="-100" cy="-60" r="16"/><circle cx="100" cy="-60" r="16"/><circle cx="-40" cy="-110" r="14"/><circle cx="40" cy="-110" r="14"/><circle cx="-130" cy="20" r="14"/><circle cx="130" cy="20" r="14"/></g>
<ellipse cx="-58" cy="-10" rx="22" ry="18" fill="#A7F3D0"/><ellipse cx="58" cy="-10" rx="22" ry="18" fill="#A7F3D0"/><ellipse cx="-58" cy="-10" rx="6" ry="16" fill="#111"/><ellipse cx="58" cy="-10" rx="6" ry="16" fill="#111"/>
<path d="M-22 44 h44 l-22 22z" fill="#F9A8D4"/><path d="M0 66 v14 M0 80 q-26 18 -44 0 M0 80 q26 18 44 0" stroke="#4B5563" stroke-width="7" fill="none" stroke-linecap="round"/></g>''')
ANIMALS["elephant"] = svg(bg("#A5B4FC", "#4338CA") + '''
<g transform="translate(256 270)">
<path d="M-90 -40 q-150 -40 -130 80 q10 70 90 60z M90 -40 q150 -40 130 80 q-10 70 -90 60z" fill="#94A3B8"/>
<path d="M-60 -40 q-90 -20 -80 60 q6 40 50 40z M60 -40 q90 -20 80 60 q-6 40 -50 40z" fill="#F9A8D4" opacity=".6"/>
<ellipse cy="-20" rx="110" ry="120" fill="#CBD5E1"/>
<path d="M-30 40 q-10 120 30 170 q30 20 40 -10 q-30 -40 -10 -160z" fill="#CBD5E1"/>
<path d="M-40 60 q-30 30 -60 20 M40 60 q30 30 60 20" stroke="#F8FAFC" stroke-width="16" stroke-linecap="round"/>
<circle cx="-46" cy="-30" r="13" fill="#1E293B"/><circle cx="46" cy="-30" r="13" fill="#1E293B"/><circle cx="-42" cy="-34" r="4" fill="#fff"/><circle cx="50" cy="-34" r="4" fill="#fff"/>
<path d="M-50 -130 q50 -40 100 0 q-50 30 -100 0z" fill="#F59E0B"/><circle cy="-122" r="12" fill="#DC2626"/>
<path d="M-30 -100 l-10 20 h80 l-10 -20" fill="#F59E0B"/></g>''')
ANIMALS["tihar-kukur"] = svg(bg("#FDE68A", "#F97316") + '''
<g transform="translate(256 280)">
<path d="M-120 -80 q-70 0 -60 110 q20 30 50 0z M120 -80 q70 0 60 110 q-20 30 -50 0z" fill="#92400E"/>
<ellipse rx="130" ry="130" fill="#D97706"/>
<ellipse cy="60" rx="80" ry="64" fill="#FDE68A"/>
<ellipse cx="-50" cy="-10" rx="15" ry="18" fill="#1F2937"/><ellipse cx="50" cy="-10" rx="15" ry="18" fill="#1F2937"/><circle cx="-45" cy="-16" r="5" fill="#fff"/><circle cx="55" cy="-16" r="5" fill="#fff"/>
<ellipse cy="38" rx="24" ry="17" fill="#1F2937"/><path d="M-20 70 q20 16 40 0" stroke="#1F2937" stroke-width="7" fill="none" stroke-linecap="round"/>
<path d="M-8 76 q8 40 16 0z" fill="#F43F5E"/>
<ellipse cy="-70" rx="12" ry="20" fill="#DC2626"/><circle cx="-4" cy="-60" r="3" fill="#FEF3C7"/><circle cx="6" cy="-74" r="3" fill="#FEF3C7"/></g>
''' + "".join(f'<circle cx="{256 + 150 * __import__("math").cos(a / 8 + 0.2)}" cy="{430 + 34 * __import__("math").sin(a / 8 + 0.2)}" r="18" fill="{["#F97316", "#FACC15"][a % 2]}"/>' for a in range(0, 26)))
ANIMALS["gai-tihar"] = svg(bg("#BBF7D0", "#16A34A") + '''
<g transform="translate(256 290)">
<path d="M-110 -110 q-50 -40 -40 -100 q30 60 70 70z M110 -110 q50 -40 40 -100 q-30 60 -70 70z" fill="#FDE68A"/>
<path d="M-150 -70 q-70 -10 -80 40 q50 20 90 -10z M150 -70 q70 -10 80 40 q-50 20 -90 -10z" fill="#F5F5F4"/>
<path d="M-120 -90 q0 -60 120 -60 q120 0 120 60 v90 q0 70 -40 110 q-40 30 -80 30 q-40 0 -80 -30 q-40 -40 -40 -110z" fill="#FAFAF9"/>
<path d="M-40 -150 q40 60 30 120 q60 -40 50 -110z" fill="#A16207" opacity=".7"/>
<ellipse cy="110" rx="80" ry="54" fill="#FBCFE8"/><ellipse cx="-28" cy="106" rx="9" ry="12" fill="#BE185D"/><ellipse cx="28" cy="106" rx="9" ry="12" fill="#BE185D"/>
<circle cx="-56" cy="-10" r="14" fill="#1F2937"/><circle cx="56" cy="-10" r="14" fill="#1F2937"/><circle cx="-52" cy="-14" r="5" fill="#fff"/><circle cx="60" cy="-14" r="5" fill="#fff"/>
<ellipse cy="-70" rx="12" ry="18" fill="#DC2626"/></g>''' + "".join(f'<circle cx="{256 + 120 * __import__("math").cos(a / 7 + 0.4)}" cy="{460 + 22 * __import__("math").sin(a / 7 + 0.4)}" r="16" fill="{["#F97316", "#FACC15"][a % 2]}"/>' for a in range(0, 22)))
ANIMALS["kaag"] = svg(bg("#93C5FD", "#1E3A8A") + '''
<g transform="translate(256 290)">
<path d="M-140 160 q-60 -150 40 -260 q140 -90 220 30 q50 100 -20 230z" fill="#111827"/>
<path d="M-120 60 q-40 -70 30 -110 q60 40 30 120z" fill="#1F2937"/>
<circle cx="40" cy="-60" r="26" fill="#fff"/><circle cx="46" cy="-60" r="14" fill="#111"/><circle cx="50" cy="-64" r="5" fill="#fff"/>
<path d="M90 -40 l110 30 l-110 30 q-20 -30 0 -60z" fill="#374151"/>
<ellipse cx="10" cy="-120" rx="10" ry="16" fill="#DC2626"/>
<g transform="translate(150 100)"><path d="M-40 -10 q40 -30 80 0 q-10 40 -40 40 q-30 0 -40 -40z" fill="#F59E0B"/><circle cy="-14" r="10" fill="#FDE68A"/></g></g>''')
ANIMALS["langur"] = svg(bg("#FCD34D", "#B45309") + '''
<g transform="translate(256 290)">
<circle cx="-140" cy="-10" r="40" fill="#D6D3D1"/><circle cx="140" cy="-10" r="40" fill="#D6D3D1"/>
<ellipse rx="150" ry="160" fill="#E7E5E4"/>
<path d="M-110 -120 q110 -80 220 0 q-50 -10 -110 20 q-60 -30 -110 -20z" fill="#A8A29E"/>
<path d="M-100 -20 q0 -70 100 -70 q100 0 100 70 q0 120 -100 140 q-100 -20 -100 -140z" fill="#44403C"/>
<circle cx="-40" cy="-20" r="18" fill="#FDE68A"/><circle cx="40" cy="-20" r="18" fill="#FDE68A"/><circle cx="-40" cy="-20" r="8" fill="#111"/><circle cx="40" cy="-20" r="8" fill="#111"/>
<ellipse cx="-12" cy="40" rx="6" ry="9" fill="#111"/><ellipse cx="12" cy="40" rx="6" ry="9" fill="#111"/><path d="M-30 80 q30 20 60 0" stroke="#111" stroke-width="7" fill="none" stroke-linecap="round"/>
<g transform="translate(110 120)"><circle r="34" fill="#F59E0B"/><path d="M-6 -34 q6 -20 18 -22" stroke="#15803D" stroke-width="6" fill="none"/></g></g>''')
ANIMALS["musk-deer"] = svg(bg("#D9F99D", "#4D7C0F") + '''
<g transform="translate(256 290)">
<path d="M-100 -120 q-60 -60 -30 -110 q20 60 60 70z M100 -120 q60 -60 30 -110 q-20 60 -60 70z" fill="#A16207"/>
<ellipse cx="-110" cy="-90" rx="44" ry="26" fill="#A16207" transform="rotate(-30 -110 -90)"/><ellipse cx="110" cy="-90" rx="44" ry="26" fill="#A16207" transform="rotate(30 110 -90)"/>
<path d="M-100 -100 q0 -40 100 -40 q100 0 100 40 q0 140 -100 200 q-100 -60 -100 -200z" fill="#CA8A04"/>
<path d="M-50 -60 q50 -30 100 0 q-10 120 -50 150 q-40 -30 -50 -150z" fill="#FEF3C7"/>
<circle cx="-56" cy="-40" r="16" fill="#1F2937"/><circle cx="56" cy="-40" r="16" fill="#1F2937"/><circle cx="-50" cy="-46" r="6" fill="#fff"/><circle cx="62" cy="-46" r="6" fill="#fff"/>
<ellipse cy="80" rx="20" ry="14" fill="#1F2937"/>
<path d="M-12 96 q-4 40 -18 60 M12 96 q4 40 18 60" stroke="#F5F5F4" stroke-width="8" stroke-linecap="round"/></g>''')
ANIMALS["gharial"] = svg(bg("#67E8F9", "#0E7490") + '''
<path d="M0 360 q128 -40 256 0 t256 0 V512 H0z" fill="#0891B2" opacity=".6"/>
<g transform="translate(256 300)">
<path d="M-170 40 q0 -110 120 -110 h150 q70 10 90 60 q-20 40 -90 50 h-150 q-120 0 -120 0z" fill="#4D7C0F"/>
<path d="M-170 40 q0 60 120 50 h150 q60 -4 90 -40" fill="#65A30D"/>
<circle cx="-90" cy="-70" r="34" fill="#4D7C0F"/><circle cx="-90" cy="-74" r="20" fill="#FEF9C3"/><circle cx="-86" cy="-74" r="10" fill="#111"/>
''' + "".join(f'<path d="M{x} 10 l8 16 l8 -16z" fill="#fff"/>' for x in range(-40, 200, 22)) + '''
<circle cx="200" cy="-4" r="16" fill="#3F6212"/></g>''')
ANIMALS["blue-sheep"] = svg(bg("#E0E7FF", "#475569") + '''
<path d="M0 430 L160 280 L260 360 L380 250 L512 400 V512 H0z" fill="#fff" opacity=".5"/>
<g transform="translate(256 290)">
<path d="M-60 -120 q-140 -40 -150 80 q-6 60 50 60 q-40 -50 0 -90 q40 -30 100 -20z M60 -120 q140 -40 150 80 q6 60 -50 60 q40 -50 0 -90 q-40 -30 -100 -20z" fill="#A8A29E" stroke="#78716C" stroke-width="5"/>
<path d="M-90 -90 q0 -50 90 -50 q90 0 90 50 q10 130 -90 210 q-100 -80 -90 -210z" fill="#94A3B8"/>
<path d="M-40 60 q40 -20 80 0 q-10 60 -40 70 q-30 -10 -40 -70z" fill="#E2E8F0"/>
<circle cx="-46" cy="-30" r="14" fill="#FDE68A"/><circle cx="46" cy="-30" r="14" fill="#FDE68A"/><rect x="-54" y="-34" width="16" height="7" rx="3" fill="#111"/><rect x="38" y="-34" width="16" height="7" rx="3" fill="#111"/>
<ellipse cx="-10" cy="96" rx="6" ry="9" fill="#334155"/><ellipse cx="10" cy="96" rx="6" ry="9" fill="#334155"/></g>''')


# ------------------------------------------------------------------ food, places and culture

THINGS = {}
THINGS["momo"] = svg(bg("#FEF3C7", "#F97316") + '''
<ellipse cx="256" cy="380" rx="200" ry="60" fill="#B45309" opacity=".25"/>
<ellipse cx="256" cy="360" rx="190" ry="50" fill="#FFFFFF" stroke="#E5E7EB" stroke-width="6"/>
''' + "".join(f'''<g transform="translate({x} {y})"><path d="M-70 30 q0 -80 70 -86 q70 6 70 86 q-70 24 -140 0z" fill="#FFF8EE" stroke="#E4CDB4" stroke-width="5"/>
<path d="M-40 -30 q40 -40 80 0 M-50 -10 q50 -40 100 0" stroke="#E4CDB4" stroke-width="5" fill="none"/><path d="M0 -60 q4 -18 -6 -24" stroke="#E4CDB4" stroke-width="6" fill="none"/>
<circle cx="-24" cy="10" r="7" fill="#2B2118"/><circle cx="24" cy="10" r="7" fill="#2B2118"/><path d="M-10 22 q10 10 20 0" stroke="#2B2118" stroke-width="5" fill="none" stroke-linecap="round"/>
<ellipse cx="-38" cy="22" rx="10" ry="6" fill="#FB7185" opacity=".5"/><ellipse cx="38" cy="22" rx="10" ry="6" fill="#FB7185" opacity=".5"/></g>''' for x, y in [(170, 320), (342, 320), (256, 260)]) + '''
<g transform="translate(400 150)"><path d="M-40 0 q40 -60 80 0 q0 40 -40 50 q-40 -10 -40 -50z" fill="#DC2626"/><path d="M-10 -10 q10 -30 20 0" stroke="#fff" stroke-width="5" fill="none" opacity=".6"/></g>
<path d="M120 170 q20 -30 0 -60 M160 160 q20 -30 0 -60" stroke="#fff" stroke-width="8" fill="none" stroke-linecap="round" opacity=".8"/>''')
THINGS["chiya"] = svg(bg("#FDE68A", "#B45309") + '''
<path d="M190 150 q30 -40 0 -80 M256 150 q30 -40 0 -80 M322 150 q30 -40 0 -80" stroke="#fff" stroke-width="12" fill="none" stroke-linecap="round" opacity=".8"/>
<path d="M140 190 h232 l-24 230 q-4 30 -34 30 h-116 q-30 0 -34 -30z" fill="#FFFFFF" fill-opacity=".85" stroke="#fff" stroke-width="6"/>
<path d="M146 230 h220 l-18 186 q-4 22 -26 22 h-132 q-22 0 -26 -22z" fill="#C2783E"/>
<path d="M372 240 q70 0 60 70 q-10 60 -70 60" stroke="#fff" stroke-width="18" fill="none"/>
<circle cx="216" cy="320" r="10" fill="#2B2118"/><circle cx="296" cy="320" r="10" fill="#2B2118"/><path d="M232 346 q24 22 48 0" stroke="#2B2118" stroke-width="7" fill="none" stroke-linecap="round"/>
<text x="256" y="490" font-family="Arial" font-weight="900" font-size="40" fill="#fff" text-anchor="middle">चिया</text>''')
THINGS["sel-roti"] = svg(bg("#FED7AA", "#C2410C") + '''
<circle cx="256" cy="270" r="170" fill="none" stroke="#B45309" stroke-width="64"/>
<circle cx="256" cy="270" r="170" fill="none" stroke="#D97706" stroke-width="44"/>
<circle cx="256" cy="270" r="170" fill="none" stroke="#FBBF24" stroke-width="10" stroke-dasharray="6 24" opacity=".8"/>
<circle cx="226" cy="270" r="10" fill="#2B2118"/><circle cx="286" cy="270" r="10" fill="#2B2118"/><path d="M236 300 q20 18 40 0" stroke="#2B2118" stroke-width="7" fill="none" stroke-linecap="round"/>''')
THINGS["juju-dhau"] = svg(bg("#FEE2E2", "#B91C1C") + '''
<path d="M110 240 h292 q-10 170 -146 186 q-136 -16 -146 -186z" fill="#B45309"/>
<ellipse cx="256" cy="240" rx="146" ry="36" fill="#FEF9C3"/><ellipse cx="256" cy="236" rx="120" ry="24" fill="#FDE68A"/>
<path d="M150 300 h212" stroke="#78350F" stroke-width="6" opacity=".5"/>
<circle cx="216" cy="350" r="10" fill="#2B2118"/><circle cx="296" cy="350" r="10" fill="#2B2118"/><path d="M236 372 q20 16 40 0" stroke="#2B2118" stroke-width="7" fill="none" stroke-linecap="round"/>
<text x="256" y="150" font-family="Arial" font-weight="900" font-size="46" fill="#fff" text-anchor="middle">जुजु धौ</text>''')
THINGS["yomari"] = svg(bg("#FBCFE8", "#9D174D") + '''
<g transform="translate(256 300) rotate(-20)">
<path d="M-60 -170 q-90 120 -70 200 q20 70 130 70 q110 0 130 -70 q20 -80 -70 -200 q-60 40 -120 0z" fill="#FFFBF0" stroke="#E4CDB4" stroke-width="6"/>
<path d="M-60 -170 q60 40 120 0" stroke="#E4CDB4" stroke-width="6" fill="none"/>
<circle cx="-30" cy="20" r="10" fill="#2B2118"/><circle cx="40" cy="20" r="10" fill="#2B2118"/><path d="M-6 44 q12 14 24 0" stroke="#2B2118" stroke-width="6" fill="none" stroke-linecap="round"/>
<path d="M-50 70 q50 30 100 0" stroke="#92400E" stroke-width="10" fill="none" opacity=".5"/></g>''')
THINGS["dal-bhat"] = svg(bg("#BBF7D0", "#15803D") + '''
<circle cx="256" cy="276" r="190" fill="#D1D5DB"/><circle cx="256" cy="276" r="170" fill="#E5E7EB"/>
<path d="M150 300 q0 -110 106 -110 q106 0 106 110z" fill="#FFFFFF" stroke="#E5E7EB" stroke-width="4"/>
<circle cx="170" cy="190" r="44" fill="#CA8A04"/><circle cx="170" cy="190" r="34" fill="#FACC15"/>
<circle cx="350" cy="196" r="40" fill="#15803D"/><path d="M330 186 q20 -20 40 0 M326 206 q24 -16 48 0" stroke="#86EFAC" stroke-width="5" fill="none"/>
<circle cx="190" cy="370" r="36" fill="#EA580C"/><circle cx="320" cy="372" r="34" fill="#DC2626"/>
<path d="M300 380 q20 -40 40 -20" stroke="#14532D" stroke-width="6" fill="none"/>
<circle cx="226" cy="270" r="9" fill="#2B2118"/><circle cx="286" cy="270" r="9" fill="#2B2118"/><path d="M240 290 q16 14 32 0" stroke="#2B2118" stroke-width="6" fill="none" stroke-linecap="round"/>''')
THINGS["panipuri"] = svg(bg("#FEF08A", "#65A30D") + '''
''' + "".join(f'<g transform="translate({x} {y})"><circle r="70" fill="#D97706"/><circle r="56" fill="#F59E0B"/><ellipse cy="-14" rx="30" ry="20" fill="#7C2D12"/><ellipse cy="-18" rx="22" ry="12" fill="#84CC16"/></g>' for x, y in [(170, 330), (342, 330), (256, 210)]) + '''
<text x="256" y="480" font-family="Arial" font-weight="900" font-size="40" fill="#fff" text-anchor="middle">पानीपुरी</text>''')
THINGS["laliguras"] = svg(bg("#FCE7F3", "#DB2777") + '''
<g transform="translate(256 260)">''' + "".join(f'<g transform="rotate({a})"><path d="M0 0 q-60 -60 -30 -150 q30 -20 60 0 q30 90 -30 150z" fill="#DC2626"/><path d="M0 -10 q-26 -50 -10 -120" stroke="#F87171" stroke-width="8" fill="none"/></g>' for a in range(0, 360, 60)) + '''
<circle r="40" fill="#FDE68A"/>''' + "".join(f'<circle cx="{40 * __import__("math").cos(a)}" cy="{40 * __import__("math").sin(a)}" r="7" fill="#7C2D12"/>' for a in [0, 1.2, 2.4, 3.6, 4.8]) + '''</g>
<path d="M90 460 q60 -40 120 -30 M300 470 q80 -30 140 -10" stroke="#15803D" stroke-width="18" stroke-linecap="round" fill="none"/>''')
THINGS["swayambhu-eyes"] = svg(bg("#FFFBEB", "#F59E0B") + '''
<path d="M180 90 h152 l-20 40 h-112z" fill="#B45309"/><rect x="206" y="40" width="100" height="56" rx="10" fill="#FBBF24"/>
<rect x="110" y="130" width="292" height="230" rx="24" fill="#FAFAF9" stroke="#E7E5E4" stroke-width="6"/>
<path d="M150 230 q50 -50 100 0 M262 230 q50 -50 100 0" stroke="#111827" stroke-width="10" fill="none"/>
<path d="M156 250 q44 -36 88 0 q-44 30 -88 0z M268 250 q44 -36 88 0 q-44 30 -88 0z" fill="#fff" stroke="#111827" stroke-width="7"/>
<circle cx="200" cy="250" r="16" fill="#1D4ED8"/><circle cx="312" cy="250" r="16" fill="#1D4ED8"/><circle cx="200" cy="250" r="7" fill="#111"/><circle cx="312" cy="250" r="7" fill="#111"/>
<path d="M248 280 q-20 30 4 40 q24 -4 6 -18" stroke="#111827" stroke-width="9" fill="none" stroke-linecap="round"/>
<circle cx="256" cy="186" r="9" fill="#1D4ED8"/>
<path d="M60 470 q196 -150 392 0z" fill="#FAFAF9"/>''' + "".join(f'<rect x="{30 + i * 40}" y="{400 + (i % 2) * 6}" width="30" height="40" fill="{c}"/>' for i, c in enumerate(["#2563EB", "#FFFFFF", "#DC2626", "#16A34A", "#FACC15"] * 2)))
THINGS["sagarmatha"] = svg(bg("#7DD3FC", "#1D4ED8") + '''
<circle cx="390" cy="120" r="46" fill="#FDE68A"/>
<path d="M0 512 L170 220 L230 300 L310 150 L512 512z" fill="#E2E8F0"/>
<path d="M310 150 L260 250 L290 240 L310 270 L340 230 L370 260z" fill="#fff"/>
<path d="M170 220 L140 270 L170 262 L200 280z" fill="#fff"/>
<path d="M0 512 L120 380 L220 470 L340 360 L512 512z" fill="#64748B"/>
<path d="M310 150 v-70" stroke="#475569" stroke-width="6"/><path d="M310 82 l50 16 l-50 18z" fill="#DC2626"/>''')
THINGS["machhapuchhre"] = svg(bg("#FED7AA", "#F43F5E") + '''
<circle cx="256" cy="230" r="150" fill="#FDE68A" opacity=".45"/>
<path d="M30 430 L150 270 L200 300 L236 120 L258 168 L286 90 L318 190 L360 260 L482 430z" fill="#FFF7ED"/>
<path d="M236 120 L220 210 L246 190 L258 168z M286 90 L270 200 L296 176 L318 190z" fill="#fff"/>
<path d="M200 300 L236 250 L270 330 L318 250 L360 300 L420 360 L90 360z" fill="#FED7AA" opacity=".6"/>
<path d="M0 512 V420 q128 -40 256 0 t256 0 V512z" fill="#0EA5E9"/>
<path d="M150 452 h70 l-16 18 h-38z" fill="#F43F5E"/><path d="M168 452 v-26" stroke="#78350F" stroke-width="4"/>''')
THINGS["prayer-flags"] = svg(bg("#BAE6FD", "#0EA5E9") + '''
<path d="M0 470 L180 300 L300 380 L512 260 V512 H0z" fill="#fff" opacity=".7"/>''' +
                         "".join(f'<path d="M{40 + i * 48} {130 + 0.12 * (i * 48 - 216) ** 2 / 10} l40 0 l0 56 l-20 -12 l-20 12z" fill="{c}"/>' for i, c in enumerate(["#2563EB", "#F8FAFC", "#DC2626", "#16A34A", "#FACC15"] * 2))
                         + '<path d="M20 130 q236 120 472 0" stroke="#7C2D12" stroke-width="4" fill="none"/>'
                         + "".join(f'<path d="M{40 + i * 48} {250 + 0.12 * (i * 48 - 216) ** 2 / 10} l40 0 l0 56 l-20 -12 l-20 12z" fill="{c}"/>' for i, c in enumerate(["#FACC15", "#16A34A", "#DC2626", "#F8FAFC", "#2563EB"] * 2))
                         + '<path d="M20 250 q236 120 472 0" stroke="#7C2D12" stroke-width="4" fill="none"/>')
THINGS["diyo"] = svg(bg("#1E1B4B", "#7C2D12") + '''
''' + "".join(f'<circle cx="{x}" cy="{y}" r="4" fill="#FDE68A" opacity=".8"/>' for x, y in [(80, 90), (140, 150), (400, 80), (450, 170), (90, 230), (430, 260)]) + '''
<ellipse cx="256" cy="230" rx="120" ry="150" fill="#F59E0B" opacity=".18"/>
<path d="M256 120 q60 80 0 150 q-60 -70 0 -150z" fill="#FBBF24"/><path d="M256 170 q30 40 0 90 q-30 -50 0 -90z" fill="#FEF3C7"/>
<path d="M130 300 q126 -20 252 0 q-20 110 -126 120 q-106 -10 -126 -120z" fill="#C2410C"/>
<path d="M130 300 q126 -20 252 0 q-126 30 -252 0z" fill="#EA580C"/>
<path d="M170 350 q86 30 172 0" stroke="#FDE68A" stroke-width="6" fill="none" stroke-dasharray="4 14"/>
<path d="M80 470 q176 -50 352 0" stroke="#F472B6" stroke-width="10" fill="none" stroke-dasharray="2 22" stroke-linecap="round"/>''')
THINGS["changa"] = svg(bg("#93C5FD", "#F472B6") + '''
<g transform="translate(256 220) rotate(45)"><rect x="-120" y="-120" width="240" height="240" fill="#F43F5E"/>
<path d="M-120 -120 L120 120 M120 -120 L-120 120" stroke="#fff" stroke-width="6"/><rect x="-60" y="-60" width="120" height="120" fill="#FACC15"/><circle r="30" fill="#2563EB"/></g>
<path d="M256 390 q-30 40 0 60 q30 20 0 60" stroke="#F43F5E" stroke-width="12" fill="none"/>
<path d="M256 390 q120 40 220 -40" stroke="#fff" stroke-width="3" fill="none"/>''')
THINGS["nyatapola"] = svg(bg("#FDE68A", "#B45309") + '''
''' + "".join(f'<path d="M{256 - w} {y} h{2 * w} l-{w * 0.3:.0f} -30 h-{2 * w - 2 * w * 0.3:.0f}z" fill="#7F1D1D"/><rect x="{256 - w * 0.62:.0f}" y="{y}" width="{w * 1.24:.0f}" height="36" fill="#78350F"/>'
          for y, w in [(140, 70), (200, 100), (260, 130), (320, 160), (380, 190)]) + '''
<path d="M256 70 v40" stroke="#F5C542" stroke-width="10"/><circle cx="256" cy="66" r="12" fill="#F5C542"/>
<rect x="40" y="416" width="432" height="40" fill="#A16207"/><rect x="80" y="456" width="352" height="40" fill="#92400E"/>''')
THINGS["dharahara"] = svg(bg("#E0F2FE", "#0284C7") + '''
<path d="M226 470 L236 160 h40 L286 470z" fill="#F8FAFC" stroke="#CBD5E1" stroke-width="5"/>
<path d="M236 160 q20 -60 40 0z" fill="#F8FAFC" stroke="#CBD5E1" stroke-width="5"/><path d="M256 100 v-30" stroke="#F5C542" stroke-width="8"/>
<rect x="222" y="250" width="68" height="12" fill="#CBD5E1"/><rect x="226" y="360" width="60" height="12" fill="#CBD5E1"/>
<path d="M60 470 h392 v42 h-392z" fill="#64748B"/>''' + "".join(f'<rect x="{x}" y="{h}" width="44" height="{470 - h}" fill="#94A3B8" opacity=".7"/>' for x, h in [(80, 380), (140, 410), (330, 400), (390, 370)]))
THINGS["madal"] = svg(bg("#FCA5A5", "#7F1D1D") + '''
<g transform="translate(256 270) rotate(-12)"><rect x="-180" y="-80" width="360" height="160" rx="80" fill="#92400E"/>
<ellipse cx="-180" rx="40" ry="80" fill="#FDE68A" stroke="#78350F" stroke-width="8"/><ellipse cx="180" rx="40" ry="80" fill="#FDE68A" stroke="#78350F" stroke-width="8"/>
<ellipse cx="-180" rx="16" ry="34" fill="#1F2937"/><ellipse cx="180" rx="16" ry="34" fill="#1F2937"/>
<path d="M-150 -76 L150 76 M-150 76 L150 -76 M-100 -78 L100 78 M-100 78 L100 -78" stroke="#FDE68A" stroke-width="5" opacity=".7"/>
<path d="M-60 -78 q60 -40 120 0" stroke="#DC2626" stroke-width="10" fill="none"/></g>''')
THINGS["prayer-wheel"] = svg(bg("#FDE68A", "#CA8A04") + '''
<rect x="246" y="390" width="20" height="110" rx="8" fill="#78350F"/>
<rect x="150" y="150" width="212" height="250" rx="30" fill="#F59E0B" stroke="#B45309" stroke-width="8"/>
<rect x="150" y="190" width="212" height="22" fill="#B45309"/><rect x="150" y="338" width="212" height="22" fill="#B45309"/>
<text x="256" y="292" font-family="Arial" font-weight="900" font-size="54" fill="#7C2D12" text-anchor="middle">ॐ</text>
<path d="M256 150 v-50" stroke="#B45309" stroke-width="10"/><circle cx="256" cy="94" r="16" fill="#B45309"/>
<path d="M362 270 q60 -10 60 40" stroke="#78350F" stroke-width="6" fill="none"/><circle cx="422" cy="318" r="16" fill="#B45309"/>
<path d="M100 220 q-30 50 0 100 M412 180 q30 30 0 60" stroke="#fff" stroke-width="8" fill="none" opacity=".7" stroke-linecap="round"/>''')
THINGS["singing-bowl"] = svg(bg("#C4B5FD", "#5B21B6") + '''
<circle cx="256" cy="260" r="150" fill="none" stroke="#fff" stroke-width="4" opacity=".4"/><circle cx="256" cy="260" r="200" fill="none" stroke="#fff" stroke-width="3" opacity=".25"/>
<path d="M110 230 h292 q-10 150 -146 160 q-136 -10 -146 -160z" fill="#CA8A04"/>
<ellipse cx="256" cy="230" rx="146" ry="34" fill="#FDE68A"/><ellipse cx="256" cy="232" rx="120" ry="22" fill="#A16207"/>
<path d="M150 290 h212" stroke="#FDE68A" stroke-width="5" opacity=".7"/>
<rect x="320" y="110" width="26" height="160" rx="12" fill="#78350F" transform="rotate(30 333 190)"/>''')
THINGS["dhaka-pattern"] = svg('<rect width="512" height="512" fill="#F4F1EA"/>' + "".join(
    f'<path d="M{x} {y} l24 -24 l24 24 l-24 24z" fill="{c}"/>' for i, (y, c) in enumerate([(y, ["#D7263D", "#2B2118", "#F28C28", "#1F4AA8"][(y // 48) % 4]) for y in range(24, 512, 48)])
    for x in range(-24 + (i % 2) * 24, 536, 48)) + '<circle cx="256" cy="256" r="96" fill="#F4F1EA"/><text x="256" y="292" font-family="Arial" font-weight="900" font-size="96" fill="#D7263D" text-anchor="middle">ढाका</text>')
THINGS["nepal-flag"] = svg(bg("#DBEAFE", "#93C5FD") + '''
<path d="M120 60 v420" stroke="#78350F" stroke-width="16" stroke-linecap="round"/>
<path d="M128 70 L392 240 L210 240 L392 420 L128 420z" fill="#DC143C" stroke="#003893" stroke-width="20" stroke-linejoin="round"/>
<g fill="#fff">
<path d="M166 196 a42 42 0 0 0 84 0 a42 30 0 0 1 -84 0z"/>
<circle cx="208" cy="196" r="13"/>''' + "".join(f'<path d="M208 172 l-5 -14 h10z" transform="rotate({a} 208 196)"/>' for a in range(-80, 81, 20)) + '''
<circle cx="200" cy="352" r="26"/>''' + "".join(f'<path d="M200 314 l-7 -14 h14z" transform="rotate({a * 30} 200 352)"/>' for a in range(12)) + '''</g>''')
THINGS["tempo"] = svg(bg("#A7F3D0", "#059669") + '''
<path d="M90 380 v-150 q0 -60 70 -70 h170 q60 0 80 60 l20 60 v100z" fill="#22C55E"/>
<path d="M120 240 q0 -50 50 -54 h60 v80 h-110z" fill="#BAE6FD"/><path d="M250 186 h70 q40 4 50 70 h-120z" fill="#BAE6FD"/>
<rect x="90" y="300" width="340" height="30" fill="#15803D"/>
<circle cx="160" cy="390" r="44" fill="#111827"/><circle cx="160" cy="390" r="18" fill="#9CA3AF"/><circle cx="380" cy="390" r="44" fill="#111827"/><circle cx="380" cy="390" r="18" fill="#9CA3AF"/>
<text x="260" y="472" font-family="Arial" font-weight="900" font-size="40" fill="#fff" text-anchor="middle">सफा टेम्पो</text>''')
THINGS["dashain-ping"] = svg(bg("#FEF9C3", "#16A34A") + '''
<path d="M120 40 L180 300 M392 40 L332 300 M120 40 L256 20 L392 40" stroke="#78350F" stroke-width="16" stroke-linecap="round" fill="none"/>
<path d="M210 40 v230 M302 40 v230" stroke="#A16207" stroke-width="6"/>
<rect x="196" y="270" width="120" height="24" rx="8" fill="#DC2626"/>
<path d="M60 512 q40 -90 100 -100 q60 10 80 100z" fill="#16A34A"/><path d="M290 512 q40 -110 110 -120 q60 20 60 120z" fill="#22C55E"/>
<g transform="translate(256 360)"><circle r="30" fill="#2563EB"/><path d="M-20 30 l-10 50 M20 30 l10 50" stroke="#1E3A8A" stroke-width="12" stroke-linecap="round"/>
<circle cy="-46" r="24" fill="#E3A982"/><ellipse cy="-60" rx="6" ry="9" fill="#DC2626"/></g>''')
THINGS["jamara-tika"] = svg(bg("#FEF08A", "#DC2626") + '''
''' + "".join(f'<path d="M{x} 300 q{(x - 256) / 6:.0f} -160 {(x - 256) / 3:.0f} -240" stroke="{c}" stroke-width="12" fill="none" stroke-linecap="round"/>' for x, c in zip(range(176, 340, 16), ["#A3E635", "#FDE047", "#BEF264", "#FACC15", "#A3E635", "#FDE047", "#BEF264", "#FACC15", "#A3E635", "#FDE047", "#BEF264"])) + '''
<path d="M150 300 h212 l-30 150 h-152z" fill="#B45309"/><ellipse cx="256" cy="300" rx="106" ry="20" fill="#78350F"/>
<ellipse cx="256" cy="380" rx="22" ry="32" fill="#DC2626"/>''' + "".join(f'<circle cx="{256 + dx}" cy="{380 + dy}" r="4" fill="#FEF9C3"/>' for dx, dy in [(-8, -10), (6, 0), (-4, 14), (10, -16)]))
THINGS["bhaktapur-pagoda"] = svg(bg("#FDBA74", "#9A3412") + '''
<path d="M256 50 l10 30 h-20z" fill="#F5C542"/>
<path d="M140 150 q116 -80 232 0 l-30 10 h-172z" fill="#7F1D1D"/><rect x="186" y="160" width="140" height="40" fill="#78350F"/>
<path d="M110 240 q146 -70 292 0 l-30 10 h-232z" fill="#7F1D1D"/><rect x="166" y="250" width="180" height="50" fill="#78350F"/>
<path d="M80 340 q176 -70 352 0 l-30 10 h-292z" fill="#7F1D1D"/><rect x="146" y="350" width="220" height="70" fill="#78350F"/>
<rect x="236" y="370" width="40" height="50" fill="#1F2937"/>''' + "".join(f'<rect x="{x}" y="364" width="12" height="44" fill="#F5C542" opacity=".7"/>' for x in (166, 196, 300, 330)) + '''
<rect x="60" y="420" width="392" height="40" fill="#A16207"/>''')
THINGS["ilam-tea"] = svg(bg("#ECFCCB", "#15803D") + '''
''' + "".join(f'<path d="M0 {y} q128 -50 256 0 t256 0 V{y + 70} H0z" fill="{c}"/>' for y, c in [(250, "#4ADE80"), (320, "#22C55E"), (390, "#16A34A"), (450, "#15803D")]) + '''
<g transform="translate(256 170)"><path d="M0 0 q-70 -40 -40 -110 q60 20 40 110z" fill="#15803D"/><path d="M0 0 q70 -40 40 -110 q-60 20 -40 110z" fill="#22C55E"/>
<path d="M0 0 q0 -60 0 -100" stroke="#14532D" stroke-width="5"/></g>''')
THINGS["rhododendron-hill"] = svg(bg("#FBCFE8", "#7C3AED") + '''
<path d="M0 512 L0 300 q120 -80 256 -40 q140 40 256 -40 V512z" fill="#14532D"/>
''' + "".join(f'<g transform="translate({x} {y})"><circle r="20" fill="#DC2626"/><circle r="8" fill="#FDE68A"/></g>' for x, y in [(60, 330), (120, 300), (190, 320), (260, 300), (330, 320), (400, 290), (460, 270), (90, 400), (170, 420), (250, 390), (330, 410), (420, 380), (60, 470), (210, 480), (370, 470)]) + '''
<circle cx="380" cy="120" r="44" fill="#FDE68A"/>''')
THINGS["bodhi"] = svg(bg("#FDE68A", "#EA580C") + '''
<circle cx="256" cy="210" r="150" fill="#FEF3C7" opacity=".5"/>
<path d="M256 90 q130 60 120 170 q-20 90 -120 140 q-100 -50 -120 -140 q-10 -110 120 -170z" fill="#16A34A"/>
<path d="M256 90 v360 M256 200 l60 -40 M256 260 l80 -40 M256 320 l70 -30 M256 200 l-60 -40 M256 260 l-80 -40 M256 320 l-70 -30" stroke="#BBF7D0" stroke-width="6" stroke-linecap="round"/>
<path d="M256 450 q0 40 -20 50" stroke="#14532D" stroke-width="8" fill="none"/>''')


# ------------------------------------------------------------------ build

ALL = {**PEOPLE, **ANIMALS, **THINGS}


def main():
    os.makedirs(SVG_DIR, exist_ok=True)
    os.makedirs(PNG_DIR, exist_ok=True)
    for f in os.listdir(PNG_DIR):
        if f.endswith(".png"):
            os.remove(os.path.join(PNG_DIR, f))
    for key, s in ALL.items():
        p = os.path.join(SVG_DIR, key + ".svg")
        with open(p, "w") as f:
            f.write(s)
        subprocess.run(["rsvg-convert", "-w", "384", "-h", "384", p, "-o", os.path.join(PNG_DIR, key + ".png")], check=True)
    # Gallery order for the app: people, animals, things.
    with open(os.path.join(PNG_DIR, "index.txt"), "w") as f:
        for group, d in (("people", PEOPLE), ("animals", ANIMALS), ("things", THINGS)):
            for k in d:
                f.write(f"{group}/{k}\n")
    print(len(ALL), "avatars:", len(PEOPLE), "people,", len(ANIMALS), "animals,", len(THINGS), "food & places")


if __name__ == "__main__":
    main()
