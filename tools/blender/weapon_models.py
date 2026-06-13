"""Duelverse weapon model pipeline (source of truth for assets/models/weapons/*.glb).

Builds the four duel weapons (ar, shotgun, smg, sniper) as hard-surface,
profile-driven meshes per the premium 3D art direction spec, renders preview
stills to /tmp/dv_weapon_<id>_<view>.png, and exports glbs.

Run:  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/weapon_models.py

Conventions (must match CharacterFactory.gun / player.gd / viewmodel.gd):
  * Blender Z-up here; glTF export converts to Godot Y-up.
  * Muzzle points +Y in Blender == -Z in Godot.
  * Origin at the mount point (roughly above the grip); bore line near z=0.01.
  * Overall length ~0.7-1.1 so the viewmodel muzzle offset (-Z * 0.45) and the
    third-person mount at (0.12, 0.86, -0.48) keep working.
  * Emissive materials are named "Accent" / "Cell" and authored white;
    CharacterFactory tints them per weapon with def.tint at runtime.
"""
import math
import os

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
WEAPONS_DIR = os.path.join(ROOT, "assets", "models", "weapons")

_parts: list = []


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _parts.clear()


# --- materials --------------------------------------------------------------

def mat(name, color, rough=0.7, metal=0.0, emission=None, e_str=1.5):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = e_str
    return m


def gun_mats():
    """Shared weapon material set. Modest metallic: full metal albedo goes
    black in Godot without reflection probes."""
    return {
        "metal": mat("GunMetal", (0.085, 0.09, 0.115), rough=0.38, metal=0.55),
        "steel": mat("GunSteel", (0.34, 0.37, 0.42), rough=0.3, metal=0.65),
        "polymer": mat("Polymer", (0.15, 0.16, 0.185), rough=0.62, metal=0.05),
        "dark": mat("PolymerDark", (0.10, 0.105, 0.13), rough=0.72),
        "rubber": mat("Rubber", (0.035, 0.035, 0.042), rough=0.95),
        "wood": mat("Wood", (0.23, 0.115, 0.045), rough=0.55),
        # Accent/Cell are tinted at runtime by CharacterFactory (def.tint)
        "accent": mat("Accent", (0.9, 0.9, 0.9), rough=0.5, emission=(1, 1, 1), e_str=2.0),
        "cell": mat("Cell", (0.9, 0.9, 0.9), rough=0.4, emission=(1, 1, 1), e_str=3.0),
        "optic": mat("Optic", (0.04, 0.07, 0.09), rough=0.08, metal=0.3),
    }


# --- mesh helpers -----------------------------------------------------------

def _finish(obj, material, name, smooth):
    obj.name = name
    obj.data.materials.append(material)
    for p in obj.data.polygons:
        p.use_smooth = smooth
    _parts.append(obj)
    return obj


def _bevel(obj, width, segments=2):
    b = obj.modifiers.new("Bevel", "BEVEL")
    b.width = width
    b.segments = segments
    b.limit_method = "ANGLE"
    b.angle_limit = math.radians(40)
    wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.keep_sharp = True


