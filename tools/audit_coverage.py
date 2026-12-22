#!/usr/bin/env python3
"""Page-by-page coverage audit for the four chemistry sources.

Every page of both textbooks (88 + 96) and both scanned handouts (85 + 87)
is analysed: how many bank items were extracted from it, and how many
question signals its raw text contains (question marks, imperative tasks,
true/false, fill-in, multiple-choice and matching section headings).
Pages are classified as:

  extracted          - items extracted from the page
  signals_no_items   - question signals present but nothing extracted yet
  no_questions       - no question signals (cover, contents, ads, tables,
                       reading passages, worked examples, pictures)

Output: tools/coverage_audit.json (full per-page record with a text snippet
so a human can verify the classification of every single page).
"""
import json
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'tools'))
import importlib.util
spec = importlib.util.spec_from_file_location('ex', ROOT / 'tools/extract_all_questions.py')
ex = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ex)
norm = ex.norm

IMPERATIVE = re.compile(
    r'(اذكر|عدد|سم|صنف|عبر عن|ارسم|وازن|زن المعادل|حدد|قارن|ميز|فرق بين|اكتب|احسب|جد |بين|وضح|علل|فسر|لماذا|ماذا|ما |كيف|هل|متى|كم |اين|أين|استنتج|ماذا تلاحظ|اشرح|لخص|دلل|برهن)')
SECTION = re.compile(
    r'(صح\s*(او|أو|ام|أم|و)\s*(خطا|خطأ)|اكمل|إكمال|اختر|اخرت|طابق|المجموعة\s*b|أسئلة ذات|اسئلة ذات|اجب عما|أجب عما|اجابات قصيرة|اختبار|مراجعة الدرس|مراجعة الفصل|اختبر معلوماتي|تفكير ناقد|ضع في الفراغ|ضع علامة)')


def signals(text):
    t = norm(text)
    return {
        'question_marks': t.count('؟') + t.count('?'),
        'imperative_starts': len(IMPERATIVE.findall(t)),
        'section_markers': len(SECTION.findall(t)),
        'fill_blanks': len(re.findall(r'\.{4,}|…', t)),
        'arabic_chars': len(re.findall(r'[ء-ي]', t)),
    }


def snippet(text, n=140):
    t = re.sub(r'\s+', ' ', text or '').strip()
    return t[:n]


def main():
    extracted = json.loads((ROOT / 'tools/extracted_questions.json').read_text(encoding='utf-8'))
    counts = Counter((i['grade'], i.get('sourceKind'), i['page']) for i in extracted)
    book_text = json.loads((ROOT / 'assets/book-text.json').read_text(encoding='utf-8'))

    sources = []
    for grade in (1, 2):
        pages = []
        for idx, raw in enumerate(book_text[str(grade)], 1):
            sig = signals(raw)
            n = counts.get((grade, 'book', idx), 0)
            has_sig = sig['question_marks'] + sig['imperative_starts'] + sig['section_markers'] + sig['fill_blanks'] > 0
            cls = 'extracted' if n else ('signals_no_items' if has_sig else 'no_questions')
            pages.append({'page': idx, 'items': n, 'signals': sig, 'class': cls, 'snippet': snippet(raw)})
        sources.append({'grade': grade, 'sourceKind': 'book', 'pages': pages})

    for grade, tag in ((1, 'g1'), (2, 'g2')):
        pages = []
        for f in sorted((ROOT / 'tools/ocr_out' / tag).glob('p*.txt')):
            page = int(f.stem[1:])
            raw = f.read_text(encoding='utf-8', errors='ignore')
            raw = re.sub(r'<!--.*?-->', ' ', raw)
            sig = signals(raw)
            n = counts.get((grade, 'handout', page), 0)
            has_sig = sig['question_marks'] + sig['imperative_starts'] + sig['section_markers'] + sig['fill_blanks'] > 0
            cls = 'extracted' if n else ('signals_no_items' if has_sig else 'no_questions')
            pages.append({'page': page, 'items': n, 'signals': sig, 'class': cls, 'snippet': snippet(raw)})
        sources.append({'grade': grade, 'sourceKind': 'handout', 'pages': pages})

    summary = {}
    for s in sources:
        c = Counter(p['class'] for p in s['pages'])
        key = f"grade{s['grade']}-{s['sourceKind']}"
        summary[key] = {
            'pages': len(s['pages']),
            'items': sum(p['items'] for p in s['pages']),
            'classes': dict(c),
            'signals_no_items_pages': [p['page'] for p in s['pages'] if p['class'] == 'signals_no_items'],
            'no_questions_pages': [p['page'] for p in s['pages'] if p['class'] == 'no_questions'],
        }
    out = {'summary': summary, 'sources': sources}
    dest = ROOT / 'tools/coverage_audit.json'
    dest.write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding='utf-8')
    print(json.dumps(summary, ensure_ascii=False, indent=1))
    print(f'Wrote {dest}')


if __name__ == '__main__':
    main()
