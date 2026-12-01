#!/usr/bin/env python3
"""Writes Hoopwise/Models/Guide/GuideData.swift from tools/guide/.

The HoopWise Guide's source of truth (1 Dec 2026, Luther: "a program names
rungs, never drills"). Files:

    sources.json          every source the Guide may cite (and "hoopwise")
    ladder.json           eight skill areas x eight stages (USA Basketball)
    ages.json             age rules, the C/B/A level table, the phase template
    checks.json           phase checks, the team rating, the outside benchmark
    slots/<AGE>.json      the rung map: per rung, technical work and a game
    pathways/<AGE>-<T>.json  one season: four phases naming rungs

Run from the repo root:

    python3 tools/guide/gen.py            # validate, then write the Swift file
    python3 tools/guide/gen.py --check    # validate only
    python3 tools/guide/gen.py --report   # validate, then print slots filled / empty

It refuses to write when a rule breaks:
- a rung is "<area>.<stage>" with a known area and a stage 1-8; every area
  covers stages 1-8 exactly once;
- every source cited is in sources.json; nothing is cited from elsewhere;
- a slot's libraryKeys / libraryKey name real library items, and a library
  item tagged for a rung names a real rung;
- a game is either sourced or absent with a `gap` saying why (never made up);
- every rung a pathway uses has a slot for its age;
- a phase adds at most one new rung per skill area (an `again` entry repeats
  earlier ones and does not count);
- no target opens a tactic the age closes (screening before U14; zone);
- a track's entry and target match the age's level table.
"""
import json, os, sys, glob, re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.join(ROOT, "tools", "guide")
LIB = os.path.join(ROOT, "tools", "library", "items")
OUT = os.path.join(ROOT, "Hoopwise", "Models", "Guide", "GuideData.swift")

TRACKS = ["C", "B", "A"]
RUNG = re.compile(r"^([a-zA-Z]+)\.([1-8])$")


def j(*parts):
    return json.load(open(os.path.join(HERE, *parts)))


def load():
    g = {
        "sources": j("sources.json"),
        "ladder": j("ladder.json"),
        "ages": j("ages.json"),
        "checks": j("checks.json"),
        "slots": [json.load(open(p)) for p in sorted(glob.glob(os.path.join(HERE, "slots", "*.json")))],
        "pathways": [json.load(open(p)) for p in sorted(glob.glob(os.path.join(HERE, "pathways", "*.json")))],
    }
    lib = {}
    for p in glob.glob(os.path.join(LIB, "*.json")):
        for item in json.load(open(p)):
            lib[item["key"]] = item
    return g, lib


def validate(g, lib):
    errors, warnings = [], []
    source_ids = [s["id"] for s in g["sources"]]
    if len(set(source_ids)) != len(source_ids):
        errors.append("sources: duplicate id")
    sources = set(source_ids)

    areas = {}
    for a in g["ladder"]["areas"]:
        covered = sorted(s for e in a["entries"] for s in e["stages"])
        if covered != list(range(1, 9)):
            errors.append(f"ladder {a['id']}: stages {covered}, want 1-8 once each")
        areas[a["id"]] = a
    if len(areas) != 8:
        errors.append(f"ladder: {len(areas)} areas, want 8")

    def rung_ok(r, where):
        m = RUNG.match(r)
        if not m or m.group(1) not in areas:
            errors.append(f"{where}: bad rung {r}")
            return None
        return m.group(1), int(m.group(2))

    ages = {a["id"]: a for a in g["ages"]["groups"]}
    order = list(ages)
    tactics = g["ages"]["closedTactics"]
    for a in ages.values():
        for t in TRACKS:
            lo, hi = a["tracks"][t]
            if not (1 <= lo <= hi <= 8):
                errors.append(f"ages {a['id']} {t}: {lo}-{hi}")
        for c in a["closed"]:
            if c not in tactics:
                errors.append(f"ages {a['id']}: unknown closed tactic {c}")

    def closes(age, area, stage):
        a = ages[age]
        for c in a["closed"]:
            t = tactics[c]
            if t.get("area") == area and stage >= t.get("fromStage", 1):
                return t["title"]
        cu = areas[area].get("closedUntil")
        if cu and order.index(age) < order.index(cu):
            return areas[area]["title"]
        return None

    def cite(src, where):
        if src.get("source") not in sources:
            errors.append(f"{where}: source {src.get('source')} is not in sources.json")

    slot_index = {}
    for s in g["slots"]:
        age = s["age"]
        if age not in ages:
            errors.append(f"slots {age}: unknown age")
            continue
        for k, slot in enumerate(s["slots"]):
            where = f"slots/{age}[{k}] {'/'.join(slot['rungs'])}"
            for r in slot["rungs"]:
                rung_ok(r, where)
                if (age, r) in slot_index:
                    errors.append(f"{where}: {r} is in two slots")
                slot_index[(age, r)] = slot
            tech = slot.get("technical")
            if not tech or not tech.get("sources"):
                errors.append(f"{where}: technical work needs its sources")
            else:
                for src in tech["sources"]:
                    cite(src, where)
                for key in tech.get("libraryKeys", []):
                    if key not in lib:
                        errors.append(f"{where}: library key {key} does not exist")
            game = slot.get("game")
            if game is None:
                if not slot.get("gap"):
                    errors.append(f"{where}: no game and no gap saying why")
            else:
                cite(game, where)
                if game.get("source") != "hoopwise" and not game.get("page"):
                    errors.append(f"{where}: game {game.get('name')} has no page")
                if game.get("libraryKey") and game["libraryKey"] not in lib:
                    errors.append(f"{where}: library key {game['libraryKey']} does not exist")

    for p in g["pathways"]:
        age, track = p["age"], p["track"]
        where0 = f"pathways/{age}-{track}"
        if age not in ages or track not in TRACKS:
            errors.append(f"{where0}: unknown age or track")
            continue
        if [p["entry"], p["target"]] != ages[age]["tracks"][track]:
            errors.append(f"{where0}: entry/target {p['entry']}-{p['target']} differ from the level table {ages[age]['tracks'][track]}")
        if [ph["phase"] for ph in p["phases"]] != [1, 2, 3, 4]:
            errors.append(f"{where0}: phases must be 1-4 in order")
        for ph in p["phases"]:
            where = f"{where0} phase {ph['phase']}"
            used = []
            new_areas = []
            for t in ph["targets"]:
                parsed = [rung_ok(r, where) for r in t["rungs"]]
                used += t["rungs"]
                if not t.get("again"):
                    tareas = {x[0] for x in parsed if x}
                    for a in tareas:
                        if a in new_areas:
                            errors.append(f"{where}: two new rungs in {a}")
                        new_areas.append(a)
                for x in parsed:
                    if x:
                        c = closes(age, *x)
                        if c:
                            errors.append(f"{where}: {x[0]}.{x[1]} is closed at {age} ({c})")
                        if areas[x[0]]["individual"] and x[1] > p["target"]:
                            warnings.append(f"{where}: target {x[0]}.{x[1]} is above the season target {p['target']}")
                if t.get("part") not in (None, 1, 2):
                    errors.append(f"{where}: part must be 1 or 2")
            for r in ph["routine"]:
                for x in r["rungs"]:
                    rung_ok(x, where)
                used += r["rungs"]
            game = ph["game"]
            for r in game.get("teamRungs", []) + game.get("teachingPoints", []):
                rung_ok(r, where)
                used.append(r)
            for f in game["forms"]:
                rung_ok(f["rung"], where)
                used.append(f["rung"])
                slot = slot_index.get((age, f["rung"]))
                if slot and slot.get("game") is None:
                    warnings.append(f"{where}: Block 3 form {f['rung']} has no game ({slot.get('gap')})")
            if not ph.get("checks"):
                errors.append(f"{where}: no phase checks")
            for r in dict.fromkeys(used):
                if (age, r) not in slot_index:
                    errors.append(f"{where}: {r} has no slot at {age}")

    # Library items tagged for the Guide.
    for key, item in lib.items():
        for r in item.get("rungs", []) or []:
            rung_ok(r, f"library {key}")
        if item.get("role") not in (None, "technical", "game"):
            errors.append(f"library {key}: role {item.get('role')}")
        if item.get("status") not in (None, "draft", "piloted", "confirmed"):
            errors.append(f"library {key}: status {item.get('status')}")
        for a in item.get("suits", []) or []:
            if a not in ages:
                errors.append(f"library {key}: suits unknown age {a}")
    return errors, warnings, slot_index


