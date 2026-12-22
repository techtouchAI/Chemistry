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
    s = re.sub(r'(?<![ء-ي])ملاذا(?![ء-ي])', 'لماذا', s)
    s = re.sub(r'لماذا\s+ال(?=[ء-ي])', 'لماذا لا ', s)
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
    if re.search(r'وازن|موازنة المعادلة|ميزان المعادلة|زن\s*المعادلة|زن\s+المعادلات', t):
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
    if re.search(r'ايون|ايونات|أيون', t) and re.search(r'تكون|يتكون|شحنة|فقد|اكتسب|تحول|مركبات ايونية|المركبات الايونية', t):
        return 'ionic'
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


IMPERATIVE_START = re.compile(
    r'^(اذكر|عدد|سم|صنف|قارن|ارسم|وازن|زن|اكتب|احسب|جد|بين|وضح|علل|فسر|عرف|حدد|ميز|دلل|اشرح|استنتج|فرق بين|لخص|ناقش|طبق|اذكر|قارن|سمي)')


def heading_mode(t):
    """Section mode from a normed heading line, or None to keep current mode."""
    if not t:
        return None
    if 'العبارة التي يناسبها' in t or 'اكتب الرقم الذي في المجموعة' in t or 'طابق بين' in t \
            or re.match(r'^\d?\s*طابق', t) or re.match(r'^\d?\s*مطابقة', t):
        return 'match'
    if ('بصح' in t and 'خطا' in t) or 'صح او خطا' in t or 'صح ام خطا' in t \
            or ('ضع' in t and 'صح' in t and ('خطا' in t or 'علامه' in t or 'كلمه' in t)):
        return 'tf'
    if 'اكمل العبارات' in t or 'اكمال العبارات' in t or t.startswith('اكمل') or 'ضع في الفراغ' in t \
            or 'املا الفراغات' in t:
        return 'fill'
    if (('اختر' in t or 'اخرت' in t) and ('اجاب' in t or 'الجاب' in t)) or 'اختر بين القوسين' in t or t.startswith('اختر'):
        return 'mcq'
    if 'اسئلة ذات اجابات' in t or 'اجب عما يلي' in t or 'مراجعة الدرس' in t \
            or 'تفكير ناقد' in t or 'مراجعة المفردات' in t or 'اجابات قصيرة' in t or 'اجابات قصرية' in t:
        return 'normal'
    return None


def option_frags_from_line(raw_line):
    """Split one option line into option texts.

    Book option lines separate alternatives with '-' and carry label tokens
    such as 'ب- أ' at the end or 'د- ' between options. Only standalone
    label tokens are removed (never a dash+letter inside a word).
    """
    t = norm(raw_line).strip()
    for _ in range(2):
        t2 = re.sub(r'\s*[أابجد]\s*-\s*[أاج]?\s*$', '', t).strip()
        if t2 == t:
            break
        t = t2
    t = re.sub(r'\s+[أابجد]\s*-\s+(?=[ء-ي])', ' - ', t)
    t = re.sub(r'\s+[أابجد]\s*-\s*$', '', t).strip()
    frags = []
    for part in re.split(r'\s*-\s*', t):
        part = part.strip(' .،؛()')
        if len(part) > 1 and not re.fullmatch(r'[أابجد]', part):
            frags.append(part)
    return frags


def trim_question_prefix(s):
    """Drop declarative lead-in clauses before the actual question sentence."""
    idx = s.rfind('. ')
    if idx > 0:
        tail = s[idx + 2:].strip()
        if re.match(r'^(سؤال\s*)?(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين|اذكر|عدد|قارن|ارسم|وازن|اكتب|احسب|علل|فسر|وضح|بين|عرف|صنف|سم|حدد|ميز|فرق)', tail):
            return tail
    m = re.search(r'سؤال\s*[:：]?\s*', s)
    if m:
        tail = s[m.end():].strip()
        mm = re.search(r'(?<![ء-ي])(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين|اذكر|زن|قارن|ارسم|وازن|احسب|اكتب|عبر)(?![ء-ي])', tail[:40])
        if mm:
            return tail[mm.start():].strip()
        if m.start() < 80 or re.match(r'^(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين)', tail):
            return tail
    return s


