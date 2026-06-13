"""Duelverse building pipeline (source of truth for assets/models/buildings/*.glb).

Five enterable, premium architectural props — modelled, NOT placed on any map.
A coding agent later drops the finished GLB onto a map; this script owns the
geometry. Per the premium 3D art direction + interior design kit specs AND the
user's quality bar (memory: buildings-quality-feedback):

  * REAL PBR TEXTURES, not flat colors. Every big surface gets a UV-mapped
    color + roughness + normal set from assets/textures/, embedded in the GLB
    (world-scale cube-projected UVs so texel density is consistent).
  * Real wall shells with real openings (segmented piers/sills/headers).
  * Everything visible is bevelled + weighted normals (no raw 90 degree edges).
  * Correct scale + program per building identity (big multi-wing hospital,
    luxury gated villa with a pool, coherent yacht, etc.).
  * Furnished, lit, walk-in interiors: distinct floors, ceiling lights, MANY
    rooms / >=2 entries.

Buildings:
  hospital      large multi-wing hospital (3 floors, many rooms + entrances)
  skyscraper    glass office tower (6 floors, rich enterable lobby + office)
  yacht         beached luxury motor yacht (lofted hull, coherent decks)
  gas_station   fuel canopy + mini-mart (pumps, stocked store, forecourt props)
  villa         luxury gated villa compound (pool, backyard, many rooms)

Run:  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/building_models.py
      DV_ONLY=hospital,yacht ... to (re)build a subset while iterating.

Conventions (the map placer relies on them):
  * Blender Z-up; glTF export converts to Godot Y-up. Origin at GROUND CENTRE.
  * Main entrance faces -Y in Blender == -Z (forward) in Godot.
  * Player ~1.8m: doors >=2.2m, ceilings >=2.6m. Units are metres at real scale.
"""
import math
import os

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
BUILD_DIR = os.path.join(ROOT, "assets", "models", "buildings")
TEX_DIR = os.path.join(ROOT, "assets", "textures")

_parts: list = []
_img_cache: dict = {}


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _parts.clear()
    _img_cache.clear()   # factory reset wipes image datablocks; drop stale refs


# --- textures + materials ---------------------------------------------------

def _img(fname, non_color=False):
    key = (fname, non_color)
    if key in _img_cache:
        return _img_cache[key]
    img = bpy.data.images.load(os.path.join(TEX_DIR, fname), check_existing=True)
    if max(img.size) > 1024:        # downscale: keeps embedded GLB textures light
        img.scale(1024, 1024)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    _img_cache[key] = img
    return img


def pbr(name, base, tile=2.5, rough=None, metal=0.0, normal=0.7, rough_fac=1.0):
    """Textured material: <base>_color/_roughness/_normalgl from assets/textures.
    `tile` = metres per texture repeat (UVs are baked at world scale). `rough`
    overrides with a constant if that map is missing."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m["tile"] = tile
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Metallic"].default_value = metal
    # base color
    col = nt.nodes.new("ShaderNodeTexImage")
    col.image = _img(base + "_color.jpg")
    nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
    # roughness
    rpath = os.path.join(TEX_DIR, base + "_roughness.jpg")
    if rough is not None:
        bsdf.inputs["Roughness"].default_value = rough
    elif os.path.exists(rpath):
        r = nt.nodes.new("ShaderNodeTexImage")
        r.image = _img(base + "_roughness.jpg", non_color=True)
        if rough_fac != 1.0:
            mul = nt.nodes.new("ShaderNodeMath")
            mul.operation = "MULTIPLY"
            mul.inputs[1].default_value = rough_fac
            nt.links.new(r.outputs["Color"], mul.inputs[0])
            nt.links.new(mul.outputs[0], bsdf.inputs["Roughness"])
        else:
            nt.links.new(r.outputs["Color"], bsdf.inputs["Roughness"])
    # normal
    npath = os.path.join(TEX_DIR, base + "_normalgl.jpg")
    if os.path.exists(npath):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = _img(base + "_normalgl.jpg", non_color=True)
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = normal
        nt.links.new(n.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def mat(name, color, rough=0.85, metal=0.0, emission=None, e_str=2.0, alpha=1.0):
    """Flat color material (signage, accents, glass)."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m["tile"] = 1.0
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, alpha)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = e_str
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
    return m


def glass(name="Glass", tint=(0.52, 0.62, 0.66), alpha=0.26, rough=0.04):
    return mat(name, tint, rough=rough, metal=0.0, alpha=alpha)


# --- mesh helpers (with world-scale cube-projected UVs) ---------------------

def _finish(obj, material, name, smooth):
    obj.name = name
    obj.data.materials.append(material)
    for p in obj.data.polygons:
        p.use_smooth = smooth
    _parts.append(obj)
    return obj


def _bevel(obj, width=0.02, segments=1, angle=40.0):
    b = obj.modifiers.new("Bevel", "BEVEL")
    b.width = width
    b.segments = segments
    b.limit_method = "ANGLE"
    b.angle_limit = math.radians(angle)
    b.use_clamp_overlap = True
    wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.keep_sharp = True


def _link(mesh, name, loc, rot):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = loc
    obj.rotation_euler = rot
    return obj


def _cube_uv(bm, tile):
    """World-scale cube projection from local coords so tiling is consistent."""
    bm.normal_update()
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for loop in f.loops:
            co = loop.vert.co
            if ax == 0:
                u, v = co.y, co.z
            elif ax == 1:
                u, v = co.x, co.z
            else:
                u, v = co.x, co.y
            loop[uv].uv = (u / tile, v / tile)


def box(name, sx, sy, sz, loc, m, rot=(0, 0, 0), bevel=0.02, smooth=False):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    _cube_uv(bm, float(m.get("tile", 2.0)))
    bm.to_mesh(mesh)
    bm.free()
    obj = _link(mesh, name, loc, rot)
    _finish(obj, m, name, smooth)
    if bevel > 0:
        _bevel(obj, bevel)
    return obj


def cyl(name, r, depth, loc, m, rot=(0, 0, 0), verts=20, r2=None, bevel=0.0, smooth=True):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts,
                          radius1=r, radius2=r if r2 is None else r2, depth=depth)
    tile = float(m.get("tile", 2.0))
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[uv].uv = (math.atan2(co.y, co.x) * r / tile, co.z / tile)
    bm.to_mesh(mesh)
    bm.free()
    obj = _link(mesh, name, loc, rot)
    _finish(obj, m, name, smooth)
    if bevel > 0:
        _bevel(obj, bevel, angle=30)
    return obj


def place(loc, yaw, lx, ly, lz):
    c, s = math.cos(yaw), math.sin(yaw)
    return (loc[0] + lx * c - ly * s, loc[1] + lx * s + ly * c, loc[2] + lz)


# --- architectural composites ----------------------------------------------

def wall(prefix, length, height, thick, loc, yaw, wmat, openings=None,
         gmat=None, fmat=None, bevel=0.02):
    """Wall strip [base..base+height] from real segments so openings are holes.
    `loc` = base-centre. openings: dicts {cx, w, h, sill, kind in glass/door/open}."""
    openings = sorted(openings or [], key=lambda o: o["cx"])
    cursor = -length / 2.0
    for o in openings:
        left = o["cx"] - o["w"] / 2.0
        pw = left - cursor
        if pw > 0.02:
            box(prefix + "_pier", pw, thick, height,
                place(loc, yaw, (cursor + left) / 2.0, 0, height / 2.0), wmat,
                rot=(0, 0, yaw), bevel=bevel)
        sill = o.get("sill", 0.0)
        if sill > 0.02:
            box(prefix + "_sill", o["w"], thick, sill,
                place(loc, yaw, o["cx"], 0, sill / 2.0), wmat, rot=(0, 0, yaw), bevel=bevel)
        top = sill + o["h"]
        hh = height - top
        if hh > 0.02:
            box(prefix + "_hdr", o["w"], thick, hh,
                place(loc, yaw, o["cx"], 0, top + hh / 2.0), wmat, rot=(0, 0, yaw), bevel=bevel)
        if o["kind"] == "glass" and gmat:
            box(prefix + "_gls", o["w"] - 0.14, thick * 0.28, o["h"] - 0.14,
                place(loc, yaw, o["cx"], 0, sill + o["h"] / 2.0), gmat, rot=(0, 0, yaw), bevel=0.0)
            if fmat:
                _frame(prefix, o, loc, yaw, thick, fmat)
        cursor = o["cx"] + o["w"] / 2.0
    pw = length / 2.0 - cursor
    if pw > 0.02:
        box(prefix + "_pier", pw, thick, height,
            place(loc, yaw, (cursor + length / 2.0) / 2.0, 0, height / 2.0), wmat,
            rot=(0, 0, yaw), bevel=bevel)


def _frame(prefix, o, loc, yaw, thick, fmat):
    cx, w, h, sill = o["cx"], o["w"], o["h"], o.get("sill", 0.0)
    t, fw = thick * 0.6, 0.07
    cz = sill + h / 2.0
    box(prefix + "_fT", w, t, fw, place(loc, yaw, cx, 0, sill + h - fw / 2.0), fmat, rot=(0, 0, yaw), bevel=0.012)
    box(prefix + "_fB", w, t, fw, place(loc, yaw, cx, 0, sill + fw / 2.0), fmat, rot=(0, 0, yaw), bevel=0.012)
    box(prefix + "_fL", fw, t, h, place(loc, yaw, cx - w / 2.0 + fw / 2.0, 0, cz), fmat, rot=(0, 0, yaw), bevel=0.012)
    box(prefix + "_fR", fw, t, h, place(loc, yaw, cx + w / 2.0 - fw / 2.0, 0, cz), fmat, rot=(0, 0, yaw), bevel=0.012)


def parapet(loc, yaw, length, depth, h, wmat, cmat):
    t = 0.24
    for (lx, ly, ll, rr) in ((0, depth / 2.0, length, 0), (0, -depth / 2.0, length, 0),
                             (length / 2.0, 0, depth, math.pi / 2.0), (-length / 2.0, 0, depth, math.pi / 2.0)):
        box("para", ll, t, h, place(loc, yaw, lx, ly, h / 2.0), wmat, rot=(0, 0, yaw + rr), bevel=0.02)
        box("paracap", ll + 0.1, t + 0.14, 0.1, place(loc, yaw, lx, ly, h + 0.05), cmat, rot=(0, 0, yaw + rr), bevel=0.02)


def column(name, r, h, loc, m, square=False, bevel=0.03):
    if square:
        return box(name, r * 2, r * 2, h, (loc[0], loc[1], loc[2] + h / 2.0), m, bevel=bevel)
    return cyl(name, r, h, (loc[0], loc[1], loc[2] + h / 2.0), m, verts=24)


def railing(loc, yaw, length, h, pmat, gmat=None, posts=None):
    posts = posts if posts is not None else max(2, int(length / 1.4) + 1)
    for i in range(posts):
        x = -length / 2.0 + length * i / (posts - 1)
        cyl("rail_post", 0.035, h, place(loc, yaw, x, 0, h / 2.0), pmat, verts=10)
    box("rail_top", length, 0.06, 0.06, place(loc, yaw, 0, 0, h), pmat, rot=(0, 0, yaw), bevel=0.02)
    if gmat:
        box("rail_glass", length - 0.1, 0.02, h - 0.16, place(loc, yaw, 0, 0, h / 2.0 + 0.02), gmat, rot=(0, 0, yaw), bevel=0.0)
    else:
        box("rail_mid", length, 0.04, 0.04, place(loc, yaw, 0, 0, h * 0.55), pmat, rot=(0, 0, yaw), bevel=0.015)


def stairs(loc, yaw, width, rise, run, m, smat=None, steps=None):
    steps = steps or max(3, int(rise / 0.18))
    sd = run / steps
    sh = rise / steps
    for i in range(steps):
        y = -run / 2.0 + sd * (i + 0.5)
        z = sh * (i + 1)
        box("step", width, sd + 0.02, sh, place(loc, yaw, 0, y, z - sh / 2.0), m, rot=(0, 0, yaw), bevel=0.01)
    if smat:
        for sgn in (-1, 1):
            box("stringer", 0.12, run * 1.02, rise + 0.2,
                place(loc, yaw, sgn * (width / 2.0 + 0.06), 0, rise / 2.0 - 0.1), smat, rot=(0, 0, yaw), bevel=0.02)


def curtain_wall(loc, yaw, length, height, gmat, mmat, vstep=1.6, hstep=3.6):
    box("cw_glass", length, 0.06, height, place(loc, yaw, 0, 0, height / 2.0), gmat, rot=(0, 0, yaw), bevel=0.0)
    n_v = max(2, int(length / vstep))
    for i in range(n_v + 1):
        x = -length / 2.0 + length * i / n_v
        box("mullion_v", 0.09, 0.18, height, place(loc, yaw, x, 0, height / 2.0), mmat, rot=(0, 0, yaw), bevel=0.012)
    n_h = max(1, int(height / hstep))
    for j in range(n_h + 1):
        z = height * j / n_h
        box("mullion_h", length, 0.18, 0.13, place(loc, yaw, 0, 0, z), mmat, rot=(0, 0, yaw), bevel=0.012)


