import math
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "maps" / "foundry_crossing.glb"
TEX = ROOT / "assets" / "textures"
PREVIEW = Path("/tmp/dv_foundry_blender_preview.png")


def clear() -> None:
	bpy.ops.object.select_all(action="SELECT")
	bpy.ops.object.delete()


def mat(name: str, color: tuple[float, float, float, float], roughness: float = 0.8,
		metallic: float = 0.0, emission: tuple[float, float, float] | None = None,
		energy: float = 0.0) -> bpy.types.Material:
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	bsdf = m.node_tree.nodes.get("Principled BSDF")
	if bsdf:
		bsdf.inputs["Base Color"].default_value = color
		bsdf.inputs["Roughness"].default_value = roughness
		bsdf.inputs["Metallic"].default_value = metallic
		if emission:
			bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1)
			bsdf.inputs["Emission Strength"].default_value = energy
	return m


def tex_mat(name: str, texset: str, tint: tuple[float, float, float, float] | None = None,
		metallic: float = 0.0) -> bpy.types.Material:
	"""PBR material from an ambientCG set in assets/textures (color +
	roughness + normal, packed into the GLB on export). Objects get UVs from
	the cube-project pass in uv_unwrap_all()."""
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	bsdf = nt.nodes.get("Principled BSDF")
	bsdf.inputs["Metallic"].default_value = metallic
	cimg = nt.nodes.new("ShaderNodeTexImage")
	cimg.image = bpy.data.images.load(str(TEX / f"{texset}_color.jpg"), check_existing=True)
	if tint:
		# Multiply tint: the glTF exporter folds this into baseColorFactor.
		mix = nt.nodes.new("ShaderNodeMix")
		mix.data_type = "RGBA"
		mix.blend_type = "MULTIPLY"
		mix.inputs["Factor"].default_value = 1.0
		a = next(s for s in mix.inputs if s.name == "A" and s.type == "RGBA")
		b = next(s for s in mix.inputs if s.name == "B" and s.type == "RGBA")
		result = next(s for s in mix.outputs if s.name == "Result" and s.type == "RGBA")
		nt.links.new(cimg.outputs["Color"], a)
		b.default_value = tint
		nt.links.new(result, bsdf.inputs["Base Color"])
	else:
		nt.links.new(cimg.outputs["Color"], bsdf.inputs["Base Color"])
	rimg = nt.nodes.new("ShaderNodeTexImage")
	rimg.image = bpy.data.images.load(str(TEX / f"{texset}_roughness.jpg"), check_existing=True)
	rimg.image.colorspace_settings.name = "Non-Color"
	nt.links.new(rimg.outputs["Color"], bsdf.inputs["Roughness"])
	nimg = nt.nodes.new("ShaderNodeTexImage")
	nimg.image = bpy.data.images.load(str(TEX / f"{texset}_normalgl.jpg"), check_existing=True)
	nimg.image.colorspace_settings.name = "Non-Color"
	nmap = nt.nodes.new("ShaderNodeNormalMap")
	nt.links.new(nimg.outputs["Color"], nmap.inputs["Color"])
	nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
	return m


def uv_unwrap_all() -> None:
	"""Uniform-density cube-projected UVs for every mesh, so the PBR
	textures map cleanly regardless of object dimensions."""
	bpy.ops.object.select_all(action="DESELECT")
	meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
	for obj in meshes:
		obj.select_set(True)
	bpy.context.view_layer.objects.active = meshes[0]
	bpy.ops.object.editmode_toggle()
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.cube_project(cube_size=3.0, correct_aspect=True)
	bpy.ops.object.editmode_toggle()
	bpy.ops.object.select_all(action="DESELECT")


