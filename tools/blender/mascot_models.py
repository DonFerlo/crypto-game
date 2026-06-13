"""Duelverse mascot model pipeline (source of truth for assets/models/*.glb).

Builds the penguin + frog chibi duelists as sculpted, smooth-shaded meshes
matching the concept sheets in assets/skins/, renders turntable previews to
/tmp/dv_model_<char>_<view>.png, and exports glbs.

Run:  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/mascot_models.py

Conventions (must match CharacterFactory / player.gd):
  * Blender Z-up here; glTF export converts to Godot Y-up.
  * Characters FACE +Y in Blender == -Z in Godot.
  * Origin at feet, ~1.5 units tall.
  * Walk-cycle hip pivots are top-level empties "LegL"/"LegR" so they end up
    direct children of the imported scene root (player.gd does a
    non-recursive get_node_or_null("LegL")).
  * Hands sit near Godot (0.10, 0.90, -0.60)/(-0.18, 0.93, -0.52) so the
    caller-attached gun lines up.
"""
import math
import os

import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MODELS_DIR = os.path.join(ROOT, "assets", "models")

# Objects belonging to the character being built (exported); render rig is not.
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


# --- primitive helpers ------------------------------------------------------

def _finish(material, name, smooth=True):
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(material)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    _parts.append(obj)
    return obj


def sphere(name, material, r, loc, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=r, location=loc)
    obj = _finish(material, name)
    obj.scale = scale
    return obj


