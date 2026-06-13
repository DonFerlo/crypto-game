class_name MapBase
extends Node3D
## Shared helpers for procedurally built arenas. Subclasses build geometry in
## _ready() and fill spawn_points / waypoints.

var spawn_points: Array[Transform3D] = []
var waypoints: Array[Vector3] = []
var pickups: Array[Pickup] = []
var kill_y := -25.0  # falling below this = death
## Dominant floor surface for footstep audio: "" (generic), "metal", "snow".
## Player picks step_<surface>_a/b, falling back to step_a/b.
var footstep_surface := ""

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
	if ResourceLoader.exists(base + "_emission.jpg"):
		m.emission_enabled = true
		m.emission_texture = load(base + "_emission.jpg")
		m.emission_energy_multiplier = 2.0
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

## Looping ambient bed for the map (wind / hum / rumble). Plays low and
## non-positional on the SFX bus so the map has a constant under-sound. Pass
## an audio basename from assets — e.g. "amb_wind". Volume in dB (negative).
func add_ambience(name: String, volume_db := -14.0) -> void:
	var path := "res://audio/%s.wav" % name
	if not ResourceLoader.exists(path):
		return
	var stream := load(path)
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = stream.data.size() / 2  # 16-bit mono frame count
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db
	p.bus = &"SFX"
	p.autoplay = true
	add_child(p)
	p.play()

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

# ---------------------------------------------------------------------------
# Premium construction kit (per docs/superpowers/specs/2026-06-12-premium-3d-
# art-direction.md): layered walls, real stairs, railings, and detailed props
# so no large surface ships as a single flat-colored primitive. Detail pieces
# are deco (non-colliding); gameplay collision stays on the simple base forms.
# ---------------------------------------------------------------------------

## Perimeter wall built in layers: plinth, panelled face, pilasters, cap, and
## an emissive trim line so the map edge reads from anywhere.
func perimeter_wall(length: float, height: float, pos: Vector3, yaw: float,
		face_mat: Material, accent_mat: Material, trim_color: Color,
		pilaster_step := 6.0) -> void:
	solid_box(Vector3(length, height, 1.0), pos + Vector3(0, height * 0.5, 0), face_mat, yaw)
	# Plinth: darker skirt at the base, slightly proud of the face
	deco_box(Vector3(length, 1.1, 1.16), pos + Vector3(0, 0.55, 0), accent_mat, yaw)
	# Cap beam along the top
	deco_box(Vector3(length + 0.3, 0.5, 1.3), pos + Vector3(0, height + 0.25, 0), accent_mat, yaw)
	# Emissive trim under the cap
	deco_box(Vector3(length, 0.12, 1.2), pos + Vector3(0, height - 0.35, 0),
		glow(trim_color, 1.8), yaw)
	# Pilasters breaking the face into bays
	var count := int(length / pilaster_step)
	for i in count + 1:
		var along := -length * 0.5 + i * (length / maxf(count, 1.0))
		deco_box(Vector3(0.5, height, 1.24),
			pos + Vector3(along, height * 0.5, 0).rotated(Vector3.UP, yaw), accent_mat, yaw)

## Solid wall with non-colliding panel relief: seam lines + framed border.
func panel_wall(size: Vector3, pos: Vector3, material: Material, frame_mat: Material,
		yaw := 0.0, panel_step := 2.2) -> void:
	solid_box(size, pos, material, yaw)
	var count := int(size.x / panel_step)
	for i in count - 1:
		var along := -size.x * 0.5 + (i + 1) * (size.x / maxf(count, 1.0))
		deco_box(Vector3(0.12, size.y - 0.3, size.z + 0.06),
			pos + Vector3(along, 0, 0).rotated(Vector3.UP, yaw), frame_mat, yaw)
	deco_box(Vector3(size.x + 0.08, 0.18, size.z + 0.08),
		pos + Vector3(0, size.y * 0.5 - 0.09, 0).rotated(Vector3.UP, yaw), frame_mat, yaw)
	deco_box(Vector3(size.x + 0.08, 0.18, size.z + 0.08),
		pos + Vector3(0, -size.y * 0.5 + 0.09, 0).rotated(Vector3.UP, yaw), frame_mat, yaw)

