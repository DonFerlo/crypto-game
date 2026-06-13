class_name BrMapKit
extends MapBase
## Shared construction kit for battle-royale maps (spec 2026-06-13-battle-
## royale-mode-design.md §2). Adds BR-only authoring on top of MapBase:
## ground + lethal water boundary, loot-spawn points, navmesh baking, and the
## parameterized district builders both BR maps compose from.

const NAV_GROUP := "br_nav_source"

var map_size := 200.0           # playable square edge length
var drop_height := 150.0        # spawn-disc altitude (spec §3)
var loot_spawn_points: Array[Vector3] = []
var nav_region: NavigationRegion3D

## Flat base ground spanning the playable square. Verticality comes from
## district platforms/shelves, never trimesh terrain (web + server physics).
func build_ground(ground_mat: Material) -> void:
	solid_box(Vector3(map_size, 1.0, map_size), Vector3(0, -0.5, 0), ground_mat)

## Water beyond the playable edge. Walking off the map drops the player into
## water below ground level; kill_y makes it lethal (grace warning is BR-2).
func build_water_boundary() -> void:
	kill_y = -1.5
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(map_size * 2.5, map_size * 2.5)
	water.mesh = plane
	var m := mat(Color(0.04, 0.13, 0.2), 0.08, 0.0)
	m.emission_enabled = true
	m.emission = Color(0.02, 0.1, 0.16)
	m.emission_energy_multiplier = 0.6
	water.material_override = m
	add_child(water)
	water.position = Vector3(0, -2.0, 0)

func add_loot_spawn(pos: Vector3) -> void:
	loot_spawn_points.append(pos)

## Author a seeded cluster of loot spawns around a district center.
func loot_cluster(center: Vector3, count: int, radius: float,
		rng: RandomNumberGenerator) -> void:
	for i in count:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(radius * 0.15, radius)
		add_loot_spawn(center + Vector3(cos(ang) * r, 0.5, sin(ang) * r))

## Bake a navmesh from every static collider in the map. Call LAST in _ready
## so all geometry exists. Synchronous: maps build once at load.
func bake_navmesh() -> void:
	add_to_group(NAV_GROUP)
	nav_region = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = NAV_GROUP
	nm.geometry_collision_mask = 1
	nm.agent_radius = 0.5    # capsule is 0.42; rounded up to a cell multiple
	nm.agent_height = 2.0    # cell_height multiples avoid voxel-precision warnings
	nm.agent_max_climb = 0.5  # still clears the 0.45 stairway rises
	nm.agent_max_slope = 46.0
	nm.cell_size = 0.25   # match the NavigationServer map default exactly
	nm.cell_height = 0.25
	nav_region.navigation_mesh = nm
	add_child(nav_region)
	nav_region.bake_navigation_mesh(false)

# ---------------------------------------------------------------------------
# District builders (spec §2: shared by Neon Basin and Duelverse Island).
# Each takes a ground-level center, a footprint half-extent `s`, and a seeded
# rng; authors its own loot spawns. Palettes mirror the source duel arenas.
# ---------------------------------------------------------------------------