def box(name, material, size, loc, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = _finish(material, name, smooth=bevel > 0.0)
    obj.scale = size
    if bevel > 0.0:
        b = obj.modifiers.new("Bevel", "BEVEL")
        # Bevel runs pre-scale, so compensate with the smallest dimension
        b.width = bevel / max(min(size), 1e-4)
        b.segments = 3
    return obj


def cyl(name, material, r, depth, loc, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=r, depth=depth, location=loc, rotation=rot)
    return _finish(material, name)


def cone(name, material, r, depth, loc, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=32, radius1=r, radius2=0.004, depth=depth, location=loc, rotation=rot)
    return _finish(material, name)


def torus(name, material, major, minor, loc, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
        major_segments=48, minor_segments=18, location=loc, rotation=rot)
    return _finish(material, name)


def rod(name, material, p1, p2, r):
    """Cylinder spanning p1 -> p2 (sleeve/limb segments)."""
    a, b = Vector(p1), Vector(p2)
    mid, d = (a + b) / 2.0, b - a
    obj = cyl(name, material, r, d.length, mid)
    obj.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return obj


def text3d(name, material, body, size, loc):
    bpy.ops.object.text_add(location=loc)
    obj = bpy.context.active_object
    obj.data.body = body
    obj.data.size = size
    obj.data.extrude = 0.006
    obj.data.align_x = "CENTER"
    obj.data.align_y = "CENTER"
    # Face +Y (character front), top of glyphs toward +Z
    obj.rotation_euler = Vector((0, 1, 0)).to_track_quat("Z", "Y").to_euler()
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(material)
    _parts.append(obj)
    return obj


def empty(name, loc):
    bpy.ops.object.empty_add(location=loc)
    obj = bpy.context.active_object
    obj.name = name
    _parts.append(obj)
    return obj


def parent(child, parent_obj):
    child.parent = parent_obj
    child.matrix_parent_inverse = parent_obj.matrix_world.inverted()


# --- shared assemblies ------------------------------------------------------

def leg(side, limb_mat, sole_mat, shoe_mat, accent_mat, limb_r=0.095):
    """Hip-pivot empty + stubby leg + chunky sneaker. side = -1 left, +1 right."""
    x = 0.15 * side
    tag = "L" if side < 0 else "R"
    pivot = empty("Leg" + tag, (x, 0, 0.30))
    limb = cyl("Limb", limb_mat, limb_r, 0.26, (x, 0, 0.16))
    parts = [
        limb,
        box("Sole" + tag, sole_mat, (0.24, 0.40, 0.10), (x, 0.06, 0.05), bevel=0.035),
        sphere("Upper" + tag, shoe_mat, 0.12, (x, 0.05, 0.13), (0.95, 1.3, 0.9)),
        sphere("Toe" + tag, sole_mat, 0.09, (x, 0.21, 0.09), (1.0, 0.9, 0.62)),
        box("Glow" + tag, accent_mat, (0.245, 0.13, 0.04), (x, 0.08, 0.105), bevel=0.012),
        box("Strap" + tag, sole_mat, (0.13, 0.10, 0.028), (x, 0.14, 0.16), rot=(-0.5, 0, 0), bevel=0.01),
    ]
    for p in parts:
        parent(p, pivot)


def arms(fabric, hand_mat, hand_r=0.075):
    """Sleeves reaching forward to the gun grip points used by callers."""
    rod("SleeveR", fabric, (0.40, 0.04, 0.80), (0.14, 0.52, 0.90), 0.09)
    rod("SleeveL", fabric, (-0.40, 0.04, 0.80), (-0.21, 0.44, 0.92), 0.09)
    sphere("HandR", hand_mat, hand_r, (0.10, 0.60, 0.90))
    sphere("HandL", hand_mat, hand_r, (-0.18, 0.52, 0.92))


# --- characters -------------------------------------------------------------

def build_penguin():
    fabric = mat("Fabric", (0.92, 0.91, 0.90), rough=0.92)
    accent = mat("Accent", (0.16, 0.95, 0.72), rough=0.5, emission=(0.16, 0.95, 0.72), e_str=1.5)
    accent2 = mat("AccentAlt", (0.62, 0.42, 0.95), rough=0.5, emission=(0.62, 0.42, 0.95), e_str=1.2)
    skin = mat("PenguinSkin", (0.045, 0.05, 0.07), rough=0.6)
    face = mat("Face", (0.96, 0.96, 0.95), rough=0.7)
    beak = mat("Beak", (0.95, 0.52, 0.10), rough=0.45)
    shades = mat("Shades", (0.015, 0.015, 0.025), rough=0.12)
    sole = mat("Sole", (0.93, 0.93, 0.91), rough=0.5)
    shoe = mat("Shoe", (0.07, 0.07, 0.10), rough=0.6)

    # Torso hoodie + black belly peeking under the hem
    sphere("Body", fabric, 0.46, (0, 0, 0.60), (1.0, 0.93, 1.0))
    sphere("Belly", skin, 0.33, (0, 0.05, 0.28), (0.92, 0.85, 0.72))
    box("Pocket", fabric, (0.40, 0.16, 0.20), (0, 0.38, 0.40), rot=(-0.26, 0, 0), bevel=0.05)
    box("PocketTrim", accent, (0.36, 0.03, 0.03), (0, 0.445, 0.495), rot=(-0.26, 0, 0), bevel=0.01)
    box("Zipper", accent, (0.02, 0.05, 0.26), (0, 0.42, 0.74), bevel=0.008)
    text3d("SolPrint", accent, "SOL", 0.075, (0.13, 0.418, 0.62))

    # Head inside the hood — all head parts hang off a top-level "Head"
    # empty at the neck so player.gd can pitch the head with look_pitch.
    head_pivot = empty("Head", (0, 0.04, 0.92))
    head_parts = [
        sphere("Skull", skin, 0.36, (0, 0.06, 1.04), (1.0, 0.92, 0.98)),
        sphere("FacePatch", face, 0.33, (0, 0.20, 1.01), (0.80, 0.52, 0.74)),
    ]
    bk = cone("BeakMesh", beak, 0.08, 0.20, (0, 0.46, 0.97), rot=(-math.pi / 2, 0, 0))
    bk.scale = (1.5, 1.0, 0.65)  # wide flat triangle, not a spike
    head_parts += [
        bk,
        sphere("LensL", shades, 0.125, (-0.13, 0.345, 1.115), (1.0, 0.42, 0.85)),
        sphere("LensR", shades, 0.125, (0.13, 0.345, 1.115), (1.0, 0.42, 0.85)),
        box("Bridge", shades, (0.09, 0.035, 0.035), (0, 0.40, 1.12), bevel=0.01),
        box("TempleL", shades, (0.025, 0.22, 0.035), (-0.27, 0.27, 1.115), bevel=0.01),
        box("TempleR", shades, (0.025, 0.22, 0.035), (0.27, 0.27, 1.115), bevel=0.01),
    ]
    for hp in head_parts:
        parent(hp, head_pivot)

    # Hood: sphere with the front boolean-cut open, solidified into a shell
    hood = sphere("Hood", fabric, 0.50, (0, -0.05, 1.07), (1.0, 1.02, 1.04))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0.55, 1.10), rotation=(-0.21, 0, 0))
    cutter = bpy.context.active_object
    cutter.scale = (1.0, 0.78, 1.0)
    cut = hood.modifiers.new("Cut", "BOOLEAN")
    cut.object = cutter
    cut.operation = "DIFFERENCE"
    bpy.context.view_layer.objects.active = hood
    bpy.ops.object.modifier_apply(modifier="Cut")
    bpy.data.objects.remove(cutter)
    hood.modifiers.new("Shell", "SOLIDIFY").thickness = 0.045
    sub = hood.modifiers.new("Smooth", "SUBSURF")
    sub.levels = 2
    sub.render_levels = 2
    parent(hood, head_pivot)  # hood is worn up: it pitches with the head
    sphere("HoodTail", fabric, 0.10, (0, -0.50, 0.95), (0.8, 1.2, 0.8))
    cyl("DrawL", face, 0.013, 0.16, (-0.10, 0.42, 0.74), rot=(0.18, 0, 0))
    cyl("DrawR", face, 0.013, 0.16, (0.10, 0.42, 0.74), rot=(0.18, 0, 0))
    sphere("DrawTipL", accent, 0.02, (-0.112, 0.44, 0.655))
    sphere("DrawTipR", accent2, 0.02, (0.112, 0.44, 0.655))

    sphere("Tail", skin, 0.12, (0, -0.44, 0.40), (1.0, 0.7, 0.9))
    arms(fabric, skin)
    leg(-1, skin, sole, shoe, accent)
    leg(1, skin, sole, shoe, accent2)