CONCRETE = tex_mat("storm concrete", "concrete034", (0.78, 0.82, 0.88, 1))
DARK = tex_mat("charcoal barrier", "asphalt010", (0.5, 0.54, 0.6, 1))
METAL = tex_mat("brushed gunmetal", "metalplates006", None, 0.4)
RUST = tex_mat("oxidized orange steel", "corrugatedsteel005", (0.95, 0.5, 0.24, 1), 0.2)
BLUE = mat("cyan route light", (0.03, 0.65, 0.95, 1), 0.35, 0.0, (0.03, 0.8, 1.0), 2.2)
GREEN = mat("solana green marker", (0.02, 0.86, 0.55, 1), 0.35, 0.0, (0.02, 1.0, 0.6), 2.4)
PURPLE = mat("violet hazard marker", (0.48, 0.22, 0.86, 1), 0.35, 0.0, (0.65, 0.32, 1.0), 2.1)
GLASS = mat("smoked glass", (0.08, 0.18, 0.22, 0.55), 0.18, 0.0)
YELLOW = mat("warm work light", (1.0, 0.68, 0.2, 1), 0.3, 0.0, (1.0, 0.55, 0.12), 2.0)


def gloc(loc: tuple[float, float, float] | Vector) -> tuple[float, float, float]:
	v = Vector(loc)
	return (v.x, -v.z, v.y)


def gscale(scale: tuple[float, float, float]) -> tuple[float, float, float]:
	return (scale[0], scale[2], scale[1])


def cube(name: str, loc: tuple[float, float, float], scale: tuple[float, float, float],
		material: bpy.types.Material, rot_z: float = 0.0) -> bpy.types.Object:
	bpy.ops.mesh.primitive_cube_add(size=1, location=gloc(loc), rotation=(0, 0, -rot_z))
	obj = bpy.context.object
	obj.name = name
	obj.dimensions = gscale(scale)
	bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
	obj.data.materials.append(material)
	return obj


def cyl(name: str, loc: tuple[float, float, float], radius: float, depth: float,
		material: bpy.types.Material, vertices: int = 24) -> bpy.types.Object:
	bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=gloc(loc))
	obj = bpy.context.object
	obj.name = name
	obj.data.materials.append(material)
	return obj


def ramp(name: str, loc: tuple[float, float, float], scale: tuple[float, float, float],
		material: bpy.types.Material, yaw: float = 0.0) -> bpy.types.Object:
	# Visual wedge only; Godot uses stepped/box collision for traversal.
	bpy.ops.mesh.primitive_cube_add(size=1, location=gloc(loc), rotation=(0, 0, -yaw))
	obj = bpy.context.object
	obj.name = name
	obj.dimensions = gscale(scale)
	bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
	obj.rotation_euler.x = math.radians(10)
	obj.data.materials.append(material)
	return obj


def stairs(name: str, base: Vector, yaw: float, count: int, rise: float, run: float,
		width: float, material: bpy.types.Material) -> None:
	rot = Matrix.Rotation(yaw, 4, "Y")
	for i in range(count):
		offset = Vector((0, rise * 0.5 + i * rise, -(i + 0.5) * run))
		offset = rot @ offset
		cube(f"{name}_{i:02d}", tuple(base + offset), (width, rise, run + 0.08), material, yaw)


def add_text(name: str, text: str, loc: tuple[float, float, float], size: float,
		material: bpy.types.Material, yaw: float = 0.0) -> None:
	bpy.ops.object.text_add(location=gloc(loc), rotation=(math.radians(90), 0, -yaw))
	obj = bpy.context.object
	obj.name = name
	obj.data.body = text
	obj.data.align_x = "CENTER"
	obj.data.align_y = "CENTER"
	obj.data.size = size
	obj.data.extrude = 0.02
	obj.data.materials.append(material)


