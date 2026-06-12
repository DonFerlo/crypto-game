class_name MapBase
extends Node3D
## Shared helpers for procedurally built arenas. Subclasses build geometry in
## _ready() and fill spawn_points / waypoints.

var spawn_points: Array[Transform3D] = []
var waypoints: Array[Vector3] = []
var pickups: Array[Pickup] = []
var kill_y := -25.0  # falling below this = death

## Factory shared by offline MatchManager and the dedicated server.
## Uses load() so the base class has no compile-time dependency on subclasses.
static func create(map_id: int) -> MapBase:
	match map_id:
		GameState.MapId.SKY_PLATFORM:
			return load("res://scripts/maps/sky_platform.gd").new()
		GameState.MapId.SOLAR_COURTYARD:
			return load("res://scripts/maps/solar_courtyard.gd").new()
		GameState.MapId.ICY_OUTPOST:
			return load("res://scripts/maps/icy_outpost.gd").new()
		GameState.MapId.LAVA_PIT:
			return load("res://scripts/maps/lava_pit.gd").new()
		_:
			return load("res://scripts/maps/neon_city.gd").new()

func add_pickup(type: Pickup.Type, pos: Vector3) -> void:
	var p := Pickup.new()
	p.type = type
	add_child(p)
	p.position = pos
	pickups.append(p)