def build_frog():
    fabric = mat("Fabric", (0.05, 0.055, 0.065), rough=0.92)
    accent = mat("Accent", (0.20, 0.95, 0.60), rough=0.5, emission=(0.20, 0.95, 0.60), e_str=1.5)
    skin = mat("FrogSkin", (0.30, 0.62, 0.22), rough=0.5)
    belly = mat("FrogBelly", (0.72, 0.82, 0.55), rough=0.6)
    lid = mat("FrogLid", (0.22, 0.48, 0.16), rough=0.55)
    eye = mat("Eye", (0.95, 0.97, 0.95), rough=0.2)
    pupil = mat("Pupil", (0.02, 0.02, 0.02), rough=0.1)
    mouth = mat("Mouth", (0.10, 0.18, 0.08), rough=0.7)
    # Slight emission so the chain reads in the dark lobby lighting
    gold = mat("Gold", (0.95, 0.78, 0.25), rough=0.35, metal=1.0,
        emission=(0.40, 0.32, 0.10), e_str=0.3)
    sole = mat("Sole", (0.93, 0.93, 0.91), rough=0.5)
    shoe = mat("Shoe", (0.06, 0.065, 0.08), rough=0.6)

    # Dark hoodie, hood worn down as a fat collar
    sphere("Body", fabric, 0.44, (0, 0, 0.55), (1.0, 0.95, 1.0))
    torus("Collar", fabric, 0.30, 0.11, (0, -0.06, 0.88), rot=(0.26, 0, 0))
    box("Pocket", fabric, (0.38, 0.15, 0.18), (0, 0.36, 0.36), rot=(-0.26, 0, 0), bevel=0.05)
    box("Zipper", accent, (0.02, 0.05, 0.30), (0, 0.405, 0.62), bevel=0.008)
    text3d("SolPrint", accent, "SOL", 0.06, (0.14, 0.385, 0.68))
    # Chain: gold beads draped on the chest surface (a torus always ends up
    # swallowed by the body/head volumes)
    for i in range(13):
        t = (i / 12.0 - 0.5) * 2.1  # -1.05..1.05 rad around the neck
        cx = 0.27 * math.sin(t)
        cz = 0.86 - 0.16 * math.cos(t)
        inner = max(0.0, 0.44 ** 2 - cx ** 2 - (cz - 0.55) ** 2)
        cy = 0.95 * math.sqrt(inner) + 0.012
        sphere("Bead%d" % i, gold, 0.024, (cx, cy, cz))
    box("Pendant", gold, (0.05, 0.022, 0.06), (0, 0.415, 0.665), bevel=0.008)

    # Big frog head with top-mounted hooded eyes — parts hang off a top-level
    # "Head" empty at the neck so player.gd can pitch it with look_pitch.
    head_pivot = empty("Head", (0, 0.02, 0.90))
    head_parts = [
        sphere("Skull", skin, 0.40, (0, 0.04, 1.12), (1.15, 0.95, 0.88)),
        sphere("Chin", belly, 0.30, (0, 0.26, 0.98), (1.0, 0.55, 0.55)),
        torus("MouthLine", mouth, 0.30, 0.014, (0, 0.20, 1.00)),
        sphere("NostrilL", mouth, 0.015, (-0.045, 0.425, 1.12)),
        sphere("NostrilR", mouth, 0.015, (0.045, 0.425, 1.12)),
    ]
    for s, tag in ((-1, "L"), (1, "R")):
        x = 0.165 * s
        head_parts += [
            sphere("Lid" + tag, lid, 0.155, (x, 0.20, 1.42), (1.0, 1.0, 0.85)),
            sphere("Eye" + tag, eye, 0.135, (x, 0.23, 1.40)),
            sphere("Pupil" + tag, pupil, 0.07, (x, 0.33, 1.39)),
        ]
    for hp in head_parts:
        parent(hp, head_pivot)

    arms(fabric, skin, hand_r=0.08)
    # Chunky 3-finger hands
    for hx, hy, hz in ((0.10, 0.60, 0.90), (-0.18, 0.52, 0.92)):
        for i, off in enumerate(((-0.045, 0.05, 0.01), (0.0, 0.06, 0.03), (0.045, 0.05, 0.01))):
            sphere("Finger%d_%.2f" % (i, hx), skin, 0.032,
                (hx + off[0], hy + off[1], hz + off[2]))
    leg(-1, fabric, sole, shoe, accent, limb_r=0.105)
    leg(1, fabric, sole, shoe, accent, limb_r=0.105)


