#!/usr/bin/env python3
"""Rephrase extracted book/handout questions into the official-exam style.

Transforms tools/extracted_questions.json in place (idempotently):
- def: 'ما المقصود بـX؟' / 'عرف X؟' -> bare term 'X' (official definition style);
  dotted fill-in statements misclassified as def -> type 'fill' with '________'.
- draw: garbled 'ارسم...' scrapes -> official 'ارسم ذرة وأيون X علماً أن
  العدد الذري لـX = N؟' with a generated shells answer (dropped when no
  element can be identified).
- atoms: a clean formula token becomes the bare item text with a generated
  counts answer; unparseable fragments are dropped.
- formula: compound-name lists are split into bare-name items with generated
  formulas; 'ما الصيغة الكيميائية؟' becomes the bare-term def; other
  what/how formula questions become 'explain'.
- explain: clean Arabic word equations (H2+I2, Na+Cl2) become 'balance'
  items with symbolic answers.

Run before tools/sync_extracted_to_bank.py. Safe to re-run.
"""
import importlib.util
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location(
    'extract_official', ROOT / 'tools' / 'extract_official_questions.py')
EO = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(EO)

SRC = ROOT / 'tools' / 'extracted_questions.json'
log = []


def keep(item, why):
    log.append(('keep', why, item['type'], item['text'][:70]))
    return [item]


def drop(item, why):
    log.append(('drop', why, item['type'], item['text'][:70]))
    return []


def fix_term(t):
    t = t.replace('االلكتروني', 'الإلكتروني').replace('الكثلة', 'الكتلة')
    t = t.replace('الصيفة', 'الصيغة').replace('الكيميانية', 'الكيميائية')
    return re.sub(r'\s+', ' ', t).strip(' ؟:،.')


def rephrase_def(it):
    text = it['text'].strip()
    n = EO.norm(text)
    if '؟' not in text and len(text.split()) <= 5 and \
       not text.startswith(('ما', 'عرف', 'كيف', 'ماذا')):
        return keep(it, 'def-bare')
    # dotted fill-in statements -> official fill style
    if re.search(r'\.{3,}', text):
        new = re.sub(r'\.{3,}', '________', text)
        new = re.sub(r'^\s*-\s*\d+\.\s*', '', new)
        new = re.sub(r'^\s*\d+\.\s*', '', new)
        it = dict(it, type='fill', text=re.sub(r'\s+', ' ', new).strip())
        return keep(it, 'def->fill')
    m = re.match(r'^ما المقصود ب(.+)$', text)
    if not m:
        m = re.match(r'^عرف (.+?)(?:[،.؛].*)?$', text)
    if m:
        term = fix_term(m.group(1))
        if ' والتوزيع ' in term:
            a, b = term.split(' والتوزيع ', 1)
            terms = [fix_term(a), 'التوزيع الإلكتروني']
        else:
            terms = [term]
        if all(1 <= len(t.split()) <= 5 and '؟' not in t for t in terms):
            return [dict(it, text=t) for t in terms]
    return drop(it, 'def-unparseable')


def find_elements(text):
    n = EO.norm(text)
    found = []
    for name, sym in EO.NAME_TO_SYMBOL.items():
        i = n.find(name)
        if i >= 0 and sym in EO.ELEMENTS:
            found.append((i, sym))
    out = []
    for _, sym in sorted(set(found)):
        if sym not in out:
            out.append(sym)
    return out


def rephrase_draw(it):
    syms = find_elements(it['text'])[:2]
    if not syms:
        return drop(it, 'draw-no-element')
    out = []
    for sym in syms:
        name, z = EO.ELEMENTS[sym][0], EO.ELEMENTS[sym][1]
        art = 'ال' + name
        stem = f'ارسم ذرة وأيون {art} علماً أن العدد الذري لـ{art} = {z}؟'
        ans = EO.draw_answer(stem)
        if not ans:
            continue
        out.append(dict(it, text=stem, answer=ans))
    return out if out else drop(it, 'draw-no-answer')


def clean_formula_candidate(text):
    for cand in re.findall(r'\d*\(?[A-Z][A-Za-z0-9()₀-₉]*', text):
        counts = EO.parse_formula_counts(cand)
        if not counts or len(counts) < 1:
            continue
        if sum(counts.values()) > 30 or max(counts.values()) > 12:
            continue
        if len(cand) < 2:
            continue
        return cand, counts
    return None, None


