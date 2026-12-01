#!/usr/bin/env python3
"""Writes Hoopwise/Models/ActivityLibraryData.swift from tools/library/.

The library's source of truth since 30 Nov 2026 (Luther: "cleaned, extended
and illustrated"): tabs.json (the age tabs' guidance) and items/<type>.json
(one file per activity type). Run from the repo root:

    python3 tools/library/gen.py          # write the Swift file
    python3 tools/library/gen.py --check  # validate only, write nothing

Rules it enforces (it refuses to write when one breaks):
- every item has key, age, block, type, kind, name, howItRuns, source;
- keys are unique and are NEVER renamed: the drill id is a hash of the key,
  so a renamed key would orphan every session plan pointing at the drill.
  Clean a name by changing `name`, not `key`;
- a new item (no `seq`) gets one past the highest, so it sorts after the
  existing items of its age and block;
- `verification` is one of verified | corrected | unverifiable | unchecked;
- a `diagram` is a DrillDrawing (court + steps[].diagram); a drill that is not
  drawn says why in `notDrawn`;
- Chinese is unreviewed unless `zhReviewed` is true.
"""
import json, os, sys, glob, uuid

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.join(ROOT, "tools", "library")
OUT = os.path.join(ROOT, "Hoopwise", "Models", "ActivityLibraryData.swift")

AGES = ["U6", "U7", "U8", "U10", "U12", "U14", "U16"]
BLOCKS = ["routine", "smallGames", "compete", "game"]
TYPES = ["warmup", "ballMovement", "dribbling", "passing", "footwork", "layups", "shooting",
         "rebounding", "oneOnOne", "defence", "teamPlay", "post", "guards", "games", "rules"]
KINDS = ["activity", "game", "rule"]
CHECKS = ["verified", "corrected", "unverifiable", "unchecked"]
REQUIRED = ["key", "age", "block", "type", "kind", "name", "howItRuns", "source"]


def load():
    tabs = json.load(open(os.path.join(HERE, "tabs.json")))
    items = []
    for path in sorted(glob.glob(os.path.join(HERE, "items", "*.json"))):
        for item in json.load(open(path)):
            item["_file"] = os.path.basename(path)
            items.append(item)
    return tabs, items


GUIDE_AGES = ["U6", "U8", "U10", "U12", "U14", "U16"]
GUIDE_STATUS = ["draft", "piloted", "confirmed"]
_LADDER = json.load(open(os.path.join(ROOT, "tools", "guide", "ladder.json")))
GUIDE_AREAS = {a["id"] for a in _LADDER["areas"]}


def guide_fields(i, where):
    """The HoopWise Guide's fields (1 Dec 2026), all optional:
    rungs     ["passing.3", …]: the rungs this item serves (tools/guide/ladder.json);
    role      technical | game: what it is in a rung's slot;
    suits     ["U8", "U10"]: the Guide age groups it suits (the library's own
              `age` stays where it is filed; U7 is not a Guide age);
    status    draft | piloted | confirmed: proven in use (not `verification`,
              which is checked against the source);
    dose      {"sets": 3, "reps": 10, "unit": "passes"} | {"sets": 1, "seconds": 45}
              | {"text": "2 games to 8 makes"}: the default dose a phase can change."""
    errors = []
    for r in i.get("rungs") or []:
        area, _, stage = r.partition(".")
        if area not in GUIDE_AREAS or stage not in [str(n) for n in range(1, 9)]:
            errors.append(f"{where}: rung {r}")
    if i.get("rungs") and i.get("role") not in ("technical", "game"):
        errors.append(f"{where}: an item with rungs needs role technical|game")
    if i.get("role") is not None and i.get("role") not in ("technical", "game"):
        errors.append(f"{where}: role {i.get('role')}")
    for a in i.get("suits") or []:
        if a not in GUIDE_AGES: errors.append(f"{where}: suits {a}")
    if i.get("status") is not None and i["status"] not in GUIDE_STATUS:
        errors.append(f"{where}: status {i['status']}")
    d = i.get("dose")
    if d is not None:
        kinds = [k for k in ("seconds", "reps", "text") if d.get(k) is not None]
        if len(kinds) != 1:
            errors.append(f"{where}: dose needs exactly one of seconds, reps, text")
        if kinds and kinds[0] != "text" and not isinstance(d.get("sets", 1), int):
            errors.append(f"{where}: dose sets must be a whole number")
    return errors


