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
var terrain: ReliefTerrain      # set by build_relief_ground; null on flat maps

## Flat base ground spanning the playable square. Verticality comes from
## district platforms/shelves, never trimesh terrain (web + server physics).
func build_ground(ground_mat: Material) -> void:
	solid_box(Vector3(map_size, 1.0, map_size), Vector3(0, -0.5, 0), ground_mat)

## Rolling heightfield ground (ReliefTerrain) replacing the flat slab: one
## seeded noise field drives both the visual mesh and a HeightMapShape3D
## collider (web + server safe; navmesh baker parses it). Districts sit on flat
## pads carved at height 0 so all their geometry stays flush; the terrain shapes
## only the approaches between them and sinks toward the water at the edges so
## the playfield reads as an island. `pads` is an Array of [center: Vector3,
## radius: float] — one per district footprint (radius ≥ footprint + margin).
func build_relief_ground(ground_mat: Material, amplitude: float, seed_val: int,
		pads: Array) -> void:
	terrain = ReliefTerrain.new()
	terrain.size = map_size + 40.0   # shore sink sits beyond the playable square
	terrain.amplitude = amplitude
	terrain.noise_seed = seed_val
	terrain.material = ground_mat
	for p in pads:
		var c: Vector3 = p[0]
		terrain.add_pad(Vector2(c.x, c.z), p[1] as float, 0.0)
	add_child(terrain)

## Ground height at a world XZ — 0 on flat maps, the heightfield height on
## relief maps. Use it to seat scattered cover, props, loot, and spawns.
func ground_y(x: float, z: float) -> float:
	return terrain.height_at(x, z) if terrain else 0.0

## Returns `pos` with its Y replaced by the ground height at its XZ plus the
## original Y as an offset above ground. Seats loose geometry on the relief so
## nothing floats or sinks where the terrain rolls.
func seat(pos: Vector3) -> Vector3:
	return Vector3(pos.x, ground_y(pos.x, pos.z) + pos.y, pos.z)

## Large water plane + lethal kill_y for relief maps. The terrain's sunken
## edges drop below the water line, so walking off the island wades into water
## and then past kill_y. Call after build_relief_ground.
## Water plane + lethal kill_y for relief maps. `tropic` swaps the moody dark
## neon-night water for the bright turquoise tropical look (kept opt-in so the
## neon maps that call this are unchanged).
func build_relief_water(water_y := -5.0, kill := -9.0, tropic := false) -> void:
	kill_y = kill
	add_child(_make_water(map_size * 3.0, water_y, tropic))

## Water plane. Dark neon-night by default; `tropic` makes it turquoise with a
## low-roughness sheen, faint shallow glow, and a slowly drifting generated normal
## so it reads as moving water (web-safe — no screen/reflection passes).
func _make_water(span: float, y: float, tropic := false) -> MeshInstance3D:
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(span, span)
	water.mesh = plane
	var m := mat(Color(0.04, 0.13, 0.2), 0.08, 0.0)
	m.emission_enabled = true
	m.emission = Color(0.02, 0.1, 0.16)
	m.emission_energy_multiplier = 0.6
	if tropic:
		m.albedo_color = Color(0.08, 0.55, 0.58)
		m.metallic = 0.15
		m.emission = Color(0.05, 0.34, 0.36)
		m.emission_energy_multiplier = 0.5
		var nrm := "res://assets/textures/water_normal_normalgl.jpg"
		if ResourceLoader.exists(nrm):
			m.normal_enabled = true
			m.normal_texture = load(nrm)
			m.normal_scale = 0.7
			m.uv1_scale = Vector3.ONE * maxf(span * 0.05, 1.0)
			# Drift the normal; integer wrap = seamless loop on the tiling texture.
			var tw := create_tween().set_loops()
			tw.tween_property(m, "uv1_offset", Vector3(1, 1, 0), 22.0)
			tw.tween_property(m, "uv1_offset", Vector3.ZERO, 0.0)
	water.material_override = m
	water.position = Vector3(0, y, 0)
	return water

