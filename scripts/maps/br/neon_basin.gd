class_name NeonBasin
extends BrMapKit
## Mini Royale map (spec §2b): ~200m, four districts — Neon Core (center),
## Foundry Yard (NW), Icy Overlook (NE shelf), Solar Flats (S). Built on rolling
## relief terrain that sinks into water at the edges (island read), with the
## districts seated on flat pads.

const SEED := 0xBA51  # fixed: layout is identical for every client/server

## District centers + pad radii (radius ≥ footprint + margin so all district
## geometry sits on flat ground). Reused for pads, keep-clear, and scatter.
var _districts := [
	[Vector3(0, 0, 0), 32.0],       # Neon Core (s=24, street is 48 wide)
	[Vector3(-60, 0, -55), 26.0],   # Foundry Yard
	[Vector3(55, 0, -60), 26.0],    # Icy Overlook (shelf skirt)
	[Vector3(0, 0, 60), 28.0],      # Solar Flats
]

func _ready() -> void:
	name = "NeonBasin"
	map_size = 200.0
	_environment()
	build_relief_ground(
		pbr_mat("rock035", 0.18, Color(0.72, 0.76, 0.66)), 4.5, SEED, _districts)
	build_relief_water()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	district_neon_core(Vector3(0, 0, 0), 24.0, rng)
	district_foundry_yard(Vector3(-60, 0, -55), 18.0, rng)
	district_icy_overlook(Vector3(55, 0, -60), 16.0, rng)
	district_solar_flats(Vector3(0, 0, 60), 20.0, rng)
	_connective_tissue(rng)
	_spawns()
	bake_navmesh()

func _environment() -> void:
	var env := Environment.new()
	# Real sky: a horizon gradient + sky-sourced ambient reads far better than a
	# flat BG_COLOR, which made the playfield look like a slab floating in a void.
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
	env.fog_sky_affect = 0.2  # keep the sky crisp; fog only veils the distance
	env.fog_density = 0.0011   # must stay readable across the full 200m map
	setup_environment(env, Color(0.95, 0.93, 1.0), 1.35, Vector3(-0.7, -0.62, -0.32))

## Scattered cover + organic landscape on the open ground between districts so
## rotations are dangerous but playable (spec §2a layout grammar). Everything is
## seated on the relief so nothing floats.
func _connective_tissue(rng: RandomNumberGenerator) -> void:
	var rock := bumpy_mat(Color(0.4, 0.42, 0.44), 0.9, 0.0, 0.8)
	var crag := pbr_mat("rock035", 0.2, Color(0.46, 0.48, 0.46), 0.95)
	var centers: Array = []
	for d in _districts:
		centers.append(d[0])
	scatter_terrain_cover(rock, crag, 7341, 30, 34.0, 92.0, centers, 26.0)
	# A ring of crags along the shoreline so the island edge reads as land, not
	# a cut-off slab dropping into water.
	for i in 16:
		var ang := TAU * i / 16.0 + rng.randf_range(-0.12, 0.12)
		var r := rng.randf_range(86.0, 96.0)
		var p := Vector3(cos(ang) * r, -0.5, sin(ang) * r)
		glb_prop("crag_a" if i % 2 == 0 else "crag_b", seat(p),
			rng.randf_range(3.5, 6.5), rng.randf() * TAU, crag)
	for i in 24:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(35.0, 90.0)
		add_loot_spawn(seat(Vector3(cos(ang) * r, 0.5, sin(ang) * r)))

func _spawns() -> void:
	add_spawn(seat(Vector3(0, 0.2, 30)), Vector3.ZERO)
	add_spawn(seat(Vector3(-40, 0.2, -40)), Vector3.ZERO)
	add_spawn(seat(Vector3(40, 0.2, 40)), Vector3.ZERO)
	add_spawn(seat(Vector3(40, 0.2, -40)), Vector3.ZERO)