## Guard railing: posts + double rails + optional glowing top edge.
## `pos` is the floor point at the railing's center; runs along local X.
func railing(length: float, pos: Vector3, yaw: float, material: Material,
		glow_color := Color.TRANSPARENT, height := 1.0) -> void:
	var posts := maxi(int(length / 1.6), 1)
	for i in posts + 1:
		var along := -length * 0.5 + i * (length / maxf(posts, 1.0))
		deco_box(Vector3(0.09, height, 0.09),
			pos + Vector3(along, height * 0.5, 0).rotated(Vector3.UP, yaw), material, yaw)
	deco_box(Vector3(length, 0.09, 0.07), pos + Vector3(0, height, 0), material, yaw)
	deco_box(Vector3(length, 0.07, 0.05), pos + Vector3(0, height * 0.55, 0), material, yaw)
	if glow_color.a > 0.0:
		deco_box(Vector3(length, 0.05, 0.09),
			pos + Vector3(0, height + 0.07, 0), glow(glow_color, 1.8), yaw)

## Stairway with stringers, treads, and handrails. Climbs along -Z of `yaw`
## starting at `base` (floor level). Collision comes from the solid treads.
func stairway(base: Vector3, yaw: float, count: int, rise: float, run: float,
		width: float, tread_mat: Material, frame_mat: Material) -> void:
	stair_steps(base, yaw, count, rise, run, width, tread_mat)
	var total_rise := count * rise
	var total_run := count * run
	var slope_len := sqrt(total_rise * total_rise + total_run * total_run)
	for side in [-1.0, 1.0]:
		# Sloped stringer beam hiding the stair-step zigzag from the side
		var stringer := deco_box(Vector3(0.14, 0.55, slope_len),
			base + Vector3(side * (width * 0.5 + 0.07), total_rise * 0.5 - 0.18,
				-total_run * 0.5).rotated(Vector3.UP, yaw), frame_mat, yaw)
		stringer.rotation.x = -atan2(total_rise, total_run)
		# Handrail following the slope
		var rail := deco_box(Vector3(0.07, 0.07, slope_len),
			base + Vector3(side * (width * 0.5 + 0.07), total_rise * 0.5 + 0.95,
				-total_run * 0.5).rotated(Vector3.UP, yaw), frame_mat, yaw)
		rail.rotation.x = -atan2(total_rise, total_run)
		for i in range(0, count, 2):
			deco_box(Vector3(0.06, 0.95, 0.06),
				base + Vector3(side * (width * 0.5 + 0.07), i * rise + 0.55,
					-(i + 0.5) * run).rotated(Vector3.UP, yaw), frame_mat, yaw)

## Shipping container: corrugated body, corner posts, top/bottom frames, and
## door detail on one end. Collides as one box.
func container_prop(pos: Vector3, yaw: float, tint: Color) -> void:
	var body := pbr_mat("corrugatedsteel005", 0.45, tint, 0.8, 0.4)
	var frame := mat(tint.darkened(0.55), 0.6, 0.5)
	var size := Vector3(7, 2.5, 2.6)
	solid_box(size, pos + Vector3(0, 1.25, 0), body, yaw)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			deco_box(Vector3(0.18, 2.56, 0.18), pos + Vector3(cx * 3.45, 1.25, cz * 1.25)
				.rotated(Vector3.UP, yaw), frame, yaw)
	for cy in [0.06, 2.46]:
		deco_box(Vector3(7.06, 0.14, 2.66), pos + Vector3(0, cy, 0), frame, yaw)
	# Door end: hinge bars + locking rods
	for dz in [-0.7, -0.25, 0.25, 0.7]:
		deco_box(Vector3(0.08, 2.3, 0.08), pos + Vector3(3.56, 1.25, dz)
			.rotated(Vector3.UP, yaw), frame, yaw)