def validate(items):
    errors = []
    keys = set()
    top = max([i.get("seq", -1) for i in items] + [-1])
    for i in items:
        where = f"{i.get('_file')}:{i.get('key', i.get('name'))}"
        for f in REQUIRED:
            if not i.get(f):
                errors.append(f"{where}: missing {f}")
        if i.get("key") in keys:
            errors.append(f"{where}: duplicate key")
        keys.add(i.get("key"))
        if i.get("age") not in AGES: errors.append(f"{where}: age {i.get('age')}")
        if i.get("block") not in BLOCKS: errors.append(f"{where}: block {i.get('block')}")
        if i.get("type") not in TYPES: errors.append(f"{where}: type {i.get('type')}")
        if i.get("kind") not in KINDS: errors.append(f"{where}: kind {i.get('kind')}")
        if i.get("_file") != i.get("type") + ".json":
            errors.append(f"{where}: lives in {i.get('_file')} but its type is {i.get('type')}")
        v = i.get("verification")
        if v is not None and v not in CHECKS: errors.append(f"{where}: verification {v}")
        for a, b in (("steps", "stepsZh"), ("points", "pointsZh"), ("variations", "variationsZh")):
            if i.get(a) and i.get(b) is not None and len(i[a]) != len(i[b]):
                errors.append(f"{where}: {a} has {len(i[a])} lines, {b} {len(i[b])}")
        d = i.get("diagram")
        if d is not None:
            if d.get("court") not in ("half", "full") or not d.get("steps"):
                errors.append(f"{where}: diagram needs court half|full and steps")
            elif i.get("notDrawn"):
                errors.append(f"{where}: both a diagram and notDrawn")
        s = i.get("series")
        if s is not None and (not s.get("name") or not isinstance(s.get("level"), int)):
            errors.append(f"{where}: series needs name and an integer level")
        errors += guide_fields(i, where)
        if "seq" not in i:
            top += 1
            i["seq"] = top
    # Series levels unique per series.
    seen = {}
    for i in items:
        s = i.get("series")
        if s:
            k = (s["name"], s["level"])
            if k in seen:
                errors.append(f"series {s['name']}: level {s['level']} twice ({seen[k]}, {i['key']})")
            seen[k] = i["key"]
    return errors


def point(p):
    """[x, y] or {x, y} -> {x, y} in metres."""
    if isinstance(p, (list, tuple)):
        return {"x": float(p[0]), "y": float(p[1])}
    return {"x": float(p["x"]), "y": float(p["y"])}


def normalize_diagram(d, key):
    """Authoring shorthand -> the DrillDrawing JSON the app decodes: points
    may be [x, y]; missing lists are empty; each step gets a stable id."""
    steps = []
    for n, st in enumerate(d["steps"]):
        g = st.get("diagram", {})
        diagram = {
            "offense": [{"number": int(p["number"]), "at": point(p["at"])} for p in g.get("offense", [])],
            "defense": [{"at": point(x["at"]), "isRead": bool(x.get("isRead", False))} for x in g.get("defense", [])],
            "actions": [],
            "notes": [{"text": t["text"], "at": point(t["at"])} for t in g.get("notes", [])],
        }
        balls = g.get("balls", [g["ball"]] if g.get("ball") is not None else [])
        diagram["balls"] = balls
        if balls: diagram["ball"] = balls[0]
        for a in g.get("actions", []):
            act = {"kind": a["kind"], "player": int(a["player"]), "path": [point(p) for p in a["path"]]}
            if a.get("receiver") is not None: act["receiver"] = int(a["receiver"])
            if a.get("shape"): act["shape"] = a["shape"]
            diagram["actions"].append(act)
        if g.get("cones"): diagram["cones"] = [point(p) for p in g["cones"]]
        if g.get("lanes"): diagram["lanes"] = True
        steps.append({
            "id": str(uuid.uuid5(uuid.NAMESPACE_URL, f"hoopwise.library|{key}|{n}")).upper(),
            "diagram": diagram,
            "caption": st.get("caption", ""),
            "text": st.get("text", ""),
        })
    return {"version": 1, "court": d["court"], "steps": steps}


def write(tabs, items):
    items = sorted(items, key=lambda i: (AGES.index(i["age"]), BLOCKS.index(i["block"]), i["seq"]))
    clean = []
    for i in items:
        c = {k: v for k, v in i.items() if not k.startswith("_") and k != "seq" and v is not None}
        if "diagram" in c:
            c["diagram"] = normalize_diagram(c["diagram"], c["key"])
        clean.append(c)
    doc = {"version": tabs["version"], "tabs": tabs["tabs"], "items": clean}
    body = json.dumps(doc, ensure_ascii=False, separators=(",", ":"))
    assert '"#####' not in body
    swift = (
        "// GENERATED by tools/library/gen.py from tools/library/ — do not hand-edit.\n"
        "// Luther's activity library (first built from his \"Activity Library: U6 to\n"
        "// U16\" Claude Doc, October 2026; cleaned, extended and illustrated from\n"
        "// November 2026). The drill ids are derived from each item's `key`, which\n"
        "// never changes; edit `name` to rename. Decoded once by\n"
        "// `ActivityLibrary.shared`.\n"
        "import Foundation\n\n"
        "extension ActivityLibrary {\n"
        "    static let embeddedJSON = #####\"\"\"\n" + body + "\n\"\"\"#####\n}\n"
    )
    open(OUT, "w").write(swift)
    # The same JSON beside the build, for the diagram renderer
    # (LibraryAuditTests reads it without a rebuild).
    side = os.path.join(ROOT, "build", "library-sources")
    os.makedirs(side, exist_ok=True)
    open(os.path.join(side, "library.json"), "w").write(body)
    return len(clean)


if __name__ == "__main__":
    tabs, items = load()
    errors = validate(items)
    if errors:
        print("\n".join(errors)); sys.exit(1)
    if "--check" in sys.argv:
        print(f"ok: {len(items)} items"); sys.exit(0)
    print(f"wrote {write(tabs, items)} items to {os.path.relpath(OUT, ROOT)}")