def marked_questions(seg):
    """Embedded ':سؤال' items. In the RTL text layer the marker line may come
    before or after the question sentence, so look on both sides."""
    out = []
    for m in re.finditer(r'سؤال', seg):
        cands = []
        after = seg[m.end():m.end() + 280]
        mm = re.search(r'(?<![ء-ي])(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين|اذكر|زن|قارن|ارسم|وازن|احسب|اكتب|عبر|برايك|برأيك)(?![ء-ي])', after[:45])
        if mm:
            cands.append(after[mm.start():])
        cands.append(after)
        before = seg[max(0, m.start() - 280):m.start()]
        idx = before.rfind('. ')
        if idx > 0:
            before = before[idx + 2:]
        cands.append(before)
        for mm in re.finditer(r'(?<![ء-ي])(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين|اذكر|زن|قارن|ارسم|وازن|احسب|اكتب|عبر|فسر|علل|وضح)(?![ء-ي])', before):
            cands.append(before[mm.start():])
        for cand in cands:
            c = cand.strip(' :.،؛-–')
            endm = re.search(r'[؟.]', c)
            if endm:
                c = c[:endm.start() + 1]
            c = c.strip(' :.،؛-–')
            if len(c) >= 15 and (re.match(r'^(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين|اذكر|زن|قارن|ارسم|وازن|احسب|اكتب|عبر|برايك|برأيك)', c)
                                or strong_match(c[:70])):
                out.append(c)
                break
    return out


