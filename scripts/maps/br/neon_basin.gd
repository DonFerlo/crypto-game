class_name NeonBasin
extends BrMapKit
## Mini Royale map (spec §2b): ~200m, four districts — Neon Core (center),
## Foundry Yard (NW), Icy Overlook (NE shelf), Solar Flats (S).

func _ready() -> void:
	name = "NeonBasin"
	map_size = 200.0
	_environment()
	build_ground(pbr_mat("rock035", 0.12, Color(0.58, 0.62, 0.58)))
	build_water_boundary()
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xBA51  # fixed: layout is identical for every client/server
	district_neon_core(Vector3(0, 0, 0), 24.0, rng)
	district_foundry_yard(Vector3(-60, 0, -55), 18.0, rng)
	district_icy_overlook(Vector3(55, 0, -60), 16.0, rng)
	district_solar_flats(Vector3(0, 0, 60), 20.0, rng)
	_connective_tissue(rng)
	_spawns()
	bake_navmesh()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.08, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.56, 0.66)
	env.ambient_light_energy = 1.25
	env.fog_enabled = true
	env.fog_light_color = Color(0.36, 0.48, 0.58)
	env.fog_density = 0.0012  # must stay readable across the full 200m map
	setup_environment(env, Color(0.85, 0.88, 1.0), 1.1, Vector3(-0.8, -0.5, -0.3))

## Scattered cover on the open ground between districts so rotations are
## dangerous but playable (spec §2a layout grammar).
func _connective_tissue(rng: RandomNumberGenerator) -> void:
	var rock := bumpy_mat(Color(0.35, 0.37, 0.4), 0.9, 0.0, 0.8)
	scatter_cover(rock, 7341, 23, 38.0, 92.0,
		[Vector3.ZERO, Vector3(-60, 0, -55), Vector3(55, 0, -60), Vector3(0, 0, 60)], 26.0)
	for i in 24:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(35.0, 90.0)
		add_loot_spawn(Vector3(cos(ang) * r, 0.5, sin(ang) * r))

func _spawns() -> void:
	add_spawn(Vector3(0, 0.2, 30), Vector3.ZERO)
	add_spawn(Vector3(-40, 0.2, -40), Vector3.ZERO)
	add_spawn(Vector3(40, 0.2, 40), Vector3.ZERO)
	add_spawn(Vector3(40, 0.2, -40), Vector3.ZERO)