def profile(name, material, pts, width, x=0.0, bevel=0.006):
    """Hard-surface solid built from a side-view outline.

    pts: (y, z) outline of the part as seen from the side (the way real guns
    are designed). Extruded along X to the given width and bevelled, so the
    silhouette comes from the reference profile instead of stacked boxes.
    """
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    verts = [bm.verts.new((x - width / 2.0, p[0], p[1])) for p in pts]
    face = bm.faces.new(verts)
    res = bmesh.ops.extrude_face_region(bm, geom=[face])
    bmesh.ops.translate(bm, vec=(width, 0, 0),
        verts=[v for v in res["geom"] if isinstance(v, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    _finish(obj, material, name, smooth=False)
    if bevel > 0.0:
        _bevel(obj, bevel)
    return obj


def box(name, material, size, loc, rot=(0, 0, 0), bevel=0.004):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.scale = size
    _finish(obj, material, name, smooth=False)
    if bevel > 0.0:
        b = obj.modifiers.new("Bevel", "BEVEL")
        b.width = bevel / max(min(size), 1e-4)  # bevel runs pre-scale
        b.segments = 2
    return obj


def cyl_y(name, material, r, length, loc, r2=None, verts=32):
    """Cylinder (or tapered cone when r2 differs) along +Y: barrels, tubes."""
    if r2 is None:
        r2 = r
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2,
        depth=length, location=loc, rotation=(-math.pi / 2, 0, 0))
    return _finish(bpy.context.active_object, material, name, smooth=True)


def cyl(name, material, r, depth, loc, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=r, depth=depth,
        location=loc, rotation=rot)
    return _finish(bpy.context.active_object, material, name, smooth=True)


def sphere(name, material, r, loc, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=r, location=loc)
    obj = _finish(bpy.context.active_object, material, name, smooth=True)
    obj.scale = scale
    return obj


def rod(name, material, p1, p2, r):
    a, b = Vector(p1), Vector(p2)
    mid, d = (a + b) / 2.0, b - a
    obj = cyl(name, material, r, d.length, mid)
    obj.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return obj


def bool_cut(obj, size, loc, rot=(0, 0, 0)):
    """Boolean-subtract a box from obj: brake slots, sight windows, ports."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    cutter = bpy.context.active_object
    cutter.scale = size
    bpy.ops.object.transform_apply(scale=True)
    mod = obj.modifiers.new("Cut", "BOOLEAN")
    mod.object = cutter
    mod.operation = "DIFFERENCE"
    bpy.context.view_layer.objects.active = obj
    # Booleans must apply before the bevel in the stack
    while obj.modifiers[0].name != "Cut":
        bpy.ops.object.modifier_move_up(modifier="Cut")
    bpy.ops.object.modifier_apply(modifier="Cut")
    bpy.data.objects.remove(cutter)


def trigger_group(m, y, z, guard_len=1.5, grip_pts=None, grip_w=0.040):
    """Trigger guard with a real hole, trigger blade, and (optionally) a
    hand-curved raked pistol grip whose profile is passed in."""
    bpy.ops.mesh.primitive_torus_add(major_radius=0.033, minor_radius=0.0045,
        major_segments=32, minor_segments=10, location=(0, y, z),
        rotation=(0, math.pi / 2, 0))
    guard = _finish(bpy.context.active_object, m["metal"], "TriggerGuard", smooth=True)
    guard.scale = (1.1, guard_len, 1.0)  # local x = world z, local y = world y
    box("Trigger", m["steel"], (0.007, 0.011, 0.030), (0, y + 0.012, z + 0.012),
        rot=(0.18, 0, 0), bevel=0.002)
    if grip_pts:
        profile("Grip", m["rubber"], grip_pts, grip_w, bevel=0.011)


def rail(m, y0, y1, z, width=0.046):
    """Picatinny top rail: base slab + repeated cross-slot ridges."""
    profile("Rail", m["metal"], [(y0, z), (y1, z), (y1, z + 0.012), (y0, z + 0.012)],
        width, bevel=0.003)
    y = y0 + 0.015
    while y < y1 - 0.015:
        box("RailSlot", m["dark"], (width + 0.002, 0.012, 0.006), (0, y, z + 0.011), bevel=0.0)
        y += 0.036


# --- weapons ----------------------------------------------------------------
# All profiles are authored in side view (y forward to muzzle, z up), the way
# the reference weapons are actually shaped. Bore line sits near z = 0.012.

def build_ar(m):
    """Modern AR-pattern carbine: flat-top upper, raked grip, curved mag,
    telescoping stock, holo sight."""
    # Upper receiver + slimmer handguard, one continuous body with a step
    profile("Upper", m["metal"], [
        (-0.145, -0.050), (0.155, -0.050), (0.175, -0.034), (0.43, -0.034),
        (0.445, -0.018), (0.445, 0.030), (0.43, 0.044), (0.175, 0.044),
        (0.155, 0.058), (-0.145, 0.058)], 0.076, bevel=0.007)
    rail(m, -0.135, 0.40, 0.058)
    # Lower receiver with integral mag well
    profile("Lower", m["metal"], [
        (-0.130, -0.048), (0.145, -0.048), (0.145, -0.072), (0.105, -0.082),
        (0.105, -0.106), (0.022, -0.106), (0.022, -0.080), (-0.025, -0.076),
        (-0.130, -0.064)], 0.070, bevel=0.006)
    # Curved 30-round magazine + emissive charge window
    profile("Mag", m["dark"], [
        (0.032, -0.100), (0.042, -0.160), (0.062, -0.220), (0.088, -0.272),
        (0.152, -0.250), (0.128, -0.200), (0.108, -0.150), (0.098, -0.100)],
        0.046, bevel=0.006)
    profile("MagPlate", m["rubber"], [
        (0.085, -0.275), (0.158, -0.252), (0.165, -0.268), (0.092, -0.292)],
        0.050, bevel=0.004)
    for side in (-1, 1):
        b = box("CellMagWin", m["cell"], (0.004, 0.085, 0.018),
            (side * 0.0235, 0.085, -0.175), rot=(-0.33, 0, 0), bevel=0.0)
    trigger_group(m, -0.030, -0.072, grip_pts=[
        (-0.075, -0.048), (-0.086, -0.085), (-0.097, -0.118), (-0.108, -0.152),
        (-0.152, -0.140), (-0.139, -0.105), (-0.126, -0.074), (-0.118, -0.048)])
    # Tapered barrel, low-profile gas block, slotted muzzle brake
    cyl_y("Barrel", m["metal"], 0.0135, 0.29, (0, 0.585, 0.012), r2=0.0110)
    box("GasBlock", m["metal"], (0.028, 0.032, 0.032), (0, 0.50, 0.014))
    box("FrontSight", m["metal"], (0.010, 0.016, 0.024), (0, 0.50, 0.042))
    brake = cyl_y("Brake", m["steel"], 0.019, 0.068, (0, 0.748, 0.012))
    bool_cut(brake, (0.06, 0.013, 0.022), (0, 0.736, 0.026))
    bool_cut(brake, (0.06, 0.013, 0.022), (0, 0.758, 0.026))
    cyl_y("Bore", m["rubber"], 0.0075, 0.006, (0, 0.781, 0.012))
    # Handguard vents + accent strips
    for side in (-1, 1):
        for i in range(3):
            box("Vent", m["dark"], (0.004, 0.046, 0.013),
                (side * 0.0385, 0.235 + i * 0.062, 0.012), bevel=0.0)
        box("AccentStrip", m["accent"], (0.003, 0.21, 0.006),
            (side * 0.0392, 0.325, 0.036), bevel=0.0)
    # Ejection port (right side) + charging handle + forward assist
    box("Port", m["dark"], (0.004, 0.072, 0.026), (0.0385, 0.055, 0.012), bevel=0.0)
    box("PortCover", m["steel"], (0.004, 0.072, 0.010), (0.0388, 0.055, -0.006), bevel=0.001)
    box("ChargingHandle", m["dark"], (0.052, 0.025, 0.012), (0, -0.135, 0.050))
    cyl("FwdAssist", m["steel"], 0.009, 0.012, (0.040, -0.085, 0.020),
        rot=(0, math.pi / 2, 0))
    # Buffer tube + telescoping stock + rubber butt pad
    cyl_y("BufferTube", m["metal"], 0.019, 0.20, (0, -0.235, 0.014))
    # M4-style sliding stock: comb over the tube, angled underside, toe notch
    profile("Stock", m["polymer"], [
        (-0.250, 0.040), (-0.378, 0.040), (-0.396, 0.020), (-0.398, -0.040),
        (-0.390, -0.072), (-0.356, -0.078), (-0.300, -0.048), (-0.258, -0.020),
        (-0.250, 0.000)], 0.056, bevel=0.008)
    profile("StockRib", m["dark"], [
        (-0.370, 0.0445), (-0.262, 0.0445), (-0.262, 0.030), (-0.370, 0.030)],
        0.060, bevel=0.003)
    profile("ButtPad", m["rubber"], [
        (-0.398, 0.036), (-0.412, 0.032), (-0.408, -0.070), (-0.392, -0.074)],
        0.058, bevel=0.004)
    # Holo sight: frame with a boolean window + emissive lens
    box("SightRiser", m["metal"], (0.045, 0.055, 0.014), (0, -0.045, 0.077))
    frame = box("SightFrame", m["metal"], (0.052, 0.050, 0.058), (0, -0.045, 0.112))
    bool_cut(frame, (0.038, 0.06, 0.042), (0, -0.045, 0.112))
    box("CellLens", m["cell"], (0.034, 0.004, 0.038), (0, -0.062, 0.112), bevel=0.0)


def build_shotgun(m):
    """Classic pump shotgun: steel receiver, vent-rib barrel, wood pump and
    stock, under-barrel magazine tube."""
    profile("Receiver", m["metal"], [
        (-0.105, -0.062), (0.155, -0.062), (0.170, -0.046), (0.170, 0.050),
        (0.155, 0.062), (-0.105, 0.062)], 0.082, bevel=0.009)
    box("LoadPort", m["dark"], (0.030, 0.075, 0.005), (0, 0.085, -0.062), bevel=0.0)
    box("EjectPort", m["dark"], (0.004, 0.078, 0.030), (0.0415, 0.035, 0.018), bevel=0.0)
    # Shell counter pips (left side)
    for i in range(3):
        box("CellPip", m["cell"], (0.004, 0.012, 0.020),
            (-0.0415, -0.02 + i * 0.045, 0.022), bevel=0.0)
    # Barrel with vent rib + posts, bead sight, under mag tube with cap
    cyl_y("Barrel", m["metal"], 0.0150, 0.56, (0, 0.45, 0.040), r2=0.0140)
    profile("VentRib", m["metal"], [
        (0.18, 0.060), (0.715, 0.060), (0.715, 0.068), (0.18, 0.068)],
        0.014, bevel=0.002)
    for i in range(5):
        box("RibPost", m["metal"], (0.010, 0.012, 0.008), (0, 0.225 + i * 0.115, 0.057), bevel=0.0)
    sphere("Bead", m["cell"], 0.0065, (0, 0.712, 0.074))
    cyl_y("MagTube", m["steel"], 0.0135, 0.45, (0, 0.385, -0.012))
    cyl_y("TubeCap", m["steel"], 0.0155, 0.022, (0, 0.617, -0.012))
    box("Clamp", m["metal"], (0.040, 0.022, 0.062), (0, 0.585, 0.014))
    # Ribbed wooden pump riding the tube + twin action bars
    profile("Pump", m["wood"], [
        (0.225, -0.048), (0.405, -0.048), (0.415, -0.032), (0.415, 0.008),
        (0.405, 0.022), (0.225, 0.022), (0.215, 0.008), (0.215, -0.032)],
        0.072, bevel=0.013)
    for i in range(4):
        box("PumpGroove", m["dark"], (0.074, 0.009, 0.052),
            (0, 0.252 + i * 0.044, -0.013), bevel=0.0)
    for side in (-1, 1):
        box("ActionBar", m["steel"], (0.005, 0.26, 0.012),
            (side * 0.038, 0.10, -0.012), bevel=0.001)
    trigger_group(m, -0.045, -0.075, guard_len=1.4)
    # Wooden buttstock with grip swell, comb, and rubber recoil pad
    profile("Stock", m["wood"], [
        (-0.105, 0.052), (-0.380, 0.010), (-0.400, 0.000), (-0.408, -0.112),
        (-0.360, -0.118), (-0.262, -0.095), (-0.190, -0.116), (-0.155, -0.126),
        (-0.124, -0.106), (-0.106, -0.064)], 0.062, bevel=0.012)
    profile("ButtPad", m["rubber"], [
        (-0.408, 0.004), (-0.424, 0.000), (-0.424, -0.110), (-0.408, -0.112)],
        0.064, bevel=0.005)
    # Accent spine: thin energy strip along the rib (sci-fi signature)
    box("AccentRib", m["accent"], (0.006, 0.50, 0.003), (0, 0.44, 0.0695), bevel=0.0)


def build_smg(m):
    """Compact suppressed SMG: stubby polymer receiver, fat can, energy mag,
    folding skeleton stock, mini red-dot."""
    profile("Receiver", m["polymer"], [
        (-0.165, -0.055), (0.195, -0.055), (0.210, -0.040), (0.210, 0.042),
        (0.190, 0.056), (-0.150, 0.056), (-0.165, 0.040)], 0.072, bevel=0.008)
    rail(m, -0.14, 0.18, 0.056, width=0.040)
    # Mag well bulge + emissive energy magazine (the SMG signature)
    profile("MagWell", m["dark"], [
        (0.010, -0.054), (0.105, -0.054), (0.105, -0.098), (0.010, -0.098)],
        0.060, bevel=0.006)
    profile("Mag", m["cell"], [
        (0.026, -0.095), (0.034, -0.175), (0.046, -0.255), (0.106, -0.243),
        (0.098, -0.170), (0.092, -0.095)], 0.042, bevel=0.005)
    profile("MagFrame", m["dark"], [
        (0.042, -0.258), (0.110, -0.245), (0.116, -0.268), (0.046, -0.282)],
        0.046, bevel=0.004)
    trigger_group(m, -0.045, -0.078, guard_len=1.4, grip_pts=[
        (-0.075, -0.054), (-0.086, -0.090), (-0.098, -0.125), (-0.110, -0.158),
        (-0.152, -0.146), (-0.139, -0.110), (-0.127, -0.080), (-0.119, -0.054)],
        grip_w=0.038)
    # Stub barrel + fat suppressor: end caps, heat-shield grooves, glow ring
    cyl_y("Barrel", m["metal"], 0.013, 0.05, (0, 0.235, 0.012))
    cyl_y("Can", m["dark"], 0.030, 0.21, (0, 0.355, 0.012))
    cyl_y("CanCapR", m["steel"], 0.0315, 0.016, (0, 0.262, 0.012))
    cyl_y("CanCapF", m["steel"], 0.0265, 0.018, (0, 0.458, 0.012))
    for i in range(3):
        cyl_y("CanGroove", m["rubber"], 0.0306, 0.007, (0, 0.305 + i * 0.045, 0.012))
    cyl_y("CellRing", m["cell"], 0.0308, 0.009, (0, 0.432, 0.012))
    cyl_y("Bore", m["rubber"], 0.009, 0.005, (0, 0.4665, 0.012))
    # Ejection port + charging handle + side accent slashes
    box("Port", m["dark"], (0.004, 0.060, 0.022), (0.0365, 0.10, 0.016), bevel=0.0)
    box("ChargingHandle", m["dark"], (0.014, 0.034, 0.010), (-0.040, 0.045, 0.045))
    for side in (-1, 1):
        for i in range(3):
            box("AccentSlash", m["accent"], (0.003, 0.012, 0.034),
                (side * 0.0365, -0.075 + i * 0.052, 0.005), rot=(0.4, 0, 0), bevel=0.0)
    # Mini red-dot
    box("DotRiser", m["metal"], (0.034, 0.040, 0.010), (0, -0.06, 0.073))
    dot = box("DotFrame", m["metal"], (0.040, 0.036, 0.040), (0, -0.06, 0.097))
    bool_cut(dot, (0.028, 0.044, 0.028), (0, -0.06, 0.097))
    box("CellLens", m["cell"], (0.024, 0.004, 0.026), (0, -0.073, 0.097), bevel=0.0)
    # Folding skeleton stock: twin struts + curved butt plate
    for zz in (0.030, -0.020):
        rod("Strut", m["steel"], (0, -0.165, zz), (0, -0.330, zz + 0.004), 0.0065)
    profile("ButtPlate", m["rubber"], [
        (-0.330, 0.052), (-0.348, 0.046), (-0.352, -0.030), (-0.340, -0.044),
        (-0.326, -0.040)], 0.048, bevel=0.006)


def build_sniper(m):
    """Bolt-action sniper: full-length stock with cheek riser, long tapered
    fluted barrel, large scope with turrets, bent bolt handle, folded bipod."""
    # One-piece stock: forend, grip dip, cheek riser, butt — the AWP outline
    profile("Stock", m["polymer"], [
        (0.310, 0.026), (0.310, -0.046), (0.060, -0.058), (0.020, -0.058),
        (-0.045, -0.060), (-0.072, -0.112), (-0.130, -0.148), (-0.215, -0.135),
        (-0.262, -0.078), (-0.298, -0.076), (-0.380, -0.100), (-0.428, -0.094),
        (-0.432, 0.018), (-0.360, 0.026), (-0.340, 0.060), (-0.165, 0.060),
        (-0.148, 0.026)], 0.060, bevel=0.010)
    profile("ButtPad", m["rubber"], [
        (-0.432, 0.020), (-0.447, 0.016), (-0.443, -0.092), (-0.428, -0.092)],
        0.062, bevel=0.005)
    # Receiver/action tube on top of the stock + ejection port
    cyl_y("Action", m["metal"], 0.026, 0.26, (0, 0.015, 0.034))
    box("ActionPort", m["dark"], (0.004, 0.060, 0.024), (0.0252, 0.04, 0.040), bevel=0.0)
    # Bent bolt handle with ball knob (right side)
    rod("Bolt", m["steel"], (0.024, -0.02, 0.038), (0.068, -0.045, 0.000), 0.0075)
    sphere("BoltKnob", m["steel"], 0.0145, (0.072, -0.048, -0.004))
    # Long tapered barrel + side flutes + slotted brake
    cyl_y("Barrel", m["metal"], 0.016, 0.58, (0, 0.435, 0.030), r2=0.0115)
    for side in (-1, 1):
        box("Flute", m["dark"], (0.0035, 0.34, 0.0045), (side * 0.0145, 0.43, 0.030), bevel=0.0)
    brake = cyl_y("Brake", m["steel"], 0.021, 0.075, (0, 0.762, 0.030))
    for side in (-1, 1):
        bool_cut(brake, (0.014, 0.020, 0.06), (side * 0.020, 0.755, 0.030))
    cyl_y("Bore", m["rubber"], 0.008, 0.006, (0, 0.799, 0.030))
    # Scope: tube, objective bell with emissive lens, eyepiece, turrets, mounts
    for y in (-0.035, 0.105):
        profile("Mount", m["metal"], [
            (y - 0.016, 0.046), (y + 0.016, 0.046), (y + 0.014, 0.092),
            (y - 0.014, 0.092)], 0.030, bevel=0.004)
    cyl_y("ScopeTube", m["metal"], 0.0195, 0.27, (0, 0.035, 0.108))
    cyl_y("ObjTaper", m["metal"], 0.0195, 0.055, (0, 0.197, 0.108), r2=0.0315)
    cyl_y("ObjBell", m["metal"], 0.0315, 0.052, (0, 0.250, 0.108))
    cyl_y("ScopeLens", m["accent"], 0.027, 0.006, (0, 0.277, 0.108))
    cyl_y("Eyepiece", m["metal"], 0.0195, 0.05, (0, -0.122, 0.108), r2=0.026)
    cyl_y("EyeLens", m["optic"], 0.022, 0.005, (0, -0.148, 0.108))
    cyl("TurretTop", m["steel"], 0.011, 0.022, (0, 0.045, 0.135))
    cyl("TurretSide", m["steel"], 0.011, 0.022, (0.033, 0.045, 0.108),
        rot=(0, math.pi / 2, 0))
    # Box magazine + emissive window, trigger group
    profile("Mag", m["dark"], [
        (-0.020, -0.058), (0.062, -0.058), (0.070, -0.118), (-0.024, -0.118)],
        0.048, bevel=0.005)
    box("CellMagWin", m["cell"], (0.050, 0.040, 0.014), (0, 0.022, -0.112), bevel=0.0)
    trigger_group(m, -0.052, -0.082, guard_len=1.4)
    # Folded bipod hugging the barrel underside
    for side in (-1, 1):
        rod("BipodLeg", m["steel"], (side * 0.012, 0.30, 0.012),
            (side * 0.014, 0.46, 0.020), 0.005)
        sphere("BipodFoot", m["rubber"], 0.008, (side * 0.014, 0.462, 0.020))
    # Accent racing stripe along the stock
    for side in (-1, 1):
        box("AccentStripe", m["accent"], (0.003, 0.42, 0.007),
            (side * 0.0305, 0.075, 0.014), bevel=0.0)


# --- export + preview renders ------------------------------------------------

def export_glb(name):
    os.makedirs(WEAPONS_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in _parts:
        obj.select_set(True)
    path = os.path.join(WEAPONS_DIR, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB",
        use_selection=True, export_apply=True, export_yup=True)
    print("[weapon] exported", path)


def render_previews(name):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.render.resolution_x = 720
    scene.render.resolution_y = 480

    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.015, 0.02, 0.04, 1.0)
    bg.inputs[1].default_value = 1.0

    def light(loc, color, energy, size=2.0):
        ld = bpy.data.lights.new("L", "AREA")
        ld.color, ld.energy, ld.size = color, energy, size
        lo = bpy.data.objects.new("L", ld)
        scene.collection.objects.link(lo)
        lo.location = loc
        lo.rotation_euler = (Vector((0, 0.15, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()

    light((1.6, 1.2, 1.8), (1.0, 0.97, 0.92), 260)
    light((-1.8, -0.8, 1.2), (0.62, 0.42, 1.0), 160)
    light((1.4, -1.6, 0.6), (0.2, 0.9, 0.8), 120)

    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    target = Vector((0, 0.15, 0.0))
    for view, az_deg, height, dist in (
            ("side", 90, 0.25, 1.45), ("three-quarter", 38, 0.45, 1.5),
            ("rear-quarter", 145, 0.35, 1.5)):
        az = math.radians(az_deg)
        cam.location = (math.sin(az) * dist, math.cos(az) * dist + 0.15, height)
        cam.rotation_euler = (target - Vector(cam.location)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = "/tmp/dv_weapon_%s_%s.png" % (name, view)
        bpy.ops.render.render(write_still=True)
        print("[weapon] rendered", scene.render.filepath)


def main():
    for name, build in (("ar", build_ar), ("shotgun", build_shotgun),
            ("smg", build_smg), ("sniper", build_sniper)):
        reset_scene()
        build(gun_mats())
        export_glb(name)
        render_previews(name)


main()
