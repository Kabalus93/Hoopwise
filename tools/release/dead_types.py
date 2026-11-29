#!/usr/bin/env python3
"""Types (struct/class/enum) in the app that nothing references.

Iterative: a type only referenced from dead types is dead too. A reference is
the bare type name appearing as a word anywhere outside the type's own
declaration body (comments stripped). #Preview blocks and the DEBUG gallery
count as references only when --strict-debug is NOT passed.

usage: tools/release/dead_types.py [--views-only]
"""
import re, os, sys
ROOTS = ["Hoopwise", "SAMWidgets", "HoopwiseNotifications"]
views_only = "--views-only" in sys.argv
src = {}
for root in ROOTS:
    for d, _, fs in os.walk(root):
        for f in fs:
            if f.endswith(".swift"):
                p = os.path.join(d, f)
                t = open(p, encoding="utf-8").read()
                t = re.sub(r"//[^\n]*", "", t)
                t = re.sub(r"/\*.*?\*/", "", t, flags=re.S)
                # previews never ship
                t = re.sub(r"#Preview[^{]*\{", "PREVIEW_BLOCK {", t)
                src[p] = t

DECL = re.compile(r"^(\s*)(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:private|fileprivate|public|internal|final|nonisolated)\s+)*(struct|class|enum|actor)\s+([A-Z]\w*)\b([^{\n]*)\{", re.M)

def body_span(text, start):
    depth = 0; i = text.index("{", start)
    for j in range(i, len(text)):
        c = text[j]
        if c == "{": depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0: return (start, j + 1)
    return (start, len(text))

decls = {}   # name -> list of (path, span, inherits)
for p, t in src.items():
    for m in DECL.finditer(t):
        name = m.group(3)
        span = body_span(t, m.start())
        decls.setdefault(name, []).append((p, span, m.group(4)))

def preview_spans(t):
    out = []
    for m in re.finditer(r"PREVIEW_BLOCK \{", t):
        out.append(body_span(t, m.start()))
    for m in re.finditer(r"struct\s+\w+\s*:\s*PreviewProvider[^{]*\{", t):
        out.append(body_span(t, m.start()))
    return out
previews = {p: preview_spans(t) for p, t in src.items()}

# One pass: where every declared name is mentioned (outside previews).
import bisect, json
names = set(decls)
TOKEN = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
uses = {n: [] for n in names}          # name -> [(path, pos)]
for p, t in src.items():
    pv = previews[p]
    for m in TOKEN.finditer(t):
        w = m.group(0)
        if w in names:
            pos = m.start()
            if any(a <= pos < b for a, b in pv): continue
            line_start = t.rfind("\n", 0, pos) + 1
            if re.match(r"\s*(?:private\s+|fileprivate\s+|public\s+)?extension\s+" + re.escape(w) + r"\b", t[line_start:pos + len(w) + 1]): continue
            uses[w].append((p, pos))

KEEP = ("App", "Widget", "WidgetBundle", "AppIntent", "UNNotificationContentExtension", "XCTestCase", "PersistentModel", "ActivityAttributes")
def exempt(name):
    places = decls[name]
    if views_only and not any("View" in inh for _, _, inh in places): return True
    if any("@main" in src[p][max(0, s[0] - 40):s[0] + 10] or "@Model" in src[p][max(0, s[0] - 40):s[0] + 10] for p, s, _ in places): return True
    return any(k in " ".join(inh for _, _, inh in places) for k in KEEP)

dead = set()
dead_spans = {}                         # path -> [(a, b)]
changed = True
while changed:
    changed = False
    for name in names:
        if name in dead or exempt(name): continue
        own = decls[name]
        alive = False
        for p, pos in uses[name]:
            if any(p == dp and ds[0] <= pos < ds[1] for dp, ds, _ in own): continue
            if any(a <= pos < b for a, b in dead_spans.get(p, [])): continue
            alive = True; break
        if not alive:
            dead.add(name); changed = True
            for dp, ds, _ in own: dead_spans.setdefault(dp, []).append(ds)

def line_of(p, pos): return src[p].count("\n", 0, pos) + 1
json.dump({p: [[line_of(p, a), line_of(p, b)] for a, b in spans] for p, spans in dead_spans.items()},
          open("build/dead-spans.json", "w"), indent=0)

rows = []
for name in sorted(dead):
    for p, s, inh in decls[name]:
        lines = src[p][s[0]:s[1]].count("\n") + 1
        rows.append((p, f"{name} @{line_of(p, s[0])}", lines, inh.strip()))
rows.sort()
total = 0
for p, name, lines, inh in rows:
    print(f"{p}: {name} ({lines} lines){' ' + inh if inh else ''}")
    total += lines
print(f"\n{len(rows)} unreferenced types, ~{total} lines")