def perimeter() -> None:
	cube("main playable slab", (0, -0.5, 0), (64, 1, 64), CONCRETE)
	for name, loc, scale, yaw in [
		("north no-exploit wall", (0, 4, -32), (65, 8, 1.2), 0),
		("south no-exploit wall", (0, 4, 32), (65, 8, 1.2), 0),
		("west no-exploit wall", (-32, 4, 0), (1.2, 8, 65), 0),
		("east no-exploit wall", (32, 4, 0), (1.2, 8, 65), 0),
	]:
		cube(name, loc, scale, DARK, yaw)
	cube("north neon cap", (0, 8.15, -31.35), (64, 0.18, 0.18), BLUE)
	cube("south neon cap", (0, 8.15, 31.35), (64, 0.18, 0.18), GREEN)
	cube("west neon cap", (-31.35, 8.15, 0), (0.18, 0.18, 64), PURPLE)
	cube("east neon cap", (31.35, 8.15, 0), (0.18, 0.18, 64), PURPLE)


def center_yard() -> None:
	cube("central furnace deck", (0, 0.45, 0), (11, 0.9, 11), METAL)
	cube("furnace glow well", (0, 0.96, 0), (4.2, 0.16, 4.2), GREEN)
	for x, z in [(-6.8, -2.5), (6.8, 2.5), (-2.5, 6.8), (2.5, -6.8)]:
		cube("center shoulder cover", (x, 0.72, z), (2.8, 1.44, 1.1), RUST, 0.35 if x < 0 else -0.35)
	for z in [-13, 13]:
		cube("mid lane broken wall", (-3.2, 1.25, z), (4.2, 2.5, 0.55), CONCRETE, 0.08)
		cube("mid lane broken wall", (3.6, 0.72, z), (3.0, 1.44, 0.55), CONCRETE, -0.12)


def east_factory() -> None:
	# Enterable building shell with roof route.
	for x in [17.0, 25.0]:
		cube("east factory side wall", (x, 1.7, -13), (0.55, 3.4, 8), CONCRETE)
		cube("east factory side wall", (x, 1.7, -23), (0.55, 3.4, 8), CONCRETE)
	cube("east factory back wall", (21, 1.7, -27), (8.6, 3.4, 0.55), CONCRETE)
	cube("east factory lintel", (21, 2.85, -9), (8.6, 1.1, 0.55), CONCRETE)
	cube("east factory roof", (21, 3.6, -18), (9, 0.5, 18), METAL)
	cube("east stair roof landing", (25.8, 3.6, -14.4), (2.0, 0.45, 2.4), METAL)
	cube("east roof low parapet", (21, 4.15, -8.8), (9, 1.0, 0.35), CONCRETE)
	cube("east roof flank parapet", (16.65, 4.1, -18), (0.35, 0.9, 17.5), CONCRETE)
	stairs("east factory exterior stairs", Vector((26.2, 0, -6.0)), 0.0, 8, 0.45, 0.95, 2.1, METAL)
	cube("east factory roof route light", (21, 4.42, -8.4), (8.8, 0.12, 0.16), BLUE)
	cube("east factory interior light", (21, 2.4, -19), (2.4, 0.18, 0.18), YELLOW)


def west_tunnel() -> None:
	# Crouch connector: low ceiling and visual pipe braces.
	cube("west tunnel floor", (-22, 0.08, 0), (14, 0.16, 4.2), METAL)
	cube("west tunnel ceiling", (-22, 1.55, 0), (14, 0.35, 4.2), DARK)
	cube("west tunnel north wall", (-22, 0.85, -2.15), (14, 1.7, 0.35), CONCRETE)
	cube("west tunnel south wall", (-22, 0.85, 2.15), (14, 1.7, 0.35), CONCRETE)
	for x in [-28, -24, -20, -16]:
		cube("west tunnel brace", (x, 1.15, -2.35), (0.35, 2.3, 0.28), RUST)
		cube("west tunnel brace", (x, 1.15, 2.35), (0.35, 2.3, 0.28), RUST)
	cube("crouch route cyan strip", (-22, 1.15, 0), (13.4, 0.08, 0.1), BLUE)