## Seeded scatter of cover that seats every piece on the relief terrain and
## salts in organic crags/boulders, so the open ground between districts reads
## as landscape rather than a flat field. Same self-spacing + keep-clear rules
## as MapBase.scatter_cover, but terrain-aware and richer.
func scatter_terrain_cover(material: Material, rock_mat: Material, seed_val: int,
		count: int, min_r: float, max_r: float, keep_clear: Array,
		clear_r: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var placed: Array[Vector3] = []
	var attempts := 0
	while placed.size() < count and attempts < count * 30:
		attempts += 1
		var ang := rng.randf() * TAU
		var r := rng.randf_range(min_r, max_r)
		var pos := Vector3(cos(ang) * r, 0, sin(ang) * r)
		var ok := true
		for kc: Vector3 in keep_clear:
			if Vector2(pos.x, pos.z).distance_to(Vector2(kc.x, kc.z)) < clear_r:
				ok = false
				break
		for pp in placed:
			if pos.distance_to(pp) < 5.0:
				ok = false
				break
		if not ok:
			continue
		placed.append(pos)
		var yaw := rng.randf() * TAU
		var roll := rng.randf()
		if roll < 0.28:
			# Organic crag/boulder cluster: the landscape filler
			var id: String = ["crag_a", "crag_b", "boulder_a", "boulder_b"][rng.randi_range(0, 3)]
			var gp := glb_prop(id, seat(pos + Vector3(0, -0.4, 0)),
				rng.randf_range(2.2, 4.5), yaw, rock_mat)
			if gp == null:  # glb missing: fall back to a chunky rock box
				var s := rng.randf_range(2.4, 3.6)
				solid_box(Vector3(s, s * 0.8, s), seat(pos + Vector3(0, s * 0.3, 0)),
					rock_mat, yaw)
		elif roll < 0.5:
			solid_box(Vector3(rng.randf_range(2.4, 3.2), 1.35, 0.6),
				seat(pos + Vector3(0, 0.675, 0)), material, yaw)
		elif roll < 0.75:
			var w := rng.randf_range(2.2, 3.0)
			solid_box(Vector3(w, 2.6, rng.randf_range(1.6, 2.2)),
				seat(pos + Vector3(0, 1.3, 0)), material, yaw)
		else:
			var s := rng.randf_range(1.6, 2.2)
			var h := rng.randf_range(1.2, 1.4)
			solid_box(Vector3(s, h, s), seat(pos + Vector3(0, h * 0.5, 0)), material, yaw)

# ---------------------------------------------------------------------------
# Atmosphere (premium art spec §"Lighting And Atmosphere"). Built only from
# features that survive the GL-Compatibility web renderer — rich procedural
# sky, strong cool/warm directional contrast, depth + height fog, glow on
# emissives, GPU-particle air — never the Forward+-only volumetric fog / SSR /
# SSAO that the web build silently drops. One call configures a moody coastal-
# night look both BR maps share, tuned per map by palette.
# ---------------------------------------------------------------------------

## A dusk/night procedural sky with a cool zenith and a warmer horizon band
## (distant city glow) so the scene is never one flat hue.
func br_sky(top: Color, horizon: Color, ground: Color) -> Sky:
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = top
	sm.sky_horizon_color = horizon
	sm.sky_curve = 0.12
	sm.sky_energy_multiplier = 1.0
	sm.ground_bottom_color = ground
	sm.ground_horizon_color = horizon
	sm.ground_curve = 0.1
	sm.sun_angle_max = 18.0
	sm.sun_curve = 0.05
	sm.use_debanding = true
	sky.sky_material = sm
	return sky

## Configures `env` with the shared BR night atmosphere, then creates the cool
## key sun (via setup_environment) plus a dim warm fill from the opposite low
## angle so shadows read warm instead of dead black (cinematic warm/cool split).
## Call this from a map's _environment() instead of building the env by hand.
func br_atmosphere(env: Environment, p: Dictionary) -> void:
	env.background_mode = Environment.BG_SKY
	env.sky = br_sky(p.sky_top, p.sky_horizon, p.sky_ground)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = p.ambient
	env.ambient_light_energy = p.ambient_energy
	# Fog: thin depth haze that fades distance INTO the sky (aerial perspective,
	# so the playfield reads crisp from above) plus a low ground mist layer for
	# atmosphere at eye level. Both work in the compatibility renderer.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = p.fog_color
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.18
	env.fog_density = p.fog_density
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.1
	env.fog_height = p.get("fog_height", -1.0)
	env.fog_height_density = p.get("fog_height_density", 0.05)
	setup_environment(env, p.sun_color, p.sun_energy, p.sun_angle)
	# Richer glow than the setup_environment defaults so neon/lava/ice emissives
	# bloom and carry the color script across the map.
	env.glow_intensity = 1.15
	env.glow_strength = 1.05
	env.glow_bloom = 0.22
	env.glow_hdr_threshold = 0.85
	# Warm fill light: shadowless, low, opposite the key, lifts the cool shadows.
	var fill := DirectionalLight3D.new()
	fill.light_color = p.fill_color
	fill.light_energy = p.fill_energy
	fill.shadow_enabled = false
	add_child(fill)
	var fdir: Vector3 = p.get("fill_angle", Vector3(0.7, -0.35, 0.5))
	fill.look_at_from_position(-fdir * 30.0, Vector3.ZERO, Vector3.UP)

## Bright tropical-noon preset for the tropical maps: a high warm sun for short
## crisp shadows, a blue sky with a bright pale horizon, clear air (thin warm
## haze for aerial perspective on the big map), a cool sky-bounce fill, and
## sparse warm pollen motes. `fog_density` scales with map extent (pass higher
## for the 400m archipelago). Mirrors br_atmosphere's web-safe feature set.
func tropic_atmosphere(env: Environment, fog_density := 0.0006) -> void:
	br_atmosphere(env, {
		"sky_top": Color(0.16, 0.42, 0.80),
		"sky_horizon": Color(0.66, 0.84, 0.93),
		"sky_ground": Color(0.40, 0.45, 0.40),
		"ambient": Color(0.70, 0.82, 0.96),
		"ambient_energy": 1.1,
		"fog_color": Color(0.72, 0.86, 0.95),
		"fog_density": fog_density,
		"fog_height": -2.0,
		"fog_height_density": 0.015,
		"sun_color": Color(1.0, 0.96, 0.86),
		"sun_energy": 1.5,
		"sun_angle": Vector3(-0.35, -0.92, -0.22),   # high noon = short shadows
		"fill_color": Color(0.58, 0.78, 1.0),
		"fill_energy": 0.30,
		"fill_angle": Vector3(0.5, -0.4, 0.6),
	})
	add_light_motes(map_size * 0.9, Color(1.0, 0.92, 0.70), 150, 24.0)

# ---------------------------------------------------------------------------
# Tropical building kit (shared by Tropic Atoll + the archipelago's Coastal
# Town). Code-built per the art direction (only organics/hero shapes are GLB):
# tropic_wood walls + a tinted tiled gable roof + a furnished "hut" interior.
# ---------------------------------------------------------------------------

## Gable roof: two tiled slopes meeting at a ridge, eave overhang, ridge beam,
## and gable-end infill. `eave` is the wall-top center; slopes tilt across local
## X (so the ridge runs along local Z / depth).
func gable_roof(eave: Vector3, w: float, d: float, yaw: float, roof_mat: Material,
		beam_mat: Material, gable_mat: Material, pitch := 0.55) -> void:
	var rise := pitch * w * 0.5
	var slope := sqrt((w * 0.5) * (w * 0.5) + rise * rise)
	var angle := atan2(rise, w * 0.5)
	var ovh := 0.6
	# Solid roof slabs so players/shots don't phase through the roof (a deco roof
	# reads fine from outside but is a bug the moment anyone gets on top of it).
	for s in [-1.0, 1.0]:
		var slab := solid_box(Vector3(slope + ovh, 0.16, d + ovh * 2.0), Vector3.ZERO, roof_mat)
		slab.position = eave + Vector3(s * w * 0.25, rise * 0.5, 0).rotated(Vector3.UP, yaw)
		# Inner (ridge) edge high, outer (eave) edge low -> a peaked gable.
		slab.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -s * angle)
	deco_box(Vector3(0.28, 0.28, d + ovh * 2.0),
		eave + Vector3(0, rise + 0.05, 0).rotated(Vector3.UP, yaw), beam_mat, yaw)
	# Solid gable-end triangles (close the interior ceiling, block the eave gap).
	for s in [-1.0, 1.0]:
		solid_box(Vector3(w * 0.5, rise, 0.12),
			eave + Vector3(0, rise * 0.5, s * d * 0.5).rotated(Vector3.UP, yaw), gable_mat, yaw)

