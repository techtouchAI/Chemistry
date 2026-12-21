#!/usr/bin/env python3
"""Extract every question from the two textbooks and the two handouts.

Inputs
  assets/book-text.json    not used directly; the textbooks' PDF text layers are
                           re-read so lines can be rebuilt span-by-span
  <ocr-dir>/g1|g2/*.txt    OCR transcripts of the scanned handouts (generated;
                           rebuild them with the steps in README.md)

Output
  tools/extracted_questions.json   manifest: verbatim text, answer where the
                                   source provides one, PDF page, chapter, type

Textbook pages are machine-extractable and come out verbatim; handout text is
OCR-derived and should be proofread against the cited PDF page in the app.
"""
import json
import re
import sys
import unicodedata
from pathlib import Path

AR_DIAC = re.compile(r'[\u064B-\u0652\u0640\u0670]')
WATERMARK = re.compile(r'(Website|Telegram|Bot|EDIRQBot|SadsHelp|iragedu\.net|@|\u00a9)\S*')

REAL_PREFIXES = ('الملح', 'الملو', 'الملائ', 'الملء', 'الملأ')

def repair_displaced(s):
    parts = re.split(r'(\s+)', s or '')
    for i, tok in enumerate(parts):
        if not tok or tok.isspace():
            continue
        prefix = ''
        core = tok
        while core[:1] in 'وفبلك' and len(core) > 4:
            prefix += core[0]
            core = core[1:]
        if core.startswith('امل') and len(core) > 4 and core[3] not in 'اأإءؤ':
            core = 'الم' + core[3:]
        elif core.startswith('المل') and len(core) > 5 and core[4] not in 'اأإءؤ' and not core.startswith(REAL_PREFIXES):
            core = 'الم' + core[4:]
        elif core == 'غري':
            core = 'غير'
        elif core == 'يف':
            core = 'في'
        parts[i] = prefix + core
    return ''.join(parts)

def norm(s):
    s = unicodedata.normalize('NFKC', s or '')
    for ch in ('\u200f', '\u200e', '\u202a', '\u202c', '\u2028', '\u000b', '\u000c'):
        s = s.replace(ch, '')
    s = AR_DIAC.sub('', s)
    s = s.replace('أ', 'ا').replace('إ', 'ا').replace('آ', 'ا').replace('ٱ', 'ا')
    s = s.replace('ى', 'ي')
    s = re.sub(r'[~€¥\ufffd\u061c\u0000-\u0008\u000e-\u001f\x7f-\x9f]', '', s)
    s = repair_displaced(s)
    s = s.replace('Sس', '-').replace('سS', '-').replace('Pس', '-').replace('سP', '-')
    s = re.sub(r'\bام(?=[ء-ي])', 'الم', s)
    s = re.sub(r'\bيف\b', 'في', s)
    s = s.replace('ميكن', 'يمكن').replace('الف\u0080صل', 'الفصل')
    s = WATERMARK.sub(' ', s)
    s = re.sub(r'\s+', ' ', s)
    return s.strip()

HEADING_JUNK = re.compile(
    r'^.*?((?:\d\s*)?الدر[سS].{0,30}?(اختبر|اختبار).{0,25}معلومات|الفكرة\s*الرئيسة|'
    r'المفاهيم\s*والمفردات|المفردات|مراجعة\s*الفصل|الفصل.{0,25}?مراجعة|'
    r'اسئلة\s*ذات\s*اجابات\s*(قصيرة|سريعة)\s*-?\s*\d*|أسئلة\s*ذات\s*اجابات\s*(قصيرة|سريعة)\s*-?\s*\d*|'
    r'تفكير\s*ناقد|تدريب\s*الي|تدريبات|أجب\s*بإجابات\s*قصيرة|اجب\s*باجابات\s*قصيرة|'
    r'أجب\s*عما\s*يلي|اجب\s*عما\s*يلي|أجب\s*عما\s*ياتي|اجب\s*عما\s*ياتي|'
    r'اختر\s*ال.جابة|اخرت\s*ال.جابة|اكمل\s*العبارات|أكمل\s*العبارات|اكمال\s*العبارات|'
    r'[أا]جب.{0,25}اجابات|اجابات\s*(قصيرة|قصرية|سريعة)|اسئلة\s*ذات|أسئلة\s*ذات|'
    r'أكمل\s*العبارات\s*الاتية|ضع\s*في\s*الفراغ)\s*:?\s*[\-–]*')
