"""Court Slate: the one 3D model behind the product page.

    blender -b -P build_slate.py -- glb   ../src/slate.glb
    blender -b -P build_slate.py -- gym   out.jpg  screen.png
    blender -b -P build_slate.py -- spine out.jpg  screen.png

Units: 1 Blender unit = 100 mm. The slate lies in the XY plane in landscape,
spine on the left (-X), screen facing +Z. Dimensions are the page's spec table;
change them here and in src/page.html together.
"""
import math
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

MM = 0.01
# Overall 322 x 222 mm; 6 mm at the sheet, 14 mm at the spine.
W, H = 322, 222
SPINE = 38
X0, X1 = -W / 2, W / 2
XS = X0 + SPINE                      # where spine meets sheet
ACTIVE = (270.4, 202.8)              # 13.3-inch panel, active area (Waveshare / Good Display)
PANEL = (285.8, 213.65)              # its glass outline
FRONT, SHEET_BACK, SPINE_BACK = 6.0, 0.0, -8.0
SCREEN_X1 = X1 - 9.6
SCREEN_X0 = SCREEN_X1 - ACTIVE[0]
SCREEN_CX = (SCREEN_X0 + SCREEN_X1) / 2

BLUE = (0.0130, 0.0423, 0.2542, 1)   # #1E3A8A, the app icon's field, linear
SHELL = (0.50, 0.52, 0.525, 1)
INK = (0.012, 0.013, 0.016, 1)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, rough=0.55, metal=0.0, bump=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = color
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if bump:
        nt = m.node_tree
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = 260
        n.inputs["Detail"].default_value = 3
        co = nt.nodes.new("ShaderNodeTexCoord")
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = bump
        bp.inputs["Distance"].default_value = 0.002
        nt.links.new(co.outputs["Object"], n.inputs["Vector"])
        nt.links.new(n.outputs["Fac"], bp.inputs["Height"])
        nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    return m


def outline(x0, y0, x1, y1, radii, seg=14):
    """Counter-clockwise rounded rectangle; radii = (bl, br, tr, tl) in mm."""
    bl, br, tr, tl = radii
    pts = []
    for cx, cy, r, a0 in ((x0 + bl, y0 + bl, bl, 180), (x1 - br, y0 + br, br, 270),
                          (x1 - tr, y1 - tr, tr, 0), (x0 + tl, y1 - tl, tl, 90)):
        if r <= 0.01:
            pts.append((cx, cy))
            continue
        for i in range(seg + 1):
            a = math.radians(a0 + 90 * i / seg)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def finish(obj, mat, bevel=0.0, segments=3):
    obj.data.materials.append(mat)
    if bevel:
        b = obj.modifiers.new("bevel", "BEVEL")
        b.width = bevel * MM
        b.segments = segments
        b.limit_method = "ANGLE"
        b.angle_limit = math.radians(50)
        b.harden_normals = True
    for p in obj.data.polygons:
        p.use_smooth = True
    if bevel:
        w = obj.modifiers.new("wn", "WEIGHTED_NORMAL")
        w.keep_sharp = True
    return obj


def link(name, mesh, parent=None):
    o = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(o)
    if parent:
        o.parent = parent
    return o


def slab(name, pts, z0, z1, mat, bevel=0.0, parent=None, hole=None, segments=3):
    """Extrude an outline from z0 to z1 (mm), optionally with a window."""
    bm = bmesh.new()
    low = [bm.verts.new((x * MM, y * MM, z0 * MM)) for x, y in pts]
    high = [bm.verts.new((x * MM, y * MM, z1 * MM)) for x, y in pts]
    n = len(pts)
    for i in range(n):
        bm.faces.new((low[i], low[(i + 1) % n], high[(i + 1) % n], high[i]))
    if not hole:
        bm.faces.new(high)
        bm.faces.new(list(reversed(low)))
    else:
        hl = [bm.verts.new((x * MM, y * MM, z0 * MM)) for x, y in hole]
        hh = [bm.verts.new((x * MM, y * MM, z1 * MM)) for x, y in hole]
        m = len(hole)
        for i in range(m):
            bm.faces.new((hl[(i + 1) % m], hl[i], hh[i], hh[(i + 1) % m]))
        for ring, inner in ((high, hh), (low, hl)):
            edges = []
            for loop in (ring, inner):
                k = len(loop)
                for i in range(k):
                    e = bm.edges.get((loop[i], loop[(i + 1) % k])) or bm.edges.new((loop[i], loop[(i + 1) % k]))
                    edges.append(e)
            bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=True, edges=edges)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return finish(link(name, me, parent), mat, bevel, segments)