## A complete tropical hut: corner posts, tropic_wood walls with a front + back
## doorway and shuttered side windows, a `roof_tint`-tinted tiled gable roof, and
## (if `enterable`) a furnished interior. `yaw` faces the front doorway.
func tropic_hut(c: Vector3, size: Vector3, yaw: float, wall_mat: Material,
		roof_tint: Color, enterable := true, style := "hut") -> void:
	var w := size.x
	var wall_h := size.y
	var d := size.z
	var roof := pbr_mat("roof_tile", 0.5, roof_tint, 0.65)
	var post := mat(roof_tint.darkened(0.6), 0.7)
	var shutter := mat(Color(0.15, 0.12, 0.09), 0.7)
	var th := 0.3
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			deco_box(Vector3(0.32, wall_h + 0.2, 0.32),
				c + Vector3(cx * w * 0.5, wall_h * 0.5, cz * d * 0.5).rotated(Vector3.UP, yaw),
				post, yaw)
	for face in [[d * 0.5, 2.4], [-d * 0.5, 2.2]]:
		var zoff: float = face[0]
		var door: float = face[1]
		var stub := (w - door) * 0.5
		for side in [-1.0, 1.0]:
			solid_box(Vector3(stub, wall_h, th),
				c + Vector3(side * (door + stub) * 0.5, wall_h * 0.5, zoff).rotated(Vector3.UP, yaw),
				wall_mat, yaw)
		deco_box(Vector3(door, 0.5, th + 0.05),
			c + Vector3(0, wall_h - 0.25, zoff).rotated(Vector3.UP, yaw), post, yaw)
	for side in [-1.0, 1.0]:
		panel_wall(Vector3(th, wall_h, d), c + Vector3(side * w * 0.5, wall_h * 0.5, 0)
			.rotated(Vector3.UP, yaw), wall_mat, post, yaw)
		deco_box(Vector3(th + 0.06, 1.0, 1.6),
			c + Vector3(side * w * 0.5, wall_h * 0.6, 0).rotated(Vector3.UP, yaw), shutter, yaw)
	gable_roof(c + Vector3(0, wall_h, 0), w, d, yaw, roof, post, wall_mat)
	if enterable:
		interior_pass(c, Vector3(w - 0.6, wall_h, d - 0.6), yaw, style)