def report(g, lib, slot_index):
    print("Slots (rung x age): technical items / game item")
    filled = empty = 0
    for s in g["slots"]:
        for slot in s["slots"]:
            tech = slot["technical"].get("libraryKeys", [])
            # Library items tagged for this rung count too.
            tagged = [k for k, i in lib.items()
                      if set(slot["rungs"]) & set(i.get("rungs") or [])
                      and (not i.get("suits") or s["age"] in i["suits"])]
            tech_n = len(set(tech) | {k for k in tagged if lib[k].get("role") == "technical"})
            game = slot.get("game")
            game_in = bool(game and (game.get("libraryKey") or any(lib[k].get("role") == "game" for k in tagged)))
            ok = tech_n > 0 and (game_in or game is None)
            filled += ok
            empty += not ok
            g_state = "GAP" if game is None else ("in library" if game_in else f"to write: {game['nameSource']} p.{game['page']}")
            print(f"  {s['age']} {'/'.join(slot['rungs']):34} technical {tech_n:2}  game {g_state}")
    print(f"{filled} filled, {empty} not yet")


def write(g):
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    # A slot not yet filled may leave libraryKeys out; the app reads it as none.
    for s in g["slots"]:
        for slot in s["slots"]:
            slot.setdefault("technical", {}).setdefault("libraryKeys", [])
    body = json.dumps(g, ensure_ascii=False, separators=(",", ":"))
    assert '"#####' not in body
    swift = (
        "// GENERATED by tools/guide/gen.py from tools/guide/ — do not hand-edit.\n"
        "// The HoopWise Guide: the skill ladder, the age rules and C/B/A tracks,\n"
        "// the rung map per age and the pathways (one season, four phases, naming\n"
        "// rungs, never drills). Decoded once by `Guide.shared`.\n"
        "import Foundation\n\n"
        "extension Guide {\n"
        "    nonisolated static let embeddedJSON = #####\"\"\"\n" + body + "\n\"\"\"#####\n}\n"
    )
    open(OUT, "w").write(swift)


if __name__ == "__main__":
    g, lib = load()
    errors, warnings, slot_index = validate(g, lib)
    for w in warnings:
        print("note:", w)
    if errors:
        print("\n".join(errors)); sys.exit(1)
    if "--report" in sys.argv:
        report(g, lib, slot_index)
    if "--check" in sys.argv or "--report" in sys.argv:
        print(f"ok: {len(g['slots'])} age(s) of slots, {len(g['pathways'])} pathways"); sys.exit(0)
    write(g)
    print(f"wrote {os.path.relpath(OUT, ROOT)}")
