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

## Neon-noir coastal basin at dusk: deep indigo night, a warm city-glow horizon
## for warm/cool contrast, cool moonlight key + warm fill, thin aerial-perspective
## haze with a low water mist, and cyan air motes catching the neon.
func _environment() -> void:
	br_atmosphere(Environment.new(), {
		"sky_top": Color(0.03, 0.05, 0.13),
		"sky_horizon": Color(0.30, 0.27, 0.34),   # faint warm city glow at the rim
		"sky_ground": Color(0.03, 0.05, 0.10),
		"ambient": Color(0.40, 0.48, 0.62),
		"ambient_energy": 0.8,                     # lower = shadows keep depth
		"fog_color": Color(0.30, 0.40, 0.54),
		"fog_density": 0.0009,
		"fog_height": -1.0,
		"fog_height_density": 0.06,
		"sun_color": Color(0.74, 0.82, 1.0),       # cool moonlight key
		"sun_energy": 1.7,                          # strong key for contrast
		"sun_angle": Vector3(-0.6, -0.5, -0.42),   # low = long dramatic shadows
		"fill_color": Color(1.0, 0.68, 0.48),      # warm bounce into the shadows
		"fill_energy": 0.35,
		"fill_angle": Vector3(0.65, -0.32, 0.55),
	})
	add_light_motes(150.0, Color(0.55, 0.85, 1.0), 200, 26.0)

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