# ---------------------------------------------------------------------------
# Organic cover vocabulary (shared by the tropical maps). Cover that reads as a
# real rock formation / crate stack / terrain spine, never a bare colored slab.
# ---------------------------------------------------------------------------

## A natural rock outcrop that fully hides a standing player. The collision box is
## INVISIBLE and kept smaller than the boulders piled around it, so the silhouette
## is all rounded rock. `rock_mat` skins the crags/boulders to the biome.
func rock_cover(p: Vector3, rock_mat: Material, rng: RandomNumberGenerator) -> void:
	var h := rng.randf_range(2.0, 2.6)
	collider_box(Vector3(1.6, h, 1.6), p + Vector3(0, h * 0.5, 0), rng.randf() * TAU)
	glb_prop("crag_a" if rng.randf() < 0.5 else "crag_b", p + Vector3(0, -0.3, 0),
		h + rng.randf_range(0.3, 0.9), rng.randf() * TAU, rock_mat)
	var n := rng.randi_range(3, 4)
	for i in n:
		var ang := TAU * i / n + rng.randf_range(-0.4, 0.4)
		var rad := rng.randf_range(0.7, 1.1)
		glb_prop("boulder_a" if i % 2 == 0 else "boulder_b",
			p + Vector3(cos(ang) * rad, -0.2, sin(ang) * rad),
			rng.randf_range(2.4, 3.4), rng.randf() * TAU, rock_mat)

## A stack of crates (two side by side + one on top): chest/standing cover.
func crate_stack(p: Vector3, rng: RandomNumberGenerator, tint := Color(0.8, 0.72, 0.5)) -> void:
	var yaw := rng.randf() * TAU
	crate_prop(p + Vector3(-0.7, 0, 0).rotated(Vector3.UP, yaw), 1.4, yaw, tint)
	crate_prop(p + Vector3(0.8, 0, 0.2).rotated(Vector3.UP, yaw), 1.3, yaw + 0.15, tint)
	crate_prop(p + Vector3(-0.1, 1.4, 0.1).rotated(Vector3.UP, yaw), 1.2, yaw + 0.3, tint)

