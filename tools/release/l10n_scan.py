#!/usr/bin/env python3
"""Find user-facing string literals that have no Chinese beside them.

Hoopwise has no String Catalog: every user-facing string is written inline as
`isChinese ? "中文" : "English"` (or goes through jp()/JText()/a (chinese:)
function). So a literal with letters in a UI call, on a line (or statement)
with no CJK character and no localisation call, is a string a Chinese-speaking
coach reads in English.

usage: tools/release/l10n_scan.py [paths…]   (default: Hoopwise SAMWidgets HoopwiseNotifications)
Prints file:line: kind: literal, grouped by file, then a count.
"""
import re, sys, os

ROOTS = sys.argv[1:] or ["Hoopwise", "SAMWidgets", "HoopwiseNotifications"]

# UI calls whose FIRST string literal is shown or spoken to the user.
CALLS = r"""(?:Text|Label|Button|Toggle|Picker|Section|Menu|TextField|SecureField|TextEditor|Link|
    DisclosureGroup|LabeledContent|ProgressView|ContentUnavailableView|Tab|NavigationLink|Stepper|DatePicker|
    ColorPicker|Gauge|GroupBox|ShareLink|ControlGroup|
    \.navigationTitle|\.alert|\.confirmationDialog|\.accessibilityLabel|\.accessibilityHint|\.accessibilityValue|
    \.help|\.badge|\.searchable|\.navigationSubtitle|\.tabItem|\.swipeActions|\.contextMenu|\.fileExporter|
    \.presentationDetents|\.toolbarTitleMenu|\.keyboardShortcut)"""
CALL_RE = re.compile(r"(?<![A-Za-z0-9_])(" + CALLS.replace("\n", "").replace(" ", "") + r")\s*\(\s*(?:[a-zA-Z]+:\s*)?\"((?:[^\"\\]|\\.)*)\"")
# named arguments that are user-facing wherever they appear
ARG_RE = re.compile(r"(?<![A-Za-z0-9_])(prompt|title|message|subtitle|placeholder|label|text|headline|detail|caption|footer|header|name|body|description|hint|emptyText|buttonTitle|actionTitle)\s*:\s*(?:Text\()?\"((?:[^\"\\]|\\.)*)\"")
ASSIGN_RE = re.compile(r"\.(title|body|subtitle|localizedDescription|errorMessage|message|alertMessage|statusMessage)\s*=\s*\"((?:[^\"\\]|\\.)*)\"")
CJK = re.compile(r"[㐀-鿿]")
LOCALISED = re.compile(r"isChinese|\bzh\b|chinese\s*\?|chinese:|\bjp\(|JText\(|\.L\(|localized|\.resolve\(|LocalizedTriple|isZh|inChinese|\bt\(\"")
WORD = re.compile(r"[A-Za-z]{2,}")
SKIP_FILES = re.compile(r"Debug|Preview|Tests|ScreenshotStore|ActivityLibraryData|ActivityLibraryAttributes|JournalPlayStrings|Lexicon\.swift|DrillContentLocalization|StarterPlays|ConnectorTools|ConnectorPlayTools|ConnectorCareTools|ConnectorDrillTools|ConnectorServer|JournalPlayAuthoring")
# literals that are not words a user reads
NOT_WORDS = re.compile(r"^(?:[a-z0-9_.\-]+\.[a-z0-9_.\-]+|[a-z][a-zA-Z0-9]*\.[a-zA-Z0-9.]+|#[0-9A-Fa-f]{3,8}|[A-Z]{1,4}|U\d+|\\\(.*\)|[a-z]+://.*|%[@d.0-9lf]+)$")
SF_SYMBOL = re.compile(r"^[a-z0-9]+(\.[a-z0-9]+)+$|^(?:plus|minus|xmark|checkmark|trash|pencil|star|heart|gear|person|clock|calendar|house|magnifyingglass|photo|camera|lock|bell|flag|bolt|globe|ellipsis|sparkles|circle|square|play|pause|stop)$")
BRAND = {"Hoopwise", "HoopWise", "Claude", "iCloud", "English", "Español", "PDF", "FIBA", "NBA", "WeChat", "Claude Desktop", "OK", "A3", "A4", "HOOPWISE", "Apple Pencil", "CloudKit", "Excel", "JSON", "CSV", "URL", "ID"}

def strip_interp(s):
    return re.sub(r"\\\([^)]*\)", "", s)

def user_words(lit):
    plain = strip_interp(lit).strip()
    if not plain or plain in BRAND: return False
    if NOT_WORDS.match(plain) or SF_SYMBOL.match(plain): return False
    if not WORD.search(plain): return False
    # identifiers: no space, has a dot/underscore/camelCase and no capital first letter
    if " " not in plain and (("." in plain) or ("_" in plain) or re.match(r"^[a-z]+[A-Z]", plain)): return False
    return True

def statement(lines, i):
    """The line plus neighbours that belong to the same expression (a
    ternary is often split over two or three lines)."""
    lo = max(0, i - 2); hi = min(len(lines), i + 3)
    return "\n".join(lines[lo:hi])

# Lines inside types nothing references (tools/release/dead_types.py writes
# build/dead-spans.json): no one can read a string there.
import json
try: DEAD = json.load(open("build/dead-spans.json"))
except Exception: DEAD = {}

found = []
for root in ROOTS:
    for dirpath, _, files in os.walk(root):
        for f in sorted(files):
            if not f.endswith(".swift") or SKIP_FILES.search(f): continue
            path = os.path.join(dirpath, f)
            lines = open(path, encoding="utf-8").read().split("\n")
            debug_depth = 0; in_preview = False
            for i, line in enumerate(lines):
                s = line.strip()
                if s.startswith("#if DEBUG"): debug_depth += 1
                elif s.startswith("#if") and debug_depth: debug_depth += 1
                elif s.startswith("#endif") and debug_depth: debug_depth -= 1
                if s.startswith("#Preview") or "PreviewProvider" in s: in_preview = True
                if debug_depth or in_preview or s.startswith("//") or s.startswith("///"): continue
                code = line.split(" //")[0]
                hits = [(m.group(1), m.group(2)) for m in CALL_RE.finditer(code)]
                hits += [(m.group(1) + ":", m.group(2)) for m in ARG_RE.finditer(code)]
                hits += [("." + m.group(1) + " =", m.group(2)) for m in ASSIGN_RE.finditer(code)]
                if not hits: continue
                if any(a <= i + 1 <= b for a, b in DEAD.get(path, [])): continue
                ctx = statement(lines, i)
                if CJK.search(code): continue
                same_stmt_localised = LOCALISED.search(code) or (CJK.search(ctx) and ("?" in ctx))
                for kind, lit in hits:
                    if kind in ("Label", "Image") and SF_SYMBOL.match(lit): continue
                    if not user_words(lit): continue
                    if same_stmt_localised: continue
                    found.append((path, i + 1, kind, lit))

last = None
for path, n, kind, lit in found:
    if path != last:
        print(f"\n{path}"); last = path
    print(f"  {n}: {kind} \"{lit}\"")
print(f"\n{len(found)} candidates in {len(set(p for p, *_ in found))} files")