def parse_blocks(lines, grade, page, ranges, source, source_kind):
    PAGE_TEXT[grade][page] = norm(' '.join(l if isinstance(l, str) else l.get('text', '') for l in lines))
    items = []
    n = len(lines)
    base_answer = f'راجع {"الكتاب" if source_kind == "book" else "الملزمة"} صفحة {page}.'

    def emit(text, typ=None, answer=None):
        text = re.sub(r'\s+', ' ', (text or '')).strip()
        if not text:
            return
        if len(text) > 340 and not (typ == 'list' and text.startswith('طابِق')):
            return
        if len(text) > 1200:
            text = text[:1200].rsplit('؛', 1)[0]
        items.append({'grade': grade, 'page': page, 'chapter': chapter_of(ranges, page),
                      'type': typ or classify(text), 'sourceKind': source_kind, 'source': source,
                      'text': text, 'answer': answer or base_answer})

    mode = 'normal'
    mcq_expect_stem = True
    i = 0
    while i < n:
        raw = lines[i]
        t = norm(raw)
        hm = heading_mode(t)
        if hm:
            mode = hm

        if mode == 'match':
            parts = []
            while i < n:
                tt = norm(lines[i])
                h2 = heading_mode(tt)
                if h2 and h2 != 'match':
                    break
                if not h2 and len(tt) > 2 and not re.fullmatch(r'[ab]', tt):
                    if 'العبارة التي يناسبها' not in tt and 'اكتب الرقم الذي في المجموعة' not in tt \
                            and 'مراجعة المفردات' not in tt:
                        parts.append(tt)
                i += 1
            joined = '؛ '.join(p.strip(' .،؛') for p in parts if p.strip(' .،؛'))
            if joined:
                emit('طابِق بين المجموعتين الآتيتين: ' + joined, 'list')
            continue

        if mode == 'tf':
            def tf_start(tt):
                return bool(re.match(r'^\d{1,2}\s*[.)\-]', tt) or NUM_BEG.match(tt)
                            or re.search(r'-\s*\d{1,2}\s*$', tt))
            if not tf_start(t):
                i += 1
                continue
            q = t
            i += 1
            while i < n and not heading_mode(norm(lines[i])) and not tf_start(norm(lines[i])):
                q += ' ' + norm(lines[i])
                i += 1
            qq = clean_question(q)
            if len(qq) >= 15:
                emit(qq if qq.endswith(('.', '؟')) else qq + '.', 'tf')
            continue

        if mode == 'fill':
            if not (FILL_BLANK.search(t) or (re.match(r'^\d{1,2}\s*[.)]', t) and len(t) > 15)):
                i += 1
                continue
            q = t
            i += 1
            while i < n and not heading_mode(norm(lines[i])) and not FILL_BLANK.search(norm(lines[i])):
                nt = norm(lines[i])
                if re.match(r'^\d{1,2}\s*[.)]', nt) and FILL_BLANK.search(q):
                    break
                q += ' ' + nt
                i += 1
                if len(q) > 320:
                    break
            qq = re.sub(r'^\s*\d{1,2}\s*[.)\-:]\s*', '', q).strip()
            qq = re.sub(r'^\s*-\s*\d{1,2}\s+', '', qq)
            qq = re.sub(r'\s*-\s*\d{1,2}\s*$', '', qq).strip()
            qq = re.sub(r'^\.\s+', '', qq)
            qq = re.sub(r'\s+', ' ', qq)
            if len(qq) >= 15:
                emit(qq, 'def')
            continue

        if mode == 'mcq':
            is_stem = NUM_BEG.match(raw) or NUM_BEG.match(t) or FILL_BLANK.search(t) \
                or re.search(r'-\s*\d{1,2}\s*$', t) or '؟' in t
            if not is_stem or heading_mode(t):
                i += 1
                continue
            stem = t
            i += 1
            frags = []
            while i < n:
                tt = norm(lines[i])
                if heading_mode(tt) or NUM_BEG.match(lines[i]) or FILL_BLANK.search(tt) \
                        or re.search(r'-\s*\d{1,2}\s*$', tt):
                    break
                of = option_frags_from_line(lines[i])
                if of and ('-' in tt or OPTION_TAIL.search(lines[i]) or len(tt) < 90):
                    frags.extend(of)
                else:
                    stem += ' ' + tt
                i += 1
                if len(frags) >= 6:
                    break
            stemc = clean_question(stem)
            stemc = re.sub(r'^\s*[.\s]+', '', stemc)
            stemc = re.sub(r'\s*-\s*\d{1,2}\s*$', '', stemc).strip()
            frags = [f for f in frags if len(f) > 1][:6]
            if len(frags) >= 3 and len(stemc) >= 12:
                emit(f"{stemc} ({' – '.join(frags[:4])}).", 'choice')
            elif len(stemc) >= 15 and ('؟' in stemc or IMPERATIVE_START.search(stemc)):
                emit(stemc if stemc.endswith('؟') else stemc + '؟', classify(stemc))
            mcq_expect_stem = True
            continue

        # normal mode: segment until the next anchored/heading line, then
        # split the segment into individual question sentences.
        q = raw
        j = i + 1
        while j < n and not NUM_BEG.match(lines[j]) and not NUM_END.search(lines[j]) \
                and not OPTION_TAIL.search(lines[j]) and not heading_mode(norm(lines[j])):
            q += ' ' + lines[j]
            j += 1
        k = j
        frags = []
        if k < n and OPTION_TAIL.search(lines[k]):
            while k < n and len(frags) < 4 and OPTION_TAIL.search(lines[k]):
                frags.extend(option_frags_from_line(lines[k]))
                k += 1
        seg = norm(q)
        made = False
        if len(frags) >= 3:
            qc = clean_question(trim_question_prefix(seg))
            if is_real_question(qc, strict=False) and len(qc) >= 12 \
                    and not re.match(r'^\s*:?\s*(اختر|اخرت)', qc):
                emit(f"{qc} ({' – '.join(frags[:4])}).", 'choice')
                made = True
        if not made:
            prose_cands = []
            for sent in re.split(r'\.\s+', seg):
                if '؟' not in sent:
                    continue
                cand = sent[:sent.find('؟') + 1]
                starts = [mm.start() for mm in re.finditer(
                    r'(?:(?<![ء-ي])|(?<=و))(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين)(?![ء-ي])', cand)]
                if starts:
                    cand = cand[starts[-1]:] if len(cand[starts[-1]:]) >= 15 else cand
                cand = cand.strip(' :.،؛-–')
                if len(cand) < 15 or len(cand) > 220:
                    continue
                if not re.match(r'^و?(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين|فسر|علل|وضح|اذكر|زن|بين|قارن)(?![ء-ي])', cand):
                    continue
                qq = clean_question(cand)
                if not qq.endswith('؟'):
                    qq = qq + '؟'
                if len(qq) >= 15:
                    prose_cands.append(qq)
            marked_norms = []
            for mq in marked_questions(seg):
                qq = clean_question(mq)
                if not qq.endswith('؟') and not qq.endswith('.'):
                    qq = qq + '؟'
                if len(qq) >= 15:
                    emit(qq, classify(qq))
                    marked_norms.append(re.sub(r'\s+', '', qq))
            prose_norms = []
            for qq in prose_cands:
                qn = re.sub(r'\s+', '', qq)
                if any(qn in mn or mn in qn for mn in marked_norms):
                    continue
                prose_norms.append(qn)
                emit(qq, classify(qq))
            for part in re.split(r'(?<=[؟?])(?:\s*\d{1,2})?\s+', seg):
                pend = part.strip()
                if not pend:
                    continue
                if pend.endswith(('؟', '?')) or '؟' in pend:
                    qq = clean_question(trim_question_prefix(pend))
                    if not qq.endswith('؟'):
                        qq = qq + '؟'
                    qn = re.sub(r'\s+', '', qq)
                    if is_real_question(qq) and not any(qn in mn or mn in qn for mn in marked_norms) \
                            and not any(qn in pn or pn in qn for pn in prose_norms):
                        emit(qq, classify(qq))
                else:
                    qq = clean_question(trim_question_prefix(pend))
                    qn = re.sub(r'\s+', '', qq)
                    if len(qq) >= 15 and not any(qn in mn or mn in qn for mn in marked_norms) \
                            and not any(qn in pn or pn in qn for pn in prose_norms) \
                            and (IMPERATIVE_START.search(qq) or strong_match(qq[:70]) or FILL_BLANK.search(pend)
                                 or re.match(r'^(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين)(?![ء-ي])', qq)
                                 or re.search(r'(فسر ذلك|وضح ذلك|علل ذلك|فسر|بين ذلك)\s*$', qq)):
                        emit(qq if qq.endswith('.') else qq + '؟', classify(qq))
        i = max(k, i + 1)
    return items


