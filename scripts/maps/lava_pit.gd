class_name LavaPit
extends MapBase
## "LAVA PIT — Low ground. High pressure."
## Volcanic basin: animated lava moat, basalt rock arena, embers in the air.
## The lava is lethal — falling in counts as a death.

const LAVA_ORANGE := Color(1.0, 0.42, 0.06)
const SOLANA_GREEN := Color(0.08, 0.94, 0.65)

var _rock: StandardMaterial3D

func _ready() -> void:
	kill_y = -2.6  # touching the lava is death
	_rock = pbr_mat("rock035", 0.3, Color(0.55, 0.42, 0.38), 0.95)
	_environment()
	_lava_floor()
	_arena()
	_cover_pass()
	_rocks()
	add_embers()
	# Pickups: health on the altar high ground, shield across the east bridge,
	# ammo and overdrive on the jump-only islands (lava-risk rewards)
	add_pickup(Pickup.Type.HEALTH, Vector3(0, 1.4, 2.2))
	add_pickup(Pickup.Type.SHIELD, Vector3(26, 0, 0))
	add_pickup(Pickup.Type.AMMO, Vector3(-26, 0, 0))
	add_pickup(Pickup.Type.OVERDRIVE, Vector3(0, 0, 26))
	_spawns_and_waypoints()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.025, 0.015)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.3, 0.18)
	env.ambient_light_energy = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.35, 0.1, 0.04)
	env.fog_density = 0.009
	setup_environment(env, Color(1.0, 0.6, 0.35), 0.4, Vector3(-0.4, -0.8, -0.3))
	# Hot glow from below
	var lava_light := OmniLight3D.new()
	lava_light.light_color = LAVA_ORANGE
	lava_light.light_energy = 2.0
	lava_light.omni_range = 40.0
	add_child(lava_light)
	lava_light.position = Vector3(0, 2.0, 0)

func _lava_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/lava.gdshader")
	m.set_shader_parameter("noise_tex", noise_texture())
	return m

func _lava_floor() -> void:
	# The deadly moat: visual lava plane below the arena (kill plane handles death)
	var lava := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(140, 140)
	lava.mesh = pm
	lava.material_override = _lava_mat()
	add_child(lava)
	lava.position = Vector3(0, -3.0, 0)

func _arena() -> void:
	# Main basalt platform with lava cracks at the rim
	solid_box(Vector3(40, 2.5, 40), Vector3(0, -1.25, 0), _rock)
	for i in 4:
		var yaw := i * PI / 2
		deco_box(Vector3(41, 0.12, 0.4),
			Vector3(0, 0.02, -20.1).rotated(Vector3.UP, yaw), glow(LAVA_ORANGE, 2.0), yaw)
	# Islands across lava gaps (jump routes) — key art pads
	for p in [Vector3(-26, 0, 0), Vector3(26, 0, 0), Vector3(0, 0, -26), Vector3(0, 0, 26)]:
		solid_box(Vector3(6, 2.0, 6), p + Vector3(0, -1.0, 0), _rock)
		deco_box(Vector3(6.1, 0.1, 6.1), p + Vector3(0, 0.04, 0), glow(LAVA_ORANGE, 1.2))
	# Rock bridges to two of the islands — safe routes; the other two stay jumps
	solid_box(Vector3(4.5, 0.4, 2.2), Vector3(21.5, -0.2, 0), _rock)
	solid_box(Vector3(2.2, 0.4, 4.5), Vector3(0, -0.2, -21.5), _rock)
	# Basalt column clusters: ascending steps up to a high vantage
	for c in [[Vector3(-15, 0, 6), 1.0], [Vector3(15, 0, -6), -1.0]]:
		var base := c[0] as Vector3
		var dir := c[1] as float
		for i in 3:
			var h := 0.8 + i * 0.8
			solid_box(Vector3(1.4, h, 1.4),
				base + Vector3(i * 1.45 * dir, h * 0.5, i * 0.4 * dir), _rock, 0.2 * i)
		deco_box(Vector3(1.5, 0.08, 1.5),
			base + Vector3(2.9 * dir, 2.44, 0.8 * dir), glow(LAVA_ORANGE, 1.4))
	# Lava geysers out in the moat: tall ember jets
	for g in [Vector3(-24, -2.5, -18), Vector3(24, -2.5, 14), Vector3(8, -2.5, 26)]:
		_geyser(g)
	# Central raised SOL altar
	solid_box(Vector3(7, 1.4, 7), Vector3(0, 0.7, 0), _rock)
	solid_box(Vector3(2.4, 3.4, 2.4), Vector3(0, 3.0, 0), _rock)
	deco_box(Vector3(2.5, 0.4, 2.5), Vector3(0, 4.8, 0), glow(SOLANA_GREEN, 2.2))
	neon_sign("SOL", Vector3(0, 3.4, 1.3), SOLANA_GREEN, 220, PI)
	neon_sign("SOL", Vector3(0, 3.4, -1.3), SOLANA_GREEN, 220)
	# Stepped cover
	for s in [[Vector3(-9, 0.8, -9), 0.4], [Vector3(9, 0.8, 9), 0.4],
			[Vector3(-9, 0.8, 9), -0.4], [Vector3(9, 0.8, -9), -0.4]]:
		solid_box(Vector3(2.6, 1.6, 2.6), s[0], _rock, s[1])
		deco_box(Vector3(2.7, 0.08, 2.7),
			(s[0] as Vector3) + Vector3(0, 0.84, 0), glow(LAVA_ORANGE, 1.0), s[1])