LATIN_JUNK = re.compile(r'^[\sA-Za-z0-9₀-₉+\-()²³.,;:=×→⇌|/\\]+$')
FILL_BLANK = re.compile(r'\.{4,}|\u2026')

def strip_heading_junk(q):
    prev = None
    while prev != q:
        prev = q
        q = HEADING_JUNK.sub('', q).strip(' :.،؛-–')
    return q

def displace_fix(q):
    q = q.strip()
    m = re.search(r'[؟?]?\s*(ما|ماذا|لماذا|كيف|هل|متى|أين|اين|كم)\s*$', q)
    if m and not q.startswith(m.group(1)):
        q = f'{m.group(1)} ' + q[:m.start()].strip().rstrip('؟?').strip() + '؟'
    m2 = re.search(r'(سبب\s+ما)\s*$', q)
    if m2:
        q = 'ما سبب ' + q[:m2.start()].strip().rstrip('؟?').strip() + '؟'
    m2b = re.search(r'^(.*?)؟\s*سبب\s+ما\s*[،,]?\s*(.*)$', q)
    if m2b:
        head = m2b.group(1).strip().rstrip('؟?')
        tail = m2b.group(2).strip()
        lead = re.match(r'^((ت|ي|ن|ا)\S+)', head.split(' ')[0])
        q = 'ما سبب ' + head + '؟' + (' ' + tail if tail else '')
    if q.startswith('؟') or q.startswith('?'):
        q = q[1:].strip() + '؟'
    m3 = re.search(r'(فانها|فأنها|فهي|وهي|فهما)\s*([A-Za-z][A-Za-z0-9₀-₉+\-()]{0,12})?\s*$', q)
    if m3 and not q.startswith(m3.group(1)):
        tail = (m3.group(1) + ' ' + (m3.group(2) or '')).strip()
        q = tail + ' ' + q[:m3.start()].strip().rstrip('؟?').strip() + '؟'
    return q.strip(' .،؛:-')

# ------------------------------------------------------- page block rebuild
def page_blocks(doc, pno):
    """Rebuild reading-order lines from PDF blocks (columns kept apart).

    Right-margin number lines are attached to the question they label; the
    narrow left column (side banners, word banks) is not question material."""
    d = doc[pno].get_text('dict')
    texts, nums = [], []
    for b in d['blocks']:
        if b['type'] != 0:
            continue
        x0, y0, x1, y1 = b['bbox']
        if y0 > 775 and x0 < 120:
            continue                      # page number
        for line in b['lines']:
            spans = sorted(((s['bbox'][0], s['bbox'][2], s['bbox'][1], s['bbox'][3], s['text'])
                            for s in line['spans'] if s['text'].strip()), key=lambda s: -s[0])
            if not spans:
                continue
            ly0 = min(y for _, _, y, _, _ in spans)
            ly1 = max(y3 for _, _, _, y3, _ in spans)
            rec = {'x0': min(x for x, _, _, _, _ in spans), 'x1': max(x1 for _, x1, _, _, _ in spans),
                   'y0': ly0, 'y1': ly1, 'text': ''.join(t for *_, t in spans)}
            blob = norm(rec['text'])
            if rec['x1'] <= 190 and not re.search(r'[؟?]', blob):
                continue                  # left banner / word bank
            if re.fullmatch(r'\d{1,2}', blob):
                nums.append(rec)
            else:
                texts.append(rec)
    for nb in nums:
        num = norm(nb['text'])
        best, best_ov = None, 0
        for tb in texts:
            ov = min(nb['y1'], tb['y1']) - max(nb['y0'], tb['y0'])
            if ov > best_ov and tb['x1'] <= nb['x0'] + 12:
                best, best_ov = tb, ov
        if best is not None:
            best['text'] = num + ' ' + best['text']   # number is rightmost = first in RTL
    texts.sort(key=lambda b: (round(b['y0'] / 10), -b['x1']))
    return [t['text'] for t in texts]

# ------------------------------------------------------------ classify

CHEM_TOKEN = re.compile(r'^(?:[A-Z][a-z]?|pH|\(?\d*[A-Z][A-Za-z0-9₀-₉()+\-]*\d[₀-₉0-9)]*\)?|[A-Z][A-Za-z0-9₀-₉()+\-]*[₀-₉0-9)]+)$')
LEAD_JUNK = re.compile(r'^[\s|,.:=+~„“”\'`«»()\[\]{}<>$£§\\/\u2000-\u206f\dA-Za-z\"\']{1,18}(?=[\u0621-\u064a])')
TAIL_JUNK = re.compile(r'[\s|,.:=+~„“”\'`«»()\[\]{}<>$£§\\/\u2000-\u206f]+$')

