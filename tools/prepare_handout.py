#!/usr/bin/env python3
"""Reassemble the grade-2 handout for local use; no third-party packages needed."""
from pathlib import Path
import shutil
import zipfile
import tempfile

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
