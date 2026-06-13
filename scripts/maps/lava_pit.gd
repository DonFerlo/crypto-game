class_name LavaPit
extends MapBase
## "LAVA PIT — Low ground. High pressure."
## Fantasy: basalt mining site over a live lava lake — drill derrick, metal
## catwalks, glowing fissures, ember air. The lava is lethal. Hero landmark:
## the central drill rig. Callouts: "rig", "islands", "bridges", "geysers".

const LAVA_ORANGE := Color(1.0, 0.42, 0.06)
const SOLANA_GREEN := Color(0.08, 0.94, 0.65)

var _rock: StandardMaterial3D
var _steel: StandardMaterial3D
var _char_steel: StandardMaterial3D

func _ready() -> void:
	kill_y = -2.6  # touching the lava is death
	_rock = pbr_mat("rock035", 0.3, Color(0.72, 0.55, 0.48), 0.95)
	_steel = pbr_mat("metalplates006", 0.45, Color(0.45, 0.38, 0.35), 0.8, 0.6)
	_char_steel = mat(Color(0.16, 0.13, 0.12), 0.6, 0.5)
	_environment()
	_lava_floor()
	_arena()
	_rig()
	_cover_pass()
	_rocks()
	add_embers()
	# Pickups: health on the rig high ground, shield across the east bridge,
	# ammo and overdrive on the jump-only islands (lava-risk rewards)
	add_pickup(Pickup.Type.HEALTH, Vector3(0, 1.4, 2.2))
	add_pickup(Pickup.Type.SHIELD, Vector3(26, 0, 0))
	add_pickup(Pickup.Type.AMMO, Vector3(-26, 0, 0))
	add_pickup(Pickup.Type.OVERDRIVE, Vector3(0, 0, 26))
	_spawns_and_waypoints()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	# Near-black smoke sky: the value range lives between dark rock and bright
	# lava instead of everything drowning in the same mid-red.
	env.background_color = Color(0.035, 0.012, 0.008)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.52, 0.36)
	env.ambient_light_energy = 1.3
	env.fog_enabled = true
	env.fog_light_color = Color(0.22, 0.07, 0.03)
	env.fog_density = 0.005
	setup_environment(env, Color(1.0, 0.68, 0.42), 1.15, Vector3(-0.4, -0.8, -0.3))
	add_ambience("amb_rumble", -11.0)  # magma under the deck
	footstep_surface = "metal"  # catwalks/rig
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
	# Main basalt platform: cracked rock with glowing fissures snaking across
	solid_box(Vector3(40, 2.5, 40), Vector3(0, -1.25, 0), _rock)
	var fissure := pbr_mat("lava004", 0.5, Color(1.0, 0.9, 0.85), 0.9)
	for f in [[Vector3(-9, 0.012, -14), 0.5, 9.0], [Vector3(12, 0.012, 10), -0.9, 7.0],
			[Vector3(-13, 0.012, 9), 1.8, 6.0], [Vector3(6, 0.012, -10), 2.6, 8.0]]:
		deco_box(Vector3(f[2], 0.025, 0.8), f[0], fissure, f[1])
	for i in 4:
		var yaw := i * PI / 2
		deco_box(Vector3(41, 0.12, 0.4),
			Vector3(0, 0.02, -20.1).rotated(Vector3.UP, yaw), glow(LAVA_ORANGE, 2.0), yaw)
	# Islands across lava gaps (jump routes) — key art pads
	for p in [Vector3(-26, 0, 0), Vector3(26, 0, 0), Vector3(0, 0, -26), Vector3(0, 0, 26)]:
		solid_box(Vector3(6, 2.0, 6), p + Vector3(0, -1.0, 0), _rock)
		deco_box(Vector3(6.1, 0.1, 6.1), p + Vector3(0, 0.04, 0), glow(LAVA_ORANGE, 1.2))
		# Marker post with a blinking beacon so islands read across the haze
		deco_box(Vector3(0.16, 2.2, 0.16), p + Vector3(-2.4, 1.1, -2.4), _char_steel)
		var beacon := deco_box(Vector3(0.24, 0.24, 0.24),
			p + Vector3(-2.4, 2.3, -2.4), glow(Color(1.0, 0.25, 0.15), 3.0))
		var tw := beacon.create_tween().set_loops()
		tw.tween_property(beacon, "scale", Vector3.ONE * 0.4, 0.55)
		tw.tween_property(beacon, "scale", Vector3.ONE, 0.55)
	# Metal catwalk bridges to two of the islands — safe routes with rails;
	# the other two islands stay risky jumps
	for b in [[Vector3(21.5, 0, 0), 0.0, 4.5], [Vector3(0, 0, -21.5), PI / 2, 4.5]]:
		var pos := b[0] as Vector3
		var yaw := b[1] as float
		var length := b[2] as float
		solid_box(Vector3(length, 0.22, 2.2), pos + Vector3(0, -0.11, 0), _steel, yaw)
		deco_box(Vector3(length + 0.2, 0.14, 0.18),
			pos + Vector3(0, -0.05, 1.1).rotated(Vector3.UP, yaw), _char_steel, yaw)
		deco_box(Vector3(length + 0.2, 0.14, 0.18),
			pos + Vector3(0, -0.05, -1.1).rotated(Vector3.UP, yaw), _char_steel, yaw)
		railing(length, pos + Vector3(0, 0, 1.05).rotated(Vector3.UP, yaw), yaw,
			_char_steel, LAVA_ORANGE, 0.9)
		railing(length, pos + Vector3(0, 0, -1.05).rotated(Vector3.UP, yaw), yaw,
			_char_steel, Color.TRANSPARENT, 0.9)
		# Truss legs dropping toward the lava
		for along in [-1.5, 1.5]:
			deco_box(Vector3(0.25, 2.4, 0.25),
				pos + Vector3(along, -1.3, 0).rotated(Vector3.UP, yaw), _char_steel, yaw)
		hazard_stripe(2.0, pos + Vector3(length * 0.5 - 0.4, 0.02, 0)
			.rotated(Vector3.UP, yaw), yaw + PI / 2, 0.5)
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

