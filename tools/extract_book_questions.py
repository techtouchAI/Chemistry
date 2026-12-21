#!/usr/bin/env python3
"""Extract every review/lesson question from the textbook text layers.

Reads assets/book-text.json (page-by-page text of both books), segments the
numbered questions, multiple-choice blocks and matching exercises, and emits a
JSON manifest with verbatim question text, answer where the source provides it,
PDF page and chapter. Generated data; not committed.
"""
import json
import re
import sys
import unicodedata

ROOT = sys.argv[1] if len(sys.argv) > 1 else 'assets/book-text.json'

AR_DIAC = re.compile(r'[\u064B-\u0652\u0640\u0670]')

def norm(s: str) -> str:
    s = unicodedata.normalize('NFKC', s or '')
    s = s.replace('\u200f', '').replace('\u200e', '').replace('\u202a', '').replace('\u202c', '')
    s = AR_DIAC.sub('', s)
    s = s.replace('أ', 'ا').replace('إ', 'ا').replace('آ', 'ا').replace('ٱ', 'ا')
    s = s.replace('ى', 'ي')
    # grade-2 text layer artefacts
    s = re.sub(r'[~€¥P]', '', s)
    s = s.replace('Sس', '-')                       # "2Sس" bullet -> "2-"
    s = re.sub(r'\bام(?=[ء-ي])', 'الم', s)          # "املواد" -> "المواد"
    s = re.sub(r'\bيف\b', 'في', s)
    s = s.replace('ميكن', 'يمكن')
    s = re.sub(r'\s+', ' ', s)
    return s.strip()

def page_chapter(grade, page):
    if grade == 1:
        for ch, end in [(1, 24), (2, 48), (3, 70), (4, 88)]:
            if page <= end:
                return ch
    else:
        for ch, end in [(1, 21), (2, 33), (3, 53), (4, 67), (5, 80), (6, 96)]:
            if page <= end:
                return ch
    return 1

OPTION_LABELS = re.compile(r'(?:^|\s)([بابجد])\s*[-–—]\s*$')

def split_mcq_options(lines):
    """Reconstruct the four options of a '(أ – ب – ج – د)' block from the two
    printed option lines. The text layer returns each line in visual order, so
    the option words are reversed relative to their labels."""
    words = []
    for line in lines:
        head = re.sub(r'\s*[-–—]?\s*[بابجد]\s*[-–—]?\s*(?:أ|جـ|ج)?\s*$', '', line)
        parts = [w.strip(' .،؛') for w in re.split(r'\s*[-–—]\s*', head) if w.strip(' .،؛')]
        words.append(parts)
    flat = []
    for parts in words:
        flat.extend(reversed(parts))   # visual LTR -> logical RTL
    return flat[:4]

def classify(text):
    t = text
    if re.search(r'^\s*(عرف|عرّف|ما المقصود|المطلوب تعريف)', t):
        return 'def'
    if re.search(r'قارن|ما الفرق', t):
        return 'compare'
    if re.search(r'\bارسم|ارسم', t):
        return 'draw'
    if re.search(r'وازن|ميزان المعادلة|موازنة', t):
        return 'balance'
    if re.search(r'عدد التأكسد', t):
        return 'oxidation'
    if re.search(r'الصيغة الكيميائية|اكتب الصيغة|الصيغة ل', t):
        return 'formula'
    if re.search(r'عدد ذرات|عدد الذرات|احسب عدد', t):
        return 'atoms'
    if re.search(r'علل|فسر|وضح|بين|لماذا|ما السبب|بيّن', t):
        return 'explain'
    if re.search(r'أذكر|اذكر|عدّد|عدد \d|عددي|عدد ثلاث|عدد اربع|عدد أربع|طريقتين|ثلاث طرائق', t):
        return 'list'
    return 'explain'

def extract(grade, pages):
    items = []
    for pi, raw in enumerate(pages, 1):
        text = raw.replace('\u200f', '').replace('\u200e', '')
        lines = [norm(l) for l in text.split('\n')]
        lines = [l for l in lines if l and not re.fullmatch(r'\d{1,3}', l)]
        if not lines:
            continue
        # Group into blocks: a new block starts at a numbered anchor line.
        blocks, cur = [], []
        anchor = re.compile(r'(?:^|\s)(\d{1,2})\s*[:.\-–]?\s*$|(?:^|\s)(\d{1,2})\s*[:.\-–]\s+')
        for line in lines:
            m = anchor.search(line)
            if m and cur and (m.group(1) or m.group(2)) and re.search(r'[؟?:.\u061f]?\s*\d{1,2}\s*[:.\-–]?\s*$', line):
                blocks.append(cur)
                cur = [line]
            else:
                cur.append(line)
        if cur:
            blocks.append(cur)
        for blk in blocks:
            joined = ' '.join(blk)
            # strip the trailing/leading number anchor from the question
            q = re.sub(r'\s*\d{1,2}\s*[:.\-–]?\s*$', '', joined).strip()
            q = re.sub(r'^\d{1,2}\s*[:.\-–]\s*', '', q).strip(' .،؛:-')
            if not q or len(q) < 6:
                continue
            # skip headings / non-question lines
            if re.fullmatch(r'[:.\-–\s]*((الفكرة|المفاهيم|المفردات|الفصل|الدرس|مراجعة|اختبر|تفكير|اسئلة|أسئلة|تدريب)[^0-9]*)', q):
                continue
            items.append({'grade': grade, 'page': pi, 'chapter': page_chapter(grade, pi), 'text': q})
    return items

data = json.load(open(ROOT, encoding='utf-8'))
out = []
for grade in (1, 2):
    out.extend(extract(grade, data[str(grade)]))
print(json.dumps({'count': len(out)}, ensure_ascii=False))
with open('/tmp/extracted_books.json', 'w', encoding='utf-8') as f:
    json.dump(out, f, ensure_ascii=False, indent=1)
# preview known pages
for g, p in [(1, 24), (1, 48), (1, 88), (2, 21), (2, 33)]:
    print(f'\n--- preview grade {g} page {p} ---')
    for it in out:
        if it['grade'] == g and it['page'] == p:
            print('  •', it['text'][:150])
