#!/usr/bin/env python3
"""Drawn faces — turns DiceBear's Notionists definitions into the app's resource.

    python3 tools/faces/gen.py           # writes Hoopwise/Resources/DrawnFaces.json
    python3 tools/faces/gen.py --check   # converts, reports, writes nothing

Source: tools/faces/src/notionists.json and notionists-neutral.json (CC0 1.0,
"Notionists" by Zoish — see src/LICENSE.md). Regenerate, never hand-edit the
output.

What the app gets: per style, the canvas size, the LAYER order (bottom first)
and, per component, its variants in the source's order, each a list of shapes
already placed in CANVAS coordinates. Every path is rewritten with ABSOLUTE
M / L / C / Z only — arcs, quadratics, smooth curves, H / V and the one
ellipse are converted here — so the app's path builder is a few lines.

Shape = [paint, d]. paint: "f0" fill black, "f1" fill white, an "e" suffix =
even-odd fill; "s0:15" / "s1:15" = stroke black / white at that width.

Left out on purpose: masks and "mix-blend-mode:difference" groups. In
Notionists they only ever wrap `clothesGraphic` (the saturn / galaxy /
electric shirt icons), which children's faces never show. The script fails
loudly if either appears anywhere else.
"""
import json
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "tools/faces/src"
OUT = ROOT / "Hoopwise/Resources/DrawnFaces.json"
STYLES = {"notionists": "notionists.json", "neutral": "notionists-neutral.json"}
SKIPPED_COMPONENTS = {"clothesGraphic"}

TOKEN = re.compile(r"[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?")


def fmt(v):
    s = f"{v:.1f}"
    s = s.rstrip("0").rstrip(".") if "." in s else s
    return "0" if s in ("-0", "") else s