# ---------------------------------------------------------- handout parsing
GARBAGE = re.compile(r'^[\s|:.،\-–\)\(A-Za-z0-9<>{}\[\]#*$£§=+_/\\~©]{0,40}$')
ANS_START = re.compile(r'^\s*(ج\s*[/\\]|ج\s*:|ج\s+(?=[ء-ي])|©|لان|لأن|بسبب|لتساوي|عندما)\s*')

Q_START = re.compile(
    r'^(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين|اذكر|عدد|سم|صنف|قارن|علل|فسر|وضح|بين|عرف|ارسم|احسب|جد|اكتب|عبر|وازن|زن|حدد|ميز|دلل|اشرح|استنتج|فرق|طبق|لخص|ناقش|سمي)')
IMPERATIVE_STRONG = re.compile(
    r'(اذكر|ارسم|وازن|زن المعادل|احسب|اكتب الصيغة|اكتب المعادلة|اكتب الرمز|قارن بين|علل|فسر|وضح|عرف|صنف|حدد|استنتج|لخص|اشرح|دلل|عبر عن|ميز بين|فرق بين|عدد ثلاث|عدد اربع|عدد أربع|عدد خمس|سم كل|سم المركبات|سم العناصر|اذكر مثال|اكتب ما ياتي|اكتب كل)')
