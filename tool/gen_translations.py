#!/usr/bin/env python3
"""docs/translations.csv (arabic, hebrew, english) -> packages/wassilni_core/lib/src/i18n_strings.dart

The arabic column is the text exactly as written inside tr('…') in the code.
Run from the repo root: python3 tool/gen_translations.py
"""
import csv

def esc(v):
    return v.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$')

out = ["// Hebrew and English for the customer app. Key: the Arabic text as written in tr('…').",
       "// Generated from docs/translations.csv; edit that file and regenerate (tool/gen_translations.py).",
       "const Map<String, (String, String)> translations = {"]
with open('docs/translations.csv', encoding='utf8', newline='') as f:
    for row in csv.DictReader(f):
        if not row['hebrew'] and not row['english']:
            continue
        out.append("  '%s': ('%s', '%s')," % (row['arabic'], esc(row['hebrew'] or row['arabic']), esc(row['english'] or row['arabic'])))
out.append('};\n')
open('packages/wassilni_core/lib/src/i18n_strings.dart', 'w', encoding='utf8').write('\n'.join(out))
print(len(out) - 4, 'texts')