def arc_to_cubics(x1, y1, rx, ry, phi, large, sweep, x2, y2):
    """SVG endpoint arc → cubic Béziers (each ≤ 90°)."""
    if (x1, y1) == (x2, y2):
        return []
    rx, ry = abs(rx), abs(ry)
    if rx == 0 or ry == 0:
        return [(x1, y1, x2, y2, x2, y2)]
    phi = math.radians(phi % 360)
    cp, sp = math.cos(phi), math.sin(phi)
    dx, dy = (x1 - x2) / 2, (y1 - y2) / 2
    x1p, y1p = cp * dx + sp * dy, -sp * dx + cp * dy
    lam = (x1p ** 2) / (rx ** 2) + (y1p ** 2) / (ry ** 2)
    if lam > 1:
        s = math.sqrt(lam)
        rx, ry = rx * s, ry * s
    num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
    den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
    co = math.sqrt(max(0.0, num / den)) if den else 0.0
    if large == sweep:
        co = -co
    cxp, cyp = co * rx * y1p / ry, -co * ry * x1p / rx
    cx = cp * cxp - sp * cyp + (x1 + x2) / 2
    cy = sp * cxp + cp * cyp + (y1 + y2) / 2

    def angle(ux, uy, vx, vy):
        a = math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        return a

    t1 = angle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
    dt = angle((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
    if not sweep and dt > 0:
        dt -= 2 * math.pi
    elif sweep and dt < 0:
        dt += 2 * math.pi
    n = max(1, math.ceil(abs(dt) / (math.pi / 2) - 1e-9))
    step = dt / n
    k = 4 / 3 * math.tan(step / 4)
    out = []

    def pt(t):
        x, y = rx * math.cos(t), ry * math.sin(t)
        return cp * x - sp * y + cx, sp * x + cp * y + cy

    def dv(t):
        x, y = -rx * math.sin(t), ry * math.cos(t)
        return cp * x - sp * y, sp * x + cp * y

    t = t1
    for i in range(n):
        ta, tb = t, t + step
        pa, pb = pt(ta), pt(tb)
        da, db = dv(ta), dv(tb)
        c1 = (pa[0] + k * da[0], pa[1] + k * da[1])
        c2 = (pb[0] - k * db[0], pb[1] - k * db[1])
        end = (x2, y2) if i == n - 1 else pb
        out.append((c1[0], c1[1], c2[0], c2[1], end[0], end[1]))
        t = tb
    return out


def absolute(d, ox, oy):
    """Any SVG path → absolute M/L/C/Z ops, offset by (ox, oy)."""
    toks = TOKEN.findall(d)
    i, cmd = 0, None
    x = y = sx = sy = 0.0
    last_c = last_q = None  # reflection points for S / T
    ops = []

    def num():
        nonlocal i
        v = float(toks[i]); i += 1
        return v

    def is_num():
        return i < len(toks) and not toks[i].isalpha()

    while i < len(toks):
        if toks[i].isalpha():
            cmd = toks[i]; i += 1
        elif cmd is None:
            raise ValueError("path starts with a number")
        rel = cmd.islower()
        c = cmd.upper()
        if c == "Z":
            ops.append(("Z",)); x, y = sx, sy; last_c = last_q = None
            continue
        if c == "M":
            nx, ny = num(), num()
            if rel: nx, ny = x + nx, y + ny
            x, y, sx, sy = nx, ny, nx, ny
            ops.append(("M", x, y)); last_c = last_q = None
            cmd = "l" if rel else "L"  # extra pairs are line-tos
            continue
        if c == "L":
            nx, ny = num(), num()
            if rel: nx, ny = x + nx, y + ny
            x, y = nx, ny; ops.append(("L", x, y)); last_c = last_q = None
        elif c == "H":
            nx = num(); x = x + nx if rel else nx
            ops.append(("L", x, y)); last_c = last_q = None
        elif c == "V":
            ny = num(); y = y + ny if rel else ny
            ops.append(("L", x, y)); last_c = last_q = None
        elif c == "C":
            a = [num() for _ in range(6)]
            if rel: a = [a[0] + x, a[1] + y, a[2] + x, a[3] + y, a[4] + x, a[5] + y]
            ops.append(("C", *a)); last_c = (a[2], a[3]); last_q = None; x, y = a[4], a[5]
        elif c == "S":
            a = [num() for _ in range(4)]
            if rel: a = [a[0] + x, a[1] + y, a[2] + x, a[3] + y]
            c1 = (2 * x - last_c[0], 2 * y - last_c[1]) if last_c else (x, y)
            ops.append(("C", c1[0], c1[1], *a)); last_c = (a[0], a[1]); last_q = None; x, y = a[2], a[3]
        elif c in ("Q", "T"):
            if c == "Q":
                q = [num() for _ in range(4)]
                if rel: q = [q[0] + x, q[1] + y, q[2] + x, q[3] + y]
                qx, qy, ex, ey = q
            else:
                ex, ey = num(), num()
                if rel: ex, ey = x + ex, y + ey
                qx, qy = (2 * x - last_q[0], 2 * y - last_q[1]) if last_q else (x, y)
            c1 = (x + 2 / 3 * (qx - x), y + 2 / 3 * (qy - y))
            c2 = (ex + 2 / 3 * (qx - ex), ey + 2 / 3 * (qy - ey))
            ops.append(("C", c1[0], c1[1], c2[0], c2[1], ex, ey))
            last_q = (qx, qy); last_c = None; x, y = ex, ey
        elif c == "A":
            rx, ry, phi = num(), num(), num()
            large, sweep = int(num()), int(num())
            ex, ey = num(), num()
            if rel: ex, ey = x + ex, y + ey
            for seg in arc_to_cubics(x, y, rx, ry, phi, large, sweep, ex, ey):
                ops.append(("C", *seg))
            x, y = ex, ey; last_c = last_q = None
        else:
            raise ValueError(f"unknown command {cmd}")
        if not is_num() and i < len(toks) and not toks[i].isalpha():
            raise ValueError("dangling number")

    parts = []
    for op in ops:
        if op[0] == "Z":
            parts.append("Z")
        else:
            coords = []
            for j, v in enumerate(op[1:]):
                coords.append(fmt(v + (ox if j % 2 == 0 else oy)))
            parts.append(op[0] + " ".join(coords))
    return "".join(parts)


def ellipse_d(cx, cy, rx, ry):
    k = 0.5522847498
    return (f"M{cx + rx} {cy}"
            f"C{cx + rx} {cy + ry * k} {cx + rx * k} {cy + ry} {cx} {cy + ry}"
            f"C{cx - rx * k} {cy + ry} {cx - rx} {cy + ry * k} {cx - rx} {cy}"
            f"C{cx - rx} {cy - ry * k} {cx - rx * k} {cy - ry} {cx} {cy - ry}"
            f"C{cx + rx * k} {cy - ry} {cx + rx} {cy - ry * k} {cx + rx} {cy}Z")


def translate(attrs):
    t = attrs.get("transform")
    if not t:
        return 0.0, 0.0
    m = re.fullmatch(r"translate\(\s*([-\d.eE]+)[\s,]+([-\d.eE]+)\s*\)", t.strip())
    if not m:
        raise ValueError(f"unsupported transform {t!r}")
    return float(m.group(1)), float(m.group(2))


def colour(v):
    if v in ("black", "#000", "#000000"): return "0"
    if v in ("white", "#fff", "#ffffff", "#FFF", "#FFFFFF"): return "1"
    raise ValueError(f"unsupported colour {v!r}")


def shapes(elements, ox, oy, where, stats):
    out = []
    for e in elements:
        if e.get("type") == "component":
            if e["name"] in SKIPPED_COMPONENTS:
                stats["skipped"] += 1; continue
            raise ValueError(f"{where}: nested component {e['name']}")
        a = e.get("attributes", {})
        name = e["name"]
        if name == "mask":
            continue
        if name == "g":
            if a.get("mask") or "difference" in a.get("style", ""):
                inner = json.dumps(e)
                if '"clothesGraphic"' not in inner:
                    raise ValueError(f"{where}: mask/blend around something other than clothesGraphic")
                stats["skipped"] += 1
                continue
            dx, dy = translate(a)
            out += shapes(e.get("children", []), ox + dx, oy + dy, where, stats)
            continue
        if name == "path":
            d = absolute(a["d"], ox, oy)
        elif name == "ellipse":
            d = absolute(ellipse_d(float(a["cx"]), float(a["cy"]), float(a["rx"]), float(a["ry"])), ox, oy)
        else:
            raise ValueError(f"{where}: unsupported element {name}")
        if "fill" in a and a["fill"] != "none":
            paint = "f" + colour(a["fill"]) + ("e" if a.get("fill-rule") == "evenodd" else "")
            out.append([paint, d])
        if "stroke" in a:
            out.append([f"s{colour(a['stroke'])}:{fmt(float(a.get('stroke-width', 1)))}", d])
        stats["shapes"] += 1
    return out


def convert(path):
    d = json.loads(path.read_text())
    stats = {"shapes": 0, "skipped": 0}
    layers = []
    for el in d["canvas"]["elements"]:
        ox, oy = translate(el.get("attributes", {}))
        kids = el.get("children", [])
        if len(kids) != 1 or kids[0].get("type") != "component":
            raise ValueError("canvas layer is not one component")
        layers.append((kids[0]["name"], ox, oy))
    components = {}
    for name, ox, oy in layers:
        comp = d["components"][name]
        variants = list(comp["variants"].keys())
        components[name] = {
            "variants": variants,
            "probability": comp.get("probability"),
            "shapes": [shapes(comp["variants"][v]["elements"], ox, oy, f"{name}.{v}", stats) for v in variants],
        }
    return {
        "size": d["canvas"]["width"],
        "layers": [n for n, _, _ in layers],
        "components": components,
    }, stats


def main():
    check = "--check" in sys.argv
    out = {"source": "Notionists by Zoish, CC0 1.0 — tools/faces/src/LICENSE.md", "styles": {}}
    for key, file in STYLES.items():
        style, stats = convert(SRC / file)
        out["styles"][key] = style
        counts = ", ".join(f"{n} {len(c['variants'])}" for n, c in style["components"].items())
        print(f"{key}: {stats['shapes']} shapes ({stats['skipped']} shirt-icon groups left out) — {counts}")
    text = json.dumps(out, separators=(",", ":"), ensure_ascii=False)
    print(f"{len(text) / 1024:.0f} KB")
    if not check:
        OUT.write_text(text)
        print(f"wrote {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
