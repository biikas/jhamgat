"""Diagrams for the QA documents (simple boxes and arrows, drawn as SVG, rendered to PNG)."""
import subprocess, os

TEAL, INK, GREY, LINE = '#0a8f78', '#1d1d1f', '#6e6e73', '#c7c7cc'
FONT = "font-family='Helvetica, Arial, sans-serif'"

def box(x, y, w, h, title, sub='', fill='#ffffff', stroke=LINE, color=INK, r=14):
    s = f"<rect x='{x}' y='{y}' width='{w}' height='{h}' rx='{r}' fill='{fill}' stroke='{stroke}' stroke-width='2'/>"
    ty = y + (h / 2 if not sub else h / 2 - 9)
    s += f"<text x='{x + w / 2}' y='{ty + 6}' text-anchor='middle' {FONT} font-size='18' font-weight='700' fill='{color}'>{title}</text>"
    if sub:
        for i, line in enumerate(sub.split('|')):
            s += f"<text x='{x + w / 2}' y='{ty + 28 + i * 18}' text-anchor='middle' {FONT} font-size='13.5' fill='{GREY if color == INK else color}'>{line}</text>"
    return s

def arrow(x1, y1, x2, y2, label='', dash=False, color=GREY, lx=None, ly=None):
    d = " stroke-dasharray='7 6'" if dash else ''
    s = f"<line x1='{x1}' y1='{y1}' x2='{x2}' y2='{y2}' stroke='{color}' stroke-width='2.2' marker-end='url(#a)'{d}/>"
    if label:
        mx, my = (lx if lx is not None else (x1 + x2) / 2), (ly if ly is not None else (y1 + y2) / 2 - 8)
        s += f"<text x='{mx}' y='{my}' text-anchor='middle' {FONT} font-size='13' fill='{INK}' font-weight='600' paint-order='stroke' stroke='#fff' stroke-width='5'>{label}</text>"
    return s

def svg(w, h, body, title):
    return f"""<svg xmlns='http://www.w3.org/2000/svg' width='{w}' height='{h}' viewBox='0 0 {w} {h}'>
<defs><marker id='a' viewBox='0 0 10 10' refX='9' refY='5' markerWidth='7' markerHeight='7' orient='auto-start-reverse'><path d='M0 0L10 5L0 10z' fill='{GREY}'/></marker></defs>
<rect width='100%' height='100%' fill='#ffffff'/>
<text x='30' y='42' {FONT} font-size='22' font-weight='800' fill='{INK}'>{title}</text>{body}</svg>"""

def render(name, s):
    p = f'diagrams/{name}.svg'
    open(p, 'w').write(s)
    subprocess.run(['rsvg-convert', '-z', '2', p, '-o', f'diagrams/{name}.png'], check=True)

# 1. Architecture ------------------------------------------------------------
b = ''
b += box(40, 90, 220, 90, 'Android app', 'Flutter · np.jhamgat.app', fill='#e9f8f4', stroke=TEAL)
b += box(40, 230, 220, 80, 'Admin panel', 'Web browser · /admin', fill='#f5f5f7')
b += box(40, 360, 220, 80, 'Website visitors', 'jhamgat.com', fill='#f5f5f7')
b += box(390, 90, 290, 220, 'Jhamgat API', 'Spring Boot 3.5 · Java 17|Apache Tomcat 10.1|port 7788|REST /api/* · admin /admin/*|Flyway migrations V1–V15', fill='#ffffff', stroke=TEAL)
b += box(390, 360, 290, 80, 'jhamgat.com website', 'Next.js 15 · pm2 · port 3100', fill='#ffffff', stroke=TEAL)
b += box(800, 170, 230, 110, 'MySQL 8.0', 'database group_expenses|site user: read-only views', fill='#fff7e6', stroke='#f5a300')
b += box(800, 330, 230, 70, 'Uploads folder', 'photos, receipts, QR', fill='#f5f5f7')
b += box(800, 60, 230, 80, 'Firebase (FCM)', 'push notifications', fill='#fdecef', stroke='#e5174b')
b += box(390, 470, 290, 60, 'Cloudflare Tunnel', 'HTTPS for jhamgat.com', fill='#eef2ff', stroke='#3b5bdb')
b += arrow(260, 135, 388, 150, 'HTTP + JSON', lx=322, ly=128)
b += arrow(260, 270, 388, 250, 'HTML pages')
b += arrow(160, 440, 388, 500, '', lx=270)
b += arrow(535, 470, 535, 442, '')
b += arrow(680, 225, 798, 225, 'JPA / SQL')
b += arrow(680, 290, 798, 360, '')
b += arrow(680, 400, 798, 260, 'read only', dash=True, lx=735, ly=350)
b += arrow(680, 120, 798, 100, 'push', lx=740, ly=100)
b += "<path d='M915 60 V48 H150 V86' fill='none' stroke='#e5174b' stroke-width='2.2' stroke-dasharray='7 6' marker-end='url(#a)'/>"
b += "<text x='540' y='40' text-anchor='middle' font-family='Helvetica' font-size='13' fill='#e5174b' font-weight='600' paint-order='stroke' stroke='#fff' stroke-width='5'>push notifications to phones</text>"
b += box(40, 470, 220, 60, 'Voice calls', 'WebRTC phone to phone', fill='#f5f5f7')
render('architecture', svg(1070, 580, b.replace('<', '<g transform="translate(0,20)"><', 1) + '</g>', 'System architecture'))

