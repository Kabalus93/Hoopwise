#!/usr/bin/env python3
"""Wires a checked library batch into an age's rung map.

    python3 tools/guide/scripts/wire_slots.py <batch folder> <AGE> [--dry]

Reads every <batch>/<group>/slots.json ({"<rung>": {"technical": [keys], "game": key|null, "note"}})
and writes the keys into tools/guide/slots/<AGE>.json: `technical.libraryKeys` and `game.libraryKey`.
A key is wired ONLY if the library item exists after the batch was applied (tools/library/items/*.json,
not removed) — a rejected item never reaches a slot. A slot is found by any of its rungs. Prints what it
wired and what it dropped; writes <batch>/wired.md.
"""
import glob, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
batch, age = sys.argv[1], sys.argv[2]
dry = "--dry" in sys.argv
batch_dir = batch if os.path.isabs(batch) else os.path.join(ROOT, "tools", "library", "audit", batch)
slots_path = os.path.join(ROOT, "tools", "guide", "slots", f"{age}.json")

library = {}
for f in glob.glob(os.path.join(ROOT, "tools", "library", "items", "*.json")):
    for i in json.load(open(f)):
        if not i.get("removed"):
            library[i["key"]] = i

rung_map = json.load(open(slots_path))
log = []
paths = sorted(glob.glob(os.path.join(batch_dir, "*", "slots.json")))
# A batch that holds several ages names its groups "<AGE>-<group>": take only this age's.
if any(os.path.basename(os.path.dirname(p)).startswith(("U6-", "U8-", "U10-", "U12-", "U14-", "U16-")) for p in paths):
    paths = [p for p in paths if os.path.basename(os.path.dirname(p)).startswith(age + "-")]
for path in paths:
    group = os.path.basename(os.path.dirname(path))
    for rung, want in json.load(open(path)).items():
        slot = next((s for s in rung_map["slots"] if rung in s["rungs"]), None)
        if slot is None:
            log.append(f"- {group} {rung}: NO SLOT"); continue
        keep = [k for k in want.get("technical") or [] if k in library]
        dropped = [k for k in want.get("technical") or [] if k not in library]
        if keep:
            slot["technical"]["libraryKeys"] = keep
        game = want.get("game")
        if game and game in library and slot.get("game") is not None:
            slot["game"]["libraryKey"] = game
        elif game:
            dropped.append(game)
        log.append(f"- {group} {rung}: technical {len(keep)}" + (f", game {game}" if game and game in library else "")
                   + (f"; DROPPED {dropped}" if dropped else "") + (f" — {want['note']}" if want.get("note") else ""))

print("\n".join(log))
if not dry:
    with open(slots_path, "w") as f:
        json.dump(rung_map, f, ensure_ascii=False, indent=2)
        f.write("\n")
    with open(os.path.join(batch_dir, f"wired-{age}.md"), "w") as f:
        f.write(f"# Wired into tools/guide/slots/{age}.json\n\n" + "\n".join(log) + "\n")
