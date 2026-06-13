"""Duelverse organic prop pipeline (source of truth for assets/models/props/*.glb).

Builds the shapes primitive stacks can't fake: a palm tree and jagged
crags/boulders (noise-displaced, irregular silhouettes). Renders previews to
/tmp/dv_prop_<id>.png and exports glbs.

Run:  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/prop_models.py

Conventions:
  * Blender Z-up; glTF export converts to Godot Y-up. Origin at the base.
  * crag_a/b are 1.0 unit tall so maps scale them to any height; boulder_a/b
    are ~1.0 unit across. palm is authored at real size (~5.5u tall).
  * Crags/boulders ship a neutral "Rock" material; maps override it with
    their biome triplanar PBR (MapBase.glb_prop override param).
"""
import math
import os

import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PROPS_DIR = os.path.join(ROOT, "assets", "models", "props")

_parts: list = []


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _parts.clear()


def mat(name, color, rough=0.8, metal=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


def _finish(material, name, smooth=True):
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(material)
    for p in obj.data.polygons:
        p.use_smooth = smooth
    _parts.append(obj)
    return obj


def _noise(name, size=0.8, depth=2):
    tex = bpy.data.textures.get(name)
    if tex:
        return tex
    tex = bpy.data.textures.new(name, "CLOUDS")
    tex.noise_scale = size
    tex.noise_depth = depth
    return tex


def displace(obj, strength, noise_size=0.8, mid=0.5):
    d = obj.modifiers.new("Displace", "DISPLACE")
    d.texture = _noise("RockNoise%.2f" % noise_size, noise_size)
    d.strength = strength
    d.mid_level = mid


# --- rocks --------------------------------------------------------------------

def build_crag(variant: int):
    """Jagged spire, 1.0 tall, origin at base: cone -> subdivide -> displace."""
    rock = mat("Rock", (0.42, 0.40, 0.38), rough=0.95)
    bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=0.36, radius2=0.04,
        depth=1.0, location=(0, 0, 0.5))
    crag = _finish(rock, "Crag", smooth=False)
    sub = crag.modifiers.new("Sub", "SUBSURF")
    sub.subdivision_type = "SIMPLE"
    sub.levels = 3
    sub.render_levels = 3
    displace(crag, 0.34 if variant == 0 else 0.45, 0.28 if variant == 0 else 0.18)
    # Slight asymmetry so instances don't tile visibly
    crag.scale = (1.0, 0.82, 1.0) if variant == 0 else (0.88, 1.05, 1.0)
    crag.rotation_euler = (0, 0.06 * (1 if variant == 0 else -1), 0)


def build_boulder(variant: int):
    """Irregular boulder, ~1.0 across, origin at base."""
    rock = mat("Rock", (0.42, 0.40, 0.38), rough=0.95)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=0.5,
        location=(0, 0, 0.42))
    b = _finish(rock, "Boulder", smooth=False)
    displace(b, 0.34 if variant == 0 else 0.26, 0.30 if variant == 0 else 0.45)
    b.scale = (1.0, 0.85, 0.78) if variant == 0 else (1.15, 0.95, 0.62)


# --- palm ---------------------------------------------------------------------

def build_palm(_variant=0):
    trunk_m = mat("Trunk", (0.38, 0.26, 0.15), rough=0.9)
    frond_m = mat("Frond", (0.16, 0.45, 0.18), rough=0.75)
    nut_m = mat("Coconut", (0.30, 0.20, 0.10), rough=0.85)
    # Leaning trunk: stacked tapered segments drifting along +X, ring collars
    # at the joints like real palm leaf scars.
    h, lean, segs = 4.6, 0.55, 6
    top = Vector((0, 0, 0))
    for i in range(segs):
        t0, t1 = i / segs, (i + 1) / segs
        p0 = Vector((lean * t0 * t0, 0, h * t0))
        p1 = Vector((lean * t1 * t1, 0, h * t1))
        mid, d = (p0 + p1) / 2.0, p1 - p0
        r = 0.20 - 0.09 * t0
        bpy.ops.mesh.primitive_cone_add(vertices=14, radius1=r, radius2=r - 0.018,
            depth=d.length + 0.02, location=mid)
        seg = _finish(trunk_m, "TrunkSeg", smooth=True)
        seg.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
        bpy.ops.mesh.primitive_torus_add(major_radius=r - 0.02, minor_radius=0.02,
            major_segments=14, minor_segments=6, location=p1)
        collar = _finish(trunk_m, "Collar", smooth=True)
        collar.rotation_euler = seg.rotation_euler
        top = p1
    # Crown: fronds drooping radially — flattened tapered cones bent downward.
    for i in range(9):
        ang = i * 2 * math.pi / 9.0 + (0.25 if i % 2 else 0.0)
        droop = 0.55 + 0.18 * (i % 3)
        length = 2.3 - 0.15 * (i % 2)
        direction = Vector((math.cos(ang), math.sin(ang),
            -math.sin(droop) / max(math.cos(droop), 0.3))).normalized()
        center = top + direction * (length * 0.45) + Vector((0, 0, 0.18))
        bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=0.30, radius2=0.015,
            depth=length, location=center)
        frond = _finish(frond_m, "Frond", smooth=True)
        frond.rotation_euler = direction.to_track_quat("Z", "Y").to_euler()
        frond.scale = (1.0, 0.10, 1.0)  # flatten into a leaf blade
        b = frond.modifiers.new("Bend", "SIMPLE_DEFORM")
        b.deform_method = "BEND"
        b.deform_axis = "Y"
        b.angle = math.radians(46)
    for i in range(3):
        ang = i * 2.1 + 0.6
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=8, radius=0.11,
            location=top + Vector((math.cos(ang) * 0.22, math.sin(ang) * 0.22, 0.02)))
        _finish(nut_m, "Coconut", smooth=True)


# --- export + previews ----------------------------------------------------------

def export_glb(name):
    os.makedirs(PROPS_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in _parts:
        obj.select_set(True)
    path = os.path.join(PROPS_DIR, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB",
        use_selection=True, export_apply=True, export_yup=True)
    print("[prop] exported", path)


def render_preview(name, dist, height):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.04, 0.07, 1.0)
    ld = bpy.data.lights.new("Sun", "SUN")
    ld.energy = 4.0
    lo = bpy.data.objects.new("Sun", ld)
    scene.collection.objects.link(lo)
    lo.rotation_euler = (math.radians(50), 0, math.radians(30))
    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.location = (dist, -dist, height)
    target = Vector((0, 0, height * 0.45))
    cam.rotation_euler = (target - Vector(cam.location)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = "/tmp/dv_prop_%s.png" % name
    bpy.ops.render.render(write_still=True)
    print("[prop] rendered", scene.render.filepath)


PROPS = (
    ("crag_a", build_crag, 0, 1.6, 1.0),
    ("crag_b", build_crag, 1, 1.6, 1.0),
    ("boulder_a", build_boulder, 0, 1.4, 0.7),
    ("boulder_b", build_boulder, 1, 1.4, 0.7),
    ("palm", build_palm, 0, 6.5, 4.5),
)


def main():
    for name, build, variant, dist, height in PROPS:
        reset_scene()
        build(variant)
        export_glb(name)
        render_preview(name, dist, height)


main()
