class_name IcyOutpost
extends MapBase
## "ICY OUTPOST — Long lanes. Precision wins."
## Glacial base: ice-block walls, long sniper lanes, frozen SOL monolith.

const ICE_BLUE := Color(0.55, 0.78, 0.95)
const SOLANA_GREEN := Color(0.08, 0.94, 0.65)
const SOLANA_PURPLE := Color(0.6, 0.35, 1.0)

var _ice: StandardMaterial3D
var _ice_dark: StandardMaterial3D

func _ready() -> void:
	_ice = bumpy_mat(Color(0.48, 0.7, 0.92), 0.15, 0.0, 0.5, 3.0)
	_ice_dark = bumpy_mat(Color(0.22, 0.38, 0.62), 0.3, 0.0, 0.5, 3.0)
	_environment()
	_ground()
	_lanes()
	_monolith()
	_glacier_walls()
	_spawns_and_waypoints()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.2, 0.38, 0.62)
	sky_mat.sky_horizon_color = Color(0.8, 0.85, 0.92)
	sky_mat.ground_bottom_color = Color(0.6, 0.7, 0.8)
	sky_mat.ground_horizon_color = Color(0.8, 0.85, 0.92)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.68, 0.85)
	env.fog_density = 0.002
	setup_environment(env, Color(0.95, 0.97, 1.0), 1.0, Vector3(-0.5, -0.6, -0.6))
	add_rain(56.0, 14.0, 250)  # light snow-ish drizzle

func _ground() -> void:
	# Packed snow with icy (reflective) patches
	var snow := bumpy_mat(Color(0.68, 0.78, 0.9), 0.45, 0.0, 0.35, 9.0)
	solid_box(Vector3(56, 1, 56), Vector3(0, -0.5, 0), snow)
	var slick := mat(Color(0.7, 0.85, 0.95), 0.06, 0.1)
	for p in [Vector3(-8, 0.01, 4), Vector3(9, 0.01, -6), Vector3(0, 0.01, 14)]:
		deco_box(Vector3(7, 0.02, 5), p, slick)

func _lanes() -> void:
	# Two long parallel walls create the sniper lanes from the key art
	for x in [-7.0, 7.0]:
		for seg in 3:
			var z := -14.0 + seg * 14.0
			solid_box(Vector3(2.2, 2.6, 8), Vector3(x, 1.3, z), _ice)
			deco_box(Vector3(2.3, 0.15, 8.1), Vector3(x, 2.7, z), glow(ICE_BLUE, 2.2))
	# Cross cover
	for c in [Vector3(0, 0.9, -8), Vector3(0, 0.9, 8), Vector3(-15, 0.9, 0),
			Vector3(15, 0.9, 0)]:
		solid_box(Vector3(3.0, 1.8, 1.8), c, _ice_dark)
	# Ice crates
	for c in [Vector3(-12, 0.75, -12), Vector3(12, 0.75, 12), Vector3(-12, 0.75, 12),
			Vector3(12, 0.75, -12), Vector3(-18, 0.75, 6), Vector3(18, 0.75, -6)]:
		solid_box(Vector3(1.5, 1.5, 1.5), c, _ice, randf() * 0.5)

func _monolith() -> void:
	# Frozen SOL monolith glowing through the ice
	solid_box(Vector3(3.4, 7, 3.4), Vector3(0, 3.5, -20), _ice)
	deco_box(Vector3(2.2, 5, 2.2), Vector3(0, 3.0, -20), glow(SOLANA_GREEN, 1.0))
	neon_sign("SOL", Vector3(0, 4.2, -18.2), SOLANA_GREEN, 240)
	deco_box(Vector3(3.5, 0.3, 3.5), Vector3(0, 7.2, -20), glow(SOLANA_PURPLE, 1.6))

func _glacier_walls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for side in 4:
		var yaw := side * PI / 2
		var offset := Vector3(0, 0, -28).rotated(Vector3.UP, yaw)
		solid_box(Vector3(57, 9, 1.5), offset + Vector3(0, 4.5, 0), _ice_dark, yaw)
	# Jagged glacier spires outside the arena
	for i in 18:
		var ang := TAU * i / 18.0 + rng.randf_range(-0.1, 0.1)
		var dist := rng.randf_range(34.0, 55.0)
		var h := rng.randf_range(8.0, 26.0)
		var spire := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.4
		cyl.bottom_radius = rng.randf_range(2.5, 5.0)
		cyl.height = h
		spire.mesh = cyl
		spire.material_override = _ice if i % 2 == 0 else _ice_dark
		add_child(spire)
		spire.position = Vector3(cos(ang) * dist, h / 2 - 1.0, sin(ang) * dist)
		spire.rotation.z = rng.randf_range(-0.12, 0.12)

func _spawns_and_waypoints() -> void:
	add_spawn(Vector3(0, 0.2, 24), Vector3.ZERO)
	add_spawn(Vector3(0, 0.2, -24), Vector3.ZERO)
	add_spawn(Vector3(-22, 0.2, 0), Vector3.ZERO)
	add_spawn(Vector3(22, 0.2, 0), Vector3.ZERO)
	waypoints = [
		Vector3(0, 0.2, -14), Vector3(0, 0.2, 14), Vector3(-12, 0.2, 0),
		Vector3(12, 0.2, 0), Vector3(-3.5, 0.2, -8), Vector3(3.5, 0.2, 8),
		Vector3(-12, 0.2, -12), Vector3(12, 0.2, 12), Vector3(-12, 0.2, 12),
		Vector3(12, 0.2, -12), Vector3(-18, 0.2, 6), Vector3(18, 0.2, -6),
		Vector3(0, 0.2, 0),
	]
