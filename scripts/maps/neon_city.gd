class_name NeonCity
extends MapBase
## "NEON CITY — Close quarters. Fast fights."
## Wet dark streets, glowing magenta/cyan signage, container cover, skyline.

const PURPLE := Color(0.65, 0.3, 1.0)
const MAGENTA := Color(1.0, 0.2, 0.75)
const CYAN := Color(0.15, 0.85, 1.0)
const SOLANA_GREEN := Color(0.08, 0.94, 0.65)

func _ready() -> void:
	_environment()
	_ground()
	_skyline()
	_arena_cover()
	_signage()
	_spawns_and_waypoints()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.01, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.26, 0.55)
	env.ambient_light_energy = 1.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.18, 0.08, 0.35)
	env.fog_density = 0.007
	setup_environment(env, Color(0.65, 0.55, 1.0), 0.6)

func _ground() -> void:
	# Wet asphalt: low roughness so neon reflects
	var asphalt := mat(Color(0.05, 0.05, 0.09), 0.25, 0.1)
	solid_box(Vector3(56, 1, 56), Vector3(0, -0.5, 0), asphalt)
	# Glowing street grid lines
	for i in range(-2, 3):
		deco_box(Vector3(52, 0.02, 0.1), Vector3(0, 0.012, i * 11.0), glow(PURPLE, 1.6))
		deco_box(Vector3(0.1, 0.02, 52), Vector3(i * 11.0, 0.012, 0), glow(CYAN, 1.2))
	# Arena edge walls (invisible-ish dark barriers + neon trim)
	var wall := mat(Color(0.04, 0.04, 0.08), 0.6)
	for side in 4:
		var yaw := side * PI / 2
		var offset := Vector3(0, 0, -28).rotated(Vector3.UP, yaw)
		solid_box(Vector3(57, 8, 1), offset + Vector3(0, 4, 0), wall, yaw)
		deco_box(Vector3(57, 0.12, 0.12), offset + Vector3(0, 8.0, 0), glow(MAGENTA, 2.0), yaw)

func _skyline() -> void:
	# Towers outside the playable area with emissive window strips
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var tower := mat(Color(0.03, 0.03, 0.07), 0.7)
	for i in 26:
		var ang := TAU * i / 26.0 + rng.randf_range(-0.08, 0.08)
		var dist := rng.randf_range(38.0, 70.0)
		var pos := Vector3(cos(ang) * dist, 0, sin(ang) * dist)
		var h := rng.randf_range(14.0, 42.0)
		var w := rng.randf_range(5.0, 11.0)
		deco_box(Vector3(w, h, w), pos + Vector3(0, h / 2, 0), tower)
		# Window strips
		var c := [PURPLE, MAGENTA, CYAN][rng.randi_range(0, 2)] as Color
		for s in rng.randi_range(2, 4):
			var sy := rng.randf_range(2.0, h - 2.0)
			deco_box(Vector3(w + 0.1, 0.3, w + 0.1), pos + Vector3(0, sy, 0), glow(c, 1.8))

func _arena_cover() -> void:
	var container := mat(Color(0.06, 0.07, 0.12), 0.55, 0.3)
	var crate := mat(Color(0.1, 0.08, 0.16), 0.7)
	# Central raised block with neon trim (the mid-fight platform)
	solid_box(Vector3(8, 1.2, 8), Vector3(0, 0.6, 0), container)
	deco_box(Vector3(8.1, 0.08, 8.1), Vector3(0, 1.22, 0), glow(SOLANA_GREEN, 2.2))
	solid_box(Vector3(3, 2.4, 3), Vector3(0, 2.4, 0), crate)
	# Shipping containers (long cover lanes)
	var spots := [
		[Vector3(-12, 1.25, -8), 0.0], [Vector3(12, 1.25, 8), 0.0],
		[Vector3(-9, 1.25, 12), PI / 2], [Vector3(9, 1.25, -12), PI / 2],
		[Vector3(-18, 1.25, 4), PI / 2], [Vector3(18, 1.25, -4), PI / 2],
	]
	for s in spots:
		solid_box(Vector3(7, 2.5, 2.6), s[0], container, s[1])
		deco_box(Vector3(7.05, 0.07, 2.65), (s[0] as Vector3) + Vector3(0, 1.3, 0), glow([MAGENTA, CYAN, PURPLE][randi() % 3], 1.8), s[1])
	# Crates scattered for hop-up cover
	var crate_spots := [
		Vector3(-6, 0.75, 6), Vector3(6, 0.75, -6), Vector3(-15, 0.75, -15),
		Vector3(15, 0.75, 15), Vector3(4, 0.75, 16), Vector3(-4, 0.75, -16),
		Vector3(20, 0.75, 10), Vector3(-20, 0.75, -10),
	]
	for cs in crate_spots:
		solid_box(Vector3(1.5, 1.5, 1.5), cs, crate, randf() * 0.6)
	# Side ramps to container tops
	_ramp(Vector3(-12, 0, -4.2), 0.0)
	_ramp(Vector3(12, 0, 4.2), PI)

func _ramp(pos: Vector3, yaw: float) -> void:
	var m := mat(Color(0.07, 0.07, 0.13), 0.6)
	for i in 5:
		solid_box(Vector3(2.4, 0.5, 1.0),
			pos + Vector3(0, 0.25 + i * 0.5, -i * 0.9).rotated(Vector3.UP, yaw), m, yaw)

func _signage() -> void:
	neon_sign("DUELVERSE", Vector3(0, 14, -27.4), MAGENTA, 320)
	neon_sign("SOL", Vector3(0, 5.5, 1.45), SOLANA_GREEN, 260)
	neon_sign("SOL", Vector3(0, 5.5, -1.45), SOLANA_GREEN, 260, PI)
	neon_sign("ネオン", Vector3(-27.4, 10, 6), CYAN, 240, PI / 2)
	neon_sign("デュエル", Vector3(27.4, 12, -6), PURPLE, 240, -PI / 2)
	neon_sign("PLAY TO EARN", Vector3(0, 9, 27.4), CYAN, 200, PI)
	# Floating point lights for atmosphere
	for c in [[Vector3(-14, 6, -14), MAGENTA], [Vector3(14, 6, 14), CYAN],
			[Vector3(14, 7, -14), PURPLE], [Vector3(-14, 7, 14), SOLANA_GREEN]]:
		var l := OmniLight3D.new()
		l.light_color = c[1]
		l.light_energy = 3.5
		l.omni_range = 26.0
		add_child(l)
		l.position = c[0]

func _spawns_and_waypoints() -> void:
	add_spawn(Vector3(-22, 0.2, -22), Vector3.ZERO)
	add_spawn(Vector3(22, 0.2, 22), Vector3.ZERO)
	add_spawn(Vector3(-22, 0.2, 22), Vector3.ZERO)
	add_spawn(Vector3(22, 0.2, -22), Vector3.ZERO)
	waypoints = [
		Vector3(0, 1.3, 0), Vector3(-12, 0.2, -12), Vector3(12, 0.2, 12),
		Vector3(-12, 0.2, 12), Vector3(12, 0.2, -12), Vector3(0, 0.2, -20),
		Vector3(0, 0.2, 20), Vector3(-20, 0.2, 0), Vector3(20, 0.2, 0),
		Vector3(-6, 0.2, 6), Vector3(6, 0.2, -6), Vector3(-18, 0.2, 18),
		Vector3(18, 0.2, -18),
	]