INTERROGATIVE = re.compile(r'(?:(?<![ء-ي])|(?<=و))(ما|ماذا|لماذا|كيف|هل|متى|كم|أين|اين)(?![ء-ي])')
STRONG_VERBS = {'اذكر', 'ارسم', 'وازن', 'احسب', 'علل', 'فسر', 'وضح', 'عرف', 'صنف', 'حدد',
                'استنتج', 'لخص', 'اشرح', 'دلل', 'قارن', 'اقارن', 'اكتب', 'عبر', 'ميز', 'فرق', 'سم',
                'املا', 'اضف', 'اضيف', 'اسجل', 'لاحظ', 'جرب', 'استعمل'}


def strong_match(s):
    toks = re.findall(r'[ء-ي]+', s or '')
    for k, tok in enumerate(toks[:6]):
        t = tok[1:] if len(tok) > 3 and tok[0] in 'وف' else tok
        if t in STRONG_VERBS:
            return True
        if tok == 'عدد' and k + 1 < len(toks) and toks[k + 1] in ('ثلاث', 'اربع', 'أربع', 'خمس', 'حالات', 'انواع', 'أنواع'):
            return True
        if tok == 'زن' and k + 1 < len(toks) and toks[k + 1].startswith('المعادل'):
            return True
    return bool(IMPERATIVE_STRONG.search(s or '')) and bool(
        re.search(r'(?<![ء-ي])(زن المعادل|اكتب الصيغة|اكتب المعادلة|عبر عن|قارن بين|فرق بين|ميز بين)', s or ''))


def handout_heading_mode(t):
    if not t:
        return None
    if 'العبارة التي يناسبها' in t or 'اكتب الرقم الذي في المجموعة' in t or ('طابق' in t and len(t) < 90):
        return 'match'
    if 'صح' in t and 'خط' in t and len(t) < 170:
        return 'tf'
    if ('اكمل' in t or 'اكمال' in t) and len(t) < 170:
        return 'fill'
    if t.startswith('اختر') or 'اختر الاجابة' in t or 'اخرت الاجابة' in t or 'اي مما ياتي' in t or 'أي مما يأتي' in t \
            or 'اختر الإجابة' in t or 'أختر' in t:
        return 'mcq'
    if ('مراجعة' in t or 'تفكير ناقد' in t or 'اجابات قصيرة' in t or 'اجب عما يلي' in t
            or 'اجب باجابات' in t or 'أجب عما' in t or 'الدرس' in t or 'الفصل' in t or 'الوحدة' in t) \
            and len(t) < 100 and '؟' not in t:
        return 'normal'
    return None


def handout_option_frags(t):
    parts = re.split(r'(?:^|\s)[أابجد]\s*[\)\.\-]\s*', t)
    frags = [p.strip(' .،؛()') for p in parts]
    frags = [f for f in frags if len(f) > 1]
    if len(frags) < 2:
        frags = option_frags_from_line(t)
    return frags


