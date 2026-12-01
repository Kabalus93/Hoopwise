#!/usr/bin/env python3
"""Applies a checked batch to tools/library/items/<type>.json.

    python3 tools/library/scripts/apply_batch.py <NN-type> <type> [--dry]

Reads audit/<NN-type>/proposal.json and check.json. Per entry:
- accept           → the proposal as it is;
- fix              → the proposal with the checker's `fixed` fields;
- partial reject   → the proposal without `rejectFields` (those fall back to the old item's value);
- reject (existing)→ the old item, marked `unverifiable` only if the checker said so, else left unchecked,
                     with the checker's problems in checkNote;
- reject (new)     → dropped.
An entry without a verdict is NOT applied (the old item stays). Writes audit/<NN-type>/applied.md.
Keys of existing items are never changed.
"""
import json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
LIB = os.path.join(ROOT, "tools", "library")

batch, typ = sys.argv[1], sys.argv[2]
dry = "--dry" in sys.argv
folder = os.path.join(LIB, "audit", batch)
items_path = os.path.join(LIB, "items", typ + ".json")
old = json.load(open(items_path))
old_by_key = {i["key"]: i for i in old}
proposal = json.load(open(os.path.join(folder, "proposal.json")))
check = json.load(open(os.path.join(folder, "check.json")))

out = {i["key"]: dict(i) for i in old}
order = [i["key"] for i in old]
log = {"accepted": [], "fixed": [], "partial": [], "kept (rejected)": [], "dropped (new, rejected)": [], "no verdict": []}

for p in proposal:
    key = p["key"]
    v = check.get(key)
    existing = key in old_by_key
    if not v:
        log["no verdict"].append(key); continue
    verdict = v.get("verdict")
    entry = dict(p)
    if existing:
        # An item added after its batch got its seq only in the generated
        # file; without one, gen.py gives it one again.
        if "seq" in old_by_key[key]:
            entry["seq"] = old_by_key[key]["seq"]
        else:
            entry.pop("seq", None)
        entry["key"] = key
    else:
        entry.pop("seq", None)
    if verdict == "accept" and not v.get("rejectFields"):
        log["accepted"].append(key)
    elif verdict == "fix":
        entry.update(v.get("fixed", {}))
        # The checker changed what the item says: it is a correction, and its
        # problems are part of the record.
        if set(v.get("fixed", {})) & {"howItRuns", "steps", "points", "variations", "name", "source", "sourcePage"}:
            if entry.get("verification") == "verified": entry["verification"] = "corrected"
        problems = "; ".join(v.get("problems", []))
        if problems:
            entry["checkNote"] = ((entry.get("checkNote") or "") + " Checker: " + problems).strip()[:900]
        for f in v.get("rejectFields", []):
            entry.pop(f, None)
            if existing and f in old_by_key[key]: entry[f] = old_by_key[key][f]
        log["fixed"].append(key)
    elif v.get("rejectFields") and (verdict == "accept" or (verdict == "reject" and existing)):
        # A rejected TAG on an existing item (batch 17: a Guide tag that did
        # not fit): only those fields fall back; the item itself is not marked
        # unchecked.
        for f in v["rejectFields"]:
            entry.pop(f, None)
            if existing and f in old_by_key[key]: entry[f] = old_by_key[key][f]
        log["partial"].append(key)
    elif verdict == "reject":
        if not existing:
            log["dropped (new, rejected)"].append(key); continue
        entry = dict(old_by_key[key])
        problems = "; ".join(v.get("problems", []))
        entry["verification"] = v.get("mark", "unchecked")
        entry["checkNote"] = ("Checker: " + problems)[:600] if problems else entry.get("checkNote")
        log["kept (rejected)"].append(key)
    else:
        log["no verdict"].append(key); continue
    if "diagram" in entry and entry.get("diagram"):
        entry.pop("notDrawn", None)
    entry["zhReviewed"] = False
    out[key] = entry
    if key not in order: order.append(key)

result = [out[k] for k in order]
if not dry:
    json.dump(result, open(items_path, "w"), ensure_ascii=False, indent=1)
lines = [f"# Applied {batch}\n"]
for k, v in log.items():
    lines.append(f"## {k} ({len(v)})")
    lines += [f"- {x}" for x in v]
    lines.append("")
open(os.path.join(folder, "applied.md"), "w").write("\n".join(lines))
print({k: len(v) for k, v in log.items()})
