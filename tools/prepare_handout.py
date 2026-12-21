#!/usr/bin/env python3
"""Reassemble the grade-2 handout and refresh its excerpt bundle for the app.

The archive splits keep the scanned handout out of the repository; this script
joins them, writes assets/handout-grade2.pdf (local only, git-ignored) and
rebuilds assets/handout-g2-excerpts.pdf + assets/content/handout-g2-excerpt-map.json
for exactly the pages the question bank cites (compressed scans).

Uses only the standard library for the archive step; the excerpt build needs
PyMuPDF (pip install pymupdf).
"""
from pathlib import Path
import json
import re
import shutil
import sys
import tempfile
import zipfile

root = Path(__file__).resolve().parent.parent
name = 'الكيمياء_مهند_السوداني_الثاني_متوسط_2027.zip'
parts = [root / f'{name}.{i:03d}' for i in range(1, 4)]
output = root / 'assets' / 'handout-grade2.pdf'

with tempfile.TemporaryFile() as joined:
    for part in parts:
        with part.open('rb') as src:
            shutil.copyfileobj(src, joined)
    joined.seek(0)
    with zipfile.ZipFile(joined) as archive:
        entries = [item for item in archive.infolist() if item.filename.lower().endswith('.pdf')]
        if len(entries) != 1:
            raise SystemExit('Expected exactly one PDF in the archive.')
        with archive.open(entries[0]) as src, output.open('wb') as dst:
            shutil.copyfileobj(src, dst)
print(f'Prepared {output}')

# ---- excerpt bundle for the pages the bank cites -------------------------
def cited_pages():
    pages = {5, 10, 20, 40, 50, 60, 70, 80}          # original reviewed sample
    bank = json.loads((root / 'assets/content/chemistry_bank.json').read_text(encoding='utf-8'))
    for item in bank['items']:
        if item.get('sourceKind') == 'handout' and item['grade'] == 2:
            pages.add(int(item['page']))
    return sorted(p for p in pages if 1 <= p <= 87)

try:
    import pymupdf
except ImportError:
    print('PyMuPDF not installed; skipped excerpt rebuild (pip install pymupdf).')
    sys.exit(0)

pages = cited_pages()
src = pymupdf.open(output)
out = pymupdf.open()
mapping = {}
for idx, p in enumerate(pages):
    pix = src[p - 1].get_pixmap(dpi=130, colorspace=pymupdf.csGRAY)
    page = out.new_page(width=pix.width * 72 / 130, height=pix.height * 72 / 130)
    page.insert_image(page.rect, stream=pix.tobytes('jpeg', jpg_quality=80))
    mapping[str(p)] = idx
out.save(root / 'assets/handout-g2-excerpts.pdf', garbage=4, deflate=True)
src.close()
out.close()
(root / 'assets/content/handout-g2-excerpt-map.json').write_text(
    json.dumps(mapping, ensure_ascii=False, indent=0), encoding='utf-8')
print(f'Rebuilt excerpt bundle: {len(pages)} pages')