ATOMS_KEEP_HINTS = ('اذكر نوع وعدد', 'وضح عدد ذرات كل عنصر اشترك',
                    'احسب عدد ذرات كل في المركب', 'احسب ذرات كل عنصر')


def rephrase_atoms(it):
    cand, _ = clean_formula_candidate(it['text'])
    if cand and len(cand) >= 3:
        ans = EO.atoms_answer(cand)
        if ans:
            return keep(dict(it, text=cand, answer=ans), 'atoms-clean-formula')
    if any(h in EO.norm(it['text']) for h in ATOMS_KEEP_HINTS):
        return keep(it, 'atoms-generic')
    return drop(it, 'atoms-fragment')


FORMULA_MANUAL = [
    ('رباعي اوكسيد النتروجين', 'رباعي أوكسيد النيتروجين', 'N₂O₄'),
    ('حامض الخليك', 'حمض الخليك', 'CH₃COOH'),
]


def rephrase_formula(it):
    text = it['text'].strip()
    n = EO.norm(text)
    for key, bare, ans in FORMULA_MANUAL:
        if EO.norm(key) in n:
            return keep(dict(it, text=bare, answer=ans), 'formula-manual')
    if 'الهيدرويوديك' in n and 'اليوديك' in n:
        return [dict(it, text='حمض الهيدرويوديك', answer='HI'),
                dict(it, text='حمض اليوديك', answer='HIO₃')]
    if EO.bank_norm(text) == 'ما الصيغة الكيميائية':
        return keep(dict(it, type='def', text='الصيغة الكيميائية'), 'formula->def')
    if 'اكتبالصيغهالكيمياييهللمركبات' in n.replace(' ', ''):
        tail = re.sub(r'^.*?مركبات\s+(?:الاتية|الآتية|االتية)?[:\s]*', '', text)
        tail = tail.rstrip(' ؟')
        out = []
        for part in tail.split('،'):
            part = part.strip()
            f = EO.formula_from_name(part) if part else None
            if f:
                out.append(dict(it, text=part, answer=f))
        return out if out else drop(it, 'formula-fragment')
    if n.startswith('ما') or n.startswith('كيف') or n.startswith('ماذا'):
        return keep(dict(it, type='explain'), 'formula->explain')
    return keep(it, 'formula-keep')


WORD_EQUATIONS = [
    (('الهيدروجين مع اليود', 'الهيدروجين معاليود'), 'H2 + I2 →', 'H₂ + I₂ → 2HI'),
    (('الصوديوم مع الكلور',), 'Na + Cl2 →', '2Na + Cl₂ → 2NaCl'),
]


def rephrase_explain(it):
    n = EO.norm(it['text'])
    if 'معادلة كيميائية رمزية عن تفاعل' in n or 'معادلة كيميائية رمزية عن المعادلات' in n:
        for keys, txt, ans in WORD_EQUATIONS:
            if any(EO.norm(k) in n for k in keys) and len(it['text']) < 110:
                return keep(dict(it, type='balance', text=txt, answer=ans),
                            'explain->balance')
    return [it]


HANDLERS = {'def': rephrase_def, 'draw': rephrase_draw, 'atoms': rephrase_atoms,
            'formula': rephrase_formula, 'explain': rephrase_explain}


def spaceless(s):
    return re.sub(r'\s+', '', EO.bank_norm(s))


def main():
    items = json.loads(SRC.read_text(encoding='utf-8'))
    out = []
    for it in items:
        handler = HANDLERS.get(it['type'])
        out.extend(handler(it) if handler else [it])
    # dedupe identical (grade, type, text) keeping the first occurrence
    seen, deduped = set(), []
    for it in out:
        k = (it['grade'], it['type'], spaceless(it['text']))
        if k in seen:
            log.append(('dup', 'dedupe', it['type'], it['text'][:70]))
            continue
        seen.add(k)
        deduped.append(it)
    SRC.write_text(json.dumps(deduped, ensure_ascii=False, indent=1) + '\n',
                   encoding='utf-8')
    import collections
    print(f'extracted items: {len(items)} -> {len(deduped)}')
    print('types:', dict(collections.Counter(i['type'] for i in deduped)))
    for action in ('keep', 'drop', 'dup'):
        c = collections.Counter(w for a, w, _, _ in log if a == action)
        print(f'{action}: {dict(c)}')
    if '--verbose' in sys.argv:
        for a, w, t, tx in log:
            if a != 'keep':
                print(f'  {a} [{w}] {t}: {tx}')


if __name__ == '__main__':
    main()