def north_catwalk() -> None:
	cube("north catwalk deck", (0, 4.2, -27.4), (38, 0.45, 3.2), METAL)
	for x in [-17, -8.5, 0, 8.5, 17]:
		cube("north catwalk support", (x, 2.1, -27.4), (0.42, 4.2, 0.42), DARK)
	cube("north catwalk front rail center", (0, 4.95, -25.7), (31.0, 1.0, 0.25), DARK)
	cube("north catwalk back rail", (0, 4.95, -29.1), (38, 1.0, 0.25), DARK)
	cube("north catwalk glow rail center", (0, 5.48, -25.55), (31.0, 0.12, 0.14), GREEN)
	stairs("west catwalk stairs", Vector((-18.5, 0, -14.8)), 0, 11, 0.38, 1.0, 2.0, METAL)
	stairs("east catwalk stairs", Vector((18.5, 0, -14.8)), 0, 11, 0.38, 1.0, 2.0, METAL)
	cube("catwalk crate cover", (-7.5, 4.9, -27.3), (1.7, 1.4, 1.4), RUST, 0.3)
	cube("catwalk crate cover", (8.2, 4.9, -27.3), (1.7, 1.4, 1.4), RUST, -0.25)


def south_service() -> None:
	cube("south service platform", (0, 1.25, 24), (18, 2.5, 5.0), CONCRETE)
	cube("south service top", (0, 2.55, 24), (18.2, 0.18, 5.2), METAL)
	stairs("south service west stairs", Vector((-10.5, 0, 21.5)), math.radians(-90), 5, 0.5, 0.9, 2.0, METAL)
	stairs("south service east stairs", Vector((10.5, 0, 26.5)), math.radians(90), 5, 0.5, 0.9, 2.0, METAL)
	cube("south service rail", (0, 3.05, 21.35), (17.5, 0.8, 0.25), DARK)
	cube("south service rail glow", (0, 3.5, 21.18), (17.5, 0.1, 0.14), PURPLE)


def cover_and_landmarks() -> None:
	for loc, rot in [
		((-15, 0.72, -13), 0.4), ((15, 0.72, 13), 0.4), ((-13, 0.72, 14), -0.4),
		((13, 0.72, -13), -0.4), ((0, 0.72, -18), 1.57), ((0, 0.72, 18), 1.57),
	]:
		cube("low route barricade", loc, (3.1, 1.44, 0.65), RUST, rot)
	for loc, rot in [
		((-24, 1.3, -17), 0.2), ((24, 1.3, 17), 0.2), ((-18, 1.3, 20), 1.0),
		((18, 1.3, -21), 1.0),
	]:
		cube("full cover stack", loc, (2.3, 2.6, 2.0), CONCRETE, rot)
	for x in [-11, 11]:
		cyl("furnace exhaust stack", (x, 3.5, 0), 0.65, 7.0, DARK, 32)
		cube("stack route lamp", (x, 7.1, 0), (1.6, 0.12, 1.6), YELLOW)
	tall_cover_clusters()
	add_text("foundry sign", "FOUNDRY", (0, 6.2, 31.25), 2.2, GREEN, math.radians(180))
	add_text("catwalk sign", "INSPECT", (0, 6.3, -31.25), 1.8, BLUE, 0)


