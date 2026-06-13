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

## Same neon-noir coastal night as the basin, scaled to 400m: thinner haze for
## the long sightlines, an aurora curtain over the northern ice ridge, and the
## lava fissure throwing its own embers (district_lava_fissure adds those).
func _environment() -> void:
	br_atmosphere(Environment.new(), {
		"sky_top": Color(0.03, 0.05, 0.13),
		"sky_horizon": Color(0.30, 0.27, 0.34),   # faint warm city glow at the rim
		"sky_ground": Color(0.03, 0.05, 0.10),
		"ambient": Color(0.40, 0.48, 0.62),
		"ambient_energy": 0.8,
		"fog_color": Color(0.30, 0.40, 0.54),
		"fog_density": 0.0007,                     # thinner: 400m sightlines
		"fog_height": -1.0,
		"fog_height_density": 0.05,
		"sun_color": Color(0.74, 0.82, 1.0),
		"sun_energy": 1.7,
		"sun_angle": Vector3(-0.6, -0.5, -0.42),
		"fill_color": Color(1.0, 0.68, 0.48),
		"fill_energy": 0.35,
		"fill_angle": Vector3(0.65, -0.32, 0.55),
	})
	add_light_motes(300.0, Color(0.55, 0.85, 1.0), 280, 30.0)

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
