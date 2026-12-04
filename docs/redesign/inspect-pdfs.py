"""Inspect the final exports and prepare page contact sheets for visual review."""
from pathlib import Path
import json
from PIL import Image, ImageDraw, ImageChops
from pypdf import PdfReader

ROOT = Path(__file__).resolve().parents[2]
TMP = ROOT / 'tmp/pdfs'
summary = json.loads((TMP / 'build-summary.json').read_text())
master = sorted((TMP / 'rendered').glob('page-*.png'))
ui = sorted((TMP / 'rendered-ui').glob('page-*.png'))
assert len(master) == summary['masterPages']
assert len(ui) == summary['uiPages']
for old in TMP.glob('contact-*.jpg'):
    old.unlink()
for batch in range(0, len(master), 20):
    sheet = Image.new('RGB', (1550, 1790), '#e2e5e4')
    draw = ImageDraw.Draw(sheet)
    for i, source in enumerate(master[batch:batch + 20]):
        im = Image.open(source).convert('RGB')
        im.thumbnail((292, 414))
        x, y = 9 + (i % 5) * 310, 24 + (i // 5) * 447
        sheet.paste(im, (x, y))
        draw.text((x, y - 16), f'Page {batch + i + 1}', fill='#152b29')
    sheet.save(TMP / f'contact-{batch // 20 + 1}.jpg', quality=93)

offset = summary['sections'][2]['page'] - 1
ui_index = summary['sections'][2]['pages'] + 2
different = []
for n, source in enumerate(ui, 1):
    if n == ui_index:
        continue
    a, b = Image.open(source).convert('RGB'), Image.open(master[n + offset - 1]).convert('RGB')
    box = (0, 0, a.width, a.height - 70)
    if ImageChops.difference(a.crop(box), b.crop(box)).getbbox():
        different.append(n)

replacement, low_text = [], []
for name in ['Jhamgat-Complete-Handoff.pdf', 'Jhamgat-UI-Mockups.pdf']:
    reader = PdfReader(ROOT / 'output/pdf' / name)
    for n, page in enumerate(reader.pages, 1):
        content = page.extract_text() or ''
        if '\ufffd' in content:
            replacement.append([name, n])
        if len(content.strip()) < 30:
            low_text.append([name, n])

report = {
    'masterPages': len(master), 'uiPages': len(ui),
    'mobileRoutes': summary['mobileRoutes'],
    'screenAndRecoveryViews': summary['mobileAndRecoveryViews'],
    'allPagesRendered': True,
    'sharedPagesMatchOutsideFooters': not different,
    'differingSharedPages': different,
    'contactSheetsPrepared': (len(master) + 19) // 20,
    'replacementGlyphPages': replacement, 'lowTextPages': low_text,
    'scope': 'Visual/export verification of local concept PDFs; not production certification'
}
(ROOT / 'docs/redesign/review/pdf-verification.json').write_text(json.dumps(report, indent=2))
print(json.dumps(report, indent=2))