## Wooden crate with frame battens and a lid seam (collides as one box).
func crate_prop(pos: Vector3, side: float, yaw: float, tint := Color(0.85, 0.78, 0.65)) -> void:
	var planks := pbr_mat("planks021", 0.55, tint, 0.9)
	var batten := mat(tint.darkened(0.5), 0.85)
	solid_box(Vector3(side, side, side), pos + Vector3(0, side * 0.5, 0), planks, yaw)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			deco_box(Vector3(0.1, side + 0.04, 0.1),
				pos + Vector3(cx * (side * 0.5 - 0.03), side * 0.5, cz * (side * 0.5 - 0.03))
					.rotated(Vector3.UP, yaw), batten, yaw)
	deco_box(Vector3(side + 0.05, 0.08, side + 0.05),
		pos + Vector3(0, side - 0.1, 0), batten, yaw)

## Industrial barrel with rim rings (collides as a cylinder).
func barrel_prop(pos: Vector3, color: Color, radius := 0.42, height := 1.15) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mi.mesh = mesh
	mi.material_override = mat(color, 0.55, 0.45)
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.position = pos + Vector3(0, height * 0.5, 0)
	var ring_mat := mat(color.darkened(0.45), 0.5, 0.6)
	for ry in [-height * 0.28, 0.0, height * 0.28]:
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = radius + 0.03
		rm.bottom_radius = radius + 0.03
		rm.height = 0.07
		ring.mesh = rm
		ring.material_override = ring_mat
		body.add_child(ring)
		ring.position = Vector3(0, ry, 0)

## Classical/structural column: base, shaft, capital (collides on the shaft).
func column_prop(pos: Vector3, height: float, material: Material,
		trim_mat: Material, side := 1.0) -> void:
	deco_box(Vector3(side * 1.3, 0.4, side * 1.3), pos + Vector3(0, 0.2, 0), trim_mat)
	solid_box(Vector3(side, height, side), pos + Vector3(0, height * 0.5, 0), material)
	deco_box(Vector3(side * 1.25, 0.35, side * 1.25),
		pos + Vector3(0, height - 0.18, 0), trim_mat)

## Yellow/black hazard stripe band (deco): alternating angled blocks.
func hazard_stripe(length: float, pos: Vector3, yaw: float, width := 0.4) -> void:
	var yellow := mat(Color(0.95, 0.75, 0.1), 0.7)
	var black := mat(Color(0.08, 0.08, 0.08), 0.7)
	var count := maxi(int(length / 0.45), 2)
	for i in count:
		var along := -length * 0.5 + (i + 0.5) * (length / count)
		deco_box(Vector3(length / count + 0.01, 0.03, width),
			pos + Vector3(along, 0, 0).rotated(Vector3.UP, yaw),
			yellow if i % 2 == 0 else black, yaw)

## Wall-mounted work light: housing + emissive face + real light source.
func wall_light(pos: Vector3, yaw: float, color: Color, energy := 1.4,
		light_range := 8.0) -> void:
	deco_box(Vector3(0.5, 0.22, 0.3), pos, mat(Color(0.07, 0.07, 0.08), 0.5, 0.6), yaw)
	deco_box(Vector3(0.42, 0.1, 0.26), pos + Vector3(0, -0.13, 0).rotated(Vector3.UP, yaw),
		glow(color, 2.6), yaw)
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	add_child(l)
	l.position = pos + Vector3(0, -0.4, 0)

## Straight pipe run between two points with flange rings (deco only).
func pipe_run(p_from: Vector3, p_to: Vector3, radius: float, material: Material) -> void:
	var mid := (p_from + p_to) * 0.5
	var length := p_from.distance_to(p_to)
	var pipe := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	pipe.mesh = mesh
	pipe.material_override = material
	add_child(pipe)
	pipe.position = mid
	var dir := (p_to - p_from).normalized()
	if absf(dir.dot(Vector3.UP)) < 0.999:
		pipe.basis = Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.RIGHT, PI / 2)
	for t in [0.12, 0.5, 0.88]:
		var flange := MeshInstance3D.new()
		var fm := CylinderMesh.new()
		fm.top_radius = radius + 0.05
		fm.bottom_radius = radius + 0.05
		fm.height = 0.08
		flange.mesh = fm
		flange.material_override = material
		add_child(flange)
		flange.position = p_from.lerp(p_to, t)
		flange.basis = pipe.basis

