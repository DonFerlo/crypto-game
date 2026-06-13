class_name DuelverseIsland
extends BrMapKit
## Battle Royale map (spec §2a): ~400m, the five arena themes as six
## districts — Neon City center, Icy Ridge N, Sky Docks NE over the void
## inlet, Foundry W, Solar Courtyard SE, Lava Fissure S. Built on rolling
## relief terrain that sinks into water at the edges (island read), with each
## district seated on a flat pad. The Sky Docks sit at the NE rim so their
## outer platforms overhang the sunken shore — a real lethal void inlet.

const SEED := 0x151A  # fixed island layout

## District centers + pad radii (radius ≥ footprint + margin). Reused for pads,
## keep-clear, and connective scatter.
var _districts := [
	[Vector3(0, 0, 0), 44.0],        # Neon Core (s=32, hottest drop)
	[Vector3(-55, 0, -130), 30.0],   # Icy Overlook (north rim perch)
	[Vector3(130, 0, -120), 40.0],   # Sky Docks (NE, over the void inlet)
	[Vector3(-130, 0, -20), 34.0],   # Foundry Yard (west)
	[Vector3(110, 0, 90), 38.0],     # Solar Flats (SE)
	[Vector3(-30, 0, 140), 34.0],    # Lava Fissure (south)
]

func _ready() -> void:
	name = "DuelverseIsland"
	map_size = 400.0
	_environment()
	build_relief_ground(
		pbr_mat("rock035", 0.16, Color(0.66, 0.7, 0.62)), 5.5, SEED, _districts)
	build_relief_water()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	district_neon_core(Vector3(0, 0, 0), 32.0, rng)
	district_icy_overlook(Vector3(-55, 0, -130), 22.0, rng)
	district_sky_docks(Vector3(130, 0, -120), 26.0, rng)
	district_foundry_yard(Vector3(-130, 0, -20), 26.0, rng)
	district_solar_flats(Vector3(110, 0, 90), 28.0, rng)
	district_lava_fissure(Vector3(-30, 0, 140), 24.0, rng)
	_connective_tissue(rng)
	_spawns()
	apply_distance_culling()
	bake_navmesh()

func _environment() -> void:
	var env := Environment.new()
	# Real sky: a horizon gradient + sky-sourced ambient reads far better than a
	# flat BG_COLOR, which made the playfield look like a slab in a void.
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.07, 0.13, 0.28)
	sm.sky_horizon_color = Color(0.42, 0.52, 0.66)
	sm.ground_bottom_color = Color(0.05, 0.08, 0.14)
	sm.ground_horizon_color = Color(0.42, 0.52, 0.66)
	sm.sun_angle_max = 30.0
	sm.energy_multiplier = 1.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.4, 0.5, 0.62)
	env.fog_sky_affect = 0.2   # keep the sky crisp; fog only veils the distance
	env.fog_density = 0.0009   # thinner than the basin: 400m sightlines
	setup_environment(env, Color(0.95, 0.93, 1.0), 1.35, Vector3(-0.7, -0.62, -0.32))

func _connective_tissue(rng: RandomNumberGenerator) -> void:
	var rock := bumpy_mat(Color(0.4, 0.42, 0.44), 0.9, 0.0, 0.8)
	var crag := pbr_mat("rock035", 0.2, Color(0.46, 0.48, 0.46), 0.95)
	var centers: Array = []
	for d in _districts:
		centers.append(d[0])
	scatter_terrain_cover(rock, crag, 8412, 70, 55.0, 185.0, centers, 36.0)
	# Shoreline crag ring so the island edge reads as land sloping into water.
	for i in 26:
		var ang := TAU * i / 26.0 + rng.randf_range(-0.1, 0.1)
		var r := rng.randf_range(176.0, 192.0)
		var p := Vector3(cos(ang) * r, -0.5, sin(ang) * r)
		glb_prop("crag_a" if i % 2 == 0 else "crag_b", seat(p),
			rng.randf_range(4.0, 7.5), rng.randf() * TAU, crag)
	for i in 70:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(50.0, 185.0)
		add_loot_spawn(seat(Vector3(cos(ang) * r, 0.5, sin(ang) * r)))

func _spawns() -> void:
	add_spawn(seat(Vector3(0, 0.2, 45)), Vector3.ZERO)
	add_spawn(seat(Vector3(-130, 0.2, -60)), Vector3.ZERO)
	add_spawn(seat(Vector3(110, 0.2, 50)), Vector3.ZERO)
	add_spawn(seat(Vector3(-55, 0.2, -95)), Vector3.ZERO)