def plane(name, x0, y0, x1, y1, z, mat, parent=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([(x0 * MM, y0 * MM, z * MM), (x1 * MM, y0 * MM, z * MM),
                    (x1 * MM, y1 * MM, z * MM), (x0 * MM, y1 * MM, z * MM)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new(name="UVMap")
    for i, c in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        uv.data[i].uv = c
    o = link(name, me, parent)
    me.materials.append(mat)
    return o


def group(name):
    return link(name, None)


def lathe(name, profile, mat, parent=None, steps=40):
    """Revolve (radius, y) points in mm about the Y axis."""
    verts, faces = [], []
    for r, y in profile:
        for i in range(steps):
            a = 2 * math.pi * i / steps
            verts.append((r * math.cos(a) * MM, y * MM, r * math.sin(a) * MM))
    for j in range(len(profile) - 1):
        for i in range(steps):
            a, b = j * steps + i, j * steps + (i + 1) % steps
            faces.append((a, a + steps, b + steps, b))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    o = link(name, me, parent)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    return o


def circle(cx, cy, r, n=28):
    return [(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def logo(parent, cx, cy, size, z, mat):
    """The app icon's mark (HoopwiseIcon.png, 1024 px), raised on the back of
    the spine. Seen from behind, so X is mirrored."""
    s = size / 716.0

    def px(x, y):
        return cx - (x - 512) * s, cy + (512 - y) * s

    def box(n, a, b, c, d, r=10):
        (x0, y0), (x1, y1) = px(c, d), px(a, b)
        slab(n, outline(min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1), (r * s,) * 4, 4), z - 0.25, z + 0.3, mat, 0, parent)
    box("logo1", 321, 273, 437, 870)
    box("logo2", 570, 154, 688, 744)
    box("logo3", 158, 453, 866, 571)
    for i, ox in enumerate((501, 629)):
        x, y = px(ox, 810)
        slab(f"logo_o{i}", circle(x, y, 59 * s), z - 0.25, z + 0.3, mat, 0, parent)
    box("logo_p1", 698, 751, 795, 829, 26)
    box("logo_p2", 698, 790, 757, 870, 22)


def grid_image():
    """The pen digitizer's coil pattern, drawn as a texture so the GLB keeps it."""
    w, h = 512, 384
    img = bpy.data.images.new("coils", w, h)
    px = [0.0] * (w * h * 4)
    for y in range(h):
        for x in range(w):
            on = (x % 32) < 3 or (y % 32) < 3
            c = (0.72, 0.43, 0.20) if on else (0.16, 0.12, 0.07)
            i = (y * w + x) * 4
            px[i:i + 4] = [*c, 1]
    img.pixels = px
    img.pack()
    return img


def build(screen=None):
    blue = material("SpineBlue", BLUE, 0.48, bump=0.35)
    shell = material("Shell", SHELL, 0.6, bump=0.3)
    ink = material("Ink", INK, 0.5)
    white = material("Mark", (0.82, 0.83, 0.82, 1), 0.5)
    strap_m = material("Strap", (0.018, 0.022, 0.040, 1), 0.92)
    pcb = material("Board", (0.01, 0.10, 0.075, 1), 0.45)
    chip = material("Chip", (0.02, 0.02, 0.022, 1), 0.35)
    metal = material("Metal", (0.62, 0.63, 0.65, 1), 0.3, 1.0)
    cell = material("Cell", (0.50, 0.52, 0.55, 1), 0.34, 0.6)
    glass = material("PanelEdge", (0.50, 0.52, 0.50, 1), 0.4)
    tape = material("Tape", (0.60, 0.28, 0.03, 1), 0.5)

    hy = H / 2
    sx0, sx1, sy = SCREEN_X0, SCREEN_X1, ACTIVE[1] / 2

    # Front frame: the bezel, flush with the spine's face.
    front = group("Front")
    slab("FrontFrame", outline(XS + 0.25, -hy, X1, hy, (0.6, 11, 11, 0.6)), 4.9, FRONT, shell, 0.5, front,
         hole=outline(sx0 - 0.3, -sy - 0.3, sx1 + 0.3, sy + 0.3, (1.2,) * 4, 4))

    # Panel with the live screen on it.
    panel = group("Panel")
    px0 = sx1 + 4 - PANEL[0]
    slab("PanelGlass", outline(px0, -PANEL[1] / 2, px0 + PANEL[0], PANEL[1] / 2, (1,) * 4, 3), 4.0, 5.3, glass, 0.15, panel)
    screen_m = material("Screen", (0.80, 0.81, 0.78, 1), 0.85)
    if screen:
        nt = screen_m.node_tree
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(screen)
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1
        # Blender 5's Mix node has one socket set per data type; take the colour ones.
        a = [s for s in mix.inputs if s.type == "RGBA"]
        a[1].default_value = (0.80, 0.81, 0.78, 1)
        nt.links.new(t.outputs["Color"], a[0])
        out = [s for s in mix.outputs if s.type == "RGBA"][0]
        nt.links.new(out, nt.nodes["Principled BSDF"].inputs["Base Color"])
    plane("Screen", sx0, -sy, sx1, sy, 5.5, screen_m, panel)

    # Pen digitizer behind the panel.
    dig = group("Digitizer")
    coil = material("Coils", (0.5, 0.3, 0.15, 1), 0.45, 0.2)
    nt = coil.node_tree
    if not any(n.type == "TEX_IMAGE" for n in nt.nodes):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = grid_image()
        nt.links.new(t.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    slab("DigitizerBoard", outline(sx0 - 4, -sy - 3, sx1 + 3, sy + 3, (2,) * 4, 3), 3.0, 3.6, tape, 0.1, dig)
    plane("DigitizerCoils", sx0 - 3, -sy - 2, sx1 + 2, sy + 2, 3.65, coil, dig)

    # Back shell: a tray, 1.6 mm floor.
    back = group("Back")
    o = outline(XS + 0.25, -hy, X1, hy, (0.6, 11, 11, 0.6))
    i = outline(XS + 2, -hy + 1.8, X1 - 1.8, hy - 1.8, (1, 9.2, 9.2, 1))
    slab("BackFloor", o, SHEET_BACK, 1.6, shell, 1.0, back)
    slab("BackWall", o, 1.6, 4.85, shell, 0, back, hole=i)
    # Strap: webbing across the back, bowed out for a hand.
    sw, n = 46, 36
    cx, y0, y1 = -18, -88, 88
    verts, faces = [], []
    for k in range(n + 1):
        u = k / n
        y = y0 + (y1 - y0) * u
        z = -0.6 - 20 * math.sin(math.pi * u) ** 0.75
        for dx, dz in ((-sw / 2, 0), (sw / 2, 0), (sw / 2, -1.6), (-sw / 2, -1.6)):
            verts.append(((cx + dx) * MM, y * MM, (z + dz) * MM))
    for k in range(n):
        for e in range(4):
            a, b = k * 4 + e, k * 4 + (e + 1) % 4
            faces.append((a, b, b + 4, a + 4))
    me = bpy.data.meshes.new("Strap")
    me.from_pydata(verts, [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    finish(link("Strap", me, back), strap_m, 0.4, 2)
    for s in (-1, 1):
        y = s * 90
        slab(f"Anchor{s}", outline(cx - sw / 2 - 5, y - 7, cx + sw / 2 + 5, y + 7, (5,) * 4, 8), -2.6, 0.2, blue, 0.7, back)

    # Spine: body behind, cap in front, so it opens for the battery.
    body = group("SpineBody")
    so = outline(X0, -hy, XS, hy, (15, 1.2, 1.2, 15))
    si = outline(X0 + 1.9, -hy + 1.9, XS - 1.9, hy - 1.9, (13, 1, 1, 13))
    slab("SpineFloor", so, SPINE_BACK, SPINE_BACK + 2.2, blue, 2.1, body, segments=5)
    slab("SpineWall", so, SPINE_BACK + 2.1, 3.0, blue, 0, body, hole=si)
    logo(body, (X0 + XS) / 2, 0, 24, SPINE_BACK, white)
    # USB-C and the power key on the bottom edge.
    usb = slab("USB", outline(-4.5, -1.6, 4.5, 1.6, (1.6,) * 4, 8), 0, 0.5, ink, 0, body)
    usb.matrix_local = Matrix.Translation(((X0 + XS) / 2 * MM, (-hy + 0.05) * MM, -2.5 * MM)) @ Matrix.Rotation(math.radians(90), 4, "X")
    pwr = slab("Power", outline(-7, -1.4, 7, 1.4, (1.4,) * 4, 8), 0, 0.9, blue, 0.3, body)
    pwr.matrix_local = Matrix.Translation(((X0 + XS) / 2 * MM, (hy - 0.05) * MM, -2.5 * MM)) @ Matrix.Rotation(math.radians(-90), 4, "X")

    cap = group("SpineCap")
    slab("SpineCapPlate", so, 3.05, FRONT, blue, 1.2, cap, segments=4)
    bx = (X0 + XS) / 2
    for name, y0_, y1_, tip in (("BtnNext", 4, 44, 1), ("BtnBack", -36, -4, -1)):
        g = group(name)
        g.parent = cap
        slab(name + "Key", outline(bx - 7, y0_, bx + 7, y1_, (7,) * 4, 12), FRONT - 0.4, FRONT + 1.1, blue, 0.55, g, segments=4)
        c = (y0_ + y1_) / 2
        slab(name + "Arrow", [(bx - 2.2 * tip, c - 3.2), (bx + 3 * tip, c), (bx - 2.2 * tip, c + 3.2)][::tip],
             FRONT + 1.0, FRONT + 1.2, white, 0, g)

    # Inside the spine: computer and display driver at the top, cells below.
    board = group("Electronics")
    slab("Pi", outline(bx - 15, 38, bx + 15, 103, (3,) * 4, 5), -0.6, 0.8, pcb, 0, board)
    slab("Soc", outline(bx - 7.5, 62, bx + 7.5, 77, (0.5,) * 4, 2), 0.8, 2.1, chip, 0.15, board)
    slab("Radio", outline(bx - 6, 84, bx + 6, 96, (0.5,) * 4, 2), 0.8, 2.3, metal, 0.2, board)
    for k, y in enumerate((44, 52)):
        slab(f"Port{k}", outline(bx + 9, y - 3, bx + 15.6, y + 3, (0.5,) * 4, 2), 0.8, 2.6, metal, 0.2, board)
    slab("Driver", outline(bx - 15, 38, bx + 15, 103, (3,) * 4, 5), -4.6, -3.2, pcb, 0, board)
    slab("DriverChip", outline(bx - 6, 58, bx + 6, 70, (0.5,) * 4, 2), -3.2, -2.0, chip, 0.15, board)

    batt = group("Battery")
    for k, z in enumerate((-5.4, -0.9)):
        slab(f"Cell{k}", outline(bx - 15, -102, bx + 15, 30, (1.6,) * 4, 4), z, z + 4.2, cell, 0.8, batt)
        slab(f"CellTape{k}", outline(bx - 15.1, 24, bx + 15.1, 30.1, (1.6,) * 4, 4), z + 0.1, z + 4.3, tape, 0.5, batt)

    # Pen, clipped to the spine's outer edge by magnets. Nib at local origin,
    # body along +Y, so the page can move it by its tip.
    pen = group("Pen")
    lathe("PenBody", [(0, 14), (3.1, 14), (4.5, 26), (4.5, 138), (4.3, 138.6)], white, pen)
    lathe("PenTail", [(4.3, 138.6), (4.5, 139.2), (4.5, 149), (3.9, 150.4), (0, 150.6)], blue, pen)
    lathe("PenNib", [(0, 0), (0.55, 0.25), (0.8, 2), (1.5, 9), (3.1, 14)], ink, pen)
    pen.location = ((X0 - 4.7) * MM, -75 * MM, -1.0 * MM)
    return {o.name: o for o in bpy.context.scene.objects}


def export_glb(path):
    build()
    for m in bpy.data.materials:             # procedural bump does not travel
        nt = m.node_tree
        for l in list(nt.nodes["Principled BSDF"].inputs["Normal"].links):
            nt.links.remove(l)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=False, export_apply=True)


# ---------------------------------------------------------------- stills

def area(loc, target, size, power, color=(1, 1, 1), shape=None):
    d = bpy.data.lights.new("area", "AREA")
    d.energy, d.color = power, color
    d.size = size[0]
    d.shape = "RECTANGLE"
    d.size_y = size[1]
    o = bpy.data.objects.new("area", d)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    return o


def camera(loc, target, lens, fstop, focus, roll=0.0):
    d = bpy.data.cameras.new("cam")
    d.lens = lens
    d.dof.use_dof = True
    d.dof.aperture_fstop = fstop
    d.dof.focus_distance = (Vector(focus) - Vector(loc)).length
    o = bpy.data.objects.new("cam", d)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    o.rotation_euler.rotate_axis("Z", math.radians(roll))
    bpy.context.scene.camera = o


def place(objs, matrix, skip=()):
    bpy.context.view_layer.update()      # matrix_world is stale until then
    for o in objs.values():
        if o.parent is None and o.name not in skip:
            o.matrix_world = matrix @ o.matrix_world


def hardwood():
    """Maple strips, 57 mm wide, running along Y, with a satin court finish."""
    m = bpy.data.materials.new("Hardwood")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    co = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (0, 0, math.radians(90))
    br = nt.nodes.new("ShaderNodeTexBrick")
    br.offset = 0.37
    br.inputs["Scale"].default_value = 1
    br.inputs["Brick Width"].default_value = 9
    br.inputs["Row Height"].default_value = 0.57
    br.inputs["Mortar Size"].default_value = 0.004
    br.inputs["Color1"].default_value = (0.52, 0.31, 0.145, 1)
    br.inputs["Color2"].default_value = (0.64, 0.41, 0.21, 1)
    br.inputs["Mortar"].default_value = (0.16, 0.08, 0.035, 1)
    gr = nt.nodes.new("ShaderNodeTexNoise")
    gm = nt.nodes.new("ShaderNodeMapping")
    gm.inputs["Scale"].default_value = (9, 0.55, 1)
    gr.inputs["Scale"].default_value = 2.6
    gr.inputs["Detail"].default_value = 9
    gr.inputs["Distortion"].default_value = 0.9
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (0.74, 0.70, 0.66, 1)
    ramp.color_ramp.elements[0].position = 0.34
    ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
    ramp.color_ramp.elements[1].position = 0.62
    mx = nt.nodes.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    mx.blend_type = "MULTIPLY"
    mx.inputs[0].default_value = 1
    c_in = [s for s in mx.inputs if s.type == "RGBA"]
    c_out = [s for s in mx.outputs if s.type == "RGBA"][0]
    L = nt.links.new
    L(co.outputs["Object"], mp.inputs["Vector"])
    L(mp.outputs["Vector"], br.inputs["Vector"])
    L(co.outputs["Object"], gm.inputs["Vector"])
    L(gm.outputs["Vector"], gr.inputs["Vector"])
    L(gr.outputs["Fac"], ramp.inputs["Fac"])
    L(br.outputs["Color"], c_in[0])
    L(ramp.outputs["Color"], c_in[1])
    L(c_out, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.24
    b.inputs["Coat Weight"].default_value = 0.5
    b.inputs["Coat Roughness"].default_value = 0.12
    return m


def basketball(loc, rot):
    """Size 5 ball (youth), 110 mm radius, seams cut as dark inlaid tubes."""
    r = 1.1
    bpy.ops.mesh.primitive_uv_sphere_add(segments=128, ring_count=64, radius=r, location=(0, 0, 0))
    ball = bpy.context.object
    bpy.ops.object.shade_smooth()
    m = bpy.data.materials.new("Ball")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.46, 0.135, 0.03, 1)
    b.inputs["Roughness"].default_value = 0.62
    v = nt.nodes.new("ShaderNodeTexVoronoi")
    v.inputs["Scale"].default_value = 30
    co = nt.nodes.new("ShaderNodeTexCoord")
    bp = nt.nodes.new("ShaderNodeBump")
    bp.invert = True
    bp.inputs["Strength"].default_value = 0.55
    bp.inputs["Distance"].default_value = 0.012
    nt.links.new(co.outputs["Object"], v.inputs["Vector"])
    nt.links.new(v.outputs["Distance"], bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    ball.data.materials.append(m)
    seam_m = material("Seam", (0.012, 0.011, 0.010, 1), 0.7)

    def seam(points):
        c = bpy.data.curves.new("seam", "CURVE")
        c.dimensions = "3D"
        c.bevel_depth = 0.021
        c.bevel_resolution = 3
        s = c.splines.new("POLY")
        s.points.add(len(points) - 1)
        for p, q in zip(s.points, points):
            p.co = (*(Vector(q).normalized() * (r - 0.006)), 1)
        s.use_cyclic_u = True
        o = bpy.data.objects.new("seam", c)
        bpy.context.scene.collection.objects.link(o)
        o.data.materials.append(seam_m)
        o.parent = ball
    N = 160
    ang = [2 * math.pi * k / N for k in range(N)]
    seam([(math.cos(a), math.sin(a), 0) for a in ang])
    seam([(0, math.cos(a), math.sin(a)) for a in ang])
    for s in (-1, 1):
        seam([(s * (0.62 + 0.16 * math.cos(2 * a)), 0.80 * math.cos(a), 0.80 * math.sin(a)) for a in ang])
    ball.rotation_euler = rot
    ball.location = loc
    return ball


def settings(w, h, samples, out):
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.cycles.use_adaptive_sampling = True
    s.cycles.adaptive_threshold = 0.02
    s.cycles.max_bounces = 6
    s.render.resolution_x, s.render.resolution_y = w, h
    s.render.image_settings.file_format = "JPEG"
    s.render.image_settings.quality = 90
    s.render.filepath = out
    s.view_settings.view_transform = "AgX"
    s.view_settings.look = "AgX - Medium High Contrast"


def world(color, strength):
    w = bpy.data.worlds.new("w")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (*color, 1)
    bg.inputs[1].default_value = strength


def gym(out, screen, w, h, samples):
    objs = build(screen)
    world((0.55, 0.62, 0.72), 0.28)
    # Landscape, long edge on the floor, leaning back on the ball.
    lean = math.radians(66)
    m = Matrix.Translation((0, 0, 0)) @ Matrix.Rotation(math.radians(-9), 4, "Z") @ Matrix.Rotation(lean, 4, "X") \
        @ Matrix.Translation((0, H / 2 * MM, 0.0))
    place(objs, m)
    wood = hardwood()
    me = bpy.data.meshes.new("floor")
    me.from_pydata([(-60, -14, 0), (60, -14, 0), (60, 90, 0), (-60, 90, 0)], [], [(0, 1, 2, 3)])
    fl = link("floor", me)
    me.materials.append(wood)
    paint = material("Paint", (0.78, 0.79, 0.78, 1), 0.3)
    key = material("Key", BLUE, 0.3)

    def strip(x0, y0, x1, y1, mat, z=0.004):
        mm = bpy.data.meshes.new("line")
        mm.from_pydata([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], [], [(0, 1, 2, 3)])
        link("line", mm)
        mm.materials.append(mat)
    strip(-60, 5.2, 60, 5.7, paint)                 # sideline just behind
    strip(8, 30, 57, 79, key, 0.003)                # painted lane in the distance
    strip(7.5, 29.5, 57.5, 30, paint, 0.005)
    strip(7.5, 29.5, 8, 90, paint, 0.005)
    # Far wall with padding, and a hoop well out of focus.
    wall = material("Wall", (0.72, 0.74, 0.74, 1), 0.9)
    pad = material("Pad", BLUE, 0.6)
    for mat, z0, z1, y in ((wall, 0, 60, 88), (pad, 0.6, 11, 87)):
        mm = bpy.data.meshes.new("wall")
        mm.from_pydata([(-90, y, z0), (90, y, z0), (90, y, z1), (-90, y, z1)], [], [(0, 1, 2, 3)])
        link("wall", mm)
        mm.materials.append(mat)
    basketball((1.28, 1.62, 1.1), (0.5, 0.35, 0.9))
    basketball((-9.5, 24, 1.1), (1.2, 0.1, 0.3))
    for x in (-18, 0, 18):
        area((x, 6, 34), (x * 0.4, 8, 0), (9, 3), 5200, (1, 0.97, 0.92))
        area((x, 46, 42), (x, 50, 0), (14, 4), 9000, (1, 0.97, 0.92))
    area((-9, -9, 8), (0, 0, 1), (7, 5), 900, (0.94, 0.97, 1))
    camera((-2.1, -8.0, 2.15), (0.42, 0.3, 1.16), 46, 1.5, (-0.1, -0.05, 1.1))
    settings(w, h, samples, out)
    bpy.ops.render.render(write_still=True)


def spine(out, screen, w, h, samples):
    """Close on the spine: keys, pen, the 6 mm sheet against the 14 mm grip."""
    objs = build(screen)
    world((0.9, 0.93, 1.0), 0.45)
    floor = material("Table", (0.60, 0.62, 0.61, 1), 0.7)
    me = bpy.data.meshes.new("t")
    me.from_pydata([(-30, -30, -0.081), (30, -30, -0.081), (30, 30, -0.081), (-30, 30, -0.081)], [], [(0, 1, 2, 3)])
    link("t", me)
    me.materials.append(floor)
    objs["Strap"].hide_render = True              # folds flat under the slate on a table
    for n in ("Anchor-1", "Anchor1"):
        objs[n].hide_render = True
    area((-5, 3.5, 5), (-1, 0, 0), (4, 2.2), 400, (1, 0.98, 0.95))
    area((5, -4, 4), (0, 0, 0), (5, 3), 90, (0.85, 0.92, 1))
    camera((-3.55, -2.75, 1.55), (-1.18, -0.02, -0.02), 62, 5.6, (-1.42, -0.2, 0.06))
    settings(w, h, samples, out)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    reset()
    if args[0] == "glb":
        export_glb(args[1])
    else:
        size = [int(v) for v in args[3].split("x")] if len(args) > 3 else [2000, 1125]
        n = int(args[4]) if len(args) > 4 else 160
        {"gym": gym, "spine": spine}[args[0]](args[1], args[2], *size, n)