## A natural ridge spine along a radial direction `d` (unit XZ), from radius
## `r0` to `r1`, ~4m tall and solid (blocks standing LOS + movement), wrapped in
## crags (rocky) or trees+bushes (jungle) so the collision core is never the
## silhouette. Snakes sideways so it reads as terrain, not a wall. Used to break
## cross-map sightlines between districts while leaving routes around the ends.
func ridge_wall(d: Vector3, r0: float, r1: float, rock_mat: Material,
		hedge_mat: Material, rng: RandomNumberGenerator, step := 7.0,
		h_min := 3.4, h_max := 4.4) -> void:
	var perp := d.cross(Vector3.UP)
	var base_yaw := atan2(d.x, d.z)
	var r := r0
	while r < r1:
		var snake := sin(r * 0.22) * 3.0 + rng.randf_range(-1.0, 1.0)
		var p := seat(d * r + perp * snake)
		var rocky := rng.randf() < 0.5
		var h := rng.randf_range(h_min, h_max)
		var yaw := base_yaw + rng.randf_range(-0.25, 0.25)
		# The snaking, rock/jungle-textured solid box IS the visual; a GLB wrap goes
		# only on ~every 2nd segment (perf: a crag/tree per segment is hundreds of
		# extra draw calls across a 400m map of ridges).
		solid_box(Vector3(3.4, h, 6.4), p + Vector3(0, h * 0.5, 0),
			rock_mat if rocky else hedge_mat, yaw)
		if int(r / step) % 2 == 0:
			if rocky:
				glb_prop("crag_a" if rng.randf() < 0.5 else "crag_b", p + Vector3(0, -0.3, 0),
					h * rng.randf_range(1.05, 1.3), rng.randf() * TAU, rock_mat)
			else:
				glb_prop("jungle_tree", p, rng.randf_range(1.3, 1.7), rng.randf() * TAU)
		r += step

