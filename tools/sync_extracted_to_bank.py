#!/usr/bin/env python3
"""Regenerate the GENERATED blocks in exam-bank.js.

Sources:
- tools/extracted_questions.json (book/handout extraction, after
  tools/rephrase_official_style.py) -> `extractedQuestions` array.
- tools/official_questions.json (tools/extract_official_questions.py,
  from the official-exam archive) -> `officialQuestions` array, each row
  carrying its official source label as an 8th element.

Official items win over extracted duplicates with the same
(grade, type, spaceless-normalized text).
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
BANK = ROOT / 'exam-bank.js'
EXTRACTED = ROOT / 'tools' / 'extracted_questions.json'
OFFICIAL = ROOT / 'tools' / 'official_questions.json'


def js_str(s):
    return json.dumps(s, ensure_ascii=False)


def bank_norm(s):
    s = re.sub(r'[أإآ]', 'ا', s)
    s = re.sub(r'[ًٌٍَُِّْـ]', '', s)
    s = re.sub(r'^ما المقصود ب', '', s)
    s = re.sub(r'[؟?!:،.]+$', '', s)
    return re.sub(r'\s+', ' ', s).strip()


def spaceless(s):
    return re.sub(r'\s+', '', bank_norm(s))


def replace_array(text, const_name, body):
    head, rest = text.split(f'const {const_name} = [', 1)
    _, tail = rest.split('];', 1)
    return head + f'const {const_name} = [' + body + '];' + tail


def main():
    items = json.loads(EXTRACTED.read_text(encoding='utf-8'))
    official = json.loads(OFFICIAL.read_text(encoding='utf-8')) \
        if OFFICIAL.exists() else []
    official_keys = {(o['grade'], o['type'], spaceless(o['text']))
                     for o in official}
    kept = [it for it in items
            if (it['grade'], it['type'], spaceless(it['text']))
            not in official_keys]
    skipped = len(items) - len(kept)

    text = BANK.read_text(encoding='utf-8')
    if 'const extractedQuestions = [' not in text:
        sys.exit('extractedQuestions array not found in exam-bank.js')
    lines = ['  [%d, %s, %s, %d, %d, %s, %s],' % (
        it['grade'], js_str(it['sourceKind']), js_str(it['type']),
        it['chapter'], it['page'], js_str(it['text']), js_str(it['answer']))
        for it in kept]
    text = replace_array(text, 'extractedQuestions',
                         '\n' + '\n'.join(lines) + '\n')
    if 'const officialQuestions = [' not in text:
        sys.exit('officialQuestions array not found in exam-bank.js')
    olines = ['  [%d, %s, %s, %d, %d, %s, %s, %s],' % (
        o['grade'], js_str(o['sourceKind']), js_str(o['type']),
        o['chapter'], o['page'], js_str(o['text']), js_str(o['answer']),
        js_str(o['source'])) for o in official]
    text = replace_array(text, 'officialQuestions',
                         '\n' + '\n'.join(olines) + '\n')
    BANK.write_text(text, encoding='utf-8')
    print(f'synced {len(kept)} extracted questions '
          f'({skipped} duplicates of official items skipped) and '
          f'{len(official)} official questions into exam-bank.js')


if __name__ == '__main__':
    main()