def polish(text):
    """Remove OCR noise tokens while keeping chemistry symbols and formulas."""
    text = LEAD_JUNK.sub('', text)
    words = []
    for tok in text.split(' '):
        bare = tok.strip('.,،؛:؟()[]{}|«»')
        if not bare:
            continue
        if re.fullmatch(r'[A-Za-z]{2,}', bare) and not CHEM_TOKEN.fullmatch(bare):
            continue                      # 'digjgo', 'll', 'dale' …
        if re.fullmatch(r'[\W_]+', bare) and bare not in ('-', '؟', '?'):
            continue
        words.append(tok)
    text = ' '.join(words)
    text = TAIL_JUNK.sub('', text)
    text = re.sub(r'\s*\(\s*$', '', text)
    text = re.sub(r'[؟?]\s*[،,]?\s*[؟?]+', '؟', text)
    text = re.sub(r'\s+', ' ', text).strip()
    return text

def classify(text):
    t = text
    if FILL_BLANK.search(t):
        return 'def'
    if re.search(r'^\s*(عرف|عرّف|ما المقصود|المطلوب تعريف)', t):
        return 'def'
    if re.search(r'قارن|ما الفرق', t):
        return 'compare'
    if re.search(r'\bارسم', t):
        return 'draw'
    if re.search(r'وازن|موازنة المعادلة|ميزان المعادلة', t):
        return 'balance'
    if re.search(r'عدد التأكسد', t):
        return 'oxidation'
    if re.search(r'الصيغة الكيميائية|اكتب الصيغة|الصيغ للمركبات|صيغة المركب', t):
        return 'formula'
    if re.search(r'عدد ذرات|عدد الذرات|احسب عدد|\bذرات كل عنصر', t):
        return 'atoms'
    if re.search(r'علل|فسر|وضح|بيّن|بين بالخطوات|لماذا|ما السبب', t):
        return 'explain'
    if re.search(r'أذكر|اذكر|عدّد|عدد ثلاث|عدد اربع|عدد أربع|عدد اربعة|عدد خمس|طريقتين|ثلاث طرائق|مثالين|مثال لكل', t):
        return 'list'
    return 'explain'

CHAPTERS = {1: [(1, 24), (2, 48), (3, 70), (4, 88)],
            2: [(1, 21), (2, 33), (3, 53), (4, 67), (5, 80), (6, 96)]}
HANDOUT_CHAPTERS = {1: [(1, 14), (2, 45), (3, 65), (4, 85)],
                    2: [(1, 26), (2, 36), (3, 55), (4, 66), (5, 76), (6, 87)]}

def chapter_of(ranges, page):
    for ch, (lo, hi) in enumerate(ranges, 1):
        if lo <= page <= hi:
            return ch
    return 1

OPTION_TAIL = re.compile(r'(?:[-–—]\s*[بابجد]\s*|[بابجد]\s*[-–—]\s*[أجـجا]{0,2}\s*)$')
NUM_END = re.compile(r'(?:^|\s)(\d{1,2})\s*[:.\-–]?\s*$')
NUM_BEG = re.compile(r'^\s*(\d{1,2})\s*[:.\-–]?\s+')

def clean_question(q):
    q = norm(q)
    q = re.sub(r'[:.\-–\s]*(اخرت|اختر)\s*ال.جابة.*$', '', q)
    q = re.sub(r'[:.\-–\s]*(أكمل|اكمال)\s*العبارات.*$', '', q)
    q = re.sub(r'[:.\-–\s]*[أا]جب.{0,25}(اجابات|إجابات|عما).{0,20}(قصيرة|قصرية|ياتي|يلي|يأتي).{0,15}(\d\s*-?\s*)?$', '', q)
    q = NUM_BEG.sub('', q)
    q = re.sub(r'^[؟?]\s*[-–—]?\s*\d{1,2}\s*', '', q)
    q = re.sub(r'\s*[-–—]\s*\d{1,2}\s*[:.\-–]?\s*', ' ', q)   # embedded anchors
    q = re.sub(r'\s*\d{1,2}\s*[:.\-–]?\s*$', '', q)
    q = re.sub(r'ملحة عن علم الكيمياء', 'علم الكيمياء', q)
    q = re.sub(r'[؟؟]\s*\S{1,2}\s*[؟؟]$', '؟', q)
    q = strip_heading_junk(q)
    q = displace_fix(q)
    q = polish(q)
    return q