func _rig() -> void:
	# Hero landmark: the central drill rig — plated work deck, derrick tower
	# with cross-braced legs, drill shaft glow, warning paint, work lights.
	solid_box(Vector3(7, 1.4, 7), Vector3(0, 0.7, 0), _steel)
	deco_box(Vector3(7.2, 0.25, 7.2), Vector3(0, 0.12, 0), _char_steel)
	hazard_stripe(6.6, Vector3(0, 1.42, -3.2), 0.0, 0.4)
	hazard_stripe(6.6, Vector3(0, 1.42, 3.2), 0.0, 0.4)
	# Derrick: four angled legs + ring brace + crown
	for i in 4:
		var ang := i * PI / 2 + PI / 4
		var leg := deco_box(Vector3(0.3, 6.4, 0.3),
			Vector3(cos(ang) * 1.9, 4.2, sin(ang) * 1.9), _char_steel)
		leg.rotation.z = -cos(ang) * 0.18
		leg.rotation.x = sin(ang) * 0.18
	for y in [3.2, 5.4]:
		deco_box(Vector3(2.9, 0.18, 2.9), Vector3(0, y, 0), _char_steel)
	deco_box(Vector3(2.2, 0.6, 2.2), Vector3(0, 7.3, 0), _steel)
	deco_box(Vector3(2.3, 0.14, 2.3), Vector3(0, 7.7, 0), glow(SOLANA_GREEN, 2.2))
	# Drill shaft: glowing core dropping through the deck into the rock
	solid_box(Vector3(2.4, 3.4, 2.4), Vector3(0, 3.0, 0), _char_steel)
	for side in 4:
		var yaw := side * PI / 2
		deco_box(Vector3(0.5, 2.8, 0.1), Vector3(0, 3.0, -1.26).rotated(Vector3.UP, yaw),
			glow(LAVA_ORANGE, 2.4), yaw)
		vent_prop(Vector3(0, 4.6, -1.3).rotated(Vector3.UP, yaw), yaw, 1.1, 0.6)
	neon_sign("SOL", Vector3(0, 3.4, 1.35), SOLANA_GREEN, 220, PI)
	neon_sign("SOL", Vector3(0, 3.4, -1.35), SOLANA_GREEN, 220)
	# Steam jets off the deck corners
	for s in [Vector3(-3.2, 1.5, -3.2), Vector3(3.2, 1.5, 3.2)]:
		var parts := GPUParticles3D.new()
		parts.amount = 26
		parts.lifetime = 1.6
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 10.0
		pm.initial_velocity_min = 1.4
		pm.initial_velocity_max = 2.4
		pm.gravity = Vector3(0, 0.3, 0)
		pm.scale_min = 2.0
		pm.scale_max = 4.0
		parts.process_material = pm
		var puff := SphereMesh.new()
		puff.radius = 0.16
		puff.height = 0.32
		var pmat := mat(Color(0.8, 0.75, 0.72, 0.16), 1.0)
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		puff.material = pmat
		parts.draw_pass_1 = puff
		add_child(parts)
		parts.position = s
	# Work lights on the rig legs
	wall_light(Vector3(2.2, 2.6, 0), -PI / 2, Color(1.0, 0.75, 0.4), 1.4, 9.0)
	wall_light(Vector3(-2.2, 2.6, 0), PI / 2, Color(1.0, 0.75, 0.4), 1.4, 9.0)
	# Stepped cover around the rig deck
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
			(r[0] as Vector3) + Vector3(0, 1.07, 0), glow(LAVA_ORANGE, 1.2), r[1])
	# Collapsed rock-wall corners: full hiding spots
	l_wall(Vector3(-8, 0, 12), 1.2, _rock, 4.0, 3.0)
	l_wall(Vector3(8, 0, -12), 1.2 + PI, _rock, 4.0, 3.0)
	# Mining gear abandoned around the rig: charred crates, barrels, pipes
	crate_prop(Vector3(-11, 0, -5), 1.4, 0.4, Color(0.45, 0.35, 0.3))
	crate_prop(Vector3(11.5, 0, 5.5), 1.2, -0.3, Color(0.45, 0.35, 0.3))
	barrel_prop(Vector3(-5.5, 0, 4.5), Color(0.55, 0.2, 0.1))
	barrel_prop(Vector3(-4.6, 0, 5.3), Color(0.25, 0.22, 0.2))
	barrel_prop(Vector3(6, 0, -4.8), Color(0.55, 0.2, 0.1))
	pipe_run(Vector3(-3.5, 0.3, -3.5), Vector3(-9.5, 0.3, -8.5), 0.22, _char_steel)
	pipe_run(Vector3(3.5, 0.3, 3.5), Vector3(8.5, 0.3, 9.5), 0.22, _char_steel)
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
	# Volcanic crags around the horizon: jagged Blender meshes wearing the
	# basalt PBR, sunk into the lava with charred-dark tinting.
	var crag_rock := pbr_mat("rock035", 0.18, Color(0.36, 0.27, 0.24), 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 20:
		var ang := TAU * i / 20.0 + rng.randf_range(-0.1, 0.1)
		var dist := rng.randf_range(45.0, 70.0)
		var h := rng.randf_range(12.0, 30.0)
		glb_prop("crag_a" if i % 2 == 0 else "crag_b",
			Vector3(cos(ang) * dist, -4.0, sin(ang) * dist), h,
			rng.randf() * TAU, crag_rock)
	# Boulder piles breaking up the arena rim
	for b in [[Vector3(-18.2, 0, -7.5), 2.2], [Vector3(18.5, 0, 7.0), 1.8],
			[Vector3(-7.0, 0, 18.3), 2.0], [Vector3(7.5, 0, -18.4), 1.6]]:
		glb_prop("boulder_a" if (b[1] as float) > 1.9 else "boulder_b",
			b[0], b[1], rng.randf() * TAU, _rock)
	# A few crags get glowing lava veins running down their flanks
	for v in [[Vector3(-48, 2, -32), 0.3], [Vector3(50, 4, 20), -0.2],
			[Vector3(10, 3, 52), 0.1]]:
		var vein := deco_box(Vector3(0.5, 14, 0.5), v[0], glow(LAVA_ORANGE, 1.6))
		vein.rotation.z = v[1]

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