## Dense CQB downtown block: two enterable shops with roof access, three
## window-shader towers, alley cover, neon signage. Hottest drop.
func district_neon_core(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var street := pbr_mat("asphalt010", 0.3, Color(0.55, 0.58, 0.62))
	var facade := pbr_mat("concrete034", 0.35, Color(0.5, 0.52, 0.58))
	var trim := mat(Color(0.1, 0.11, 0.13), 0.5, 0.4)
	deco_box(Vector3(s * 2, 0.04, s * 2), c + Vector3(0, 0.02, 0), street)
	# Three towers (sealed, window shaders, sign on the tallest)
	for t in [[Vector3(-s * 0.55, 0, -s * 0.55), 22.0, Color(0.1, 0.9, 0.8)],
			[Vector3(s * 0.6, 0, -s * 0.4), 16.0, Color(0.9, 0.3, 0.8)],
			[Vector3(s * 0.5, 0, s * 0.6), 19.0, Color(0.3, 0.6, 1.0)]]:
		var pos: Vector3 = c + t[0]
		var h: float = t[1]
		solid_box(Vector3(7, h, 7), pos + Vector3(0, h * 0.5, 0), facade)
		for face in 4:
			var yaw := face * PI * 0.5
			deco_box(Vector3(6.4, h - 2.0, 0.1),
				pos + Vector3(0, h * 0.5, -3.56).rotated(Vector3.UP, yaw),
				window_mat(t[2], Vector2(5, int(h / 2.2)), 0.4, rng.randf() * 10.0), yaw)
		deco_box(Vector3(7.4, 0.6, 7.4), pos + Vector3(0, h + 0.3, 0), trim)
	neon_sign("BASIN", c + Vector3(-s * 0.55, 23.5, -s * 0.55), Color(0.1, 0.9, 0.8))
	# Two enterable shops: 3 walls + doorway gap front, flat roof + stair up
	for shop in [[Vector3(-s * 0.5, 0, s * 0.45), 0.0], [Vector3(0, 0, -s * 0.1), PI]]:
		var p: Vector3 = c + shop[0]
		var yaw: float = shop[1]
		panel_wall(Vector3(10, 3.4, 0.4), p + Vector3(0, 1.7, -4).rotated(Vector3.UP, yaw),
			facade, trim, yaw)
		for side in [-1.0, 1.0]:
			panel_wall(Vector3(0.4, 3.4, 8), p + Vector3(side * 5, 1.7, 0)
				.rotated(Vector3.UP, yaw), facade, trim, yaw)
		# Front: two wall stubs leaving a 2.4m doorway
		for side in [-1.0, 1.0]:
			solid_box(Vector3(3.8, 3.4, 0.4), p + Vector3(side * 3.1, 1.7, 4)
				.rotated(Vector3.UP, yaw), facade, yaw)
		solid_box(Vector3(10.4, 0.4, 8.8), p + Vector3(0, 3.6, 0).rotated(Vector3.UP, yaw),
			facade, yaw)
		railing(9.6, p + Vector3(0, 3.8, -4.1).rotated(Vector3.UP, yaw), yaw, trim,
			Color(0.1, 0.9, 0.8))
		stairway(p + Vector3(6.2, 0, 3.4).rotated(Vector3.UP, yaw), yaw, 8, 0.45, 0.9,
			1.6, facade, trim)
		wall_light(p + Vector3(0, 3.0, 3.8).rotated(Vector3.UP, yaw), yaw,
			Color(0.95, 0.9, 0.8))
		loot_cluster(p, 4, 3.0, rng)
		add_loot_spawn(p + Vector3(0, 4.0, 0))  # roof
	# Alley cover
	cover_mid(c + Vector3(0, 0, s * 0.55), 0.3, trim)
	cover_low(c + Vector3(-s * 0.2, 0, 0), -0.4, trim)
	l_wall(c + Vector3(s * 0.15, 0, s * 0.2), rng.randf() * TAU, facade)
	for i in 3:
		crate_prop(c + Vector3(rng.randf_range(-s * 0.3, s * 0.3), 0,
			rng.randf_range(-s * 0.3, s * 0.3)), 1.3, rng.randf() * TAU)
	loot_cluster(c, 8, s * 0.7, rng)

## Industrial cluster: open-front warehouse, container maze, pipe runs.
## Mid-range lanes between machinery (Foundry Crossing's language).
func district_foundry_yard(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var steel := pbr_mat("corrugatedsteel005", 0.4, Color(0.55, 0.5, 0.45), 0.8, 0.4)
	var frame := mat(Color(0.12, 0.12, 0.13), 0.55, 0.6)
	var slab := pbr_mat("concrete034", 0.3, Color(0.42, 0.43, 0.45))
	deco_box(Vector3(s * 2, 0.05, s * 2), c + Vector3(0, 0.025, 0), slab)
	# Warehouse: roof on columns, one solid back wall, open front
	var w := c + Vector3(-s * 0.35, 0, -s * 0.3)
	panel_wall(Vector3(16, 5.0, 0.5), w + Vector3(0, 2.5, -5.5), steel, frame)
	for cx in [-7.0, 0.0, 7.0]:
		column_prop(w + Vector3(cx, 0, 5.5), 5.0, frame, frame, 0.7)
	solid_box(Vector3(17, 0.5, 12.5), w + Vector3(0, 5.25, 0), steel)
	hazard_stripe(15.0, w + Vector3(0, 0.06, 5.9), 0.0)
	wall_light(w + Vector3(0, 4.4, -5.2), 0.0, Color(1.0, 0.7, 0.3))
	loot_cluster(w, 5, 5.0, rng)
	# Container maze SE of the warehouse
	for k in [[Vector3(s * 0.3, 0, s * 0.2), 0.2, Color(0.7, 0.3, 0.2)],
			[Vector3(s * 0.45, 0, -s * 0.15), 1.75, Color(0.2, 0.4, 0.6)],
			[Vector3(s * 0.1, 0, s * 0.5), -0.4, Color(0.6, 0.55, 0.2)]]:
		container_prop(c + k[0], k[1], k[2])
		add_loot_spawn(c + (k[0] as Vector3) + Vector3(0, 0.5, 3.0))
	pipe_run(c + Vector3(-s * 0.7, 0.6, s * 0.4), c + Vector3(s * 0.4, 0.6, s * 0.55),
		0.3, frame)
	for i in 4:
		barrel_prop(c + Vector3(rng.randf_range(-s * 0.5, s * 0.5), 0,
			rng.randf_range(-s * 0.5, s * 0.5)), Color(0.55, 0.2, 0.15))
	antenna_prop(c + Vector3(-s * 0.7, 0, -s * 0.6), 11.0)
	cover_mid(c + Vector3(0, 0, 0), rng.randf() * TAU, frame)
	loot_cluster(c, 6, s * 0.7, rng)

## Raised shelf (~12m): the sniper perch over the basin. Two access ramps,
## low parapet cover, comms gear on top (Icy Outpost's language).
func district_icy_overlook(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var ice := pbr_mat("snow006", 0.18, Color(0.85, 0.9, 0.98))
	var dark := mat(Color(0.16, 0.2, 0.26), 0.6, 0.3)
	var h := 12.0
	# The shelf: solid block with a walkable top. Rock skirt + vertical ribs
	# break up the big faces (premium rule: no large flat primitives).
	solid_box(Vector3(s * 2, h, s * 1.7), c + Vector3(0, h * 0.5, 0), ice)
	deco_box(Vector3(s * 2 + 0.4, 0.5, s * 1.7 + 0.4), c + Vector3(0, h + 0.25, 0), dark)
	var skirt := bumpy_mat(Color(0.22, 0.26, 0.32), 0.95, 0.0, 0.9)
	deco_box(Vector3(s * 2 + 0.7, 2.2, s * 1.7 + 0.7), c + Vector3(0, 1.1, 0), skirt)
	for face in [[Vector3(0, 0, s * 0.85), 0.0], [Vector3(0, 0, -s * 0.85), 0.0],
			[Vector3(s, 0, 0), PI * 0.5], [Vector3(-s, 0, 0), PI * 0.5]]:
		var n: Vector3 = face[0]
		var fyaw: float = face[1]
		var width := s * 2 if fyaw != 0.0 else s * 1.7
		var ribs := int(width / 10.0)
		for i in ribs + 1:
			var along := -width * 0.5 + i * (width / maxf(ribs, 1.0))
			deco_box(Vector3(0.5, h - 1.0, 0.5),
				c + n + Vector3(along, h * 0.5 - 0.3, 0).rotated(Vector3.UP, fyaw),
				dark, fyaw)
	deco_box(Vector3(s * 2 + 0.5, 0.14, s * 1.7 + 0.5),
		c + Vector3(0, h - 0.6, 0), glow(Color(0.3, 0.8, 1.0), 1.6))
	# Two long access ramps on opposite faces (south + west). Each climbs
	# along local -Z from a ground point 28m out, topping out just past the
	# shelf lip so the navmesh stitches. No railings in v1 — revisit if the
	# screenshots make the edges read poorly.
	for r in [[Vector3(0, 0, s * 0.85 + 28.0), 0.0], [Vector3(-s - 28.0, 0, 0), -PI * 0.5]]:
		var base: Vector3 = c + r[0]
		var yaw: float = r[1]
		var ramp := solid_box(Vector3(4.0, 0.5, 31.5), Vector3.ZERO, dark, yaw)
		# Lowered so the sloped top SURFACE meets the shelf top flush (the
		# box's half-thickness would otherwise leave a navmesh-breaking lip).
		ramp.position = base + Vector3(0, h * 0.5 - 0.45, -14.0).rotated(Vector3.UP, yaw)
		# Godot Euler order is YXZ: pitch applies in the already-yawed frame,
		# so a plain rotation.x slopes the ramp toward the shelf either way.
		# Positive pitch raises the local -Z (shelf-side) end.
		ramp.rotation.x = atan2(h, 28.0)
	# Parapet cover on the top edges + comms
	for e in [Vector3(-s * 0.7, h, -s * 0.6), Vector3(s * 0.7, h, -s * 0.6),
			Vector3(0, h, s * 0.65)]:
		cover_low(c + e, 0.0, dark)
	antenna_prop(c + Vector3(s * 0.5, h, s * 0.3), 9.0, Color(0.3, 0.8, 1.0))
	crate_prop(c + Vector3(-s * 0.3, h, s * 0.2), 1.4, 0.5, Color(0.7, 0.8, 0.9))
	loot_cluster(c + Vector3(0, h, 0), 6, s * 0.6, rng)
	loot_cluster(c, 4, s * 0.9, rng)  # ground level around the base

## Open southern ground: tilted solar arrays as low cover rows, one pavilion,
## scattered crates. Rotation space, long sightlines (Solar Courtyard's language).
func district_solar_flats(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var panel := mat(Color(0.1, 0.16, 0.38), 0.1, 0.85)
	panel.emission_enabled = true
	panel.emission = Color(0.12, 0.3, 0.65)
	panel.emission_energy_multiplier = 0.8  # solar glass sheen, reads at range
	var stand := mat(Color(0.42, 0.43, 0.46), 0.55, 0.55)
	var stone := pbr_mat("pavingstones070", 0.3, Color(0.6, 0.58, 0.52))
	# Three rows of solar arrays: solid stands (crouch cover) + tilted deco panels
	for row in 3:
		var z := -s * 0.6 + row * s * 0.6
		for i in 4:
			var p := c + Vector3(-s * 0.75 + i * s * 0.5, 0, z)
			solid_box(Vector3(3.6, 1.1, 0.4), p + Vector3(0, 0.55, 0), stand)
			var top := deco_box(Vector3(3.8, 0.08, 2.6), p + Vector3(0, 1.35, -0.6), panel)
			top.rotation.x = -0.5
			if i == 1:
				add_loot_spawn(p + Vector3(0, 0.5, 1.2))
	# Pavilion: 4 columns + roof, open all sides
	var pv := c + Vector3(s * 0.55, 0, s * 0.55)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			column_prop(pv + Vector3(cx * 3.2, 0, cz * 3.2), 3.6, stone, stand, 0.8)
	solid_box(Vector3(8.4, 0.45, 8.4), pv + Vector3(0, 3.85, 0), stone)
	loot_cluster(pv, 4, 3.0, rng)
	for i in 3:
		crate_prop(c + Vector3(rng.randf_range(-s, s * 0.4), 0,
			rng.randf_range(-s * 0.4, s)), 1.5, rng.randf() * TAU)
	loot_cluster(c, 8, s * 0.8, rng)
