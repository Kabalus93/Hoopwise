#!/usr/bin/env python3
"""The localization audit's tables, from git: every English/Chinese pair that
is new since <base>, and every pair whose Chinese changed.

usage: tools/release/l10n_diff_report.py <base-commit>  > tables.md
"""
import re, subprocess, sys, collections
base = sys.argv[1]
PAIR = re.compile(r"\?\s*\(?\s*(?:Text\()?\"((?:[^\"\\]|\\.)*)\"\)?\s*\)?\s*:\s*\(?\s*(?:Text\()?\"((?:[^\"\\]|\\.)*)\"")
CJK = re.compile(r"[\u3400-\u9fff]")
def pairs(text):
    out = []
    for m in PAIR.finditer(text):
        a, b = m.group(1), m.group(2)
        if CJK.search(a) and not CJK.search(b): out.append((b, a))
        elif CJK.search(b) and not CJK.search(a): out.append((a, b))
    return out
files = subprocess.run(["git", "diff", "--name-only", base, "--", "*.swift", "*.plist"], capture_output=True, text=True).stdout.split()
fixed = []; changed = []
for f in files:
    if "Tests" in f: continue
    old = subprocess.run(["git", "show", f"{base}:{f}"], capture_output=True, text=True).stdout
    try: new = open(f, encoding="utf-8").read()
    except FileNotFoundError: continue
    if not f.endswith(".swift"): continue
    op = collections.defaultdict(list)
    for en, zh in pairs(old): op[en].append(zh)
    old_literals = set(re.findall(r"\"((?:[^\"\\]|\\.)*)\"", old))
    seen = collections.Counter()
    for n, line in enumerate(new.split("\n"), 1):
        for en, zh in pairs(line):
            k = seen[en]; seen[en] += 1
            if en in op:
                was = op[en][min(k, len(op[en]) - 1)]
                if zh not in op[en]: changed.append((f, n, en, was, zh))
            else:
                fixed.append((f, n, en, zh))
def cell(s): return s.replace("|", "\\|").replace("\n", " ")[:160]
print(f"### Strings that had no Chinese ({len(fixed)})\n\n| File | English | Chinese |\n|---|---|---|")
for f, n, en, zh in fixed: print(f"| `{f.replace('Hoopwise/', '')}:{n}` | {cell(en)} | {cell(zh)} |")
print(f"\n### Chinese changed to follow the glossary ({len(changed)})\n\n| File | English | Was | Now |\n|---|---|---|---|")
for f, n, en, was, zh in changed: print(f"| `{f.replace('Hoopwise/', '')}:{n}` | {cell(en)} | {cell(was)} | {cell(zh)} |")
