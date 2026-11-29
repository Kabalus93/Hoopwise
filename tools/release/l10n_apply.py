#!/usr/bin/env python3
"""Add Chinese beside English literals, by line number.

usage: tools/release/l10n_apply.py <file.swift> <accessor> <spec.json>
spec: { "<line>": "中文"                     → the line's one English prose literal becomes  ACC ? "中文" : "English"
        "<line>": ["中文1", "中文2"]          → its prose literals, in order
        "<line>": {"text": "中文"}            → Text("English") becomes (ACC ? Text("中文") : Text("English"))  (keeps markdown / inflection)
        "<line>": {"old": "…", "new": "…"}   → raw substring replacement on that line }
The English literal is never altered. Line numbers are those of the file as it is now.
"""
import sys, json, re
path, acc, spec_path = sys.argv[1:4]
spec = json.load(open(spec_path))
lines = open(path, encoding="utf-8").read().split("\n")
CJK = re.compile(r"[\u3400-\u9fff]")

def literals(s):
    """Top-level string literals as (start, end) spans, interpolation-aware."""
    out = []; i = 0; n = len(s)
    def skip_string(i):
        # s[i] == '"'; returns index after the closing quote
        i += 1
        while i < n:
            c = s[i]
            if c == "\\":
                if i + 1 < n and s[i + 1] == "(":
                    depth = 1; i += 2
                    while i < n and depth:
                        if s[i] == "(": depth += 1
                        elif s[i] == ")": depth -= 1
                        elif s[i] == '"': i = skip_string(i) - 1
                        i += 1
                    continue
                i += 2; continue
            if c == '"': return i + 1
            i += 1
        return n
    while i < n:
        if s[i] == '"':
            j = skip_string(i); out.append((i, j)); i = j
        elif s.startswith("//", i): break
        else: i += 1
    return out

def prose(lit):
    plain = re.sub(r"\\\((?:[^()]|\([^()]*\))*\)", "", lit[1:-1])
    return bool(re.search(r"[A-Za-z]{2,}", plain)) and not CJK.search(lit)

errors = 0
for key, val in spec.items():
    n = int(key); line = lines[n - 1]
    if isinstance(val, dict) and "old" in val:
        if line.count(val["old"]) != 1:
            print(f"!! {path}:{n}: 'old' found {line.count(val['old'])} times"); errors += 1; continue
        lines[n - 1] = line.replace(val["old"], val["new"]); continue
    NOT_WORDS = ("systemImage:", "systemName:", "Image(", "forKey:", "Identifier(", "named:", "hex:", "icon:")
    spans = [(a, b) for a, b in literals(line)
             if prose(line[a:b]) and not line[:a].rstrip().endswith(NOT_WORDS)]
    if isinstance(val, dict) and "text" in val:
        if len(spans) != 1: print(f"!! {path}:{n}: {len(spans)} literals for text"); errors += 1; continue
        a, b = spans[0]; en = line[a:b]
        call = "Text(" + en + ")"
        if line.count(call) != 1: print(f"!! {path}:{n}: no Text(literal)"); errors += 1; continue
        zh = '"' + val["text"] + '"'
        lines[n - 1] = line.replace(call, f"({acc} ? Text({zh}) : Text({en}))"); continue
    zhs = val if isinstance(val, list) else [val]
    if len(spans) != len(zhs):
        print(f"!! {path}:{n}: {len(spans)} English literals, {len(zhs)} Chinese given: {line.strip()[:140]}"); errors += 1; continue
    for (a, b), zh in sorted(zip(spans, zhs), reverse=True):
        en = line[a:b]
        line = line[:a] + f'{acc} ? "{zh}" : {en}' + line[b:]
    lines[n - 1] = line
if errors: sys.exit(f"{errors} problems — nothing written")
open(path, "w", encoding="utf-8").write("\n".join(lines))
print(f"{path}: {len(spec)} lines")