# --- export + preview renders ----------------------------------------------

def export_glb(name):
    os.makedirs(MODELS_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in _parts:
        obj.select_set(True)
    path = os.path.join(MODELS_DIR, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB",
        use_selection=True, export_apply=True, export_yup=True)
    print("[mascot] exported", path)


def render_previews(name):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.render.resolution_x = 512
    scene.render.resolution_y = 600

    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.012, 0.016, 0.035, 1.0)
    bg.inputs[1].default_value = 1.0

    bpy.ops.mesh.primitive_plane_add(size=20, location=(0, 0, 0))
    floor = bpy.context.active_object
    floor.data.materials.append(mat("FloorPrev", (0.02, 0.022, 0.04), rough=0.25))

    def light(loc, color, energy, size=3.0):
        ld = bpy.data.lights.new("L", "AREA")
        ld.color, ld.energy, ld.size = color, energy, size
        lo = bpy.data.objects.new("L", ld)
        scene.collection.objects.link(lo)
        lo.location = loc
        lo.rotation_euler = (Vector((0, 0, 0.8)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()

    light((2.2, 2.6, 2.6), (1.0, 0.97, 0.92), 420)
    light((-2.6, -1.6, 2.0), (0.62, 0.42, 1.0), 300)
    light((2.4, -2.2, 1.2), (0.2, 0.9, 0.8), 200)
    light((0, 3.2, 1.2), (1.0, 1.0, 1.0), 90, size=5.0)

    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    target = Vector((0, 0, 0.78))
    for view, az_deg in (("front", 0), ("three-quarter", 40), ("side", 90), ("back", 180)):
        az = math.radians(az_deg)
        cam.location = (math.sin(az) * 3.1, math.cos(az) * 3.1, 1.05)
        cam.rotation_euler = (target - Vector(cam.location)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = "/tmp/dv_model_%s_%s.png" % (name, view)
        bpy.ops.render.render(write_still=True)
        print("[mascot] rendered", scene.render.filepath)


def main():
    for name, build in (("penguin", build_penguin), ("frog", build_frog)):
        reset_scene()
        build()
        export_glb(name)
        render_previews(name)


main()
