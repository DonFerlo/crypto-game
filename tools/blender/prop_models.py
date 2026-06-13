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


def emissive_mat(name, color, strength=2.5, rough=0.3):
    """Self-lit material (authored final, not runtime-tinted): glTF exports the
    emission so Godot shows it glowing. Used for the totem crystal core."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
    if "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Strength"].default_value = strength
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
    sub.levels = 2   # was 3; level 2 keeps the jagged read at ~1/4 the tris
    sub.render_levels = 2
    displace(crag, 0.34 if variant == 0 else 0.45, 0.28 if variant == 0 else 0.18)
    # Slight asymmetry so instances don't tile visibly
    crag.scale = (1.0, 0.82, 1.0) if variant == 0 else (0.88, 1.05, 1.0)
    crag.rotation_euler = (0, 0.06 * (1 if variant == 0 else -1), 0)


def build_boulder(variant: int):
    """Irregular boulder, ~1.0 across, origin at base."""
    rock = mat("Rock", (0.42, 0.40, 0.38), rough=0.95)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.5,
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


# --- tropical foliage ---------------------------------------------------------

def _canopy(material, blobs):
    """Cluster of noise-displaced ico-spheres = a broadleaf/blossom crown."""
    for x, y, z, r in blobs:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r, location=(x, y, z))
        b = _finish(material, "Canopy", smooth=True)
        displace(b, r * 0.28, 0.5)
        b.scale = (1.0, 1.0, 0.85)


def build_jungle_tree(_variant=0):
    """Broadleaf tree ~4.6u: tapered trunk + lumpy green canopy."""
    trunk_m = mat("TreeTrunk", (0.33, 0.23, 0.14), rough=0.9)
    leaf_m = mat("Leaf", (0.11, 0.38, 0.14), rough=0.7)
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=0.24, radius2=0.13,
        depth=4.0, location=(0, 0, 2.0))
    trunk = _finish(trunk_m, "Trunk", smooth=True)
    displace(trunk, 0.04, 0.5)
    _canopy(leaf_m, [(0, 0, 4.4, 1.4), (0.7, 0.25, 3.9, 1.0),
        (-0.6, 0.35, 4.0, 1.05), (0.15, -0.6, 4.05, 0.95), (-0.2, -0.3, 4.7, 0.8)])


def build_blossom_tree(_variant=0):
    """Festival pink-blossom tree ~4.0u (BR concept hub centerpiece)."""
    trunk_m = mat("BlossomTrunk", (0.30, 0.22, 0.17), rough=0.9)
    bloom_m = mat("Blossom", (0.95, 0.55, 0.74), rough=0.6)
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=0.20, radius2=0.11,
        depth=3.2, location=(0, 0, 1.6))
    _finish(trunk_m, "Trunk", smooth=True)
    _canopy(bloom_m, [(0, 0, 3.5, 1.3), (0.8, 0.1, 3.2, 0.95), (-0.7, 0.4, 3.3, 1.0),
        (0.2, -0.7, 3.25, 0.9), (-0.3, -0.4, 3.8, 0.75), (0.5, 0.5, 3.7, 0.7)])


def build_fern_bush(_variant=0):
    """Low fern/banana clump ~0.9u: radiating flattened blades."""
    leaf_m = mat("Fern", (0.17, 0.44, 0.16), rough=0.7)
    for i in range(10):
        ang = i * 2 * math.pi / 10.0 + (0.3 if i % 2 else 0.0)
        droop = 0.5 + 0.12 * (i % 3)
        length = 0.95 - 0.12 * (i % 2)
        direction = Vector((math.cos(ang), math.sin(ang),
            math.sin(droop))).normalized()
        center = direction * (length * 0.45) + Vector((0, 0, 0.18))
        bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.13, radius2=0.006,
            depth=length, location=center)
        f = _finish(leaf_m, "Frond", smooth=True)
        f.rotation_euler = direction.to_track_quat("Z", "Y").to_euler()
        f.scale = (1.0, 0.12, 1.0)
        b = f.modifiers.new("Bend", "SIMPLE_DEFORM")
        b.deform_method = "BEND"
        b.deform_axis = "Y"
        b.angle = math.radians(52)


def build_bamboo(_variant=0):
    """Clustered bamboo stalks ~4u with node collars."""
    stalk_m = mat("Bamboo", (0.46, 0.55, 0.22), rough=0.55)
    offs = [(0, 0, 4.2), (0.22, 0.12, 3.6), (-0.18, 0.2, 3.9),
        (0.1, -0.22, 4.4), (-0.24, -0.1, 3.3)]
    for x, y, h in offs:
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.06,
            depth=h, location=(x, y, h / 2.0))
        _finish(stalk_m, "Stalk", smooth=True)
        n = 1
        while n * 0.8 < h:
            bpy.ops.mesh.primitive_torus_add(major_radius=0.065, minor_radius=0.016,
                major_segments=10, minor_segments=6, location=(x, y, n * 0.8))
            _finish(stalk_m, "Node", smooth=True)
            n += 1


# --- shore props --------------------------------------------------------------

def build_driftwood(_variant=0):
    """Beached log ~2.2u long lying on the sand (low cover / shore dressing)."""
    wood = mat("Driftwood", (0.56, 0.5, 0.42), rough=0.88)
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.22, depth=2.2,
        location=(0, 0, 0.2))
    log = _finish(wood, "Log", smooth=True)
    log.rotation_euler = (0, math.radians(90), 0)  # lay along X
    displace(log, 0.05, 0.4)


def build_dock_post(_variant=0):
    """Mooring piling ~2u for piers and stilt huts."""
    wood = mat("Piling", (0.4, 0.3, 0.2), rough=0.9)
    cap = mat("PilingCap", (0.32, 0.24, 0.16), rough=0.85)
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.16, depth=2.0,
        location=(0, 0, 1.0))
    p = _finish(wood, "Piling", smooth=True)
    displace(p, 0.02, 0.5)
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.19, depth=0.12,
        location=(0, 0, 2.0))
    _finish(cap, "Cap", smooth=True)


# --- temple landmark ----------------------------------------------------------

def build_temple_roof(_variant=0):
    """Two-tier hipped octagonal terracotta roof (origin at eaves, ~1u radius;
    the map scales it onto the temple walls). Flat-shaded for crisp facets."""
    tile = mat("Terracotta", (0.78, 0.34, 0.17), rough=0.7)
    ridge = mat("RoofRidge", (0.5, 0.22, 0.12), rough=0.75)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=1.05, radius2=0.62,
        depth=0.42, location=(0, 0, 0.21))
    _finish(tile, "RoofLower", smooth=False)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.66, radius2=0.0,
        depth=0.5, location=(0, 0, 0.66))
    _finish(tile, "RoofUpper", smooth=False)
    # ring beam where the tiers meet + a finial spike
    bpy.ops.mesh.primitive_torus_add(major_radius=0.62, minor_radius=0.05,
        major_segments=8, minor_segments=6, location=(0, 0, 0.42))
    _finish(ridge, "Ridge", smooth=True)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.09, radius2=0.0,
        depth=0.3, location=(0, 0, 1.05))
    _finish(ridge, "Finial", smooth=True)


def build_totem_crystal(_variant=0):
    """Glowing faceted idol-crystal ~2u: dark carved base + emissive blue gem.
    Authored final (NOT runtime-tinted) — place it WITHOUT a glb_prop override
    so the emission survives."""
    stone = mat("IdolStone", (0.18, 0.19, 0.22), rough=0.85)
    core = emissive_mat("Cell", (0.28, 0.72, 1.0), strength=3.0, rough=0.2)
    # Carved pedestal idol base
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.42, depth=0.5,
        location=(0, 0, 0.25))
    _finish(stone, "IdolBase", smooth=False)
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.34, radius2=0.22,
        depth=0.55, location=(0, 0, 0.72))
    _finish(stone, "IdolBody", smooth=False)
    # Floating bipyramid crystal: two hexagonal cones base-to-base
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.32, radius2=0.0,
        depth=0.85, location=(0, 0, 1.95))
    _finish(core, "Crystal", smooth=False)
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.32, radius2=0.0,
        depth=0.6, location=(0, 0, 1.22))
    low = _finish(core, "CrystalLow", smooth=False)
    low.rotation_euler = (math.radians(180), 0, 0)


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
    ("jungle_tree", build_jungle_tree, 0, 7.0, 4.5),
    ("blossom_tree", build_blossom_tree, 0, 6.0, 4.0),
    ("fern_bush", build_fern_bush, 0, 1.4, 0.7),
    ("bamboo", build_bamboo, 0, 6.0, 4.0),
    ("driftwood", build_driftwood, 0, 2.4, 0.6),
    ("dock_post", build_dock_post, 0, 3.0, 1.6),
    ("temple_roof", build_temple_roof, 0, 2.6, 1.0),
    ("totem_crystal", build_totem_crystal, 0, 3.4, 1.6),
)


def main():
    for name, build, variant, dist, height in PROPS:
        reset_scene()
        build(variant)
        export_glb(name)
        render_preview(name, dist, height)


main()
