#!/usr/bin/env python3
"""Regenerate the GENERATED block in exam-bank.js from tools/extracted_questions.json.

Run after tools/extract_all_questions.py. Only the array between
`const extractedQuestions = [` and the following `];` inside the
BEGIN/END GENERATED markers is replaced; the manual items above and
the push loop below are preserved verbatim.
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
BANK = ROOT / 'exam-bank.js'
EXTRACTED = ROOT / 'tools' / 'extracted_questions.json'
BEGIN = '// ==== BEGIN GENERATED QUESTION EXTRACTION'
END = '// ==== END GENERATED QUESTION EXTRACTION'


def js_str(s):
    return json.dumps(s, ensure_ascii=False)


def main():
    items = json.loads(EXTRACTED.read_text(encoding='utf-8'))
    text = BANK.read_text(encoding='utf-8')
    if BEGIN not in text or END not in text:
        sys.exit('GENERATED markers not found in exam-bank.js')
    head, rest = text.split('const extractedQuestions = [', 1)
    _, tail = rest.split('];', 1)
    lines = []
    for it in items:
        lines.append('  [%d, %s, %s, %d, %d, %s, %s],' % (
            it['grade'], js_str(it['sourceKind']), js_str(it['type']),
            it['chapter'], it['page'], js_str(it['text']), js_str(it['answer'])))
    array_body = '\n' + '\n'.join(lines) + '\n'
    new_text = head + 'const extractedQuestions = [' + array_body + '];' + tail
    BANK.write_text(new_text, encoding='utf-8')
    print(f'synced {len(items)} extracted questions into exam-bank.js')


if __name__ == '__main__':
    main()