def is_real_question(q, strict=True):
    if len(q) < 15 or LATIN_JUNK.fullmatch(q):
        return False
    if strict and not re.search(r'[؟?.]|\.{4,}', q):
        return False
    if re.fullmatch(r'[:.\-–\s]*((الفكرة|المفاهيم|المفردات|الفصل|الدرس|مراجعة|اختبر|تفكير|اسئلة|أسئلة|تدريب|الوحدة)[^؟]*)', q):
        return False
    return True

PAGE_TEXT = {1: {}, 2: {}}


def parse_blocks(lines, grade, page, ranges, source, source_kind):
    PAGE_TEXT[grade][page] = norm(' '.join(l if isinstance(l, str) else l.get('text', '') for l in lines))
    items = []
    n = len(lines)
    i = 0
    while i < n:
        line = lines[i]
        # question segment: everything until the next anchored segment
        q = line
        j = i + 1
        while j < n and not NUM_BEG.match(lines[j]) and not NUM_END.search(lines[j]) and not OPTION_TAIL.search(lines[j]):
            q += ' ' + lines[j]
            j += 1
        q = clean_question(q)
        k = j
        # multiple choice: option line(s) follow
        frags = []
        if k < n and OPTION_TAIL.search(lines[k]):
            while k < n and len(frags) < 4 and OPTION_TAIL.search(lines[k]):
                head = OPTION_TAIL.sub('', norm(lines[k]))
                head = re.sub(r'\s*[-–—]?\s*[بابجد]\s*[-–—]\s*[أجـجا]{0,2}\s*', ' ', head)  # label tokens
                head = re.sub(r'\s*[-–—]\s*[بابجد](?:\s*[-–—]\s*[أجـجا]{0,2})?\s*', ' ', head)
                head = re.sub(r'^\s*[.:،\-–]\s*', '', head)
                for part in re.split(r'\s*[-–—]\s*', head):
                    part = part.strip(' .،؛')
                    if part and len(part) > 1 and not re.fullmatch(r'[بابجدئءأا-]', part):
                        frags.append(part)
                k += 1
        if len(frags) >= 3 and is_real_question(q, strict=False):
            items.append({'grade': grade, 'page': page, 'chapter': chapter_of(ranges, page),
                          'type': 'choice', 'sourceKind': source_kind, 'source': source,
                          'text': f'{q} ({" – ".join(frags[:4])}).',
                          'answer': f'راجع {"الكتاب" if source_kind == "book" else "الملزمة"} صفحة {page}.'})
            i = k
            continue
        if is_real_question(q):
            text = q if (q.endswith('؟') or q.endswith('.') or q.endswith(':') or FILL_BLANK.search(q)) else q + '؟'
            items.append({'grade': grade, 'page': page, 'chapter': chapter_of(ranges, page),
                          'type': classify(q), 'sourceKind': source_kind, 'source': source,
                          'text': text,
                          'answer': f'راجع {"الكتاب" if source_kind == "book" else "الملزمة"} صفحة {page}.'})
        i = max(k, i + 1)
    return items

# ---------------------------------------------------------- handout parsing
GARBAGE = re.compile(r'^[\s|:.،\-–\)\(A-Za-z0-9<>{}\[\]#*$£§=+_/\\~©]{0,40}$')
ANS_START = re.compile(r'^\s*(ج[/\\]?|©|لان|لأن|بسبب|لتساوي|عندما)\s*')