def handout_page_items(text, grade, page, ranges, source, state=None):
    items = []
    lines = [norm(l) for l in text.split('\n')]
    ad_markers = ('اللاصقة الليزرية', 'دار المغرب', 'ملازمنا حائزة', 'تحذر من استنساخ', 'علما ان ملازمنا',
                  'الغلاف غير ذلك تعتبرمزورة', 'تعتبرمزورة')
    lines = [l for l in lines if l and not GARBAGE.fullmatch(l)
             and '<!--' not in l and not any(m in l for m in ad_markers)]
    split_lines = []
    for l in lines:
        parts = re.split(r'\s+(?=(?:س\d+\s*[/.:\-])|(?:\d{1,2}\s*[-.]\s+(?:ما|ماذا|لماذا|كيف|هل|متى|كم|اذكر|زن|ارسم|اكتب))|(?:[أابجد]\s*[.\-\)]\s+))', l)
        split_lines.extend(p for p in parts if p.strip())
    lines = split_lines
    n = len(lines)
    base_answer = f'راجع الملزمة صفحة {page}.'
    if state is None:
        state = {}

    def quality_ok(qtext):
        if len(qtext) < 15 or len(qtext) > 340:
            return False
        if '<!--' in qtext:
            return False
        if re.match(r'^[أابجد]\s', qtext) and not re.match(r'^[أابجد]\s+(ال|ما|كيف|لماذا|أين|اين)', qtext):
            return False
        if qtext.count('.') >= 3:
            return False
        if re.search(r'الصف\s*(ادول|االول|اول|الأول)\s*المتوسي', qtext):
            return False
        if LATIN_JUNK.fullmatch(qtext):
            return False
        if qtext.startswith('سو') and '؟' not in qtext:
            return False
        arabic = len(re.findall(r'[ء-ي]', qtext))
        if arabic < 0.5 * max(len(qtext), 1):
            return False
        glued = len(re.findall(r'[ء-ي][A-Za-z0-9]|[A-Za-z0-9][ء-ي]', qtext))
        return glued < 6

    def emit(qtext, typ, answer=None):
        qtext = re.sub(r'\s+', ' ', (qtext or '')).strip()
        qtext = re.sub(r'^سوال\s*[:.\-]?\s*', '', qtext)
        qtext = re.sub(r'^سؤال\s*[:.\-]?\s*', '', qtext)
        if '<!--' in qtext:
            return False
        if typ not in ('choice', 'tf', 'list'):
            cut = qtext.find(' ج/')
            if cut > 15:
                qtext = qtext[:cut].strip()
            qm = qtext.find('؟')
            if qm > 14:
                qtext = qtext[:qm + 1]
        if typ != 'list' and not quality_ok(qtext):
            return False
        if typ == 'list' and len(qtext) > 1200:
            qtext = qtext[:1200].rsplit('؛', 1)[0]
        items.append({'grade': grade, 'page': page, 'chapter': chapter_of(ranges, page),
                      'type': typ, 'sourceKind': 'handout', 'source': source,
                      'text': qtext, 'answer': answer or base_answer})
        return True

    def stripped_start(line):
        s = re.sub(r'^\s*س\d+\s*[/.\-:]\s*', '', line)
        s = re.sub(r'^\s*\d{1,2}\s*[.)\-/:]\s*', '', s)
        s = re.sub(r'^\s*\d{1,2}\s+', '', s)
        return s

    def numbered(line):
        if re.match(r'^\s*(س\d+\s*[/.\-:]|\d{1,2}\s*[.)\-/:])', line):
            return True
        return len(line) > 18 and bool(re.search(r'([.)]\s*\d{1,2}|\s\d{1,2})\s*$', line))

    def option_line(line):
        return bool(re.match(r'^\s*[أابجد]\s*[.\-\)]', line))

    def is_question_start(idx):
        line = lines[idx]
        if ANS_START.match(line) or handout_heading_mode(line):
            return False
        s = stripped_start(line)
        if s.startswith('مثال'):
            return False
        prefix = s[:45]
        if len(line) > 12 and '؟' in line:
            return True
        if len(line) > 12 and strong_match(prefix):
            return True
        if len(s) > 15 and re.match(r'^(ما|ماذا|لماذا|كيف|هل|متى|كم|اين|أين)(?![ء-ي])', s):
            return True
        if len(s) > 15 and INTERROGATIVE.search(s[:50]):
            return True
        return False

    def collect_until(idx, stop_at_question=True, max_lines=4):
        parts = [lines[idx]]
        j = idx + 1
        while j < n and len(parts) < max_lines:
            nxt = lines[j]
            if ANS_START.match(nxt) or handout_heading_mode(nxt):
                break
            if stop_at_question and is_question_start(j):
                break
            joined = ' '.join(parts)
            if ('؟' in joined or joined.endswith(':')) and len(joined) > 25:
                break
            parts.append(nxt)
            j += 1
        return ' '.join(parts), j

    def collect_answer(j):
        ans = ''
        if j < n and ANS_START.match(lines[j]):
            ans = ANS_START.sub('', lines[j])
            j += 1
            if j < n and not ANS_START.match(lines[j]) and not is_question_start(j) \
                    and not handout_heading_mode(lines[j]):
                ans += ' ' + lines[j]
                j += 1
        ans = polish(ans)
        return (ans if len(ans) > 8 else base_answer), j

    mode = state.get('mode', 'normal')
    i = 0
    while i < n:
        line = lines[i]
        hm = handout_heading_mode(line)
        if hm:
            mode = hm

        if mode == 'match':
            parts = []
            while i < n and len(parts) < 60:
                tt = lines[i]
                h2 = handout_heading_mode(tt)
                if h2 and h2 != 'match':
                    break
                if parts and is_question_start(i):
                    mode = 'normal'
                    break
                if not h2 and len(tt) > 3 and 'العبارة التي يناسبها' not in tt \
                        and 'اكتب الرقم الذي في المجموعة' not in tt:
                    parts.append(tt)
                i += 1
            joined = '؛ '.join(p.strip(' .،؛') for p in parts if p.strip(' .،؛'))[:950]
            if joined and '<!--' not in joined:
                emit('طابِق بين المجموعتين الآتيتين: ' + joined, 'list')
            continue

        if mode == 'tf':
            if re.match(r'^\s*\.{3,}', line):
                mode = 'mcq'
                continue
            if is_question_start(i) and not numbered(line):
                mode = 'normal'
                continue
            if ANS_START.match(line) or handout_heading_mode(line) or option_line(line) or len(line) < 18:
                i += 1
                continue
            parts = [line]
            j = i + 1
            while j < n and len(parts) < 3:
                nxt = lines[j]
                joined = ' '.join(parts)
                if handout_heading_mode(nxt) or re.match(r'^\s*\.{3,}', nxt) or numbered(nxt) or option_line(nxt):
                    break
                if re.search(r'(صح|خطأ|خطا|الصحيح)\s*\)?\s*[:：]?', joined):
                    break
                parts.append(nxt)
                j += 1
            raw = ' '.join(parts)
            extra = ''
            if j < n and 'الصحيح' in lines[j] and not numbered(lines[j]) \
                    and not re.search(r'(صح|خطأ|خطا)\s*\)?\s*$', raw):
                extra = ' ' + lines[j]
                j += 1
            qq = clean_question(trim_question_prefix(raw))
            m_err = re.search(r'خط[أا]\s*(?:الصحيح\s*)?[:：]?\s*(.{3,80})', raw + extra)
            if m_err:
                corr = polish(m_err.group(1)).strip(' .،؛')
                answer = f'خطأ؛ {corr}.' if corr and len(corr) > 3 else base_answer
            elif re.search(r'صح\s*\)?\s*$', qq) or re.search(r'صح\s*\)?\s*$', raw):
                answer = 'صح.'
            else:
                answer = base_answer
            qq = re.sub(r'\s*(صح|خطأ|خطا)\s*\)?\s*$', '', qq).strip()
            if len(qq) >= 15:
                emit(qq if qq.endswith('.') else qq + '.', 'tf', answer)
            i = j
            continue

        if mode == 'fill':
            if is_question_start(i) and not re.search(r'\.{3,}', line):
                mode = 'normal'
                continue
            if not (numbered(line) or re.search(r'\.{3,}', line)):
                i += 1
                continue
            parts = [line]
            j = i + 1
            while j < n and len(parts) < 3:
                nxt = lines[j]
                if handout_heading_mode(nxt) or numbered(nxt) or option_line(nxt):
                    break
                parts.append(nxt)
                j += 1
            raw = ' '.join(parts)
            qq = re.sub(r'^\s*(س\d+\s*[/.\-:]|\d{1,2}\s*[.)\-:])\s*', '', raw).strip()
            qq = re.sub(r'\s+', ' ', qq)
            if len(qq) >= 15:
                emit(qq, 'def')
            i = j
            continue

        if mode == 'mcq':
            if option_line(line) or ANS_START.match(line):
                i += 1
                continue
            if not (is_question_start(i) or numbered(line) or re.search(r'\.{3,}', line)):
                i += 1
                continue
            parts = [line]
            j = i + 1
            while j < n and len(parts) < 3:
                nxt = lines[j]
                if handout_heading_mode(nxt) or numbered(nxt) or option_line(nxt) or ANS_START.match(nxt):
                    break
                if is_question_start(j):
                    break
                parts.append(nxt)
                j += 1
            raw = ' '.join(parts)
            frags = []
            while j < n and not handout_heading_mode(lines[j]) and not numbered(lines[j]) \
                    and not ANS_START.match(lines[j]) and not is_question_start(j):
                of = handout_option_frags(lines[j])
                if not of and not option_line(lines[j]):
                    break
                frags.extend(of)
                j += 1
                if len(frags) >= 6:
                    break
            qq = clean_question(trim_question_prefix(raw))
            answer, j = collect_answer(j)
            if len(frags) >= 2 and len(qq) >= 12:
                emit(f"{qq} ({' – '.join(frags[:4])}).", 'choice', answer)
            else:
                text = qq if qq.endswith('؟') else qq + '؟'
                emit(text, classify(qq), answer)
            i = j
            continue

        # normal mode
        if not is_question_start(i):
            i += 1
            continue
        raw, j = collect_until(i)
        if '؟' in raw:
            first, rest = raw.split('؟', 1)
            if len(rest) > 40 and not re.search(r'[أابجد]\s*[.\-\)]', rest[:60]):
                raw = first + '؟'
        qq = clean_question(trim_question_prefix(raw))
        answer, j = collect_answer(j)
        text = qq if (qq.endswith('؟') or FILL_BLANK.search(qq)) else qq + '؟'
        emit(text, classify(qq), answer)
        i = j
    state['mode'] = mode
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
    # Front matter (cover, credits, introduction, contents) contains no
    # questions in either textbook; the coverage audit records those pages.
    FRONT_PAGES = {1, 2, 3, 4, 5}
    for grade, fname in [(1, 'كتاب الكيمياء اول متوسط.pdf'), (2, 'كتاب الكيمياء الثاني المتوسط.pdf')]:
        doc = pymupdf.open(root / fname)
        for pno in range(len(doc)):
            if pno + 1 in FRONT_PAGES:
                continue
            segs = page_blocks(doc, pno)
            all_items.extend(parse_blocks(segs, grade, pno + 1, CHAPTERS[grade], 'الكتاب المدرسي', 'book'))
        doc.close()
    for grade, tag, src in [(1, 'g1', 'ملزمة حسين حمزة'), (2, 'g2', 'ملزمة مهند السوداني')]:
        state = {}
        for f in sorted((ocr / tag).glob('p*.txt')):
            page = int(f.stem[1:])
            text = f.read_text(encoding='utf-8', errors='ignore')
            all_items.extend(handout_page_items(text, grade, page, HANDOUT_CHAPTERS[grade], src, state))
    seen, out = set(), []
    for it in all_items:
        key = (it['grade'], re.sub(r'[\s.؟?،؛:()\-–—]', '', it['text']))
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
        # Contents-page pseudo items (dot leaders with page numbers) and
        # overlong merged paragraphs are not questions.
        if re.search(r'\.{4,}\s*\d{1,3}\s*(الدرس|الفصل|الوحدة)', it['text']):
            dropped += 1
            continue
        if len(it['text']) > 340 and not (it['type'] == 'list' and it['text'].startswith('طابِق')):
            dropped += 1
            continue
        glued = len(re.findall(r'[\u0600-\u06FF][A-Za-z0-9]|[A-Za-z0-9][\u0600-\u06FF]', it['text']))
        cov = coverage(it)
        if it['sourceKind'] != 'handout' and (cov < 0.5 or glued >= 5 or (glued >= 4 and cov < 0.65)):
            dropped += 1
            continue
        gated.append(it)
    print('dropped low-coverage/pseudo items:', dropped, file=sys.stderr)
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
