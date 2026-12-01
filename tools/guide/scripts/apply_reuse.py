#!/usr/bin/env python3
"""Tags existing library items an age group's drafted rung map reuses.

    python3 tools/guide/scripts/apply_reuse.py <AGE> [--dry]

Reads tools/guide/drafts/<AGE>-reuse.json ({"<library key>": {"slot": "<rung>", "role": …, "why": …}})
and, for each item: adds <AGE> to `suits` (keeping the age it was filed under, as the Guide reads an item
with no `suits` as suiting its own age), adds the slot's rung to `rungs` and sets `role` when the item has
none, `status` "draft" when it has none. Text is never touched. Keys that do not exist are reported.
"""
import glob, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
age = sys.argv[1]
dry = "--dry" in sys.argv
reuse = json.load(open(os.path.join(ROOT, "tools", "guide", "drafts", f"{age}-reuse.json")))
FILED = {"U6": "U6", "U7": "U8", "U8": "U8", "U10": "U10", "U12": "U12", "U14": "U14", "U16": "U16"}

found, changed = set(), []
for path in sorted(glob.glob(os.path.join(ROOT, "tools", "library", "items", "*.json"))):
    items = json.load(open(path))
    dirty = False
    for it in items:
        want = reuse.get(it["key"])
        if not want:
            continue
        found.add(it["key"])
        before = json.dumps(it, sort_keys=True)
        suits = list(it.get("suits") or [])
        own = FILED.get(it.get("age", ""))
        if not suits and own:
            suits = [own]
        if age not in suits:
            suits.append(age)
        it["suits"] = suits
        rung = want.get("slot")
        if rung and rung not in (it.get("rungs") or []):
            it["rungs"] = list(it.get("rungs") or []) + [rung]
        if not it.get("role") and want.get("role"):
            it["role"] = want["role"]
        it.setdefault("status", "draft")
        if json.dumps(it, sort_keys=True) != before:
            changed.append(it["key"]); dirty = True
    if dirty and not dry:
        json.dump(items, open(path, "w"), ensure_ascii=False, indent=1)

missing = sorted(set(reuse) - found)
print(f"{age}: {len(changed)} items tagged, {len(found) - len(changed)} already tagged" + (f", MISSING {missing}" if missing else ""))