def tall_cover_clusters() -> None:
	# Full-height cover pass: these pieces are tall/wide enough to hide the
	# player outright, while leaving the route loops and stairs open.
	for loc, scale, rot in [
		((-9.5, 1.65, 7.8), (5.4, 3.3, 0.75), 0.58),
		((9.5, 1.65, -7.8), (5.4, 3.3, 0.75), -0.58),
		((-4.4, 1.55, -15.6), (0.85, 3.1, 5.4), -0.18),
		((4.4, 1.55, 15.6), (0.85, 3.1, 5.4), -0.18),
		((-16.6, 1.55, 4.8), (4.2, 3.1, 0.7), 1.05),
		((16.6, 1.55, -4.8), (4.2, 3.1, 0.7), 1.05),
	]:
		cube("full-height blast wall", loc, scale, CONCRETE, rot)
		cube("blast wall route stripe", (loc[0], loc[1] + scale[1] * 0.5 + 0.04, loc[2]),
			(scale[0], 0.08, 0.08), BLUE if loc[0] < 0 else PURPLE, rot)
	for loc, rot in [
		((-21.5, 1.55, -10.5), 0.18), ((21.5, 1.55, 10.5), -0.18),
		((-8.5, 1.55, 21.0), -0.3), ((8.5, 1.55, -21.0), 0.3),
		((-22.5, 1.55, 11.5), 0.65), ((22.5, 1.55, -11.5), -0.65),
	]:
		cube("stacked cargo base", loc, (3.2, 2.2, 2.3), RUST, rot)
		cube("stacked cargo top", (loc[0] + 0.25, loc[1] + 1.65, loc[2] - 0.15),
			(2.3, 1.1, 1.8), METAL, rot + 0.08)
	for loc in [(-7.4, 1.8, -7.4), (7.4, 1.8, 7.4), (-1.5, 1.8, 13.0), (1.5, 1.8, -13.0)]:
		cyl("vertical pressure tank", loc, 1.05, 3.6, DARK, 32)
		cube("tank service panel", (loc[0], loc[1] + 0.2, loc[2] - 1.08), (1.4, 1.6, 0.08), BLUE, 0)
	for loc, rot in [
		((-13.5, 1.65, 0.0), 0.0), ((13.5, 1.65, 0.0), 0.0),
		((0.0, 1.65, -10.2), math.radians(90)), ((0.0, 1.65, 10.2), math.radians(90)),
	]:
		cube("tall machine housing", loc, (2.6, 3.3, 2.0), METAL, rot)
		cube("machine glow slit", (loc[0], loc[1] + 0.5, loc[2] - 1.02), (1.8, 0.16, 0.08), GREEN, rot)


def lights_and_camera() -> None:
	bpy.ops.object.light_add(type="SUN", location=(0, -24, 30), rotation=(math.radians(55), 0, math.radians(35)))
	sun = bpy.context.object
	sun.name = "low storm sun"
	sun.data.energy = 2.4
	sun.data.color = (0.75, 0.86, 1.0)
	for loc, color in [
		((-18, 5, -18), (0.0, 0.8, 1.0)), ((18, 5, 18), (0.0, 1.0, 0.55)),
		((18, 5, -18), (0.65, 0.28, 1.0)), ((-18, 5, 18), (1.0, 0.45, 0.12)),
	]:
		bpy.ops.object.light_add(type="POINT", location=gloc(loc))
		l = bpy.context.object
		l.data.energy = 500
		l.data.color = color
		l.data.shadow_soft_size = 8
	bpy.ops.object.camera_add(location=(37, -43, 30))
	camera = bpy.context.object
	direction = Vector((0, 0, 0)) - camera.location
	camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
	bpy.context.scene.camera = camera


def export() -> None:
	OUT.parent.mkdir(parents=True, exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_apply=True)
	bpy.context.scene.render.engine = "CYCLES"
	bpy.context.scene.cycles.samples = 48
	bpy.context.scene.render.resolution_x = 1600
	bpy.context.scene.render.resolution_y = 900
	bpy.context.scene.view_settings.view_transform = "Filmic"
	bpy.context.scene.render.filepath = str(PREVIEW)
	bpy.ops.render.render(write_still=True)
	print(f"[foundry] exported {OUT}")
	print(f"[foundry] preview {PREVIEW}")


def main() -> None:
	clear()
	perimeter()
	center_yard()
	east_factory()
	west_tunnel()
	north_catwalk()
	south_service()
	cover_and_landmarks()
	uv_unwrap_all()
	lights_and_camera()
	export()


if __name__ == "__main__":
	main()