# 2. Sign-in -------------------------------------------------------------------
b = ''
steps = [('Welcome', 'Get started'), ('Phone number', '+977 98XXXXXXXX'), ('6-digit code', 'SMS (code)'), ('Your name', '+ accept terms'), ('Photo or avatar', 'required'), ('Home', 'news feed')]
for i, (t, s) in enumerate(steps):
    x = 30 + i * 175
    b += box(x, 100, 150, 80, t, s, fill='#e9f8f4' if i in (0, 5) else '#ffffff', stroke=TEAL if i in (0, 5) else LINE)
    if i < len(steps) - 1:
        b += arrow(x + 150, 140, x + 173, 140)
b += "<text x='30' y='230' font-family='Helvetica' font-size='14' fill='#6e6e73'>Returning users skip name and photo. An expired session sends the user back to the phone screen and returns them to where they were.</text>"
render('signin', svg(1080, 260, b, 'Sign-in flow'))

# 3. Bill & payment ------------------------------------------------------------
b = ''
b += box(30, 90, 200, 80, 'Bill added', 'in a group chat', fill='#e9f8f4', stroke=TEAL)
b += box(300, 70, 230, 70, 'Awaiting payer approval', 'someone else paid', fill='#fff7e6', stroke='#f5a300')
b += box(300, 170, 230, 70, 'Posted', 'shares visible to all', fill='#ffffff', stroke=TEAL)
b += box(600, 70, 200, 70, 'Payer declined', 'bill not used', fill='#fdecef', stroke='#e5174b')
b += arrow(230, 115, 298, 105, 'someone else paid', lx=265, ly=72)
b += arrow(230, 140, 298, 200, 'you paid', lx=245, ly=200)
b += arrow(415, 140, 415, 168, 'approve', lx=455, ly=158)
b += arrow(530, 105, 598, 105, 'decline')
b += box(300, 300, 230, 96, '"I\'ve paid" report', 'Awaiting confirmation|method · amount · proof', fill='#ffffff', stroke=LINE)
b += arrow(415, 240, 415, 298, 'participant pays', lx=480, ly=275)
b += box(620, 250, 180, 60, 'Confirmed', 'counts as paid', fill='#e9f8f4', stroke=TEAL)
b += box(620, 330, 180, 60, 'Not received', 'payer says no', fill='#fdecef', stroke='#e5174b')
b += box(620, 410, 180, 60, 'Amount differs', 'payer enters actual', fill='#fff7e6', stroke='#f5a300')
b += arrow(530, 330, 618, 280, 'payer confirms', lx=570, ly=262)
b += arrow(530, 345, 618, 360)
b += arrow(530, 360, 618, 440)
b += box(880, 250, 170, 60, 'Settled', 'everyone paid', fill='#e9f8f4', stroke=TEAL)
b += arrow(800, 280, 878, 280)
b += box(30, 300, 200, 80, 'Withdrawn', 'sender cancels report', fill='#f5f5f7')
b += arrow(298, 340, 232, 340, '')
b += box(880, 400, 170, 80, 'Adjusted / Voided', 'bill changed or|cancelled later', fill='#f5f5f7')
b += "<text x='30' y='520' font-family='Helvetica' font-size='14' fill='#6e6e73'>Rules: Jhamgat never moves money. A payment only counts after the payer confirms. Every change keeps history (revisions, claim events).</text>"
render('bill_flow', svg(1080, 550, b, 'Bill and payment flow'))

# 4. Entities --------------------------------------------------------------------
b = ''
E = {
    'user': (430, 80, 'User', 'app_user'),
    'group': (430, 260, 'Group / Chat', 'friend_group (GROUP or DIRECT)'),
    'membership': (130, 260, 'Membership', 'role · status'),
    'message': (730, 230, 'Message', 'text, photo, card, system'),
    'outing': (730, 350, 'Plan (outing)', 'RSVP per member'),
    'expense': (430, 440, 'Bill (expense)', 'shares · revisions'),
    'claim': (130, 440, 'Payment report', 'payment_claim · events'),
    'receiving': (130, 80, 'Payment details', 'receiving_profile (QR)'),
    'post': (730, 20, 'Post', 'audience · supports · views'),
    'activity': (130, 600, 'Activity item', 'each user\'s notifications'),
    'money': (730, 120, 'My Money', 'personal_* (private)'),
    'call': (730, 600, 'Call', 'call_log (direct chats)'),
}
for k, (x, y, t, s) in E.items():
    b += box(x, y, 230, 70, t, s, fill='#e9f8f4' if k in ('user', 'group', 'expense') else '#ffffff', stroke=TEAL if k in ('user', 'group', 'expense') else LINE)
def link(a, c, label=''):
    ax, ay = E[a][0] + 115, E[a][1] + 35
    cx, cy = E[c][0] + 115, E[c][1] + 35
    return f"<line x1='{ax}' y1='{ay}' x2='{cx}' y2='{cy}' stroke='{LINE}' stroke-width='2'/>" + (f"<text x='{(ax+cx)/2}' y='{(ay+cy)/2-6}' text-anchor='middle' font-family='Helvetica' font-size='12.5' fill='#0a8f78' font-weight='700' paint-order='stroke' stroke='#fff' stroke-width='5'>{label}</text>" if label else '')
links = [('user', 'membership', '1..n'), ('membership', 'group', 'n..1'), ('group', 'message', '1..n'), ('group', 'outing', '1..n'), ('group', 'expense', '1..n'),
         ('expense', 'claim', '1..n'), ('user', 'receiving', '1..n'), ('user', 'post', 'author'), ('user', 'money', 'owner'), ('group', 'call', '')]
b = ''.join(link(*l) for l in links) + b
b += "<text x='30' y='720' font-family='Helvetica' font-size='14' fill='#6e6e73'>Simplified. Full table list in section 5. Every table has an id and timestamps; money amounts are stored in paisa (NPR × 100).</text>"
render('entities', svg(1000, 740, b, 'Main data entities'))
print('ok')