def sign_panel(name, w, h, loc, yaw, base_mat, glow, text_cells=None):
    box(name + "_bg", w, 0.14, h, loc, base_mat, rot=(0, 0, yaw), bevel=0.03)
    for (lx, lz, cw, ch) in (text_cells or []):
        box(name + "_em", cw, 0.06, ch, place(loc, yaw, lx, -0.1, lz), glow, rot=(0, 0, yaw), bevel=0.01)


def ceil_light(loc, yaw=0.0, w=1.1, color=(1.0, 0.95, 0.85), e=5.0):
    em = mat("LightPanel_%.2f_%.2f_%.2f" % color, color, rough=0.4, emission=color, e_str=e)
    box("ceil_light", w, 0.28, 0.06, loc, em, rot=(0, 0, yaw), bevel=0.01)


# --- furniture vocabulary ---------------------------------------------------

def reception_desk(loc, yaw, length, body, top):
    box("desk_body", length, 0.7, 1.0, place(loc, yaw, 0, 0, 0.5), body, rot=(0, 0, yaw), bevel=0.03)
    box("desk_top", length + 0.18, 0.9, 0.07, place(loc, yaw, 0, -0.08, 1.06), top, rot=(0, 0, yaw), bevel=0.02)
    box("desk_kick", length - 0.2, 0.4, 0.12, place(loc, yaw, 0, 0.18, 0.06), body, rot=(0, 0, yaw), bevel=0.01)


def desk(loc, yaw, top, leg):
    box("wd_top", 1.5, 0.75, 0.06, place(loc, yaw, 0, 0, 0.74), top, rot=(0, 0, yaw), bevel=0.02)
    box("wd_drawer", 0.45, 0.7, 0.66, place(loc, yaw, 0.45, 0, 0.37), top, rot=(0, 0, yaw), bevel=0.02)
    for sx in (-1,):
        for sy in (-1, 1):
            cyl("wd_leg", 0.03, 0.72, place(loc, yaw, sx * 0.68, sy * 0.3, 0.36), leg, verts=8)


def shelf_unit(loc, yaw, length, m, stock=None):
    h = 1.85
    for sgn in (-0.27, 0.27):
        for x in (-length / 2.0 + 0.06, length / 2.0 - 0.06):
            box("shelf_post", 0.07, 0.07, h, place(loc, yaw, x, sgn, h / 2.0), m, rot=(0, 0, yaw), bevel=0.01)
    for z in (0.35, 0.85, 1.35, 1.8):
        box("shelf_board", length, 0.62, 0.05, place(loc, yaw, 0, 0, z), m, rot=(0, 0, yaw), bevel=0.01)
    if stock:
        for z in (0.42, 0.92, 1.42):
            for i in range(int(length / 0.42)):
                x = -length / 2.0 + 0.25 + i * 0.42
                c = (0.2 + (i % 3) * 0.25, 0.3 + (i % 2) * 0.3, 0.55 - (i % 3) * 0.1)
                box("goods", 0.22, 0.4, 0.26, place(loc, yaw, x, 0, z + 0.15), mat("Goods%d" % (i % 6), c, rough=0.6), rot=(0, 0, yaw), bevel=0.02)


def bed(loc, yaw, frame, sheet):
    box("bed_frame", 1.0, 2.05, 0.36, place(loc, yaw, 0, 0, 0.18), frame, rot=(0, 0, yaw), bevel=0.03)
    box("bed_mat", 0.92, 1.95, 0.18, place(loc, yaw, 0, 0, 0.46), sheet, rot=(0, 0, yaw), bevel=0.06, smooth=True)
    box("bed_pillow", 0.8, 0.42, 0.12, place(loc, yaw, 0, -0.72, 0.58), sheet, rot=(0, 0, yaw), bevel=0.05, smooth=True)


def king_bed(loc, yaw, frame, sheet, head):
    box("kb_base", 2.1, 2.2, 0.32, place(loc, yaw, 0, 0, 0.16), frame, rot=(0, 0, yaw), bevel=0.03)
    box("kb_mat", 2.0, 2.1, 0.26, place(loc, yaw, 0, 0, 0.45), sheet, rot=(0, 0, yaw), bevel=0.08, smooth=True)
    box("kb_head", 2.1, 0.16, 0.9, place(loc, yaw, 0, 1.1, 0.7), head, rot=(0, 0, yaw), bevel=0.04)
    for sx in (-1, 1):
        box("kb_pillow", 0.8, 0.5, 0.16, place(loc, yaw, sx * 0.5, 0.7, 0.62), sheet, rot=(0, 0, yaw), bevel=0.06, smooth=True)


def sofa(loc, yaw, length, m):
    box("sofa_base", length, 0.95, 0.4, place(loc, yaw, 0, 0, 0.2), m, rot=(0, 0, yaw), bevel=0.06, smooth=True)
    box("sofa_back", length, 0.25, 0.55, place(loc, yaw, 0, 0.35, 0.62), m, rot=(0, 0, yaw), bevel=0.06, smooth=True)
    for sgn in (-1, 1):
        box("sofa_arm", 0.24, 0.95, 0.6, place(loc, yaw, sgn * (length / 2.0 - 0.12), 0, 0.45), m, rot=(0, 0, yaw), bevel=0.07, smooth=True)
    box("sofa_seat", length - 0.4, 0.8, 0.16, place(loc, yaw, 0, -0.02, 0.48), m, rot=(0, 0, yaw), bevel=0.06, smooth=True)