func _cover_pass() -> void:
	# Boulder field: varied-height rock cover so the basin isn't one open bowl
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for b in [Vector3(-14, 0, -3), Vector3(14, 0, 3), Vector3(-4, 0, 13),
			Vector3(4, 0, -13), Vector3(-7, 0, -16), Vector3(7, 0, 16),
			Vector3(-17, 0, 11), Vector3(17, 0, -11)]:
		var h := rng.randf_range(1.0, 1.7)
		var w := rng.randf_range(1.5, 2.3)
		solid_box(Vector3(w, h, w * 0.8), b + Vector3(0, h * 0.5, 0),
			_rock, rng.randf_range(0.0, PI))
	# Low ridge lines with ember-lit cracks
	for r in [[Vector3(-6, 0, -7), 1.0], [Vector3(6, 0, 7), 1.0],
			[Vector3(-12, 0, 12), -0.6], [Vector3(12, 0, -12), -0.6]]:
		cover_low(r[0], r[1], _rock, 3.6)
		deco_box(Vector3(3.5, 0.06, 0.12),
			(r[0] as Vector3) + Vector3(0, 0.67, 0), glow(LAVA_ORANGE, 1.2), r[1])
	# Collapsed rock-wall corners: full hiding spots
	l_wall(Vector3(-8, 0, 12), 1.2, _rock, 4.0, 3.0)
	l_wall(Vector3(8, 0, -12), 1.2 + PI, _rock, 4.0, 3.0)
	# Rubble scatter filling the rest of the basin
	scatter_cover(_rock, 1111, 12, 5.5, 17.0, [
		Vector3(-16, 0, -16), Vector3(16, 0, 16), Vector3(-16, 0, 16),
		Vector3(16, 0, -16), Vector3(-15, 0, 6), Vector3(15, 0, -6),
		Vector3(-9, 0, -9), Vector3(9, 0, 9), Vector3(-9, 0, 9),
		Vector3(9, 0, -9)])

func _geyser(pos: Vector3) -> void:
	var parts := GPUParticles3D.new()
	parts.amount = 60
	parts.lifetime = 1.4
	parts.preprocess = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.6
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 6.0
	pm.initial_velocity_min = 9.0
	pm.initial_velocity_max = 14.0
	pm.gravity = Vector3(0, -9.0, 0)
	parts.process_material = pm
	var spark := BoxMesh.new()
	spark.size = Vector3(0.12, 0.25, 0.12)
	spark.material = glow(LAVA_ORANGE, 3.5)
	parts.draw_pass_1 = spark
	add_child(parts)
	parts.position = pos
	var l := OmniLight3D.new()
	l.light_color = LAVA_ORANGE
	l.light_energy = 1.8
	l.omni_range = 12.0
	add_child(l)
	l.position = pos + Vector3(0, 3.0, 0)

func _rocks() -> void:
	# Volcanic crags around the horizon
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 20:
		var ang := TAU * i / 20.0 + rng.randf_range(-0.1, 0.1)
		var dist := rng.randf_range(45.0, 70.0)
		var h := rng.randf_range(10.0, 30.0)
		var crag := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = rng.randf_range(0.5, 2.0)
		cyl.bottom_radius = rng.randf_range(4.0, 8.0)
		cyl.height = h
		crag.mesh = cyl
		crag.material_override = _rock
		add_child(crag)
		crag.position = Vector3(cos(ang) * dist, h / 2 - 4.0, sin(ang) * dist)
		crag.rotation.z = rng.randf_range(-0.15, 0.15)

func _spawns_and_waypoints() -> void:
	add_spawn(Vector3(-16, 0.2, -16), Vector3.ZERO)
	add_spawn(Vector3(16, 0.2, 16), Vector3.ZERO)
	add_spawn(Vector3(-16, 0.2, 16), Vector3.ZERO)
	add_spawn(Vector3(16, 0.2, -16), Vector3.ZERO)
	waypoints = [
		Vector3(-9, 0.2, -9), Vector3(9, 0.2, 9), Vector3(-9, 0.2, 9),
		Vector3(9, 0.2, -9), Vector3(0, 0.2, -16), Vector3(0, 0.2, 16),
		Vector3(-16, 0.2, 0), Vector3(16, 0.2, 0), Vector3(0, 1.6, 0),
		Vector3(-14, 0.2, 14), Vector3(14, 0.2, -14),
		# Bridged islands
		Vector3(26, 0.3, 0), Vector3(0, 0.3, -26),
	]