## Slow-drifting glowing motes filling the air over the playfield — gives the
## atmosphere substance and catches the map's accent color. One cheap
## GPUParticles field (a couple hundred additive billboards), web-safe.
func add_light_motes(area: float, color: Color, count := 200, ceiling := 26.0) -> void:
	var parts := GPUParticles3D.new()
	parts.amount = count
	parts.lifetime = 9.0
	parts.preprocess = 7.0
	parts.randomness = 1.0
	parts.visibility_aabb = AABB(
		Vector3(-area * 0.5, -2, -area * 0.5), Vector3(area, ceiling + 6, area))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(area * 0.5, ceiling * 0.5, area * 0.5)
	pm.direction = Vector3(0.3, 0.05, 0.15)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.8
	pm.gravity = Vector3(0, 0.015, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_scale = 0.8
	pm.scale_min = 0.4
	pm.scale_max = 1.0
	parts.process_material = pm
	var mote := QuadMesh.new()
	mote.size = Vector2(0.08, 0.08)
	var mm := glow(color, 2.2)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mm.billboard_keep_scale = true
	mote.material = mm
	parts.draw_pass_1 = mote
	add_child(parts)
	parts.position = Vector3(0, ceiling * 0.5, 0)

## Water beyond the playable edge. Walking off the map drops the player into
## water below ground level; kill_y makes it lethal (grace warning is BR-2).
func build_water_boundary() -> void:
	kill_y = -1.5
	add_child(_make_water(map_size * 2.5, -2.0))

func add_loot_spawn(pos: Vector3) -> void:
	loot_spawn_points.append(pos)

## Author a seeded cluster of loot spawns around a district center.
func loot_cluster(center: Vector3, count: int, radius: float,
		rng: RandomNumberGenerator) -> void:
	for i in count:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(radius * 0.15, radius)
		add_loot_spawn(center + Vector3(cos(ang) * r, 0.5, sin(ang) * r))

## Web perf (spec §9): small detail meshes stop rendering past `range_end`;
## fog hides the cutoff. Big structures (towers, shelf, banks) stay visible.
## Call after all districts are built, before bake_navmesh.
func apply_distance_culling(range_end := 260.0, big_size := 12.0) -> void:
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for child in n.get_children():
			stack.push_back(child)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var aabb := mi.get_aabb()
			if aabb.size.length() < big_size:
				mi.visibility_range_end = range_end
				mi.visibility_range_end_margin = 25.0
				mi.visibility_range_fade_mode = \
					GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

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
	# Two enterable shops: doorway front AND back door (no one-door camp
	# rooms — interior kit spec), flat roof + stair up, furnished interior.
	for shop in [[Vector3(-s * 0.5, 0, s * 0.45), 0.0], [Vector3(0, 0, -s * 0.1), PI]]:
		var p: Vector3 = c + shop[0]
		var yaw: float = shop[1]
		# Back: stubs leaving a 2.0m rear door at the east corner
		panel_wall(Vector3(6.6, 3.4, 0.4), p + Vector3(-1.7, 1.7, -4)
			.rotated(Vector3.UP, yaw), facade, trim, yaw)
		solid_box(Vector3(1.4, 3.4, 0.4), p + Vector3(4.3, 1.7, -4)
			.rotated(Vector3.UP, yaw), facade, yaw)
		solid_box(Vector3(2.0, 1.2, 0.4), p + Vector3(2.6, 2.8, -4)
			.rotated(Vector3.UP, yaw), facade, yaw)
		for side in [-1.0, 1.0]:
			panel_wall(Vector3(0.4, 3.4, 8), p + Vector3(side * 5, 1.7, 0)
				.rotated(Vector3.UP, yaw), facade, trim, yaw)
		# Front: two wall stubs leaving a 2.4m doorway
		for side in [-1.0, 1.0]:
			solid_box(Vector3(3.8, 3.4, 0.4), p + Vector3(side * 3.1, 1.7, 4)
				.rotated(Vector3.UP, yaw), facade, yaw)
		interior_pass(p, Vector3(10, 3.4, 8), yaw, "shop")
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
	interior_pass(w, Vector3(16, 5.0, 11), 0.0, "industrial")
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
	var ice_rock := pbr_mat("snow006", 0.22, Color(0.66, 0.74, 0.88), 0.9)
	# Ice seracs on the shelf top: tall crags clustered at the rear corners give
	# the perch a jagged ice-formation silhouette (cover for the sniper too)
	# instead of a bare slab, while leaving the firing line over the basin open.
	for spire in [[Vector3(-s * 0.6, 0, -s * 0.45), 3.0], [Vector3(-s * 0.3, 0, -s * 0.6), 3.8],
			[Vector3(s * 0.55, 0, -s * 0.5), 2.6]]:
		glb_prop("crag_a", c + (spire[0] as Vector3) + Vector3(0, h - 0.4, 0),
			spire[1] as float, rng.randf() * TAU, ice_rock)
	# A glowing ice shard as the district's beacon, visible across the basin.
	var shard := deco_box(Vector3(0.5, 4.5, 0.5), c + Vector3(s * 0.1, h + 2.0, -s * 0.7),
		glow(Color(0.5, 0.85, 1.0), 2.2))
	shard.rotation.z = 0.12
	# Ice crags wedged against the base so the shelf reads as carved rock/ice,
	# not a single white primitive (premium rule: break up big flat faces). Skip
	# the two ramp faces (south +Z, west -X) so access stays clear.
	for ci in 7:
		var ang := TAU * ci / 7.0
		var off := Vector3(cos(ang) * (s + 1.0), 0, sin(ang) * (s * 0.85 + 1.0))
		if off.z > s * 0.6 or off.x < -s * 0.6:
			continue  # keep the ramp approaches clear
		glb_prop("crag_b" if ci % 2 == 0 else "boulder_b", c + off + Vector3(0, -0.4, 0),
			rng.randf_range(2.2, 3.8), rng.randf() * TAU, ice_rock)
	loot_cluster(c + Vector3(0, h, 0), 6, s * 0.6, rng)
	loot_cluster(c, 4, s * 0.9, rng)  # ground level around the base

## Open southern ground: tilted solar arrays as low cover rows, one pavilion,
## scattered crates. Rotation space, long sightlines (Solar Courtyard's language).
func district_solar_flats(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var panel := mat(Color(0.08, 0.13, 0.34), 0.12, 0.8)
	panel.emission_enabled = true
	panel.emission = Color(0.14, 0.32, 0.7)
	panel.emission_energy_multiplier = 0.95  # solar glass sheen, reads at range
	var cell := mat(Color(0.04, 0.06, 0.13), 0.25, 0.6)  # mullions between cells
	var stand := mat(Color(0.4, 0.41, 0.45), 0.55, 0.55)
	var stone := pbr_mat("pavingstones070", 0.3, Color(0.62, 0.6, 0.54))
	# Ground pad: the footprint reads as a paved solar farm, not bare terrain
	# (every district lays its own floor; solar's was missing). Trim border too.
	deco_box(Vector3(s * 2, 0.06, s * 2), c + Vector3(0, 0.03, 0), stone)
	deco_box(Vector3(s * 2 + 0.3, 0.1, 0.3), c + Vector3(0, 0.05, -s), stand)
	deco_box(Vector3(s * 2 + 0.3, 0.1, 0.3), c + Vector3(0, 0.05, s), stand)
	# Three rows of tilted solar arrays. Each: a solid stand (crouch cover), a
	# torque-tube spine, the tilted panel with a cell-grid mullion cross, and a
	# rear support strut — so they read as real arrays, not floating slabs.
	for row in 3:
		var z := -s * 0.6 + row * s * 0.6
		for i in 4:
			var p := c + Vector3(-s * 0.75 + i * s * 0.5, 0, z)
			solid_box(Vector3(3.6, 1.1, 0.4), p + Vector3(0, 0.55, 0), stand)
			deco_box(Vector3(3.9, 0.16, 0.16), p + Vector3(0, 1.12, 0), stand)  # torque tube
			var ctr := p + Vector3(0, 1.35, -0.6)
			var top := deco_box(Vector3(3.8, 0.08, 2.6), ctr, panel)
			top.rotation.x = -0.5
			# Mullion cross dividing the glass into cells (shares the panel tilt)
			var mx := deco_box(Vector3(3.82, 0.09, 0.06), ctr + Vector3(0, 0.01, 0), cell)
			mx.rotation.x = -0.5
			var mz := deco_box(Vector3(0.06, 0.09, 2.62), ctr + Vector3(0, 0.01, 0), cell)
			mz.rotation.x = -0.5
			var strut := deco_box(Vector3(0.12, 1.5, 0.12), p + Vector3(0, 1.35, -1.5), stand)
			strut.rotation.x = 0.5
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

## Floating platforms stepping down toward a void inlet; fall risk = reward
## (Sky Platform's language). The void under the platforms is lethal via the
## map's kill_y — author this district at the map edge over water.
func district_sky_docks(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var deck := pbr_mat("metalplates006", 0.4, Color(0.75, 0.8, 0.9), 0.5, 0.7)
	var frame := mat(Color(0.14, 0.16, 0.2), 0.55, 0.6)
	var heights := [10.0, 7.5, 5.0, 7.5, 10.0]
	for i in 5:
		var ang := -PI * 0.5 + i * PI * 0.25
		var p := c + Vector3(cos(ang) * s * 0.8, 0, sin(ang) * s * 0.8)
		var h: float = heights[i]
		var size := rng.randf_range(7.0, 10.0)
		solid_box(Vector3(size, 0.8, size), p + Vector3(0, h, 0), deck)
		deco_box(Vector3(size + 0.3, 0.25, size + 0.3),
			p + Vector3(0, h + 0.5, 0), frame)
		railing(size - 0.5, p + Vector3(0, h + 0.4, -size * 0.5 + 0.3), 0.0,
			frame, Color(0.2, 0.85, 1.0))
		# Connector bridge to the next platform
		if i < 4:
			var next_ang := -PI * 0.5 + (i + 1) * PI * 0.25
			var np := c + Vector3(cos(next_ang) * s * 0.8, 0, sin(next_ang) * s * 0.8)
			var mid := (p + np) * 0.5
			var nh: float = heights[i + 1]
			var bh := (h + nh) * 0.5 + 0.4
			var dir := np - p
			var bridge := solid_box(Vector3(2.2, 0.3, dir.length() * 0.6),
				Vector3.ZERO, frame, atan2(-dir.x, -dir.z))
			bridge.position = mid + Vector3(0, bh, 0)
			bridge.rotation.x = atan2(nh - h, dir.length() * 0.6)
		loot_cluster(p + Vector3(0, h + 0.5, 0), 3, size * 0.3, rng)
	# Central hub platform, highest, best loot
	solid_box(Vector3(9, 0.8, 9), c + Vector3(0, 12.0, 0), deck)
	antenna_prop(c + Vector3(0, 12.4, 0), 8.0, Color(0.2, 0.85, 1.0))
	loot_cluster(c + Vector3(0, 12.5, 0), 4, 3.0, rng)
	# Access: one long ramp from the inland side
	var ramp := solid_box(Vector3(3.5, 0.4, 34.0), Vector3.ZERO, frame, 0.0)
	ramp.position = c + Vector3(0, 5.0, s * 0.8 + 15.0)
	ramp.rotation.x = atan2(10.0, 32.0)

## Canyon scar cut below grade with lava channels (hazard, not instant death)
## and chokepoint bridges (Lava Pit's language). `hazard` ticks 8 dps.
func district_lava_fissure(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var basalt := bumpy_mat(Color(0.28, 0.23, 0.22), 0.95, 0.0, 1.0)
	var strata := mat(Color(0.42, 0.3, 0.24), 0.85)
	var lava := glow(Color(1.0, 0.35, 0.08), 2.2)
	var depth := 8.0
	# Canyon walls: two long banks leaving a fissure floor between them.
	# Strata bands + glowing cracks break up the big faces (premium rule).
	for side in [-1.0, 1.0]:
		solid_box(Vector3(s * 2.4, depth, s * 0.55),
			c + Vector3(0, depth * 0.5, side * s * 0.75), basalt)
		for band_y in [depth * 0.3, depth * 0.62]:
			deco_box(Vector3(s * 2.4 + 0.15, 0.5, s * 0.55 + 0.15),
				c + Vector3(0, band_y, side * s * 0.75), strata)
		deco_box(Vector3(s * 2.4 + 0.1, 0.1, s * 0.55 + 0.1),
			c + Vector3(0, 0.45, side * s * 0.75), lava)
		for lx in [-s * 0.7, 0.0, s * 0.7]:
			wall_light(c + Vector3(lx, 2.2, side * s * 0.46), 0.0,
				Color(1.0, 0.45, 0.1), 1.8, 12.0)
	# Fissure floor at grade between the two raised banks, with lava strips
	solid_box(Vector3(s * 2.4, 0.6, s * 0.95), c + Vector3(0, -0.3, 0), basalt)
	for i in 3:
		var x := -s * 0.8 + i * s * 0.8
		deco_box(Vector3(s * 0.5, 0.08, 2.2), c + Vector3(x, 0.35, 0), lava)
		hazard_floor(Vector3(s * 0.5, 1.2, 2.2), c + Vector3(x, 0.9, 0), 8.0)
	# Chokepoint bridges over the scar at canyon-top height
	for x in [-s * 0.55, s * 0.55]:
		solid_box(Vector3(3.0, 0.5, s * 1.6), c + Vector3(x, depth + 0.25, 0), basalt)
		railing(3.0, c + Vector3(x, depth + 0.5, -s * 0.78), 0.0, basalt)
	# Stairs up the west bank to bridge height (18 × 0.45 = 8.1m)
	stairway(c + Vector3(-s * 0.55, 0.1, s * 1.6), 0.0, 18, 0.45, 0.9, 2.6,
		basalt, basalt)
	add_embers(s * 1.6, Color(1.0, 0.5, 0.12))
	loot_cluster(c, 8, s * 0.6, rng)
	for x in [-s * 0.55, s * 0.55]:
		add_loot_spawn(c + Vector3(x, depth + 0.8, 0))  # bridge loot

## Invisible Area3D that ticks `dps` damage while a fighter stands in it.
func hazard_floor(size: Vector3, pos: Vector3, dps: float) -> void:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	area.add_child(col)
	add_child(area)
	area.position = pos
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	area.add_child(t)
	t.timeout.connect(func() -> void:
		for body in area.get_overlapping_bodies():
			if body is DuelPlayer and (body as DuelPlayer).alive:
				(body as DuelPlayer).take_damage(dps * 0.5, null))