def handout_page_items(text, grade, page, ranges, source):
    items = []
    lines = [norm(l) for l in text.split('\n')]
    lines = [l for l in lines if l and not GARBAGE.fullmatch(l)]
    i, n = 0, len(lines)
    while i < n:
        line = lines[i]
        numq = re.match(r'^\d{1,2}[.\-–\s]\s*', line) and re.search(
            r'(ما|ماذا|لماذا|كيف|هل|متى|كم|أذكر|اذكر|عرف|علل|فسر|وضح|قارن|ارسم|احسب|اكتب|صنف|وازن|سم|علل)', line)
        is_q = (('؟' in line or line.endswith('?')) and len(line) > 12 and not ANS_START.match(line)) or numq
        if is_q:
            q = clean_question(line)
            if re.search(r'^[؟?]|^[\u0600-\u06ff\s\dA-Za-z₀-₉+()\-.,:]{0,200}$', q):
                pass
            ans = ''
            for j in range(i + 1, min(i + 4, n)):
                cand = lines[j]
                if ANS_START.match(cand):
                    ans = ANS_START.sub('', cand)
                    break
                if '؟' in cand:
                    break
            probe = q if (q.endswith('؟') or q.endswith('?') or FILL_BLANK.search(q)) else q + '؟'
            if noisy(probe):
                i += 1
                continue
            arabic = len(re.findall(r'[\u0621-\u064a]', q))
            if (is_real_question(probe) or re.match(r'^(ما|ماذا|لماذا|كيف|هل|متى|كم|أذكر|اذكر|عرف|علل|فسر|وضح|قارن|ارسم|احسب|اكتب|صنف|وازن|سم)', q)) \
                    and not q.startswith('سو') and arabic >= 0.5 * max(len(q), 1):
                text = q if (q.endswith('؟') or FILL_BLANK.search(q)) else q + '؟'
                items.append({'grade': grade, 'page': page, 'chapter': chapter_of(ranges, page),
                              'type': classify(q), 'sourceKind': 'handout', 'source': source,
                              'text': text,
                              'answer': (polish(ans) if len(polish(ans)) > 8 else f'راجع الملزمة صفحة {page}.')})
        i += 1
    return items


def noisy(text):
    if '|' in text or '==' in text or '؟' not in text and '...' not in text and not FILL_BLANK.search(text):
        return True
    if text.count('؟') + text.count('?') > 1:
        return True
    if re.search(r'[؟?]\s*\d{1,2}\s*$', text) or re.search(r'\(\s*\d{1,2}\s*[؟?]$', text):
        return True
    if len(re.findall(r'[\u0621-\u064a]', text)) < 0.6 * max(len(text), 1):
        return True
    return False

def main():
    root = Path(__file__).resolve().parent.parent
    ocr = Path('/home/user/Chemistry/tools/ocr_out')
    if not ocr.exists():
        ocr = Path('/tmp/ocr_out')
    if '--ocr' in sys.argv:
        ocr = Path(sys.argv[sys.argv.index('--ocr') + 1])
    all_items = []
    import pymupdf
    for grade, fname in [(1, 'كتاب الكيمياء اول متوسط.pdf'), (2, 'كتاب الكيمياء الثاني المتوسط.pdf')]:
        doc = pymupdf.open(root / fname)
        for pno in range(len(doc)):
            segs = page_blocks(doc, pno)
            all_items.extend(parse_blocks(segs, grade, pno + 1, CHAPTERS[grade], 'الكتاب المدرسي', 'book'))
        doc.close()
    for grade, tag, src in [(1, 'g1', 'ملزمة حسين حمزة'), (2, 'g2', 'ملزمة مهند السوداني')]:
        for f in sorted((ocr / tag).glob('p*.txt')):
            page = int(f.stem[1:])
            text = f.read_text(encoding='utf-8', errors='ignore')
            all_items.extend(handout_page_items(text, grade, page, HANDOUT_CHAPTERS[grade], src))
    seen, out = set(), []
    for it in all_items:
        key = (it['grade'], re.sub(r'\s+', '', it['text'])[:120])
        if key in seen:
            continue
        seen.add(key)
        out.append(it)
    page_words = {}
    for g in (1, 2):
        for pg, rec in PAGE_TEXT.get(g, {}).items():
            page_words[(g, pg)] = set(rec.split())

    def coverage(it):
        words = page_words.get((it['grade'], it['page']), set())
        toks = it['text'].split()
        return 1.0 if not toks else sum(1 for w in toks if w in words) / len(toks)

    gated, dropped = [], 0
    for it in out:
        glued = len(re.findall(r'[\u0600-\u06FF][A-Za-z0-9]|[A-Za-z0-9][\u0600-\u06FF]', it['text']))
        cov = coverage(it)
        if it['sourceKind'] != 'handout' and (cov < 0.5 or glued >= 5 or (glued >= 4 and cov < 0.65)):
            dropped += 1
            continue
        gated.append(it)
    print('dropped low-coverage items:', dropped, file=sys.stderr)
    out = gated
    dest = root / 'tools/extracted_questions.json'
    json.dump(out, open(dest, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    stats = {}
    for it in out:
        k = f"{it['grade']}-{it['sourceKind']}"
        stats[k] = stats.get(k, 0) + 1
    print(json.dumps({'total': len(out), 'by': stats}, ensure_ascii=False))

if __name__ == '__main__':
    main()