def table(loc, yaw, w, d, top, leg):
    box("tbl_top", w, d, 0.07, place(loc, yaw, 0, 0, 0.74), top, rot=(0, 0, yaw), bevel=0.02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("tbl_leg", 0.04, 0.72, place(loc, yaw, sx * (w / 2.0 - 0.1), sy * (d / 2.0 - 0.1), 0.36), leg, verts=10)


def kitchen_island(loc, yaw, length, body, top):
    box("isl_body", length, 0.9, 0.92, place(loc, yaw, 0, 0, 0.46), body, rot=(0, 0, yaw), bevel=0.02)
    box("isl_top", length + 0.12, 1.02, 0.06, place(loc, yaw, 0, 0, 0.95), top, rot=(0, 0, yaw), bevel=0.02)
    box("isl_sink", 0.4, 0.34, 0.04, place(loc, yaw, length * 0.25, 0, 0.99), mat("Sink", (0.7, 0.72, 0.74), rough=0.2, metal=0.9), rot=(0, 0, yaw), bevel=0.01)


def cooler(loc, yaw, w, frame):
    box("cool_frame", w, 0.72, 2.0, place(loc, yaw, 0, 0, 1.0), frame, rot=(0, 0, yaw), bevel=0.03)
    glow = mat("CoolerGlow", (0.7, 0.85, 1.0), rough=0.3, emission=(0.7, 0.85, 1.0), e_str=2.2)
    box("cool_glass", w - 0.18, 0.05, 1.7, place(loc, yaw, 0, -0.36, 1.02), glass("CoolerGlass", (0.7, 0.85, 1.0), 0.35), rot=(0, 0, yaw), bevel=0.0)
    for z in (0.45, 0.95, 1.45):
        box("cool_shelf", w - 0.2, 0.5, 0.04, place(loc, yaw, 0, 0, z), glow, rot=(0, 0, yaw), bevel=0.01)


def gas_pump(loc, yaw, body, screen):
    box("pump_base", 0.7, 0.5, 0.25, place(loc, yaw, 0, 0, 0.12), mat("PumpBase", (0.2, 0.21, 0.23), rough=0.7), rot=(0, 0, yaw), bevel=0.02)
    box("pump_body", 0.62, 0.42, 1.55, place(loc, yaw, 0, 0, 1.0), body, rot=(0, 0, yaw), bevel=0.04)
    box("pump_screen", 0.46, 0.06, 0.34, place(loc, yaw, 0, -0.22, 1.45), screen, rot=(0, 0, yaw), bevel=0.02)
    box("pump_top", 0.66, 0.46, 0.12, place(loc, yaw, 0, 0, 1.83), mat("PumpTop", (0.85, 0.2, 0.18), rough=0.5), rot=(0, 0, yaw), bevel=0.03)
    cyl("pump_hose", 0.03, 0.9, place(loc, yaw, 0.34, -0.1, 1.1), mat("Hose", (0.05, 0.05, 0.06), rough=0.9), rot=(yaw, 0.4, 0), verts=8)


def hvac(loc, yaw, w, d):
    body = pbr("HVAC", "metalplates006", tile=1.2, rough_fac=0.9, metal=0.4)
    box("hvac_body", w, d, 0.9, (loc[0], loc[1], loc[2] + 0.45), body, rot=(0, 0, yaw), bevel=0.03)
    for sx in (-0.22, 0.22):
        cyl("hvac_fan", min(w, d) * 0.2, 0.06, place((loc[0], loc[1], loc[2]), yaw, sx * w, 0, 0.93), mat("HVACGrill", (0.2, 0.2, 0.22), rough=0.6), rot=(0, 0, 0), verts=16)


def planter(loc, yaw, foliage, w=0.7):
    box("plant_box", w, w, 0.55, (loc[0], loc[1], loc[2] + 0.27), pbr("PlanterStone", "temple_stone", tile=1.0), rot=(0, 0, yaw), bevel=0.03)
    for i in range(6):
        a = i * 1.1
        cyl("plant_leaf", 0.05, 1.0, place(loc, yaw, math.cos(a) * 0.14, math.sin(a) * 0.14, 1.0), foliage,
            rot=(0.3 * math.cos(a), 0.3 * math.sin(a), 0), verts=6, r2=0.005)


def chair(loc, yaw, m):
    box("ch_seat", 0.46, 0.46, 0.08, place(loc, yaw, 0, 0, 0.46), m, rot=(0, 0, yaw), bevel=0.02)
    box("ch_back", 0.46, 0.08, 0.5, place(loc, yaw, 0, 0.2, 0.72), m, rot=(0, 0, yaw), bevel=0.02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("ch_leg", 0.025, 0.44, place(loc, yaw, sx * 0.19, sy * 0.19, 0.22), m, verts=8)


def wardrobe(loc, yaw, m):
    box("wr_body", 2.0, 0.65, 2.2, place(loc, yaw, 0, 0, 1.1), m, rot=(0, 0, yaw), bevel=0.02)
    for sx in (-0.5, 0.5):
        box("wr_door", 0.95, 0.04, 2.05, place(loc, yaw, sx, -0.33, 1.1), m, rot=(0, 0, yaw), bevel=0.02)
        cyl("wr_handle", 0.018, 0.3, place(loc, yaw, sx + (0.4 if sx < 0 else -0.4), -0.36, 1.1), mat("Handle", (0.7, 0.72, 0.75), rough=0.2, metal=0.9), rot=(math.pi / 2, 0, 0), verts=8)


def lounger(loc, yaw, frame, cushion):
    box("lg_frame", 0.7, 2.0, 0.3, place(loc, yaw, 0, 0, 0.28), frame, rot=(0, 0, yaw), bevel=0.03)
    box("lg_cush", 0.62, 1.5, 0.12, place(loc, yaw, 0, -0.2, 0.46), cushion, rot=(0, 0, yaw), bevel=0.06, smooth=True)
    box("lg_back", 0.62, 0.7, 0.12, place(loc, yaw, 0, 0.78, 0.62), cushion, rot=(math.radians(38), 0, yaw), bevel=0.06, smooth=True)
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("lg_leg", 0.025, 0.3, place(loc, yaw, sx * 0.3, sy * 0.85, 0.15), frame, verts=8)


def pool(loc, yaw, length, width, water, coping, depth=1.3):
    """Raised stone-coped pool with water + tiled basin. loc = ground centre."""
    tile_b = pbr("PoolTile", "pavingstones070", tile=1.0, metal=0.0)
    # basin sunk below grade
    box("pool_floor", length, width, 0.1, place(loc, yaw, 0, 0, -depth), tile_b, rot=(0, 0, yaw), bevel=0.0)
    for (lx, ly, ll, rr) in ((0, width / 2, length, 0), (0, -width / 2, length, 0),
                             (length / 2, 0, width, math.pi / 2), (-length / 2, 0, width, math.pi / 2)):
        box("pool_side", ll, 0.2, depth, place(loc, yaw, lx, ly, -depth / 2 + 0.05), tile_b, rot=(0, 0, yaw + rr), bevel=0.0)
    # coping ring
    for (lx, ly, ll, rr) in ((0, width / 2 + 0.25, length + 0.9, 0), (0, -width / 2 - 0.25, length + 0.9, 0),
                             (length / 2 + 0.25, 0, width + 0.4, math.pi / 2), (-length / 2 - 0.25, 0, width + 0.4, math.pi / 2)):
        box("pool_coping", ll, 0.5, 0.16, place(loc, yaw, lx, ly, 0.08), coping, rot=(0, 0, yaw + rr), bevel=0.03)
    # water surface (sits just below the coping so it reads as a full pool)
    box("pool_water", length - 0.12, width - 0.12, 0.12, place(loc, yaw, 0, 0, -0.06), water, rot=(0, 0, yaw), bevel=0.0)


def perimeter_wall(loc, yaw, length, depth, h, wmat, cap, gate_w=4.0):
    """Gated boundary wall around a length x depth plot, front gate gap on -Y."""
    half_gate = gate_w / 2.0
    # front (-Y) split for the gate
    for sgn in (-1, 1):
        seg = length / 2.0 - half_gate
        cx = sgn * (half_gate + seg / 2.0)
        box("perim", seg, 0.3, h, place(loc, yaw, cx, -depth / 2, h / 2), wmat, rot=(0, 0, yaw), bevel=0.02)
        box("perim_cap", seg, 0.42, 0.12, place(loc, yaw, cx, -depth / 2, h + 0.06), cap, rot=(0, 0, yaw), bevel=0.02)
    # gate piers
    for sgn in (-1, 1):
        box("gate_pier", 0.6, 0.6, h + 0.6, place(loc, yaw, sgn * half_gate, -depth / 2, (h + 0.6) / 2), cap, rot=(0, 0, yaw), bevel=0.04)
    # sliding metal gate panel
    gm = pbr("GateMetal", "metalplates006", tile=1.0, metal=0.5, rough_fac=0.8)
    box("gate_panel", gate_w - 0.2, 0.08, h - 0.2, place(loc, yaw, -0.3, -depth / 2, (h - 0.2) / 2), gm, rot=(0, 0, yaw), bevel=0.02)
    for i in range(7):
        gx = -half_gate + 0.4 + i * (gate_w - 0.8) / 6.0
        cyl("gate_bar", 0.03, h - 0.3, place(loc, yaw, gx - 0.3, -depth / 2, (h - 0.2) / 2), gm, verts=8)
    # other three sides
    for (lx, ly, ll, rr) in ((0, depth / 2, length, 0),
                             (length / 2, 0, depth, math.pi / 2), (-length / 2, 0, depth, math.pi / 2)):
        box("perim", ll, 0.3, h, place(loc, yaw, lx, ly, h / 2), wmat, rot=(0, 0, yaw + rr), bevel=0.02)
        box("perim_cap", ll, 0.42, 0.12, place(loc, yaw, lx, ly, h + 0.06), cap, rot=(0, 0, yaw + rr), bevel=0.02)


def ward_floor(z0, fh, L, D, struct, partm, doorm, furnish, lights_y=0.0):
    """A hospital/office floor: central corridor along X with rooms front & back.
    Generates MANY rooms. struct=floor/ceiling mat, partm=partition, furnish in
    {ward, office}. Returns nothing; appends geometry."""
    cw = 2.8                      # corridor width (Y)
    pt = 0.14                     # partition thickness
    margin = 1.2
    room_w = 3.6
    n = int((L - 2 * margin) / room_w)
    span = n * room_w
    x0 = -span / 2.0
    rd = D / 2.0 - cw / 2.0 - 0.3  # room depth front/back
    ceil = fh - 0.3
    # corridor floor strip distinct tone already from struct; lay a runner
    # corridor walls (front & back) with a door per room
    for side in (-1, 1):
        doors = [{"cx": x0 + (i + 0.5) * room_w, "w": 1.1, "h": 2.3, "sill": 0, "kind": "door"} for i in range(n)]
        wall("ward_cw%d" % side, span, ceil, pt, (0, side * cw / 2.0, z0), 0.0, partm, doors)
    # cross partitions between rooms
    for side in (-1, 1):
        for i in range(n + 1):
            x = x0 + i * room_w
            box("ward_part", pt, rd, ceil, place((0, 0, z0), 0, x, side * (cw / 2.0 + rd / 2.0 + 0.15), ceil / 2.0), partm, bevel=0.02)
    # furnish each room
    bedf = mat("GurneyFrame", (0.6, 0.62, 0.66), rough=0.4, metal=0.5)
    sheet = pbr("Sheet", "fabric030", tile=1.0, rough=0.9)
    deskt = pbr("OfficeDesk", "planks021", tile=1.5)
    for side in (-1, 1):
        ry = side * (cw / 2.0 + rd / 2.0 + 0.15)
        for i in range(n):
            x = x0 + (i + 0.5) * room_w
            if furnish == "ward":
                bed((x - 0.7, ry, z0), 0.0 if side > 0 else math.pi, bedf, sheet)
                box("nstand", 0.5, 0.45, 0.6, place((0, 0, z0), 0, x + 0.7, ry - side * 0.6, 0.3), deskt, bevel=0.02)
            else:
                desk((x, ry - side * 0.4, z0), 0.0 if side > 0 else math.pi, deskt, mat("DeskLeg", (0.2, 0.2, 0.22), rough=0.4, metal=0.5))
                chair((x, ry - side * 1.1, z0), math.pi if side > 0 else 0.0, mat("OfficeChair", (0.12, 0.13, 0.15), rough=0.6))
    # corridor lights
    for lx in range(int(-span / 2 + 2), int(span / 2), 5):
        ceil_light((lx, lights_y, z0 + ceil - 0.16), 0.0, 1.4, (0.86, 0.92, 1.0), 3.2)


# --- rich interior decor vocabulary (color + light + detail) ---------------

def _cid(c):
    return "%.2f_%.2f_%.2f" % c


def emissive(name, color, e=4.0, rough=0.45):
    return mat(name, color, rough=rough, emission=color, e_str=e)


def rug(loc, yaw, w, d, color):
    box("rug", w, d, 0.03, (loc[0], loc[1], loc[2] + 0.015), mat("Rug" + _cid(color), color, rough=0.95), rot=(0, 0, yaw), bevel=0.0)


def pendant(loc, drop=0.8, color=(1.0, 0.88, 0.66), r=0.16):
    cyl("pend_cord", 0.012, drop, (loc[0], loc[1], loc[2] - drop / 2), mat("Cord", (0.08, 0.08, 0.09), rough=0.6), verts=6)
    cyl("pend_shade", r, 0.22, (loc[0], loc[1], loc[2] - drop), emissive("Pend" + _cid(color), color, 6.0), r2=r * 0.5, verts=20)


def chandelier(loc, r=0.9, color=(1.0, 0.9, 0.7)):
    brass = mat("ChStem", (0.55, 0.47, 0.25), rough=0.35, metal=0.8)
    cyl("ch_stem", 0.02, 0.7, (loc[0], loc[1], loc[2] - 0.35), brass, verts=8)
    em = emissive("ChandBulb", color, 7.0)
    for i in range(8):
        a = i * math.pi / 4
        x, y = loc[0] + math.cos(a) * r, loc[1] + math.sin(a) * r
        cyl("ch_bulb", 0.06, 0.18, (x, y, loc[2] - 0.72), em, verts=10)
        box("ch_arm", r, 0.02, 0.02, ((loc[0] + x) / 2, (loc[1] + y) / 2, loc[2] - 0.62), brass, rot=(0, 0, a), bevel=0.0)


def floor_lamp(loc):
    pole = mat("LampPole", (0.14, 0.14, 0.15), rough=0.4, metal=0.6)
    cyl("lamp_pole", 0.025, 1.5, (loc[0], loc[1], loc[2] + 0.75), pole, verts=10)
    cyl("lamp_base", 0.18, 0.04, (loc[0], loc[1], loc[2] + 0.02), pole, verts=16)
    cyl("lamp_shade", 0.2, 0.3, (loc[0], loc[1], loc[2] + 1.52), emissive("LampShade", (1.0, 0.92, 0.78), 3.5, 0.5), r2=0.26, verts=18)


def wall_art(loc, yaw, w, h, color):
    box("art_fr", w + 0.08, 0.05, h + 0.08, loc, mat("ArtFrame", (0.08, 0.07, 0.06), rough=0.4), rot=(0, 0, yaw), bevel=0.01)
    box("art_canvas", w, 0.03, h, place(loc, yaw, 0, -0.03, 0), mat("Art" + _cid(color), color, rough=0.85), rot=(0, 0, yaw), bevel=0.0)


def gallery_wall(loc, yaw, n=3):
    cols = [(0.62, 0.3, 0.24), (0.2, 0.36, 0.46), (0.72, 0.6, 0.3), (0.3, 0.42, 0.32)]
    for i in range(n):
        wall_art(place(loc, yaw, -(n - 1) * 0.9 / 2 + i * 0.9, 0, 0), yaw, 0.6, 0.8, cols[i % 4])


def coffee_table(loc, yaw, top, leg):
    box("ct_top", 1.2, 0.65, 0.05, place(loc, yaw, 0, 0, 0.4), top, rot=(0, 0, yaw), bevel=0.02)
    box("ct_low", 1.1, 0.55, 0.04, place(loc, yaw, 0, 0, 0.12), top, rot=(0, 0, yaw), bevel=0.02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("ct_leg", 0.05, 0.05, 0.4, place(loc, yaw, sx * 0.5, sy * 0.25, 0.2), leg, rot=(0, 0, yaw), bevel=0.01)
    box("ct_books", 0.3, 0.22, 0.08, place(loc, yaw, -0.3, 0, 0.46), mat("BookDecor", (0.6, 0.25, 0.2), rough=0.7), rot=(0, 0, yaw), bevel=0.01)
    cyl("ct_vase", 0.06, 0.22, place(loc, yaw, 0.3, 0, 0.52), mat("Vase", (0.2, 0.3, 0.35), rough=0.3), verts=14, r2=0.08)


def tv_unit(loc, yaw, w, wood):
    box("tvc_body", w, 0.45, 0.5, place(loc, yaw, 0, 0, 0.25), wood, rot=(0, 0, yaw), bevel=0.02)
    box("tv_screen", w * 0.7, 0.06, 0.92, place(loc, yaw, 0, 0.02, 1.3), mat("TVScreen", (0.02, 0.02, 0.03), rough=0.15, emission=(0.06, 0.08, 0.12), e_str=0.5), rot=(0, 0, yaw), bevel=0.02)
    box("tv_bar", w * 0.5, 0.1, 0.08, place(loc, yaw, 0, 0, 0.58), mat("Soundbar", (0.08, 0.08, 0.09), rough=0.5), rot=(0, 0, yaw), bevel=0.01)


def bookshelf(loc, yaw, w, h, m):
    box("bs_back", w, 0.06, h, place(loc, yaw, 0, 0.17, h / 2), m, rot=(0, 0, yaw), bevel=0.02)
    for sx in (-1, 1):
        box("bs_side", 0.06, 0.36, h, place(loc, yaw, sx * w / 2, 0, h / 2), m, rot=(0, 0, yaw), bevel=0.01)
    n = max(2, int(h / 0.42))
    cols = [(0.6, 0.25, 0.2), (0.2, 0.35, 0.45), (0.72, 0.6, 0.3), (0.3, 0.45, 0.3), (0.5, 0.3, 0.5)]
    for j in range(n + 1):
        box("bs_shelf", w, 0.36, 0.04, place(loc, yaw, 0, 0, j * h / n), m, rot=(0, 0, yaw), bevel=0.01)
    for j in range(n):
        for i in range(int(w / 0.12)):
            bh = 0.28 + 0.04 * ((i * 7 + j * 3) % 3)
            box("book", 0.1, 0.24, bh, place(loc, yaw, -w / 2 + 0.1 + i * 0.12, 0, j * h / n + bh / 2 + 0.04), mat("Bk%d" % ((i + j) % 5), cols[(i + j) % 5], rough=0.7), rot=(0, 0, yaw), bevel=0.0)


def kitchen_run(loc, yaw, length, base, top, upper=True):
    box("kr_base", length, 0.65, 0.88, place(loc, yaw, 0, 0, 0.44), base, rot=(0, 0, yaw), bevel=0.02)
    box("kr_top", length + 0.04, 0.68, 0.06, place(loc, yaw, 0, 0, 0.91), top, rot=(0, 0, yaw), bevel=0.02)
    for i in range(int(length / 0.6)):
        x = -length / 2 + 0.3 + i * 0.6
        box("kr_door", 0.55, 0.03, 0.7, place(loc, yaw, x, -0.34, 0.45), base, rot=(0, 0, yaw), bevel=0.01)
        cyl("kr_handle", 0.01, 0.12, place(loc, yaw, x + 0.22, -0.36, 0.7), mat("Knob", (0.7, 0.72, 0.75), rough=0.2, metal=0.9), rot=(math.pi / 2, 0, 0), verts=6)
    box("kr_range", 0.6, 0.6, 0.05, place(loc, yaw, length * 0.3, 0, 0.94), mat("Range", (0.1, 0.1, 0.12), rough=0.3, metal=0.4), rot=(0, 0, yaw), bevel=0.01)
    box("kr_sink", 0.5, 0.4, 0.04, place(loc, yaw, -length * 0.3, 0, 0.94), mat("KSink", (0.7, 0.72, 0.74), rough=0.2, metal=0.8), rot=(0, 0, yaw), bevel=0.01)
    if upper:
        box("kr_back", length, 0.03, 0.55, place(loc, yaw, 0, 0.32, 1.3), pbr("Backsplash", "pavingstones070", tile=0.5), rot=(0, 0, yaw), bevel=0.0)
        box("kr_upper", length, 0.4, 0.7, place(loc, yaw, 0, 0.12, 1.85), base, rot=(0, 0, yaw), bevel=0.02)
        box("kr_hood", 0.7, 0.5, 0.4, place(loc, yaw, length * 0.3, 0.06, 1.7), mat("Hood", (0.6, 0.62, 0.65), rough=0.3, metal=0.7), rot=(0, 0, yaw), bevel=0.03)


def bar_stool(loc, yaw, seatm):
    pole = mat("StoolPole", (0.14, 0.14, 0.15), rough=0.4, metal=0.6)
    cyl("st_seat", 0.18, 0.07, place(loc, yaw, 0, 0, 0.75), seatm, verts=16)
    cyl("st_pole", 0.025, 0.72, place(loc, yaw, 0, 0, 0.37), pole, verts=10)
    cyl("st_base", 0.2, 0.03, place(loc, yaw, 0, 0, 0.02), pole, verts=16)


def nightstand(loc, yaw, m, lamp=True):
    box("ns_body", 0.5, 0.45, 0.55, place(loc, yaw, 0, 0, 0.28), m, rot=(0, 0, yaw), bevel=0.02)
    box("ns_draw", 0.44, 0.03, 0.16, place(loc, yaw, 0, -0.23, 0.36), m, rot=(0, 0, yaw), bevel=0.01)
    if lamp:
        cyl("ns_lamp_b", 0.04, 0.22, place(loc, yaw, 0, 0, 0.67), mat("LampBrass", (0.6, 0.5, 0.25), rough=0.3, metal=0.7), verts=10)
        cyl("ns_lamp_s", 0.13, 0.16, place(loc, yaw, 0, 0, 0.84), emissive("NSLamp", (1.0, 0.88, 0.62), 3.0, 0.5), r2=0.1, verts=16)


def dresser(loc, yaw, m):
    box("dr_body", 1.6, 0.5, 0.9, place(loc, yaw, 0, 0, 0.45), m, rot=(0, 0, yaw), bevel=0.02)
    for j in range(3):
        box("dr_draw", 1.5, 0.03, 0.24, place(loc, yaw, 0, -0.26, 0.18 + j * 0.27), m, rot=(0, 0, yaw), bevel=0.01)
        cyl("dr_knob", 0.015, 0.06, place(loc, yaw, 0, -0.28, 0.18 + j * 0.27), mat("Knob", (0.7, 0.72, 0.75), rough=0.2, metal=0.9), rot=(math.pi / 2, 0, 0), verts=6)


def indoor_plant(loc, h=1.4):
    cyl("pot", 0.2, 0.4, (loc[0], loc[1], loc[2] + 0.2), mat("Pot", (0.5, 0.35, 0.25), rough=0.6), verts=16, r2=0.16)
    leaf = mat("IndoorLeaf", (0.16, 0.42, 0.2), rough=0.6)
    for i in range(7):
        a = i * 0.9
        cyl("leaf", 0.045, h, (loc[0] + math.cos(a) * 0.1, loc[1] + math.sin(a) * 0.1, loc[2] + 0.4 + h / 2), leaf, rot=(0.4 * math.cos(a), 0.4 * math.sin(a), 0), verts=6, r2=0.005)


def curtains(loc, yaw, w, h, color):
    for sx in (-1, 1):
        box("curtain", 0.12, 0.08, h, place(loc, yaw, sx * (w / 2 - 0.06), 0, h / 2), mat("Curtain" + _cid(color), color, rough=0.9), rot=(0, 0, yaw), bevel=0.05, smooth=True)
    box("curtain_rod", w + 0.2, 0.04, 0.04, place(loc, yaw, 0, 0, h), mat("Rod", (0.18, 0.18, 0.2), rough=0.3, metal=0.7), rot=(0, 0, yaw), bevel=0.01)


def dining_set(loc, yaw, seats, wood, seatm):
    tl = 0.7 * seats / 2
    table(loc, yaw, tl, 1.0, wood, mat("DiningLeg", (0.2, 0.18, 0.15), rough=0.5))
    box("dn_runner", tl - 0.4, 0.5, 0.02, place(loc, yaw, 0, 0, 0.78), mat("Runner", (0.55, 0.2, 0.18), rough=0.85), rot=(0, 0, yaw), bevel=0.0)
    cyl("dn_center", 0.08, 0.3, place(loc, yaw, 0, 0, 0.92), mat("Centerpiece", (0.7, 0.65, 0.4), rough=0.3, metal=0.5), verts=12, r2=0.05)
    for i in range(seats // 2):
        x = -tl / 2 + (i + 0.5) * (tl / (seats // 2))
        chair(place(loc, yaw, x, 0.75, 0), yaw + math.pi, seatm)
        chair(place(loc, yaw, x, -0.75, 0), yaw, seatm)


# ===========================================================================
#  BUILDING 1 — Large multi-wing hospital (3 floors, many rooms + entrances)
# ===========================================================================

def build_hospital():
    facade = pbr("HospFacade", "concrete034", tile=3.0, rough_fac=1.0, normal=0.8)
    facade2 = pbr("HospFacade2", "concrete034", tile=2.5, rough_fac=1.1, normal=0.9)
    panel = pbr("HospPanel", "metalplates006", tile=1.4, metal=0.3, rough_fac=0.9)
    floor_t = pbr("HospFloor", "pavingstones070", tile=1.6)
    plaza = pbr("HospPlaza", "asphalt010", tile=6.0)
    trim = mat("HospTrim", (0.30, 0.33, 0.36), rough=0.5, metal=0.6)
    gl = glass("HospGlass", (0.42, 0.55, 0.58), 0.26)
    redx = mat("RedCross", (0.82, 0.12, 0.12), rough=0.5, emission=(0.75, 0.08, 0.08), e_str=1.5)
    grey = pbr("HospStruct", "concrete034", tile=4.0, rough=0.9, normal=0.4)

    L, D = 40.0, 22.0
    fh = 3.7
    floors = 3
    t = 0.32
    xL, xR, yF, yB = -L / 2, L / 2, -D / 2, D / 2
    total_h = floors * fh

    # ---- site + slabs ----
    box("plaza", L + 18, D + 14, 0.3, (0, -3, -0.15), plaza, bevel=0.0)
    box("foundation", L + 0.8, D + 0.8, 0.5, (0, 0, -0.25), grey, bevel=0.05)
    box("floor1", L - 2 * t, D - 2 * t, 0.08, (0, 0, 0.05), floor_t, bevel=0.0)
    for f in range(1, floors):
        box("slab%d" % f, L, D, 0.3, (0, 0, f * fh - 0.15), grey, bevel=0.02)
        box("ifloor%d" % f, L - 2 * t, D - 2 * t, 0.06, (0, 0, f * fh + 0.03), floor_t, bevel=0.0)
    box("roof", L, D, 0.34, (0, 0, total_h - 0.17), grey, bevel=0.02)

    # ---- facade per floor: long window bands + spandrel panel bands ----
    def band(z0, m):
        xs = [-16 + i * 3.2 for i in range(11)]
        wins = [{"cx": x, "w": 2.0, "h": 1.8, "sill": 1.0, "kind": "glass"} for x in xs]
        return wins
    for f in range(floors):
        z0 = f * fh
        m = facade if f == 0 else facade2
        # front: ground floor gets the main entrance + ER entrance
        if f == 0:
            front = [{"cx": -3, "w": 4.0, "h": 2.8, "sill": 0, "kind": "glass"},
                     {"cx": 1.5, "w": 2.4, "h": 2.6, "sill": 0, "kind": "door"},
                     {"cx": -16, "w": 3.0, "h": 2.6, "sill": 0, "kind": "door"},  # ER bay
                     {"cx": 14, "w": 2.2, "h": 1.8, "sill": 1.0, "kind": "glass"},
                     {"cx": 10, "w": 2.2, "h": 1.8, "sill": 1.0, "kind": "glass"},
                     {"cx": -10, "w": 2.0, "h": 1.8, "sill": 1.0, "kind": "glass"}]
            wall("h_f%d" % f, L, fh, t, (0, yF, z0), 0.0, m, front, gl, trim)
            wall("h_b%d" % f, L, fh, t, (0, yB, z0), 0.0, m,
                 band(z0, m) + [{"cx": 0, "w": 2.0, "h": 2.4, "sill": 0, "kind": "door"},
                                {"cx": 17, "w": 1.4, "h": 2.3, "sill": 0, "kind": "door"}], gl, trim)
        else:
            wall("h_f%d" % f, L, fh, t, (0, yF, z0), 0.0, m, band(z0, m), gl, trim)
            wall("h_b%d" % f, L, fh, t, (0, yB, z0), 0.0, m, band(z0, m), gl, trim)
        for x, yaw in ((xL, math.pi / 2), (xR, math.pi / 2)):
            side = [{"cx": -6, "w": 1.8, "h": 1.8, "sill": 1.0, "kind": "glass"},
                    {"cx": 0, "w": 1.8, "h": 1.8, "sill": 1.0, "kind": "glass"},
                    {"cx": 6, "w": 1.8, "h": 1.8, "sill": 1.0, "kind": "glass"}]
            if f == 0 and x == xR:
                side = [{"cx": 0, "w": 1.6, "h": 2.4, "sill": 0, "kind": "door"}] + side  # side wing door
            wall("h_s%d_%d" % (f, int(x)), D, fh, t, (x, 0, z0), yaw, m, side, gl, trim)
        # floor band trim
        for (px, py, yaw2, ll) in ((0, yF, 0, L), (0, yB, 0, L), (xL, 0, math.pi / 2, D), (xR, 0, math.pi / 2, D)):
            box("band", ll, t + 0.12, 0.18, (px, py, z0 + fh - 0.06), panel, rot=(0, 0, yaw2), bevel=0.02)

    # ---- parapet + rooftop ----
    parapet((0, 0, total_h), 0.0, L, D, 0.9, facade2, panel)
    box("rooftop_plant", 5.0, 4.0, 2.6, (-13, 4, total_h + 1.3), panel, bevel=0.04)
    box("stair_pent", 3.4, 3.2, 2.6, (12, -3, total_h + 1.3), facade2, bevel=0.04)
    hvac((-2, -4, total_h + 0.05), 0.0, 3.0, 2.0)
    hvac((4, 5, total_h + 0.05), 0.4, 2.6, 1.8)
    for px in (8, -8, 0):
        cyl("vent", 0.22, 1.3, (px, 7, total_h + 0.65), panel, verts=14)
    # rooftop helipad pad with H
    cyl("h_helipad", 4.2, 0.12, (0, -6, total_h + 0.07), mat("HeliPad", (0.16, 0.17, 0.18), rough=0.9), verts=40)
    box("h_h1", 0.5, 2.0, 0.05, (-0.8, -6, total_h + 0.14), mat("HeliH", (0.95, 0.78, 0.1), rough=0.5), bevel=0.0)
    box("h_h2", 0.5, 2.0, 0.05, (0.8, -6, total_h + 0.14), mat("HeliH", (0.95, 0.78, 0.1), rough=0.5), bevel=0.0)
    box("h_h3", 1.6, 0.5, 0.05, (0, -6, total_h + 0.14), mat("HeliH", (0.95, 0.78, 0.1), rough=0.5), bevel=0.0)

    # ---- main entrance portico (2-storey columns + canopy) ----
    box("portico", 9.0, 4.5, 0.4, (-1.5, yF - 2.0, fh + 0.4), panel, bevel=0.05)
    for cx in (-5.0, -1.5, 2.0):
        column("port_col", 0.3, fh + 0.6, (cx, yF - 3.8, 0.0), facade, square=True)
    # red cross + hospital signage
    box("cross_v", 0.7, 0.16, 2.2, (-1.5, yF - 0.09, fh + 2.0), redx, bevel=0.02)
    box("cross_h", 2.2, 0.16, 0.7, (-1.5, yF - 0.09, fh + 2.0), redx, bevel=0.02)
    sign_panel("er_sign", 4.4, 0.9, (-16, yF - 0.12, 2.9), 0.0, mat("ERSign", (0.7, 0.1, 0.1), rough=0.5), redx,
               [(-1.3, 0, 0.45, 0.5), (-0.4, 0, 0.45, 0.5), (0.5, 0, 0.45, 0.5), (1.4, 0, 0.45, 0.5)])
    box("er_canopy", 5.0, 3.2, 0.3, (-16, yF - 1.6, 3.0), panel, bevel=0.04)
    for cx in (-18, -14):
        column("er_col", 0.16, 2.9, (cx, yF - 3.0, 0), trim)

    # ---- INTERIORS: 3 floors of wards (many rooms) ----
    partm = pbr("HospPart", "concrete034", tile=2.5, rough=0.85, normal=0.5)
    doorm = trim
    # ground floor: a lobby zone in the front-centre + reception, wards elsewhere
    ward_floor(0.06, fh, L, D, floor_t, partm, doorm, "office")
    ward_floor(fh + 0.06, fh, L, D, floor_t, partm, doorm, "ward")
    ward_floor(2 * fh + 0.06, fh, L, D, floor_t, partm, doorm, "ward")
    # reception + waiting in the corridor near the main door
    reception_desk((-1.5, 0.0, 0.06), 0.0, 3.2, pbr("RecDesk", "planks021", tile=1.5), mat("RecTop", (0.25, 0.27, 0.29), rough=0.4))
    for i in range(4):
        chair((-6 + i * 0.65, -0.4, 0.06), 0.0, mat("WaitChair", (0.2, 0.36, 0.44), rough=0.7))
    # interior stairs (two stairwells) up through the floors
    for sx, ssy in ((14, 3), (-12, -3)):
        for f in range(floors - 1):
            stairs((sx, ssy, f * fh + 0.06), 0.0, 1.4, fh, 3.8, grey, trim)
    ceil_light((-1.5, 0, fh - 0.18), 0.0, 2.0, (0.9, 0.94, 1.0), 5.0)


# ===========================================================================
#  BUILDING 2 — Glass office tower (6 floors, rich lobby + furnished office)
# ===========================================================================

def build_skyscraper():
    core_m = pbr("SkyCore", "concrete034", tile=3.0, normal=0.6)
    stone = pbr("SkyStone", "pavingstones070", tile=2.0)
    marble = pbr("LobbyMarble", "temple_stone", tile=2.4, rough=0.18)
    steel = pbr("SkySteel", "metalplates006", tile=1.4, metal=0.6, rough_fac=0.7)
    mullion = mat("Mullion", (0.2, 0.21, 0.24), rough=0.4, metal=0.7)
    gl_tower = glass("SkyGlass", (0.32, 0.45, 0.52), 0.32, rough=0.06)
    gl_lobby = glass("LobbyGlass", (0.6, 0.7, 0.74), 0.2, rough=0.04)
    accent = mat("SkyAccent", (0.2, 0.85, 0.9), rough=0.4, emission=(0.2, 0.85, 0.9), e_str=2.2)
    wood = pbr("SkyWood", "tropic_wood", tile=1.6)

    W = 18.0
    lobby_h = 7.6
    floors = 5
    fh = 4.0
    top = lobby_h + floors * fh        # ~27.6
    halfW = W / 2

    # ---- podium / plaza ----
    box("sky_plaza", W + 16, W + 16, 0.3, (0, 0, -0.15), stone, bevel=0.0)
    box("sky_base", W + 1.0, W + 1.0, 1.0, (0, 0, 0.5), stone, bevel=0.05)
    for px in (-(W / 2 + 3), W / 2 + 3):
        planter((px, -W / 2 - 2, 0.0), 0.0, mat("SkyPlant", (0.14, 0.4, 0.2), rough=0.6), w=1.2)

    # ---- core (visible through glass) ----
    box("sky_core", 6.0, 6.0, top + 1.0, (0, 1.2, (top + 1.0) / 2.0), core_m, bevel=0.04)
    for cx in (-1.7, 0.0, 1.7):
        box("elev", 1.2, 0.1, 2.5, (cx, 1.2 - 3.0 - 0.05, 1.25), steel, bevel=0.02)
        box("elev_call", 0.14, 0.06, 0.22, (cx + 0.8, 1.2 - 3.0 - 0.06, 1.4), accent, bevel=0.01)

    # ---- floor slabs ----
    z = lobby_h
    for i in range(floors + 1):
        box("sky_slab", W - 0.3, W - 0.3, 0.3, (0, 0, z), stone, bevel=0.02)
        z += fh

    # ---- facades: lobby storefront + mullioned tower ----
    for face, yaw, cx, cy in (("F", 0.0, 0, -halfW), ("B", 0.0, 0, halfW),
                              ("L", math.pi / 2, -halfW, 0), ("R", math.pi / 2, halfW, 0)):
        if face == "F":
            wall("lobby_F", W, lobby_h, 0.3, (cx, cy, 1.0), yaw, steel,
                 [{"cx": 0, "w": 4.0, "h": 3.0, "sill": 0, "kind": "glass"},
                  {"cx": -6, "w": 3.6, "h": 6.0, "sill": 0.2, "kind": "glass"},
                  {"cx": 6, "w": 3.6, "h": 6.0, "sill": 0.2, "kind": "glass"}], gl_lobby, mullion)
            box("entry_canopy", 7.0, 2.6, 0.25, (0, cy - 1.3, 3.4), steel, bevel=0.04)
        else:
            entr = [{"cx": 0, "w": 1.8, "h": 2.6, "sill": 0, "kind": "glass"}] if face == "L" else []
            wall("lobby_%s" % face, W, lobby_h, 0.3, (cx, cy, 1.0), yaw, steel,
                 entr + [{"cx": -6, "w": 4.0, "h": 6.0, "sill": 0.2, "kind": "glass"},
                         {"cx": 6, "w": 4.0, "h": 6.0, "sill": 0.2, "kind": "glass"}], gl_lobby, mullion)
        curtain_wall((cx, cy, 1.0 + lobby_h), yaw, W, floors * fh, gl_tower, mullion)

    # ---- crown ----
    parapet((0, 0, 1.0 + top), 0.0, W, W, 1.2, core_m, steel)
    hvac((-3, 3, 1.0 + top), 0.0, 3.0, 2.0)
    hvac((3, -2.5, 1.0 + top), 0.4, 2.4, 1.6)
    cyl("mast", 0.18, 6.0, (3.5, 3.5, 1.0 + top + 3.0), steel, verts=12, r2=0.06)
    box("beacon", 0.3, 0.3, 0.3, (3.5, 3.5, 1.0 + top + 6.2), mat("Beacon", (1, 0.2, 0.15), rough=0.4, emission=(1, 0.2, 0.15), e_str=4.0), bevel=0.05)
    sign_panel("crown_logo", 5.0, 1.2, (0, -halfW - 0.1, 1.0 + top - 2.0), 0.0, core_m, accent,
               [(-1.6, 0, 0.6, 0.7), (-0.4, 0, 0.6, 0.7), (0.8, 0, 0.6, 0.7)])

    # ---- INTERIOR: rich lobby ----
    box("lobby_floor", W - 0.4, W - 0.4, 0.06, (0, 0, 1.03), marble, bevel=0.0)
    reception_desk((-4.5, -4.0, 1.0), 0.5, 4.0, mat("LobbyDeskBody", (0.1, 0.11, 0.13), rough=0.4), wood)
    sofa((5.0, -3.5, 1.0), math.pi * 0.5, 2.8, pbr("LobbySofa", "fabric030", tile=1.0, rough=0.8))
    sofa((5.0, 2.5, 1.0), -math.pi * 0.5, 2.8, pbr("LobbySofa", "fabric030", tile=1.0, rough=0.8))
    table((5.0, -0.5, 1.0), 0.0, 1.1, 0.75, mat("LobbyTableTop", (0.08, 0.09, 0.1), rough=0.15, metal=0.4), steel)
    rug((5.0, -0.5, 1.0), 0.0, 3.4, 5.2, (0.22, 0.24, 0.3))
    coffee_table((5.0, -0.5, 1.0), 0.0, wood, steel)
    for px in (-7.5, 7.5):
        indoor_plant((px, -6.0, 1.0), 2.0)
    for px in (-7.0, 7.0):
        indoor_plant((px, 5.0, 1.0), 1.8)
    floor_lamp((7.2, -3.5, 1.0))
    gallery_wall((-7.5, -W / 2 + 0.18, 2.6), 0.0, 4)
    chandelier((0, -2, lobby_h - 0.4), 1.2, (1.0, 0.92, 0.78))
    # backlit reception logo wall (wood + accent)
    box("logo_wall", 5.0, 0.25, 4.0, (0, 1.2 - 3.0, 1.0 + 2.0), wood, bevel=0.03)
    sign_panel("sky_logo", 3.2, 0.9, (0, 1.2 - 3.0 - 0.16, 1.0 + 3.2), 0.0, wood, accent,
               [(-1.0, 0, 0.45, 0.55), (0.0, 0, 0.45, 0.55), (1.0, 0, 0.45, 0.55)])
    for lx in (-4, 0, 4):
        ceil_light((lx, -2, lobby_h + 0.4), 0.0, 2.0, (0.92, 0.94, 1.0), 5.5)
    # ---- INTERIOR: furnished office on level 2 (visible through glass) ----
    oz = 1.0 + lobby_h
    box("office_floor", W - 0.5, W - 0.5, 0.05, (0, 0, oz + 0.03), pbr("OfficeCarpet", "fabric030", tile=2.0, rough=0.9), bevel=0.0)
    for ox in (-6, -2, 2, 6):
        desk((ox, -5.5, oz), 0.0, wood, mat("OfficeLeg", (0.2, 0.2, 0.22), rough=0.4, metal=0.5))
        box("o_monitor", 0.6, 0.05, 0.36, (ox, -5.3, oz + 1.1), mat("OMonitor", (0.03, 0.03, 0.04), rough=0.2, emission=(0.1, 0.13, 0.18), e_str=0.5), bevel=0.01)
        chair((ox, -4.6, oz), math.pi, mat("OffChair", (0.1, 0.11, 0.13), rough=0.6))
    indoor_plant((-8, 0, oz), 1.8)
    indoor_plant((8, -6, oz), 1.8)
    # meeting room glass partition + table
    box("mtg_glass", 7.0, 0.05, 2.2, (3, 3.0, oz + 1.1), gl_lobby, bevel=0.0)
    table((3, 4.5, oz), 0.0, 3.0, 1.4, wood, steel)
    for mx in (1.8, 3.0, 4.2):
        chair((mx, 5.4, oz), math.pi, mat("OffChair", (0.1, 0.11, 0.13), rough=0.6))
        chair((mx, 3.6, oz), 0.0, mat("OffChair", (0.1, 0.11, 0.13), rough=0.6))
    ceil_light((-3, -5, oz + fh - 0.2), 0.0, 1.8, (0.95, 0.96, 1.0), 4.0)
    ceil_light((3, 4, oz + fh - 0.2), 0.0, 1.8, (0.95, 0.96, 1.0), 4.0)


# ===========================================================================
#  BUILDING 3 — Beached luxury motor yacht (lofted hull, coherent decks)
# ===========================================================================

def _yacht_hull(mat_hull, mat_deck):
    L, Bmax, D = 21.0, 5.8, 2.9
    N = 18
    rings, deck_loop = [], []
    for i in range(N):
        t = i / (N - 1)
        y = -L / 2 + t * L
        if t <= 0.40:
            s = 0.82 + 0.18 * (t / 0.40)
        elif t <= 0.58:
            s = 1.0
        else:
            u = (t - 0.58) / 0.42
            s = 1.0 - u ** 1.55 * 0.985
        hb = (Bmax / 2.0) * max(s, 0.02)
        keel_z = 0.0 + 0.95 * (max(0.0, t - 0.62) / 0.38) ** 2 + 0.12 * (max(0.0, 0.12 - t) / 0.12)
        deck_z = D + 0.85 * t + 0.12 * (1 - t)
        chx = hb * 0.92
        chz = keel_z + 0.42 * (deck_z - keel_z)
        rings.append([(-hb, y, deck_z), (-chx, y, chz), (0.0, y, keel_z), (chx, y, chz), (hb, y, deck_z)])
        deck_loop.append(((-hb, y, deck_z), (hb, y, deck_z)))
    mesh = bpy.data.meshes.new("hull")
    bm = bmesh.new()
    vgrid = [[bm.verts.new(p) for p in ring] for ring in rings]
    for i in range(N - 1):
        for j in range(4):
            bm.faces.new((vgrid[i][j], vgrid[i][j + 1], vgrid[i + 1][j + 1], vgrid[i + 1][j]))
    bm.faces.new(vgrid[0][::-1])
    bm.normal_update()
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[uv].uv = (co.y / 3.0, (co.z + co.x) / 3.0)
    bm.to_mesh(mesh)
    bm.free()
    obj = _link(mesh, "hull", (0, 0, 0), (0, 0, 0))
    _finish(obj, mat_hull, "hull", smooth=True)
    sol = obj.modifiers.new("Solid", "SOLIDIFY")
    sol.thickness = 0.1
    sol.offset = 1.0
    _bevel(obj, 0.04, angle=50)
    # teak deck
    dmesh = bpy.data.meshes.new("deck")
    bm = bmesh.new()
    rv = [bm.verts.new(deck_loop[i][1]) for i in range(N)]
    lv = [bm.verts.new(deck_loop[i][0]) for i in range(N - 1, -1, -1)]
    bm.faces.new(rv + lv)
    bm.normal_update()
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[uv].uv = (co.x / 1.4, co.y / 1.4)
    bm.to_mesh(dmesh)
    bm.free()
    dobj = _link(dmesh, "deck", (0, 0, 0.0), (0, 0, 0))
    _finish(dobj, mat_deck, "deck", smooth=False)

    # curved bulwark/toe-rail that HUGS the deck edge (follows the hull, so it
    # never juts out past the bow/stern like a straight box would).
    bh = 0.5
    bw = bpy.data.meshes.new("bulwark")
    bm = bmesh.new()
    for edge in (0, 1):                       # 0=port(deckL), 1=stbd(deckR)
        pts = [deck_loop[i][edge] for i in range(N)]
        bot = [bm.verts.new((p[0] * 0.98, p[1], p[2] - 0.02)) for p in pts]
        top = [bm.verts.new((p[0] * 0.93, p[1], p[2] + bh)) for p in pts]
        for i in range(N - 1):
            if edge == 1:
                bm.faces.new((bot[i], bot[i + 1], top[i + 1], top[i]))
            else:
                bm.faces.new((bot[i + 1], bot[i], top[i], top[i + 1]))
    bm.normal_update()
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for loop in f.loops:
            loop[uv].uv = (loop.vert.co.y / 2.0, loop.vert.co.z / 2.0)
    bm.to_mesh(bw)
    bm.free()
    bobj = _link(bw, "bulwark", (0, 0, 0), (0, 0, 0))
    _finish(bobj, mat_hull, "bulwark", smooth=True)
    s2 = bobj.modifiers.new("Solid", "SOLIDIFY")
    s2.thickness = 0.06
    _bevel(bobj, 0.02, angle=50)
    return L, Bmax, D


def _yacht_cabin(deck_z, mat_cabin, mat_glass):
    """Lofted single-deck sport-yacht coachroof: curved cabin sides with a swept
    window band + crowned roof, flowing out of the hull (NOT a box). Front/aft
    faces are glass (windscreen / aft sliders). Returns (yf, ya, roof_z)."""
    yf, ya = 3.8, -3.4
    base = deck_z
    side_top = base + 1.45
    roof = base + 1.78
    N = 14

    def hw(t):                       # half-width (t: 0 aft -> 1 fwd); sleek nose
        w = 2.42 * (0.9 + 0.1 * math.sin(t * math.pi))
        if t > 0.72:
            w *= 1.0 - (t - 0.72) / 0.28 * 0.30
        return w

    rings = []
    for i in range(N):
        t = i / (N - 1)
        y = ya + t * (yf - ya)
        w = hw(t)
        rings.append([(-w, y, base), (-w * 0.98, y, base + 0.5), (-w * 0.93, y, side_top),
                      (-w * 0.55, y, roof), (0, y, roof + 0.06), (w * 0.55, y, roof),
                      (w * 0.93, y, side_top), (w * 0.98, y, base + 0.5), (w, y, base)])

    mesh = bpy.data.meshes.new("cabin")
    mesh.materials.append(mat_cabin)
    mesh.materials.append(mat_glass)
    bm = bmesh.new()
    vg = [[bm.verts.new(p) for p in r] for r in rings]
    glass_faces = []
    for i in range(N - 1):
        for j in range(8):
            f = bm.faces.new((vg[i][j], vg[i][j + 1], vg[i + 1][j + 1], vg[i + 1][j]))
            if j in (1, 6):          # the swept window band on each side
                glass_faces.append(f)
    glass_faces.append(bm.faces.new(vg[N - 1]))        # windscreen
    glass_faces.append(bm.faces.new(vg[0][::-1]))      # aft glass bulkhead
    bm.normal_update()
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for loop in f.loops:
            loop[uv].uv = (loop.vert.co.y / 2.0, loop.vert.co.z / 2.0)
    for f in glass_faces:
        f.material_index = 1
    bm.to_mesh(mesh)
    bm.free()
    obj = _link(mesh, "cabin", (0, 0, 0), (0, 0, 0))
    for p in obj.data.polygons:
        p.use_smooth = True
    _parts.append(obj)
    _bevel(obj, 0.03, angle=44)
    return yf, ya, roof


def build_yacht():
    hull_white = mat("HullGel", (0.94, 0.95, 0.97), rough=0.14, metal=0.1)
    teak = pbr("Teak", "planks021", tile=1.2)
    chrome = mat("Chrome", (0.82, 0.84, 0.87), rough=0.1, metal=1.0)
    gl = glass("YachtGlass", (0.1, 0.16, 0.22), 0.34, rough=0.03)
    cabin = mat("CabinShell", (0.93, 0.94, 0.96), rough=0.16, metal=0.1)
    fabric = pbr("DeckFabric", "fabric030", tile=1.2, rough=0.85)
    console_m = mat("Console", (0.1, 0.11, 0.13), rough=0.4)
    screen_m = mat("HelmScreen", (0.13, 0.42, 0.5), rough=0.2, emission=(0.1, 0.4, 0.5), e_str=1.6)

    L, B, D = _yacht_hull(hull_white, teak)
    deck_z = D + 0.12

    # ---- lofted single-deck coachroof (flows out of the hull) ----
    yf, ya, roof_z = _yacht_cabin(deck_z, cabin, gl)
    salon_y = (yf + ya) / 2.0
    sw = 2.0

    # ---- low wide faired hardtop over the cockpit (single level, no tower) ----
    htL = 3.4
    box("hardtop", 4.4, htL, 0.16, (0, ya - htL / 2 + 0.2, roof_z), cabin, bevel=0.14, smooth=True)
    for sgn in (-1, 1):              # faired arch fins (not spindly posts)
        box("arch_fin", 0.14, 0.6, roof_z - deck_z, (sgn * 1.95, ya - htL + 0.6, deck_z + (roof_z - deck_z) / 2), cabin, bevel=0.06)
    cyl("radar_dome", 0.3, 0.24, (0, ya - htL + 0.7, roof_z + 0.22), mat("Radar", (0.9, 0.91, 0.93), rough=0.4), verts=18, r2=0.34)

    # ---- foredeck: sun pad + windlass + bow pulpit ----
    box("sunpad", 2.2, 2.0, 0.26, (0, yf + 1.9, deck_z + 0.14), fabric, bevel=0.1, smooth=True)
    cyl("windlass", 0.2, 0.3, (0, yf + 3.8, deck_z + 0.15), chrome, verts=16)
    box("anchor_roller", 0.3, 0.6, 0.18, (0, L / 2 - 0.5, deck_z + 0.05), chrome, bevel=0.03)
    railing((0, yf + 3.0, deck_z + 0.2), math.pi / 2, 1.7, 0.7, chrome)

    # ---- cockpit (U-settee) + boarding swim platform ----
    box("cockpit_sole", 4.6, 3.2, 0.1, (0, ya - 1.7, deck_z), teak, bevel=0.0)
    box("ckt_seat", 4.0, 0.8, 0.5, (0, ya - 3.0, deck_z + 0.25), fabric, bevel=0.06, smooth=True)
    for sgn in (-1, 1):
        box("ckt_seat_s", 0.7, 1.8, 0.5, (sgn * 1.9, ya - 2.1, deck_z + 0.25), fabric, bevel=0.06, smooth=True)
    box("ckt_table", 1.4, 0.85, 0.06, (0, ya - 1.8, deck_z + 0.62), teak, bevel=0.03)
    cyl("ckt_leg", 0.05, 0.6, (0, ya - 1.8, deck_z + 0.3), chrome, verts=10)
    box("swim_platform", B - 1.4, 1.8, 0.14, (0, -L / 2 - 0.5, 1.35), teak, bevel=0.04)
    box("transom", B - 0.8, 0.12, deck_z - 1.35, (0, -L / 2 + 0.15, (1.35 + deck_z) / 2), hull_white, bevel=0.03)

    # ---- hull portholes ----
    for sgn in (-1, 1):
        for k in range(4):
            yy = -4.0 + k * 2.0
            cyl("porthole", 0.24, 0.08, (sgn * (B / 2 - 0.3), yy, 1.7), chrome, rot=(0, math.pi / 2, 0), verts=18)
            cyl("porthole_g", 0.17, 0.06, (sgn * (B / 2 - 0.26), yy, 1.7), gl, rot=(0, math.pi / 2, 0), verts=18)

    # ---- INTERIOR: salon (single deck, helm forward) ----
    box("salon_sole", 4.0, (yf - ya) - 0.3, 0.05, (0, salon_y, deck_z + 0.03), teak, bevel=0.0)
    box("helm", 2.4, 0.8, 1.0, (0, yf - 0.9, deck_z + 0.5), console_m, bevel=0.04)
    box("helm_dash", 2.0, 0.06, 0.45, (0, yf - 1.3, deck_z + 1.0), screen_m, rot=(0.3, 0, 0), bevel=0.02)
    cyl("helm_wheel", 0.26, 0.06, (0.5, yf - 1.35, deck_z + 0.9), chrome, rot=(math.radians(72), 0, 0), verts=20)
    box("helm_seat", 0.7, 0.7, 0.5, (-0.6, yf - 1.8, deck_z + 0.45), fabric, bevel=0.06, smooth=True)
    rug((-0.2, salon_y - 0.6, deck_z), 0.0, 2.6, 2.4, (0.25, 0.22, 0.2))
    sofa((-sw + 0.4, salon_y - 0.6, deck_z), math.pi / 2, 2.8, mat("SalonSofa", (0.86, 0.83, 0.76), rough=0.8))
    sofa((sw - 0.4, salon_y - 0.6, deck_z), -math.pi / 2, 2.8, mat("SalonSofa", (0.86, 0.83, 0.76), rough=0.8))
    coffee_table((0, salon_y - 0.6, deck_z), 0.0, teak, chrome)
    kitchen_run((0, ya + 0.6, deck_z), 0.0, 3.0, pbr("Galley", "tropic_wood", tile=1.4), mat("GalleyTop", (0.1, 0.11, 0.13), rough=0.2, metal=0.3), upper=False)
    pendant((0, salon_y - 0.6, roof_z - 0.1), 0.35, (1.0, 0.9, 0.72), 0.12)
    ceil_light((0, salon_y + 0.8, roof_z - 0.1), 0.0, 1.4, (0.96, 0.92, 0.82), 2.6)


# ===========================================================================
#  BUILDING 4 — Gas station + convenience store (textured, polished)
# ===========================================================================

def build_gas_station():
    stucco = pbr("GasStucco", "concrete034", tile=2.5, normal=0.6)
    brick = pbr("GasBrick", "temple_stone", tile=1.6)
    steel = pbr("GasSteel", "metalplates006", tile=1.3, metal=0.6, rough_fac=0.7)
    panel = mat("GasPanel", (0.93, 0.94, 0.93), rough=0.4)
    red = mat("GasRed", (0.82, 0.16, 0.14), rough=0.45)
    gl = glass("GasGlass", (0.55, 0.66, 0.7), 0.22)
    tile = pbr("GasTile", "pavingstones070", tile=1.4, rough=0.4)
    glow = mat("GasGlow", (1.0, 0.95, 0.7), rough=0.4, emission=(1.0, 0.95, 0.7), e_str=3.0)
    asphalt = pbr("GasAsphalt", "asphalt010", tile=6.0)

    box("forecourt", 30, 22, 0.2, (0, 4, -0.1), asphalt, bevel=0.0)
    # painted lane markings
    for lx in (-7, 7):
        box("lane_paint", 0.16, 8, 0.02, (lx, -1, 0.01), mat("LanePaint", (0.85, 0.85, 0.8), rough=0.6), bevel=0.0)

    # ---- store ----
    SL, SD, SH = 10.0, 7.5, 3.8
    cy0 = 8.5
    xL, xR = -SL / 2, SL / 2
    yF, yB = cy0 - SD / 2, cy0 + SD / 2
    box("store_floor", SL - 0.4, SD - 0.4, 0.06, (0, cy0, 0.03), tile, bevel=0.0)
    box("store_roofslab", SL + 0.5, SD + 0.5, 0.3, (0, cy0, SH - 0.15), panel, bevel=0.03)
    wall("gs_front", SL, SH, 0.25, (0, yF, 0), 0.0, panel,
         [{"cx": -3.0, "w": 2.8, "h": 2.9, "sill": 0.3, "kind": "glass"},
          {"cx": 0.7, "w": 1.6, "h": 2.5, "sill": 0, "kind": "glass"},
          {"cx": 3.4, "w": 2.4, "h": 2.9, "sill": 0.3, "kind": "glass"}], gl, steel)
    wall("gs_back", SL, SH, 0.25, (0, yB, 0), 0.0, brick,
         [{"cx": 3.2, "w": 1.2, "h": 2.3, "sill": 0, "kind": "door"},
          {"cx": -2.6, "w": 1.4, "h": 1.2, "sill": 1.7, "kind": "glass"}], gl, steel)
    for x, yaw in ((xL, math.pi / 2), (xR, math.pi / 2)):
        wall("gs_side", SD, SH, 0.25, (x, cy0, 0), yaw, stucco,
             [{"cx": -1.6, "w": 1.2, "h": 1.3, "sill": 1.5, "kind": "glass"}], gl, steel)
    parapet((0, cy0, SH), 0.0, SL + 0.5, SD + 0.5, 0.7, stucco, red)
    # fascia sign band
    box("gs_fascia", SL + 0.2, 0.3, 1.0, (0, yF - 0.2, SH + 0.35), red, bevel=0.03)
    sign_panel("gs_store_sign", 5.0, 0.7, (0, yF - 0.38, SH + 0.35), 0.0, red, glow,
               [(-1.6, 0, 0.5, 0.45), (-0.5, 0, 0.5, 0.45), (0.6, 0, 0.5, 0.45), (1.7, 0, 0.5, 0.45)])

    # ---- canopy ----
    cz = 4.8
    canL, canD = 12.0, 7.0
    cany = -1.5
    box("canopy_slab", canL, canD, 0.55, (0, cany, cz + 0.28), panel, bevel=0.04)
    box("canopy_fascia", canL + 0.25, canD + 0.25, 0.42, (0, cany, cz + 0.3), red, bevel=0.04)
    box("canopy_under", canL - 0.35, canD - 0.35, 0.1, (0, cany, cz - 0.02), panel, bevel=0.02)
    for cxp in (-4.6, 4.6):
        column("canopy_col", 0.3, cz, (cxp, cany, 0), steel, square=True, bevel=0.04)
        box("col_base", 1.0, 1.0, 0.32, (cxp, cany, 0.16), mat("ColBase", (0.18, 0.18, 0.2), rough=0.8), bevel=0.03)
    for lx in (-3.8, 0, 3.8):
        for ly in (-1.8, 1.8):
            box("can_light", 0.65, 0.65, 0.08, (lx, cany + ly, cz - 0.06), glow, bevel=0.01)

    # ---- pumps + islands ----
    pump_body = mat("PumpBody", (0.93, 0.93, 0.91), rough=0.45)
    pump_screen = mat("PumpScreen", (0.1, 0.5, 0.45), rough=0.2, emission=(0.1, 0.5, 0.45), e_str=1.5)
    for px in (-3.2, 3.2):
        box("pump_island", 2.4, 1.1, 0.18, (px, cany, 0.09), pbr("Island", "pavingstones070", tile=1.0), bevel=0.04)
        gas_pump((px - 0.55, cany, 0.18), 0.0, pump_body, pump_screen)
        gas_pump((px + 0.55, cany, 0.18), math.pi, pump_body, pump_screen)
        for bx in (-1.0, 1.0):  # bollards
            cyl("bollard", 0.12, 0.8, (px + bx, cany - 0.7, 0.4), mat("Bollard", (0.85, 0.7, 0.1), rough=0.6), verts=12)

    # ---- forecourt props: pylon sign, trash, air pump ----
    cyl("pylon_pole", 0.22, 7.5, (-12, -4, 3.75), steel, verts=14)
    box("pylon_sign", 2.8, 0.45, 3.4, (-12, -4, 8.5), red, bevel=0.05)
    sign_panel("pylon_face", 2.4, 3.0, (-12, -4.24, 8.5), 0.0, panel, glow,
               [(0, 0.8, 1.5, 0.55), (0, -0.2, 1.7, 0.45), (0, -1.0, 1.7, 0.45)])
    box("trash", 0.6, 0.6, 1.0, (5.2, cany + 2.5, 0.5), steel, bevel=0.04)
    box("airpump", 0.5, 0.4, 1.3, (8.5, 2, 0.65), red, bevel=0.04)

    # ---- INTERIOR ----
    reception_desk((-3.0, yF + 1.4, 0), 0.0, 2.6, pbr("StoreCounter", "planks021", tile=1.5), mat("CounterTop", (0.2, 0.22, 0.24), rough=0.3))
    shelf_unit((-1.2, cy0 + 0.5, 0), 0.0, 5.0, mat("ShelfMetal", (0.7, 0.71, 0.72), rough=0.5, metal=0.4), stock=True)
    shelf_unit((1.8, cy0 + 0.5, 0), 0.0, 5.0, mat("ShelfMetal", (0.7, 0.71, 0.72), rough=0.5, metal=0.4), stock=True)
    cooler((-1.0, yB - 0.6, 0), 0.0, 3.4, steel)
    ceil_light((0, cy0 - 1.6, SH - 0.18), 0.0, 1.8, (1.0, 0.97, 0.9), 4.0)
    ceil_light((0, cy0 + 1.6, SH - 0.18), 0.0, 1.8, (1.0, 0.97, 0.9), 4.0)


# ===========================================================================
#  BUILDING 5 — Luxury gated villa compound (pool, backyard, many rooms)
# ===========================================================================

def build_villa():
    stucco = pbr("VillaStucco", "concrete034", tile=3.0, rough_fac=0.9, normal=0.5)
    wood = pbr("VillaWood", "tropic_wood", tile=1.5)
    stone = pbr("VillaStone", "temple_stone", tile=2.0)
    deck_wood = pbr("VillaDeck", "planks021", tile=1.3)
    marble = pbr("VillaMarble", "pavingstones070", tile=2.0, rough=0.25)
    lawn = pbr("VillaLawn", "grass_tropic", tile=4.0)
    steel = mat("VillaSteel", (0.28, 0.29, 0.31), rough=0.4, metal=0.6)
    gl = glass("VillaGlass", (0.55, 0.68, 0.72), 0.18, rough=0.03)
    water = mat("PoolWater", (0.16, 0.58, 0.72), rough=0.05, alpha=0.8, emission=(0.1, 0.42, 0.55), e_str=0.6)
    floor_up = pbr("VillaUpFloor", "planks021", tile=1.5)

    # plot
    PLOT_L, PLOT_D = 46.0, 44.0
    box("villa_lawn", PLOT_L, PLOT_D, 0.16, (0, 4, -0.08), lawn, bevel=0.0)
    perimeter_wall((0, 4, 0.0), 0.0, PLOT_L, PLOT_D, 2.4, stucco, stone, gate_w=5.5)

    # paved driveway + entry path
    box("driveway", 6.0, 16, 0.06, (0, -12, 0.02), pbr("Drive", "pavingstones070", tile=2.0), bevel=0.0)

    # ---- main house ----
    L, D = 20.0, 13.0
    f1, f2 = 3.4, 3.2
    t = 0.26
    hy = 1.0            # house centre Y (set back toward the front)
    xL, xR, yF, yB = -L / 2, L / 2, hy - D / 2, hy + D / 2
    box("villa_pod", L + 1.6, D + 1.6, 0.5, (0, hy, -0.25), stone, bevel=0.05)
    box("villa_f1", L - 2 * t, D - 2 * t, 0.06, (0, hy, 0.05), marble, bevel=0.0)
    box("villa_f2slab", L, D, 0.3, (0, hy, f1 - 0.15), stone, bevel=0.02)
    box("villa_f2", L - 2 * t, D - 2 * t, 0.06, (0, hy, f1 + 0.03), floor_up, bevel=0.0)

    # ground floor walls — glazed rear (pool side, +Y), entrance front (-Y)
    wall("v_f1f", L, f1, t, (0, yF, 0), 0.0, stucco,
         [{"cx": 0, "w": 2.0, "h": 2.5, "sill": 0, "kind": "door"},
          {"cx": -5, "w": 2.6, "h": 1.6, "sill": 1.0, "kind": "glass"},
          {"cx": 5, "w": 2.6, "h": 1.6, "sill": 1.0, "kind": "glass"},
          {"cx": -8.2, "w": 1.6, "h": 1.6, "sill": 1.0, "kind": "glass"},
          {"cx": 8.2, "w": 1.6, "h": 1.6, "sill": 1.0, "kind": "glass"}], gl, steel)
    wall("v_f1b", L, f1, t, (0, yB, 0), 0.0, stucco,
         [{"cx": -6.5, "w": 4.0, "h": 2.8, "sill": 0, "kind": "glass"},
          {"cx": -0.5, "w": 3.0, "h": 2.8, "sill": 0, "kind": "glass"},
          {"cx": 6.0, "w": 4.0, "h": 2.8, "sill": 0, "kind": "glass"}], gl, steel)
    for x, yaw in ((xL, math.pi / 2), (xR, math.pi / 2)):
        wall("v_f1s", D, f1, t, (x, hy, 0), yaw, stucco,
             [{"cx": -3, "w": 1.8, "h": 1.7, "sill": 0.9, "kind": "glass"},
              {"cx": 3, "w": 1.8, "h": 1.7, "sill": 0.9, "kind": "glass"}], gl, steel)
    # wood-clad accent on the entrance side
    box("v_clad", 4.0, t + 0.06, f1 - 0.2, (4, yF - 0.02, f1 / 2 - 0.1), wood, bevel=0.0)

    # second floor — bedroom glazing + balconies
    wall("v_f2f", L, f2, t, (0, yF, f1), 0.0, stucco,
         [{"cx": -5, "w": 3.0, "h": 2.3, "sill": 0, "kind": "glass"},
          {"cx": 5, "w": 3.0, "h": 2.3, "sill": 0, "kind": "glass"},
          {"cx": 0, "w": 1.6, "h": 1.5, "sill": 0.9, "kind": "glass"}], gl, steel)
    wall("v_f2b", L, f2, t, (0, yB, f1), 0.0, stucco,
         [{"cx": -6, "w": 3.0, "h": 2.3, "sill": 0, "kind": "glass"},
          {"cx": 0, "w": 2.4, "h": 2.3, "sill": 0, "kind": "glass"},
          {"cx": 6, "w": 3.0, "h": 2.3, "sill": 0, "kind": "glass"}], gl, steel)
    for x, yaw in ((xL, math.pi / 2), (xR, math.pi / 2)):
        wall("v_f2s", D, f2, t, (x, hy, f1), yaw, stucco,
             [{"cx": -3, "w": 1.6, "h": 1.5, "sill": 1.0, "kind": "glass"},
              {"cx": 3, "w": 1.6, "h": 1.5, "sill": 1.0, "kind": "glass"}], gl, steel)

    # flat roof + deep overhang + fascia
    box("villa_roof", L + 2.0, D + 2.0, 0.32, (0, hy, f1 + f2 - 0.05), stucco, bevel=0.03)
    box("roof_fascia", L + 2.1, D + 2.1, 0.14, (0, hy, f1 + f2 - 0.24), wood, bevel=0.02)

    # rear cantilevered balcony (overlooking the pool)
    box("balcony", L * 0.7, 2.4, 0.16, (0, yB + 1.2, f1), deck_wood, bevel=0.02)
    railing((0, yB + 2.3, f1 + 0.08), 0.0, L * 0.7, 1.05, steel, gmat=gl)
    for sgn in (-1, 1):
        railing((sgn * L * 0.35, yB + 1.2, f1 + 0.08), math.pi / 2, 2.2, 1.05, steel, gmat=gl)

    # ---- entry portico + steps + stone base (luxury front) ----
    for i in range(3):
        box("entry_step", 6.0 - 0.5 * i, 1.1, 0.18, (0, yF - 1.7 + 0.45 * i, 0.09 + i * 0.18), stone, bevel=0.02)
    box("portico_roof", 6.4, 3.0, 0.22, (0, yF - 1.5, f1 - 0.2), stucco, bevel=0.03)
    for cxp in (-2.6, 2.6):
        column("portico_col", 0.15, f1 - 0.3, (cxp, yF - 2.5, 0.0), stone, square=True)
    box("pivot_door", 1.7, 0.1, 2.4, (0, yF - 0.02, 1.2), deck_wood, bevel=0.02)
    box("v_stone_base", L + 0.1, t + 0.08, 1.1, (0, yF - 0.02, 0.55), stone, bevel=0.0)
    for px in (-3.8, 3.8):
        planter((px, yF - 1.8, 0.0), 0.0, mat("EntryPlant", (0.16, 0.42, 0.2), rough=0.6), w=0.7)

    # ---- loggia: covered outdoor terrace between house and pool ----
    log_y = yB + 4.2
    box("loggia_floor", L * 0.85, 6.4, 0.1, (0, log_y, 0.04), pbr("LoggiaPave", "pavingstones070", tile=1.8), bevel=0.0)
    box("loggia_roof", L * 0.9, 6.8, 0.22, (0, log_y, 3.2), wood, bevel=0.03)
    for cxp in (-L * 0.38, L * 0.38):
        for cyp in (log_y - 2.8, log_y + 2.8):
            column("loggia_col", 0.14, 3.1, (cxp, cyp, 0.0), stone, square=True)
    sofa((-4.0, log_y + 0.6, 0), math.pi, 3.2, mat("OutSofa", (0.78, 0.74, 0.66), rough=0.85))
    coffee_table((-4.0, log_y - 0.8, 0), 0.0, wood, steel)
    rug((-4.0, log_y, 0), 0.0, 3.6, 2.6, (0.42, 0.37, 0.3))
    dining_set((4.5, log_y, 0), 0.0, 6, deck_wood, mat("OutChair", (0.3, 0.3, 0.32), rough=0.6))
    pendant((4.5, log_y, 3.1), 0.5, (1.0, 0.85, 0.6))

    # ---- backyard: big pool + loungers + planting ----
    pool_y = log_y + 7.5
    pool_hl, pool_hw, mg = 6.5, 2.5, 0.55           # pool half-len(X), half-wid(Y), deck clearance
    pd = pbr("PoolDeck", "pavingstones070", tile=1.8)
    # paved deck as a FRAME around the pool (leaves the opening clear so water shows)
    box("pool_deck_b", L + 8, 3.0, 0.12, (0, pool_y + pool_hw + mg + 1.5, 0.04), pd, bevel=0.0)   # behind
    box("pool_deck_f", L + 8, 1.6, 0.12, (0, pool_y - pool_hw - mg - 0.8, 0.04), pd, bevel=0.0)   # in front (meets loggia)
    for sx in (-1, 1):                                                                            # sides
        box("pool_deck_s", 7.0, 2 * (pool_hw + mg), 0.12, (sx * (pool_hl + mg + 3.5), pool_y, 0.04), pd, bevel=0.0)
    pool((0, pool_y, 0.0), 0.0, 13.0, 5.0, water, stone, depth=1.4)
    lf = pbr("LoungerFrame", "tropic_wood", tile=1.0)
    lc = mat("LoungerCush", (0.92, 0.9, 0.84), rough=0.85)
    for lx in (-4.5, -1.5, 1.5, 4.5):
        lounger((lx, pool_y + 3.7, 0.0), math.pi, lf, lc)
    for px in (xL - 3, xR + 3):
        planter((px, pool_y, 0.0), 0.0, mat("VillaPalm", (0.16, 0.42, 0.2), rough=0.6), w=1.0)
        indoor_plant((px, pool_y - 4, 0.0), 1.9)

    # ====== INTERIOR ground: living + kitchen + dining (richly furnished) ======
    warm_sofa = mat("VillaSofa", (0.82, 0.78, 0.7), rough=0.85)
    rug((-5.5, hy - 1.2, 0), 0.0, 4.8, 3.6, (0.36, 0.3, 0.26))
    sofa((-5.5, hy - 3.0, 0), 0.0, 3.6, warm_sofa)
    sofa((-8.6, hy + 0.0, 0), -math.pi / 2, 2.8, warm_sofa)
    coffee_table((-5.5, hy - 1.2, 0), 0.0, wood, steel)
    tv_unit((-5.5, yB - 0.25, 0), math.pi, 3.0, deck_wood)
    gallery_wall((-5.5, yB - 0.2, 2.0), math.pi, 3)
    floor_lamp((-8.8, hy - 2.8, 0))
    indoor_plant((-9.0, hy - 3.4, 0), 1.6)
    curtains((-5.5, yF + 0.25, 0), 0.0, 3.2, f1 - 0.2, (0.72, 0.66, 0.58))
    pendant((-5.5, hy - 1.2, f1 - 0.08), 0.7, (1.0, 0.88, 0.66))
    # kitchen (right-back) + island + stools
    kitchen_run((6.0, yB - 0.55, 0), 0.0, 5.0, deck_wood, mat("VillaCounter", (0.16, 0.17, 0.18), rough=0.2, metal=0.2))
    kitchen_island((6.0, hy - 0.6, 0), 0.0, 3.0, wood, mat("VillaCounter", (0.16, 0.17, 0.18), rough=0.2, metal=0.2))
    for cx in (5.0, 6.0, 7.0):
        bar_stool((cx, hy - 1.7, 0), 0.0, mat("StoolSeat", (0.32, 0.22, 0.16), rough=0.6))
    box("fridge", 0.9, 0.7, 1.95, (3.3, yB - 0.6, 0.97), mat("Fridge", (0.72, 0.74, 0.77), rough=0.3, metal=0.7), bevel=0.03)
    pendant((5.2, hy - 0.6, f1 - 0.08), 0.45, (1.0, 0.9, 0.7), 0.1)
    pendant((6.8, hy - 0.6, f1 - 0.08), 0.45, (1.0, 0.9, 0.7), 0.1)
    # dining (right-front)
    dining_set((7.0, hy + 2.6, 0), 0.0, 6, wood, mat("DineChair", (0.35, 0.28, 0.2), rough=0.6))
    pendant((7.0, hy + 2.6, f1 - 0.08), 0.6, (1.0, 0.85, 0.6))
    indoor_plant((9.2, hy + 4.2, 0), 1.5)
    for lx in (-5.5, 6.5):
        ceil_light((lx, hy + 1.8, f1 - 0.16), 0.0, 1.4, (1.0, 0.95, 0.85), 2.0)

    # interior stair to upper floor (front-right corner)
    stairs((xR - 1.4, hy - 3.0, 0.0), 0.0, 1.3, f1, 3.9, wood, wood)
    railing((xR - 0.7, hy - 3.0, f1), math.pi / 2, 3.7, 1.0, steel, gmat=gl)

    # ====== INTERIOR upstairs: master suite + 2 bedrooms ======
    wall("v_up1", D - 2 * t, f2 - 0.4, 0.14, (-3.5, hy, f1 + 0.06), math.pi / 2, stucco,
         [{"cx": 1.5, "w": 1.0, "h": 2.2, "sill": 0, "kind": "door"}])
    wall("v_up2", D - 2 * t, f2 - 0.4, 0.14, (3.5, hy, f1 + 0.06), math.pi / 2, stucco,
         [{"cx": 1.5, "w": 1.0, "h": 2.2, "sill": 0, "kind": "door"}])
    bedf = pbr("VillaBedFrame", "tropic_wood", tile=1.0)
    sheet = mat("VillaSheet", (0.9, 0.88, 0.84), rough=0.85)
    # master (left)
    rug((-7.0, hy + 0.6, f1 + 0.06), 0.0, 4.2, 3.6, (0.32, 0.28, 0.24))
    king_bed((-7.0, hy + 1.6, f1 + 0.06), math.pi, bedf, sheet, wood)
    nightstand((-9.3, hy + 2.3, f1 + 0.06), 0.0, wood)
    nightstand((-4.7, hy + 2.3, f1 + 0.06), 0.0, wood)
    dresser((-7.0, hy - 3.6, f1 + 0.06), math.pi, deck_wood)
    wall_art((-7.0, yB - 0.2, f1 + 2.0), math.pi, 1.6, 1.1, (0.3, 0.4, 0.45))
    curtains((-7.0, yF + 0.25, f1 + 0.06), 0.0, 3.0, f2 - 0.3, (0.72, 0.66, 0.58))
    pendant((-7.0, hy + 0.6, f1 + f2 - 0.1), 0.6, (1.0, 0.88, 0.66))
    # bedroom 2 (centre)
    rug((0.0, hy + 0.9, f1 + 0.06), 0.0, 3.2, 2.8, (0.4, 0.34, 0.3))
    bed((0.0, hy + 1.7, f1 + 0.06), math.pi, bedf, sheet)
    nightstand((-1.2, hy + 2.4, f1 + 0.06), 0.0, wood)
    dresser((0.0, hy - 3.4, f1 + 0.06), math.pi, deck_wood)
    wall_art((0.0, yB - 0.2, f1 + 2.0), math.pi, 1.1, 0.8, (0.62, 0.3, 0.25))
    # bedroom 3 (right)
    rug((7.0, hy + 0.9, f1 + 0.06), 0.0, 3.2, 2.8, (0.34, 0.4, 0.36))
    bed((7.0, hy + 1.7, f1 + 0.06), math.pi, bedf, sheet)
    nightstand((5.8, hy + 2.4, f1 + 0.06), 0.0, wood)
    wardrobe((8.6, hy - 3.4, f1 + 0.06), 0.0, wood)
    for lx in (-7, 0, 7):
        ceil_light((lx, hy + 0.9, f1 + f2 - 0.16), 0.0, 1.4, (1.0, 0.95, 0.85), 2.0)


# ===========================================================================
#  export + preview render
# ===========================================================================

def export_glb(name):
    os.makedirs(BUILD_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in _parts:
        obj.select_set(True)
    if _parts:
        bpy.context.view_layer.objects.active = _parts[0]
    path = os.path.join(BUILD_DIR, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_tangents=False,
                              export_image_format="JPEG", export_image_quality=85)
    print("[bld] exported", path, "(%d parts)" % len(_parts))


def render_views(name, views, lights):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.render.resolution_x = 1000
    scene.render.resolution_y = 660
    world = bpy.data.worlds.new("W_" + name)
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.18, 0.24, 0.32, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    sd = bpy.data.lights.new("Sun", "SUN")
    sd.energy = 3.4
    sd.angle = math.radians(2.0)
    so = bpy.data.objects.new("Sun", sd)
    scene.collection.objects.link(so)
    so.rotation_euler = (math.radians(50), math.radians(14), math.radians(40))
    for (lx, ly, lz, e, col) in lights:
        ld = bpy.data.lights.new("Pt", "POINT")
        ld.energy = e
        ld.color = col
        ld.shadow_soft_size = 0.7
        lo = bpy.data.objects.new("Pt", ld)
        scene.collection.objects.link(lo)
        lo.location = (lx, ly, lz)
    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    for (loc, target, label) in views:
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = "/tmp/dv_bld_%s_%s.png" % (name, label)
        bpy.ops.render.render(write_still=True)
        print("[bld] rendered", scene.render.filepath)


BUILDINGS = {
    "hospital": (build_hospital,
                 [((46, -40, 24), (0, -2, 6), "ext"),
                  ((-15.5, 0.0, 1.7), (16, 0.2, 1.55), "int")],
                 [(-10, 0, 3.3, 380, (0.92, 0.95, 1.0)), (0, 0, 3.3, 380, (0.92, 0.95, 1.0)),
                  (10, 0, 3.3, 380, (0.92, 0.95, 1.0)), (-1.5, 0, 3.3, 300, (1.0, 0.95, 0.85))]),
    "skyscraper": (build_skyscraper,
                   [((40, -46, 26), (0, 0, 15), "ext"),
                    ((6.5, -6.5, 2.6), (-4.0, -1.0, 2.0), "lobby")],
                   [(0, -2, 5.8, 600, (0.95, 0.96, 1.0)), (5, 0, 5.0, 420, (0.95, 0.96, 1.0)),
                    (-5, 0, 5.0, 420, (0.95, 0.96, 1.0))]),
    "yacht": (build_yacht,
              [((22, -16, 8.5), (0, 0, 3.0), "ext"),
               ((14, -14, 5.6), (-1, 2, 3.0), "bow"),
               ((0.5, 0.0, 34), (0, 0, 3), "top"),
               ((1.8, 2.2, 3.8), (-0.8, -2.6, 3.3), "salon")],
              [(0, -0.4, 4.3, 120, (0.96, 0.92, 0.82)), (0, -2.8, 4.3, 90, (0.96, 0.92, 0.82)),
               (0, 2.9, 4.3, 90, (0.96, 0.92, 0.82)), (0, -6, 3.4, 80, (0.95, 0.95, 1.0))]),
    "gas_station": (build_gas_station,
                    [((22, -20, 13), (0, 4, 3), "ext"),
                     ((3.4, 5.2, 1.7), (-2.0, 12.0, 1.5), "store")],
                    [(0, 8.5, 3.3, 340, (1.0, 0.97, 0.9)), (0, 7, 3.3, 280, (1.0, 0.97, 0.9))]),
    "villa": (build_villa,
              [((40, -40, 27), (0, 2, 3.0), "ext"),
               ((30, 36, 17), (0, 13, 2.0), "pool"),
               ((6.5, -4.6, 1.7), (-6.0, 2.5, 1.3), "living"),
               ((-4.2, -4.4, 5.2), (-8.0, 2.5, 4.7), "master")],
              [(-5.5, -0.2, 2.9, 300, (1.0, 0.94, 0.82)), (6.5, 0.5, 2.9, 300, (1.0, 0.94, 0.82)),
               (7.0, 3.6, 2.9, 220, (1.0, 0.9, 0.7)),
               (-7, 1.6, 5.6, 260, (1.0, 0.94, 0.82)), (3.5, 1.6, 5.6, 220, (1.0, 0.94, 0.82))]),
}


def main():
    only = os.environ.get("DV_ONLY", "").strip()
    wanted = [s.strip() for s in only.split(",") if s.strip()] or list(BUILDINGS.keys())
    for name in wanted:
        builder, views, lights = BUILDINGS[name]
        print("\n=== building:", name, "===")
        reset_scene()
        builder()
        export_glb(name)
        render_views(name, views, lights)


main()