static func mat(color: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m

static func glow(color: Color, energy := 2.5) -> StandardMaterial3D:
	var m := mat(color, 0.4)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

func solid_box(size: Vector3, pos: Vector3, material: Material, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.position = pos
	body.rotation.y = yaw
	return body

func deco_box(size: Vector3, pos: Vector3, material: Material, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	add_child(mi)
	mi.position = pos
	mi.rotation.y = yaw
	return mi

func neon_sign(text: String, pos: Vector3, color: Color, size := 220, yaw := 0.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.01
	label.modulate = color
	label.outline_size = 18
	label.outline_modulate = Color(color, 0.35)
	label.double_sided = false
	add_child(label)
	label.position = pos
	label.rotation.y = yaw
	return label

func add_spawn(pos: Vector3, face_toward: Vector3) -> void:
	var t := Transform3D.IDENTITY
	t.origin = pos
	var dir := face_toward - pos
	t.basis = Basis(Vector3.UP, atan2(-dir.x, -dir.z))
	spawn_points.append(t)

func setup_environment(env: Environment, sun_color := Color(0.8, 0.85, 1.0),
		sun_energy := 0.6, sun_angle := Vector3(-0.9, -0.6, -0.4)) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = Settings.glow_enabled()
	env.glow_intensity = 0.9
	env.glow_bloom = 0.15
	# Screen-space depth: reflections on glossy floors, contact shadows in corners
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssao_enabled = true
	env.ssao_intensity = 2.2
	env.ssao_radius = 1.5
	env.ssil_enabled = true
	env.ssil_intensity = 1.2
	# Filmic punch
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.18
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	if sun_energy > 0.0:
		var sun := DirectionalLight3D.new()
		sun.light_color = sun_color
		sun.light_energy = sun_energy
		sun.shadow_enabled = Settings.shadows_enabled()
		sun.shadow_bias = 0.03
		add_child(sun)
		sun.look_at_from_position(Vector3.ZERO - sun_angle * 30.0, Vector3.ZERO, Vector3.UP)

## Loads an ambientCG PBR set from assets/textures (triplanar so it maps
## cleanly onto procedural boxes regardless of their UVs / size).
static func pbr_mat(tex: String, uv_scale := 0.25, tint := Color.WHITE,
		rough := 1.0, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	var base := "res://assets/textures/%s" % tex
	m.albedo_texture = load(base + "_color.jpg")
	if ResourceLoader.exists(base + "_normalgl.jpg"):
		m.normal_enabled = true
		m.normal_texture = load(base + "_normalgl.jpg")
		m.normal_scale = 1.0
	if ResourceLoader.exists(base + "_roughness.jpg"):
		m.roughness_texture = load(base + "_roughness.jpg")
	m.roughness = rough
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * uv_scale
	return m

static var _noise_tex: NoiseTexture2D

static func noise_texture() -> NoiseTexture2D:
	if not _noise_tex:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		noise.frequency = 0.012
		noise.fractal_octaves = 4
		_noise_tex = NoiseTexture2D.new()
		_noise_tex.noise = noise
		_noise_tex.seamless = true
		_noise_tex.width = 256
		_noise_tex.height = 256
	return _noise_tex

static func bumpy_mat(color: Color, rough := 0.8, metal := 0.0,
		normal_strength := 0.6, uv_scale := 4.0) -> StandardMaterial3D:
	var m := mat(color, rough, metal)
	m.normal_enabled = true
	var nt := NoiseTexture2D.new()
	nt.noise = noise_texture().noise
	nt.as_normal_map = true
	nt.bump_strength = normal_strength * 8.0
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	m.normal_texture = nt
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	return m

func window_mat(color: Color, grid := Vector2(6, 14), lit_ratio := 0.45,
		seed_val := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/windows.gdshader")
	m.set_shader_parameter("window_color", color)
	m.set_shader_parameter("grid", grid)
	m.set_shader_parameter("lit_ratio", lit_ratio)
	m.set_shader_parameter("seed", seed_val)
	return m

func flicker(label: Label3D) -> void:
	# Neon-sign flicker: random dips in modulate alpha, loops forever.
	var tw := label.create_tween().set_loops()
	tw.tween_property(label, "modulate:a", 0.55, 0.06).set_delay(randf_range(1.2, 3.5))
	tw.tween_property(label, "modulate:a", 1.0, 0.05)
	tw.tween_property(label, "modulate:a", 0.7, 0.04).set_delay(randf_range(0.1, 0.4))
	tw.tween_property(label, "modulate:a", 1.0, 0.06)

func add_rain(area_size := 56.0, height := 16.0, amount := 700) -> void:
	var parts := GPUParticles3D.new()
	parts.amount = amount
	parts.lifetime = 0.9
	parts.preprocess = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(area_size / 2, 0.5, area_size / 2)
	pm.direction = Vector3(0, -1, 0)
	pm.initial_velocity_min = 18.0
	pm.initial_velocity_max = 22.0
	pm.gravity = Vector3.ZERO
	pm.spread = 0.0
	parts.process_material = pm
	var streak := BoxMesh.new()
	streak.size = Vector3(0.012, 0.45, 0.012)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.6, 0.7, 1.0, 0.35)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = sm
	parts.draw_pass_1 = streak
	add_child(parts)
	parts.position = Vector3(0, height, 0)

func add_jump_pad(pos: Vector3, strength := 12.0, color := Color(0.2, 0.9, 1.0)) -> void:
	var base := deco_box(Vector3(2.2, 0.16, 2.2), pos + Vector3(0, 0.08, 0), glow(color, 2.5))
	var tw := base.create_tween().set_loops()
	tw.tween_property(base, "scale", Vector3(0.88, 1.0, 0.88), 0.7) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(base, "scale", Vector3.ONE, 0.7) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.1
	shape.height = 1.4
	col.shape = shape
	area.add_child(col)
	add_child(area)
	area.position = pos + Vector3(0, 0.7, 0)
	area.body_entered.connect(func(body: Node3D) -> void:
		if body is CharacterBody3D:
			body.velocity.y = strength)
	# Rising sparkle column so the pad reads from across the map
	var parts := GPUParticles3D.new()
	parts.amount = 24
	parts.lifetime = 0.8
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.9, 0.05, 0.9)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 4.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 4.0
	pm.gravity = Vector3.ZERO
	parts.process_material = pm
	var spark := BoxMesh.new()
	spark.size = Vector3(0.06, 0.06, 0.06)
	spark.material = glow(color, 3.0)
	parts.draw_pass_1 = spark
	add_child(parts)
	parts.position = pos + Vector3(0, 0.2, 0)

# Cover vocabulary (heights follow FPS level-design convention; every piece
# must FULLY hide the ~1.8m player in some stance: low hides a crouched
# player, mid hides crouched + lets you stand and shoot over, full hides a
# standing player. Nothing between 2.0–2.5m so climbability reads at a glance).
func cover_low(pos: Vector3, yaw: float, material: Material, length := 2.4) -> void:
	solid_box(Vector3(length, 1.05, 0.6), pos + Vector3(0, 0.525, 0), material, yaw)

func cover_mid(pos: Vector3, yaw: float, material: Material, length := 2.6) -> void:
	solid_box(Vector3(length, 1.35, 0.6), pos + Vector3(0, 0.675, 0), material, yaw)

func cover_full(pos: Vector3, yaw: float, material: Material, length := 2.2) -> void:
	solid_box(Vector3(length, 2.6, 0.9), pos + Vector3(0, 1.3, 0), material, yaw)

# L-shaped wall pair: a real hiding spot — stand inside the corner and you
# are invisible from two directions, with a corner to peek around.
func l_wall(pos: Vector3, yaw: float, material: Material,
		arm_a := 4.0, arm_b := 3.0, height := 2.6) -> void:
	solid_box(Vector3(arm_a, height, 0.5),
		pos + Vector3(arm_a * 0.5, height * 0.5, 0).rotated(Vector3.UP, yaw), material, yaw)
	solid_box(Vector3(0.5, height, arm_b),
		pos + Vector3(0, height * 0.5, arm_b * 0.5).rotated(Vector3.UP, yaw), material, yaw)

# Seeded scatter of crouch/stand-height blocks across a ring of the arena.
# Skips keep_clear spots (spawns, lanes, landmarks) and self-spaces so the
# result is dense but walkable.
func scatter_cover(material: Material, seed_val: int, count: int,
		min_r: float, max_r: float, keep_clear: Array = [], clear_r := 4.0) -> void:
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
			if pos.distance_to(pp) < 4.2:
				ok = false
				break
		if not ok:
			continue
		placed.append(pos)
		var yaw := rng.randf() * TAU
		var roll := rng.randf()
		if roll < 0.3:
			# Mid wall segment (crouch-hide, stand-and-shoot-over)
			solid_box(Vector3(rng.randf_range(2.4, 3.2), 1.35, 0.6),
				pos + Vector3(0, 0.675, 0), material, yaw)
		elif roll < 0.6:
			# Full block: tall and wide enough to hide a standing player
			var w := rng.randf_range(2.2, 3.0)
			solid_box(Vector3(w, 2.6, rng.randf_range(1.6, 2.2)),
				pos + Vector3(0, 1.3, 0), material, yaw)
		else:
			# Chunky crate: wider than the player, hides a crouch
			var s := rng.randf_range(1.6, 2.2)
			var h := rng.randf_range(1.2, 1.4)
			solid_box(Vector3(s, h, s), pos + Vector3(0, h * 0.5, 0), material, yaw)

func stair_steps(base: Vector3, yaw: float, count: int, rise: float,
		run: float, width: float, material: Material) -> void:
	# Steps climbing away from `base` along -Z of the given yaw.
	for i in count:
		solid_box(Vector3(width, rise, run + 0.1),
			base + Vector3(0, rise * 0.5 + i * rise, -(i + 0.5) * run)
				.rotated(Vector3.UP, yaw), material, yaw)

func add_embers(area_size := 50.0, color := Color(1.0, 0.5, 0.1)) -> void:
	var parts := GPUParticles3D.new()
	parts.amount = 120
	parts.lifetime = 4.0
	parts.preprocess = 2.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(area_size / 2, 0.5, area_size / 2)
	pm.direction = Vector3(0, 1, 0)
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0, 0.4, 0)
	pm.spread = 25.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	parts.process_material = pm
	var spark := BoxMesh.new()
	spark.size = Vector3(0.05, 0.05, 0.05)
	spark.material = glow(color, 3.0)
	parts.draw_pass_1 = spark
	add_child(parts)
	parts.position = Vector3(0, 1.0, 0)