## Louvered vent grille (deco): frame + slats. Faces -Z of `yaw`.
func vent_prop(pos: Vector3, yaw: float, w := 1.2, h := 0.9) -> void:
	var frame := mat(Color(0.12, 0.13, 0.14), 0.55, 0.6)
	var slat := mat(Color(0.2, 0.21, 0.23), 0.5, 0.7)
	deco_box(Vector3(w, h, 0.1), pos, frame, yaw)
	for i in 4:
		deco_box(Vector3(w - 0.16, 0.08, 0.05),
			pos + Vector3(0, -h * 0.5 + (i + 0.8) * h / 5.0, -0.06).rotated(Vector3.UP, yaw),
			slat, yaw)

## Invisible collision box: movement blocker for furniture whose visuals are
## layered deco pieces (shelves, tables) rather than one solid primitive.
func collider_box(size: Vector3, pos: Vector3, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.position = pos
	body.rotation.y = yaw

# ---------------------------------------------------------------------------
# Interior kit (per docs/superpowers/specs/2026-06-13-interior-design-kit.md):
# furniture vocabulary + one-call room dressing for enterable buildings.
# Furniture collision is intentionally low (<=1.05m) so shots pass over it;
# only wall-hugging lockers go full height.
# ---------------------------------------------------------------------------

## Service counter: body + overhanging worn top + kick plate. Crouch cover.
func counter_prop(pos: Vector3, yaw: float, length := 2.4) -> void:
	var body := pbr_mat("planks021", 0.55, Color(0.5, 0.42, 0.34), 0.9)
	var top := mat(Color(0.16, 0.17, 0.19), 0.35, 0.3)
	solid_box(Vector3(length, 1.0, 0.7), pos + Vector3(0, 0.5, 0), body, yaw)
	deco_box(Vector3(length + 0.16, 0.06, 0.88), pos + Vector3(0, 1.03, 0), top, yaw)
	deco_box(Vector3(length, 0.14, 0.76), pos + Vector3(0, 0.07, 0), top, yaw)

## Open double-sided shelving: posts + three boards. Breaks sightlines while
## showing feet/heads; collision stops walking but shots clear the top.
func shelf_unit(pos: Vector3, yaw: float, length := 3.0) -> void:
	var board := pbr_mat("planks021", 0.55, Color(0.58, 0.5, 0.4), 0.9)
	var post := mat(Color(0.13, 0.14, 0.16), 0.5, 0.5)
	collider_box(Vector3(length, 1.05, 0.5), pos + Vector3(0, 0.525, 0), yaw)
	for along in [-length * 0.5 + 0.05, 0.0, length * 0.5 - 0.05]:
		deco_box(Vector3(0.08, 1.8, 0.45),
			pos + Vector3(along, 0.9, 0).rotated(Vector3.UP, yaw), post, yaw)
	for y in [0.35, 0.95, 1.55]:
		deco_box(Vector3(length, 0.05, 0.5), pos + Vector3(0, y, 0), board, yaw)

## Ceiling light: emissive fixture + real OmniLight. Hang one over every
## entrance and one over the loot zone so entering players silhouette.
func interior_light(pos: Vector3, color := Color(1.0, 0.92, 0.78),
		energy := 1.3, light_range := 7.0) -> void:
	deco_box(Vector3(1.2, 0.07, 0.2), pos, glow(color, 2.2))
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	add_child(l)
	l.position = pos + Vector3(0, -0.5, 0)

## Break-room table with two stools (deco stools, low table collision).
func table_set(pos: Vector3, yaw: float) -> void:
	var wood := pbr_mat("planks021", 0.55, Color(0.55, 0.46, 0.36), 0.9)
	var leg := mat(Color(0.14, 0.15, 0.17), 0.5, 0.5)
	collider_box(Vector3(1.3, 0.78, 0.9), pos + Vector3(0, 0.39, 0), yaw)
	deco_box(Vector3(1.3, 0.06, 0.9), pos + Vector3(0, 0.78, 0), wood, yaw)
	for corner in [Vector3(-0.55, 0.36, -0.35), Vector3(0.55, 0.36, -0.35),
			Vector3(-0.55, 0.36, 0.35), Vector3(0.55, 0.36, 0.35)]:
		deco_box(Vector3(0.07, 0.72, 0.07),
			pos + corner.rotated(Vector3.UP, yaw), leg, yaw)
	for side in [-1.0, 1.0]:
		var stool := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.2
		cm.bottom_radius = 0.17
		cm.height = 0.5
		stool.mesh = cm
		stool.material_override = leg
		add_child(stool)
		stool.position = pos + Vector3(side * 0.95, 0.25, 0).rotated(Vector3.UP, yaw)

## Full-height locker row — wall dressing only, never mid-room (it would be
## an unfair full hide next to a lane).
func locker_bank(pos: Vector3, yaw: float, count := 4) -> void:
	var shell := mat(Color(0.25, 0.32, 0.36), 0.45, 0.6)
	var shell_b := mat(Color(0.2, 0.26, 0.3), 0.45, 0.6)
	var handle := mat(Color(0.7, 0.72, 0.75), 0.3, 0.8)
	var width := count * 0.57
	collider_box(Vector3(width, 2.0, 0.5), pos + Vector3(0, 1.0, 0), yaw)
	for i in count:
		var along := -width * 0.5 + (i + 0.5) * 0.57
		deco_box(Vector3(0.53, 2.0, 0.5),
			pos + Vector3(along, 1.0, 0).rotated(Vector3.UP, yaw),
			shell if i % 2 == 0 else shell_b, yaw)
		deco_box(Vector3(0.05, 0.22, 0.04),
			pos + Vector3(along + 0.18, 1.25, -0.26).rotated(Vector3.UP, yaw), handle, yaw)

## Stacked shipping pallets: low warehouse cover.
func pallet_stack(pos: Vector3, yaw: float, layers := 3) -> void:
	var wood := pbr_mat("planks021", 0.6, Color(0.62, 0.52, 0.4), 0.9)
	collider_box(Vector3(1.25, layers * 0.16, 1.05),
		pos + Vector3(0, layers * 0.08, 0), yaw)
	for i in layers:
		deco_box(Vector3(1.25, 0.13, 1.05),
			pos + Vector3(0, 0.08 + i * 0.16, 0)
				.rotated(Vector3.UP, yaw + (0.0 if i % 2 == 0 else 0.06)), wood, yaw)

## Dresses a rectangular shell interior in one call. `center` is the floor
## center, `size` the inner (w, ceiling_h, d), doorway faces local +Z.
## Guarantees: clear entry lane, a crouch counter, a shelf sightline breaker,
## lit door + center. Styles: "shop", "industrial", "outpost".
func interior_pass(center: Vector3, size: Vector3, yaw := 0.0,
		style := "shop") -> void:
	var floor_m: Material
	match style:
		"industrial":
			floor_m = pbr_mat("metalplates006", 0.4, Color(0.5, 0.5, 0.52), 0.85, 0.4)
		"outpost":
			floor_m = pbr_mat("concrete034", 0.4, Color(0.55, 0.58, 0.62))
		"hut":
			floor_m = pbr_mat("tropic_wood", 0.4, Color(0.72, 0.56, 0.38), 0.85)
		_:
			floor_m = pbr_mat("planks021", 0.45, Color(0.6, 0.52, 0.42), 0.9)
	deco_box(Vector3(size.x - 0.3, 0.05, size.z - 0.3),
		center + Vector3(0, 0.05, 0), floor_m, yaw)
	var lc := Color(0.85, 0.92, 1.0)
	if style == "shop":
		lc = Color(1.0, 0.92, 0.78)
	elif style == "hut":
		lc = Color(1.0, 0.84, 0.58)  # warm lantern
	interior_light(center + Vector3(0, size.y - 0.15, size.z * 0.3)
		.rotated(Vector3.UP, yaw), lc)
	interior_light(center + Vector3(0, size.y - 0.15, -size.z * 0.2)
		.rotated(Vector3.UP, yaw), lc)
	# Counter mid-room toward the back, off the door lane
	counter_prop(center + Vector3(-size.x * 0.18, 0, -size.z * 0.16)
		.rotated(Vector3.UP, yaw), yaw, minf(2.6, size.x * 0.3))
	# Shelf row perpendicular, on the other flank
	shelf_unit(center + Vector3(size.x * 0.24, 0, size.z * 0.05)
		.rotated(Vector3.UP, yaw), yaw + PI / 2, minf(3.0, size.z * 0.45))
	match style:
		"industrial":
			pallet_stack(center + Vector3(size.x * 0.05, 0, size.z * 0.3)
				.rotated(Vector3.UP, yaw), yaw + 0.3)
			locker_bank(center + Vector3(-size.x * 0.3, 0, -size.z * 0.5 + 0.35)
				.rotated(Vector3.UP, yaw), yaw)
		"outpost":
			locker_bank(center + Vector3(-size.x * 0.28, 0, -size.z * 0.5 + 0.35)
				.rotated(Vector3.UP, yaw), yaw, 3)
			table_set(center + Vector3(size.x * 0.28, 0, size.z * 0.3)
				.rotated(Vector3.UP, yaw), yaw + 0.4)
		"hut":
			# Woven-mat market feel: low pallet stash + a work table, no metal lockers.
			pallet_stack(center + Vector3(-size.x * 0.28, 0, -size.z * 0.5 + 0.5)
				.rotated(Vector3.UP, yaw), yaw + 0.2)
			table_set(center + Vector3(size.x * 0.28, 0, size.z * 0.3)
				.rotated(Vector3.UP, yaw), yaw + 0.5)
		_:
			shelf_unit(center + Vector3(-size.x * 0.1, 0, -size.z * 0.5 + 0.35)
				.rotated(Vector3.UP, yaw), yaw, minf(3.4, size.x * 0.4))
			table_set(center + Vector3(size.x * 0.3, 0, size.z * 0.32)
				.rotated(Vector3.UP, yaw), yaw + 0.5)

## Instantiates a Blender-authored organic prop (assets/models/props/*.glb:
## palm, crag_a/b, boulder_a/b). Deco only by default — gameplay collision stays
## on the simple primitives. `override` re-skins every surface, so the shared crag
## geometry can wear each biome's triplanar PBR (basalt, ice, ...). Pass
## `solid = true` for hero props that must block movement AND shots (the temple
## roof, totem) — adds a trimesh static collider on layer 1 from the mesh itself.
func glb_prop(id: String, pos: Vector3, scale_v := 1.0, yaw := 0.0,
		override: Material = null, solid := false) -> Node3D:
	var path := "res://assets/models/props/%s.glb" % id
	if not ResourceLoader.exists(path):
		push_warning("missing prop glb: " + path)
		return null
	var node: Node3D = (load(path) as PackedScene).instantiate()
	add_child(node)
	node.position = pos
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale_v
	for mi in node.find_children("*", "MeshInstance3D"):
		if override:
			(mi as MeshInstance3D).material_override = override
		if solid:
			# Exact mesh collision so the cone/idol is solid as drawn (small hero
			# prop, not terrain — the web/server trimesh caveat is about ground).
			(mi as MeshInstance3D).create_trimesh_collision()
	return node

## Antenna mast with cross-arms and a blinking beacon (deco only).
func antenna_prop(pos: Vector3, height: float, beacon_color := Color(1.0, 0.25, 0.2)) -> void:
	var steel := mat(Color(0.32, 0.34, 0.38), 0.5, 0.7)
	deco_box(Vector3(0.6, 0.5, 0.6), pos + Vector3(0, 0.25, 0), steel)
	deco_box(Vector3(0.16, height, 0.16), pos + Vector3(0, height * 0.5, 0), steel)
	for i in 3:
		var y := height * (0.45 + 0.2 * i)
		deco_box(Vector3(1.5 - 0.35 * i, 0.07, 0.07), pos + Vector3(0, y, 0), steel)
	var beacon := deco_box(Vector3(0.18, 0.18, 0.18),
		pos + Vector3(0, height + 0.1, 0), glow(beacon_color, 3.0))
	var tw := beacon.create_tween().set_loops()
	tw.tween_property(beacon, "scale", Vector3.ONE * 0.45, 0.8) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(beacon, "scale", Vector3.ONE, 0.8) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
