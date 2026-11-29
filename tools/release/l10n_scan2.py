#!/usr/bin/env python3
"""Second pass: prose-looking string literals ANYWHERE (returned from a
function, an enum's raw value, a dictionary of labels…) with no Chinese and no
localisation call in the same statement. Noisier than l10n_scan.py — the
output is a list to read, not a verdict.

usage: tools/release/l10n_scan2.py [paths…]
"""
import re, sys, os, json
ROOTS = sys.argv[1:] or ["Hoopwise", "SAMWidgets", "HoopwiseNotifications"]
LIT = re.compile(r"\"((?:[^\"\\]|\\.)*)\"")
CJK = re.compile(r"[㐀-鿿]")
LOCALISED = re.compile(r"isChinese|\bzh\b|chinese\s*\?|chinese:|\bjp\(|JText\(|\.L\(|localized|\.resolve\(|LocalizedTriple|isZh|inChinese|\bt\(\"|en:|JPString")
NOT_UI = re.compile(r"print\(|Logger|NSLog|\blog\.|\.log\(|os_log|debugLog|assert|fatalError|precondition|accessibilityIdentifier|forKey:|systemImage:|systemName:|named:|Notification\.Name|UserDefaults|identifier:|\.environment\[|Image\(\"|Color\(hex|hex:|dateFormat|keyPath|CodingKey|case .* = \"[a-z]|NSPredicate|URL\(string|withExtension|ofType|subsystem|category:|trace\(|Trace\(|\.tag\(\"|AppStorage\(\"|SceneStorage\(\"|#Predicate|contains\(\"|hasPrefix\(\"|hasSuffix\(\"|== \"|!= \"|\.id\(\"|queue|label: \"com\.|throw |Error\(|NSError|description: \"|interpolatingSpring|font|setValue|value\(forKey|replacingOccurrences|components\(separatedBy|split\(|joined\(|FileManager|appendingPathComponent|\.json|\.pdf|\.png|\.jpg|mimeType|contentType|header|HTTP|http|Bearer|\"type\"|schema|\"role\"|properties|required|enum:")
SKIP_FILES = re.compile(r"Debug|Preview|Tests|ScreenshotStore|ActivityLibraryData|ActivityLibraryAttributes|JournalPlayStrings|Lexicon\.swift|DrillContentLocalization|StarterPlays|Connector|JournalPlayAuthoring|DrillFinder|DrillWriter|DrillRater|XLSX|PinyinConverter|HoopwiseBundle|SessionIntegrity|SessionDedupe|SessionAdoption|PhaseAssignment|ProductionMove|PhaseTemplates?\.swift|FEB")
try: DEAD = json.load(open("build/dead-spans.json"))
except Exception: DEAD = {}
try: PASS1 = set(l.strip() for l in open("build/l10n-scan-1.txt"))
except Exception: PASS1 = set()

def prose(lit):
    plain = re.sub(r"\\\([^)]*\)", "", lit).strip()
    if len(plain) < 3: return False
    if not re.search(r"[A-Za-z]{3,}", plain): return False
    if re.match(r"^[a-z0-9_.:\-/#%@]+$", plain): return False          # key, id, symbol, format
    if re.match(r"^[a-z]+[A-Z][A-Za-z]*$", plain): return False       # camelCase id
    if re.match(r"^[A-Z0-9_]{2,}$", plain) and len(plain) <= 5: return False  # PTS, REB…
    if re.match(r"^U\d+$|^#[0-9A-Fa-f]+$", plain): return False
    return bool(re.match(r"^[A-Z]", plain) or " " in plain)

n = 0; files = 0
for root in ROOTS:
    for d, _, fs in os.walk(root):
        for f in sorted(fs):
            if not f.endswith(".swift") or SKIP_FILES.search(f): continue
            path = os.path.join(d, f)
            lines = open(path, encoding="utf-8").read().split("\n")
            depth = 0; out = []
            for i, line in enumerate(lines):
                s = line.strip()
                if s.startswith("#if DEBUG"): depth += 1
                elif s.startswith("#if") and depth: depth += 1
                elif s.startswith("#endif") and depth: depth -= 1
                if depth or s.startswith("//") or s.startswith("#Preview"): continue
                if any(a <= i + 1 <= b for a, b in DEAD.get(path, [])): continue
                code = line.split(" //")[0]
                if CJK.search(code) or LOCALISED.search(code) or NOT_UI.search(code): continue
                ctx = "\n".join(lines[max(0, i - 2):i + 3])
                if CJK.search(ctx) and "?" in ctx: continue
                lits = [m for m in LIT.findall(code) if prose(m)]
                if not lits: continue
                out.append((i + 1, lits))
            if out:
                files += 1
                print(f"\n{path}")
                for ln, lits in out:
                    n += 1
                    print(f"  {ln}: " + " | ".join(f"\"{l[:90]}\"" for l in lits))
print(f"\n{n} lines in {files} files")
