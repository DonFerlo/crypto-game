class_name DuelverseIsland
extends BrMapKit
## Battle Royale map (spec §2a): ~400m, the five arena themes as six
## districts — Neon City center, Icy Ridge N, Sky Docks NE over the void
## inlet, Foundry W, Solar Courtyard SE, Lava Fissure S.

func _ready() -> void:
	name = "DuelverseIsland"
	map_size = 400.0
	_environment()
	build_ground(pbr_mat("rock035", 0.1, Color(0.5, 0.55, 0.5)))
	build_water_boundary()
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x151A  # fixed island layout
	# Center: the hottest drop, larger than the basin's core
	district_neon_core(Vector3(0, 0, 0), 32.0, rng)
	# North rim: elevated sniper terrain
	district_icy_overlook(Vector3(-55, 0, -130), 22.0, rng)
	# NE: platforms over the void inlet (kill_y water below)
	district_sky_docks(Vector3(130, 0, -120), 26.0, rng)
	# West: industrial lanes
	district_foundry_yard(Vector3(-130, 0, -20), 26.0, rng)
	# SE: open rotation ground
	district_solar_flats(Vector3(110, 0, 90), 28.0, rng)
	# South: the canyon scar
	district_lava_fissure(Vector3(-30, 0, 140), 24.0, rng)
	_connective_tissue(rng)
	_spawns()
	apply_distance_culling()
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
	env.fog_density = 0.0009  # thinner than the basin: 400m sightlines
	setup_environment(env, Color(0.85, 0.88, 1.0), 1.1, Vector3(-0.8, -0.5, -0.3))

func _connective_tissue(rng: RandomNumberGenerator) -> void:
	var rock := bumpy_mat(Color(0.35, 0.37, 0.4), 0.9, 0.0, 0.8)
	var district_centers: Array = [Vector3.ZERO, Vector3(-55, 0, -130),
		Vector3(130, 0, -120), Vector3(-130, 0, -20), Vector3(110, 0, 90),
		Vector3(-30, 0, 140)]
	scatter_cover(rock, 8412, 60, 55.0, 185.0, district_centers, 36.0)
	for i in 70:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(50.0, 185.0)
		add_loot_spawn(Vector3(cos(ang) * r, 0.5, sin(ang) * r))

func _spawns() -> void:
	add_spawn(Vector3(0, 0.2, 45), Vector3.ZERO)
	add_spawn(Vector3(-130, 0.2, -60), Vector3.ZERO)
	add_spawn(Vector3(110, 0.2, 50), Vector3.ZERO)
	add_spawn(Vector3(-55, 0.2, -95), Vector3.ZERO)
