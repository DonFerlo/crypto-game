class_name DuelverseArchipelago
extends BrMapKit
## Battle Royale map (spec 2026-06-13-tropic-maps-design.md §B): a ~400m tropical
## archipelago built from the BR concept art. Seven biome districts ring a central
## forest festival hub — Frozen Peak (NW), Volcano Bastion (NE), Solar Array (E),
## Coastal Town (W), Harbor Docks (SW), Canyon Arena (SE) — connected by a dirt
## ring road, footbridges, and decorative cable runs. Relief terrain flattens
## under each district and sinks to a turquoise sea at the edges.
##
## Frozen Peak and Solar Array reuse the proven BrMapKit district builders (they
## already read as daytime snow/solar); the tropical-specific districts are built
## by the _grove/_volcano/_town/_harbor/_canyon methods below.

const SEED := 0xA12C  # fixed: identical layout for every client/server

## [center, pad radius]. One per district footprint (radius >= footprint + margin).
var _districts := [
	[Vector3(0, 0, 0), 42.0],          # Festival Grove (center hub)
	[Vector3(-120, 0, -120), 30.0],    # Frozen Peak    (NW)
	[Vector3(125, 0, -120), 32.0],     # Volcano Bastion(NE)
	[Vector3(125, 0, 85), 30.0],       # Solar Array    (E/SE)
	[Vector3(-132, 0, -8), 34.0],      # Coastal Town   (W)
	[Vector3(-108, 0, 128), 30.0],     # Harbor Docks   (SW, at the water)
	[Vector3(118, 0, 122), 28.0],      # Canyon Arena   (SE)
]

var _grass: Material
var _rock: Material
var _hedge: Material


func _ready() -> void:
	name = "DuelverseArchipelago"
	map_size = 400.0
	_grass = pbr_mat("grass_tropic", 0.1, Color(0.74, 0.8, 0.6))
	_rock = pbr_mat("rock035", 0.2, Color(0.58, 0.6, 0.54), 0.95)
	_hedge = pbr_mat("grass_tropic", 0.3, Color(0.22, 0.4, 0.16), 0.95)
	_environment()
	# Moderate relief (was 6): enough to help break lines, but not so tall that
	# barriers in valleys pass under hilltop-to-hilltop sightlines. Districts stay
	# on flat pads (height 0).
	build_relief_ground(_grass, 8.0, SEED, _districts)
	build_relief_water(-5.0, -9.0, true)
	_shoreline()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_grove(_districts[0][0], rng)
	_frozen_peak(_districts[1][0], rng)
	_volcano(_districts[2][0], rng)
	_solar_farm(_districts[3][0], rng)
	_town(_districts[4][0], rng)
	_harbor(_districts[5][0], rng)
	_canyon(_districts[6][0], rng)
	_barriers(rng)
	_connective(rng)
	_spawns()
	# Tight cull for a 400m map: from any point you see ~the next district through
	# fog, not the whole island. The dominant perf lever (was 135 -> drew the inner
	# half from the hub). Big LOS-blocking ridge cores (>big_size) stay visible.
	apply_distance_culling(92.0, 11.0)
	bake_navmesh()


## Terrain barriers that kill cross-map sightlines (the #1 complaint) while
## leaving the ring road + bridges as routes. A broken jungle/rock belt rings the
## central grove, and a ridge spine sits on the bisector between each pair of
## adjacent outer districts, running from the hub rim out toward the shore.
func _barriers(rng: RandomNumberGenerator) -> void:
	# Collect outer-district bearings, sorted by angle.
	var bearings: Array[float] = []
	for i in range(1, _districts.size()):
		var c: Vector3 = _districts[i][0]
		bearings.append(atan2(c.x, c.z))
	bearings.sort()
	# Ridge spine on each bisector between consecutive districts — runs from just
	# outside the hub rim almost to the shore so no tangential line slips past.
	for i in bearings.size():
		var a := bearings[i]
		var b: float = bearings[(i + 1) % bearings.size()]
		var diff := fposmod(b - a, TAU)
		var mid := a + diff * 0.5
		var d := Vector3(sin(mid), 0, cos(mid))
		# Tall spine (6.5–8.5m) so it blocks lines even across terrain dips.
		ridge_wall(d, 46.0, 182.0, _rock, _hedge, rng, 6.0, 6.5, 8.5)
	# Sparse ring of tall blockers around the grove hub. Gaps where a spoke road
	# enters (within ~13deg of a district bearing). The central totem + 6 booths
	# block most through-hub lines; this ring (kept light for perf — the hub is
	# the densest viewpoint) closes the rest. The bisector ridges from r46 cover
	# the band beyond it.
	for ring in [[44.0, 20, 0.0]]:
		var ring_r: float = ring[0]
		var ring_segs: int = ring[1]
		var ring_off: float = ring[2]
		for k in ring_segs:
			var ang := TAU * k / ring_segs + ring_off
			var near_spoke := false
			for br: float in bearings:
				if absf(wrapf(ang - br, -PI, PI)) < deg_to_rad(13.0):
					near_spoke = true
					break
			if near_spoke:
				continue
			var p := seat(Vector3(sin(ang) * ring_r, 0, cos(ang) * ring_r))
			# Blocker spanning a FIXED world band (-2 .. +8m) rather than ground-
			# relative, so it blocks eye-lines through the hub even where it sits in
			# a terrain dip (the cause of the last axial LOS leaks). Wrapped in a
			# crag + tree so the box is never the silhouette.
			solid_box(Vector3(3.4, 10.0, 3.4), Vector3(p.x, 3.0, p.z), _rock, rng.randf() * TAU)
			glb_prop("crag_a" if k % 2 == 0 else "crag_b", p + Vector3(0, -0.3, 0),
				rng.randf_range(8.0, 10.0), rng.randf() * TAU, _rock)
			if k % 2 == 0:  # tree wrap only on alternate blockers (perf)
				glb_prop("jungle_tree", p + Vector3(2.6, 0, 1.6), rng.randf_range(1.3, 1.7),
					rng.randf() * TAU)


## Tropical daytime, with a touch more aerial haze for the 400m depth + warm
## embers handled locally by the volcano.
func _environment() -> void:
	tropic_atmosphere(Environment.new(), 0.0007)
	add_ambience("amb_wind", -16.0)


# --- shoreline ----------------------------------------------------------------

func _shoreline() -> void:
	var sand := pbr_mat("sand_beach", 0.14, Color(0.95, 0.9, 0.74))
	for i in 64:
		var ang := TAU * i / 64.0
		var p := seat(Vector3(cos(ang) * 178.0, 0.06, sin(ang) * 178.0))
		var q := deco_box(Vector3(34.0, 0.12, 34.0), p, sand, ang)
		q.rotation.x = -0.03


# --- Festival Grove (center hub) ----------------------------------------------

func _grove(c: Vector3, rng: RandomNumberGenerator) -> void:
	var floor_m := pbr_mat("jungle_floor", 0.16, Color(0.7, 0.72, 0.6))
	var stone := pbr_mat("temple_stone", 0.2, Color(0.72, 0.7, 0.64))
	var trim := mat(Color(0.4, 0.38, 0.34), 0.7)
	deco_box(Vector3(64, 0.06, 64), c + Vector3(0, 0.03, 0), floor_m)
	# Central round market rotunda: a ring of columns under a tiled pavilion roof.
	for i in 10:
		var ang := TAU * i / 10.0
		column_prop(c + Vector3(cos(ang) * 7.0, 0, sin(ang) * 7.0), 4.4, stone, trim, 0.7)
	solid_box(Vector3(17, 0.5, 17), c + Vector3(0, 4.65, 0), stone)
	gable_roof(c + Vector3(0, 5.1, 0), 18.0, 18.0, 0.0,
		pbr_mat("roof_tile", 0.5, Color(0.9, 0.55, 0.3), 0.65), trim, stone, 0.4)
	# Solid central totem pillar: the hub landmark AND a guaranteed blocker for any
	# sightline threading dead-center across the map (kills through-hub LOS).
	solid_box(Vector3(2.4, 9.0, 2.4), c + Vector3(0, 4.5, 0), stone)
	glb_prop("totem_crystal", c + Vector3(0, 9.0, 0), 2.2, 0.0, null, true)
	# Ring of solid roofed market booths around the totem (r~14): closes lines that
	# thread the open grove interior, and gives the hub real CQB cover. Gaps
	# between booths keep it walkable.
	var booth := pbr_mat("tropic_wood", 0.4, Color(0.72, 0.56, 0.4), 0.85)
	for i in 6:
		var ang := TAU * i / 6.0 + 0.3
		var bp := c + Vector3(cos(ang) * 14.0, 0, sin(ang) * 14.0)
		solid_box(Vector3(4.2, 3.0, 3.0), bp + Vector3(0, 1.5, 0), booth, ang)
		gable_roof(bp + Vector3(0, 3.0, 0), 4.6, 3.4, ang,
			pbr_mat("roof_tile", 0.5, [Color(0.9, 0.3, 0.5), Color(0.3, 0.7, 0.9),
				Color(0.95, 0.75, 0.2)][i % 3], 0.65), trim, booth, 0.4)
	# Colorful market tents (tilted fabric canopies on poles) around the rotunda.
	var tent_cols := [Color(0.9, 0.3, 0.5), Color(0.3, 0.7, 0.9), Color(0.95, 0.75, 0.2),
		Color(0.6, 0.35, 0.85)]
	for i in 4:
		var ang := PI * 0.25 + i * PI * 0.5
		var p := c + Vector3(cos(ang) * 18.0, 0, sin(ang) * 18.0)
		_tent(p, ang, tent_cols[i])
		loot_cluster(p, 3, 3.0, rng)
	# Blossom trees + bushes ring the grove (the concept's pink canopy).
	for i in 12:
		var ang := TAU * i / 12.0 + rng.randf_range(-0.15, 0.15)
		var r := rng.randf_range(24.0, 30.0)
		glb_prop("blossom_tree", c + Vector3(cos(ang) * r, 0, sin(ang) * r),
			rng.randf_range(1.0, 1.5), rng.randf() * TAU)
	for i in 6:
		glb_prop("fern_bush", c + Vector3(rng.randf_range(-20, 20), 0,
			rng.randf_range(-20, 20)), rng.randf_range(0.8, 1.3), rng.randf() * TAU)
	# Inner-grove cover between the totem and the booth ring: crate stalls + rock +
	# ferns. Fills the hot center with CQB cover and closes the last sightline that
	# threaded the open grove interior.
	for i in 5:
		var ang := TAU * i / 5.0 + 0.7
		var p := c + Vector3(cos(ang) * 8.0, 0, sin(ang) * 8.0)
		if i % 2 == 0:
			crate_stack(p, rng)
		else:
			rock_cover(p, pbr_mat("rock035", 0.2, Color(0.6, 0.62, 0.56), 0.95), rng)
		glb_prop("fern_bush", p + Vector3(2.0, 0, 1.0), rng.randf_range(0.9, 1.3), rng.randf() * TAU)
	cover_low(c + Vector3(12, 0, -6), 0.4, trim)
	cover_mid(c + Vector3(-10, 0, 10), -0.3, trim)
	loot_cluster(c, 10, 24.0, rng)


## Market tent: four poles + a tilted colored fabric canopy (deco). Low cover.
func _tent(c: Vector3, yaw: float, color: Color) -> void:
	var pole := mat(Color(0.4, 0.32, 0.22), 0.8)
	var canvas := pbr_mat("thatch_roof", 0.5, color, 0.7)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			deco_box(Vector3(0.16, 2.6, 0.16),
				c + Vector3(cx * 2.2, 1.3, cz * 2.2).rotated(Vector3.UP, yaw), pole, yaw)
	var top := deco_box(Vector3(5.4, 0.12, 5.4), c + Vector3(0, 2.8, 0), canvas, yaw)
	top.rotation.x = 0.18
	crate_prop(c + Vector3(0, 0, 0), 1.2, yaw, Color(0.8, 0.72, 0.5))


# --- Frozen Peak (NW) — a snow-capped island peak, daytime ---------------------

## A tropical snow peak: a two-tier snow massif (climbable lookout via a ramp),
## rock skirt, a cabin + cover up top, pines/crags. Bright daytime palette — no
## neon. Replaces the old neon district_icy_overlook.
func _frozen_peak(c: Vector3, rng: RandomNumberGenerator) -> void:
	var snow := pbr_mat("snow006", 0.18, Color(0.92, 0.95, 1.0))
	var ice := pbr_mat("snow006", 0.26, Color(0.7, 0.82, 0.95), 0.6)
	var rock := pbr_mat("rock035", 0.2, Color(0.5, 0.52, 0.55), 0.95)
	# Two snow terraces -> a climbable peak. Tops walkable.
	var tiers := [[26.0, 4.0], [16.0, 8.0]]  # [side, top_y]
	var prev := 0.0
	for t in tiers:
		var side: float = t[0]
		var top: float = t[1]
		solid_box(Vector3(side, top - prev + 0.2, side), c + Vector3(0, (top + prev) * 0.5, 0), snow)
		deco_box(Vector3(side + 0.5, 0.3, side + 0.5), c + Vector3(0, top, 0), ice)
		prev = top
	# Rock skirt so the base reads as a mountain, not a white box.
	for i in 7:
		var ang := TAU * i / 7.0
		if ang > 2.4 and ang < 4.0:
			continue  # leave the ramp face clear
		glb_prop("crag_a" if i % 2 == 0 else "crag_b",
			c + Vector3(cos(ang) * 25.0, -0.4, sin(ang) * 25.0),
			rng.randf_range(4.0, 6.5), rng.randf() * TAU, rock)
	# Ramp up the south face to the summit (8m over ~30m run).
	var ramp := solid_box(Vector3(5.0, 0.6, 32.0), Vector3.ZERO, ice, 0.0)
	ramp.position = c + Vector3(0, 4.0, 22.0)
	ramp.rotation.x = atan2(8.0, 28.0)
	# Summit: a cabin (enterable) + parapet cover + a lookout view.
	var top_y := 8.2
	tropic_hut(c + Vector3(-5, top_y, -4), Vector3(7.0, 2.8, 6.0), 0.4,
		pbr_mat("tropic_wood", 0.4, Color(0.6, 0.46, 0.34), 0.85), Color(0.45, 0.55, 0.7), true)
	for e in [Vector3(6, 0, 5), Vector3(7, 0, -4), Vector3(-2, 0, 7)]:
		cover_low(c + Vector3(e.x, top_y, e.z), rng.randf() * TAU, ice)
	rock_cover(c + Vector3(4, top_y, -6), rock, rng)
	# Snow pines around the base.
	for i in 5:
		var ang := rng.randf() * TAU
		glb_prop("jungle_tree", c + Vector3(cos(ang) * 30.0, 0, sin(ang) * 30.0),
			rng.randf_range(1.0, 1.4), rng.randf() * TAU, ice)
	loot_cluster(c + Vector3(0, top_y, 0), 5, 7.0, rng)
	loot_cluster(c, 5, 24.0, rng)


# --- Solar Array (E) — a sun-baked solar farm, daytime -------------------------

## A daytime solar farm: rows of tilted panels (cover lanes), an enterable control
## hut, crates. Warm/daytime palette — drops the old neon emissive. Replaces the
## old neon district_solar_flats.
func _solar_farm(c: Vector3, rng: RandomNumberGenerator) -> void:
	var pad := pbr_mat("dirt_path", 0.2, Color(0.78, 0.72, 0.58))
	var panel := mat(Color(0.12, 0.18, 0.42), 0.2, 0.6)   # dark glass, low sheen, NO neon
	var cell := mat(Color(0.06, 0.09, 0.2), 0.3, 0.4)
	var stand := mat(Color(0.5, 0.5, 0.52), 0.6, 0.4)
	deco_box(Vector3(50, 0.06, 50), c + Vector3(0, 0.03, 0), pad)
	# Three rows of tilted panels: solid stand (crouch cover) + tilted panel + strut.
	for row in 3:
		var z := -16.0 + row * 16.0
		for i in 4:
			var p := c + Vector3(-18.0 + i * 12.0, 0, z)
			solid_box(Vector3(3.6, 1.1, 0.4), p + Vector3(0, 0.55, 0), stand)
			var ctr := p + Vector3(0, 1.35, -0.6)
			var top := deco_box(Vector3(3.8, 0.12, 2.6), ctr, panel)
			top.rotation.x = -0.5
			var mz := deco_box(Vector3(0.06, 0.14, 2.62), ctr + Vector3(0, 0.02, 0), cell)
			mz.rotation.x = -0.5
			var strut := deco_box(Vector3(0.12, 1.5, 0.12), p + Vector3(0, 1.35, -1.5), stand)
			strut.rotation.x = 0.5
			if i == 1:
				add_loot_spawn(p + Vector3(0, 0.5, 1.2))
	# Control hut (enterable) at the edge.
	tropic_hut(c + Vector3(18, 0, 16), Vector3(8.0, 3.0, 7.0), -0.6,
		pbr_mat("tropic_wood", 0.4, Color(0.66, 0.52, 0.38), 0.85), Color(0.8, 0.7, 0.3), true)
	rock_cover(c + Vector3(-18, 0, 16), _rock, rng)
	for i in 3:
		crate_prop(c + Vector3(rng.randf_range(-16, 16), 0, rng.randf_range(-16, 16)),
			1.4, rng.randf() * TAU, Color(0.8, 0.72, 0.5))
	loot_cluster(c, 8, 22.0, rng)


# --- Volcano Bastion (NE) -----------------------------------------------------

func _volcano(c: Vector3, rng: RandomNumberGenerator) -> void:
	var rock := pbr_mat("volcanic_rock", 0.16, Color(0.7, 0.66, 0.62))
	var dark := bumpy_mat(Color(0.16, 0.13, 0.13), 0.95, 0.0, 1.0)
	var lava := glow(Color(1.0, 0.4, 0.1), 2.4)
	# Raised volcanic cone: three stacked terraces (walkable) with a ramp up, so
	# bots and players can reach the rim. Crags break the silhouette.
	var tiers := [[26.0, 0.0], [18.0, 3.0], [11.0, 6.0]]
	for t in tiers:
		var r: float = t[0]
		var y: float = t[1]
		solid_box(Vector3(r * 2.0, y + 2.0, r * 2.0), c + Vector3(0, (y + 2.0) * 0.5, 0), rock)
		deco_box(Vector3(r * 2.0 + 0.4, 0.4, r * 2.0 + 0.4), c + Vector3(0, y + 2.0, 0), dark)
	# Lava crater at the summit + ember field + damage pool.
	var summit := 8.0
	deco_box(Vector3(10, 0.3, 10), c + Vector3(0, summit, 0), lava)
	hazard_floor(Vector3(10, 1.6, 10), c + Vector3(0, summit + 0.6, 0), 8.0)
	add_embers(40.0, Color(1.0, 0.5, 0.12))
	# Lava runnels spilling down a face.
	for dx in [-3.0, 3.0]:
		var spill := deco_box(Vector3(1.4, 0.2, 18.0), c + Vector3(dx, 4.0, 11.0), lava)
		spill.rotation.x = -0.4
	# Ruined basalt fort wall on the mid terrace with a gap, + ramp access.
	for side in [-1.0, 1.0]:
		solid_box(Vector3(7.0, 3.0, 0.8), c + Vector3(side * 7.0, 4.5, -17.0), dark)
	var ramp := solid_box(Vector3(5.0, 0.6, 34.0), Vector3.ZERO, dark, 0.0)
	ramp.position = c + Vector3(0, 4.0, 17.0)
	ramp.rotation.x = atan2(8.0, 30.0)
	for i in 6:
		var ang := TAU * i / 6.0
		glb_prop("crag_a" if i % 2 == 0 else "crag_b",
			c + Vector3(cos(ang) * 27.0, -0.4, sin(ang) * 27.0),
			rng.randf_range(3.0, 5.0), rng.randf() * TAU, dark)
	loot_cluster(c + Vector3(0, summit, 0), 5, 6.0, rng)
	loot_cluster(c, 6, 24.0, rng)


# --- Coastal Town (W) ---------------------------------------------------------

func _town(c: Vector3, rng: RandomNumberGenerator) -> void:
	var plaza := pbr_mat("dirt_path", 0.18, Color(0.72, 0.62, 0.46))
	var wall := pbr_mat("tropic_wood", 0.4, Color(0.74, 0.58, 0.4), 0.85)
	var well := pbr_mat("temple_stone", 0.25, Color(0.7, 0.68, 0.62))
	deco_box(Vector3(58, 0.06, 58), c + Vector3(0, 0.03, 0), plaza)
	# A cluster of colored-roof houses facing the plaza, each enterable.
	var houses := [
		[Vector3(-16, 0, -14), Color(0.86, 0.32, 0.26)],
		[Vector3(15, 0, -16), Color(0.30, 0.55, 0.92)],
		[Vector3(18, 0, 12), Color(0.35, 0.68, 0.36)],
		[Vector3(-14, 0, 16), Color(0.90, 0.74, 0.30)],
		[Vector3(-2, 0, -22), Color(0.78, 0.5, 0.85)],
	]
	for h in houses:
		var p: Vector3 = c + h[0]
		var yaw := atan2(-(h[0] as Vector3).x, -(h[0] as Vector3).z)  # face plaza
		tropic_hut(p, Vector3(9.0, 3.2, 8.0), yaw, wall, h[1], true)
		loot_cluster(p, 4, 4.0, rng)
	# Central plaza well + market crates.
	solid_box(Vector3(2.6, 1.1, 2.6), c + Vector3(0, 0.55, 0), well)
	deco_box(Vector3(0.3, 2.4, 0.3), c + Vector3(-1.0, 1.2, 0), well)
	deco_box(Vector3(0.3, 2.4, 0.3), c + Vector3(1.0, 1.2, 0), well)
	deco_box(Vector3(2.8, 0.2, 0.5), c + Vector3(0, 2.4, 0), well)
	for i in 4:
		crate_prop(c + Vector3(rng.randf_range(-22, 22), 0, rng.randf_range(-22, 22)),
			1.3, rng.randf() * TAU, Color(0.8, 0.72, 0.5))
	# Market-stall cover so the open plaza isn't a shooting gallery between houses.
	crate_stack(c + Vector3(-7, 0, 5), rng)
	crate_stack(c + Vector3(8, 0, -6), rng)
	_tent(c + Vector3(6, 0, 8), 0.4, Color(0.9, 0.4, 0.3))
	glb_prop("palm", c + Vector3(24, 0, 0), 1.1, 0.0)
	glb_prop("palm", c + Vector3(-24, 0, 6), 1.0, 1.0)
	loot_cluster(c, 8, 26.0, rng)


# --- Harbor Docks (SW, over the water) ----------------------------------------

func _harbor(c: Vector3, rng: RandomNumberGenerator) -> void:
	var deck_m := pbr_mat("tropic_wood", 0.35, Color(0.62, 0.5, 0.36), 0.85)
	var steel := pbr_mat("metalplates006", 0.4, Color(0.3, 0.45, 0.7), 0.6, 0.6)
	var frame := mat(Color(0.16, 0.2, 0.28), 0.55, 0.6)
	# Main blue platform on pilings, half over the water toward the shore edge.
	var deck := c + Vector3(0, 0, 8)
	solid_box(Vector3(34, 0.6, 26), deck + Vector3(0, 1.6, 0), steel)
	for px in range(-2, 3):
		for pz in range(-1, 2):
			glb_prop("dock_post", deck + Vector3(px * 8.0, -4.0, pz * 10.0), 2.2)
	railing(34, deck + Vector3(0, 1.9, 13), 0.0, frame, Color(0.3, 0.7, 1.0))
	railing(26, deck + Vector3(17, 1.9, 0), PI * 0.5, frame, Color(0.3, 0.7, 1.0))
	# Enterable warehouse on the deck (industrial interior).
	var wh := deck + Vector3(-8, 1.9, 0)
	for side in [-1.0, 1.0]:
		panel_wall(Vector3(0.4, 4.2, 11), wh + Vector3(side * 7, 2.1, 0), deck_m, frame)
	panel_wall(Vector3(14, 4.2, 0.4), wh + Vector3(0, 2.1, -5.5), deck_m, frame)
	for side in [-1.0, 1.0]:
		solid_box(Vector3(5.0, 4.2, 0.4), wh + Vector3(side * 4.5, 2.1, 5.5), deck_m)
	solid_box(Vector3(14.4, 0.4, 11.4), wh + Vector3(0, 4.3, 0), deck_m)
	interior_pass(wh + Vector3(0, 0.1, 0), Vector3(14, 4.0, 11), 0.0, "industrial")
	# Dockside crane (frame mast + arm) — a landmark visible across the water.
	var crane := deck + Vector3(13, 1.9, 8)
	solid_box(Vector3(1.0, 12.0, 1.0), crane + Vector3(0, 6.0, 0), frame)
	var arm := deco_box(Vector3(0.8, 0.8, 12.0), crane + Vector3(0, 11.5, -4.0), frame)
	pipe_run(crane + Vector3(0, 11.5, -9.5), crane + Vector3(0, 5.0, -9.5), 0.12, frame)
	antenna_prop(crane + Vector3(0, 12.0, 0), 3.0, Color(0.3, 0.7, 1.0))
	# Containers + barrels on the deck.
	container_prop(deck + Vector3(8, 2.0, -8), 0.3, Color(0.2, 0.4, 0.6))
	container_prop(deck + Vector3(8, 2.0, 8), 1.6, Color(0.7, 0.4, 0.2))
	for i in 3:
		barrel_prop(deck + Vector3(rng.randf_range(-12, 0), 1.9, rng.randf_range(-10, 10)),
			Color(0.2, 0.3, 0.5))
	loot_cluster(deck + Vector3(0, 2.0, 0), 8, 14.0, rng)


# --- Canyon Arena (SE) --------------------------------------------------------

func _canyon(c: Vector3, rng: RandomNumberGenerator) -> void:
	var rock := pbr_mat("rock035", 0.2, Color(0.78, 0.66, 0.5), 0.95)
	var sand := pbr_mat("sand_beach", 0.2, Color(0.86, 0.74, 0.52))
	var wall := pbr_mat("temple_stone", 0.22, Color(0.66, 0.56, 0.46))
	deco_box(Vector3(50, 0.06, 50), c + Vector3(0, 0.03, 0), sand)
	# A round arena: a ring wall (with two entry gaps) around a central drum.
	var segs := 12
	for i in segs:
		if i == 0 or i == segs / 2:
			continue  # entry gaps N/S
		var ang := TAU * i / segs
		var p := c + Vector3(cos(ang) * 18.0, 0, sin(ang) * 18.0)
		solid_box(Vector3(5.6, 3.2, 1.0), p + Vector3(0, 1.6, 0), wall, ang + PI * 0.5)
	# Central drum building (blue-capped, like the concept's round SE structure).
	solid_box(Vector3(11, 4.0, 11), c + Vector3(0, 2.0, 0), wall)
	# Solid overhanging cap (was deco — its lip could be shot/clipped through).
	solid_box(Vector3(11.6, 0.5, 11.6), c + Vector3(0, 4.25, 0),
		mat(Color(0.3, 0.5, 0.85), 0.5, 0.3))
	for face in 4:
		var yaw := face * PI * 0.5
		deco_box(Vector3(8, 2.4, 0.1), c + Vector3(0, 2.2, -5.56).rotated(Vector3.UP, yaw),
			window_mat(Color(0.4, 0.7, 1.0), Vector2(4, 3), 0.4, float(face)), yaw)
	stairway(c + Vector3(0, 0, 5.6), 0.0, 8, 0.5, 0.9, 2.2, wall, rock)
	# Rocky cover scattered in the arena ring.
	scatter_cover(rock, SEED ^ 0x55, 6, 20.0, 24.0, [c], 8.0)
	for i in 5:
		var ang := TAU * i / 5.0
		glb_prop("boulder_a" if i % 2 == 0 else "crag_b",
			c + Vector3(cos(ang) * 23.0, -0.3, sin(ang) * 23.0),
			rng.randf_range(2.5, 4.0), rng.randf() * TAU, rock)
	loot_cluster(c, 8, 20.0, rng)


# --- connective tissue --------------------------------------------------------

## Dirt ring road touching each district, footbridges over low gaps, decorative
## cable runs between the high points, plus organic crag + foliage scatter and a
## loose loot scatter across the open ground.
func _connective(rng: RandomNumberGenerator) -> void:
	var dirt := pbr_mat("dirt_path", 0.16, Color(0.7, 0.6, 0.46))
	var rock := pbr_mat("rock035", 0.2, Color(0.6, 0.62, 0.56), 0.95)
	var cable := mat(Color(0.1, 0.1, 0.12), 0.6, 0.4)
	# Ring road: connect consecutive outer districts (skip the center hub) with
	# chains of seated dirt quads.
	var ring := [_districts[1][0], _districts[2][0], _districts[3][0], _districts[6][0],
		_districts[5][0], _districts[4][0]]
	for i in ring.size():
		_road(ring[i], ring[(i + 1) % ring.size()], dirt)
		_road(ring[i], _districts[0][0], dirt)  # spoke into the hub
	# Footbridges over the low (water-prone) gaps on a couple of spokes.
	_bridge(_districts[4][0], _districts[5][0])   # Town <-> Harbor
	_bridge(_districts[5][0], _districts[0][0])   # Harbor <-> Hub
	# Decorative cable runs from the high points toward the hub (concept ziplines).
	for hi in [_districts[1][0] + Vector3(0, 13, 0), _districts[2][0] + Vector3(0, 14, 0)]:
		pipe_run(hi, _districts[0][0] + Vector3(0, 8, 0), 0.1, cable)
	# Organic crags between districts so rotations read as wild landscape.
	var centers: Array = []
	for d in _districts:
		centers.append(d[0])
	scatter_terrain_cover(_grass, rock, SEED ^ 0x3333, 120, 46.0, 168.0, centers, 22.0)
	# Shoreline crag wall: two staggered rings so the coast is rock-walled and
	# near-shore tangential lines (the last LOS leak) break. Tall + dense.
	for i in 56:
		var ang := TAU * i / 56.0 + rng.randf_range(-0.06, 0.06)
		var r := rng.randf_range(166.0, 186.0) if i % 2 == 0 else rng.randf_range(150.0, 162.0)
		glb_prop("crag_a" if i % 2 == 0 else "crag_b",
			seat(Vector3(cos(ang) * r, -0.5, sin(ang) * r)),
			rng.randf_range(5.0, 8.5), rng.randf() * TAU, rock)
	# Palms + trees + bushes across the open ground.
	var foliage := ["palm", "jungle_tree", "fern_bush", "bamboo", "palm"]
	var placed := 0
	var attempts := 0
	while placed < 90 and attempts < 1600:
		attempts += 1
		var ang := rng.randf() * TAU
		var r := rng.randf_range(40.0, 175.0)
		var p := Vector3(cos(ang) * r, 0, sin(ang) * r)
		var ok := true
		for ctr: Vector3 in centers:
			if Vector2(p.x, p.z).distance_to(Vector2(ctr.x, ctr.z)) < 30.0:
				ok = false
				break
		if not ok:
			continue
		placed += 1
		var id: String = foliage[rng.randi_range(0, foliage.size() - 1)]
		if r > 165.0:
			id = ["palm", "fern_bush", "driftwood"][rng.randi_range(0, 2)]
		glb_prop(id, seat(p + Vector3(0, -0.1, 0)), rng.randf_range(0.9, 1.4), rng.randf() * TAU)
	# Loose loot across the rotation ground.
	for i in 50:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(45.0, 170.0)
		add_loot_spawn(seat(Vector3(cos(ang) * r, 0.5, sin(ang) * r)))


## Chain of seated dirt quads from a -> b so a path follows the rolling ground.
func _road(a: Vector3, b: Vector3, dirt: Material) -> void:
	var dir := b - a
	var dist := Vector2(dir.x, dir.z).length()
	var n := int(dist / 5.0)
	var yaw := atan2(dir.x, dir.z)
	for i in range(2, n - 1):
		var t := float(i) / n
		deco_box(Vector3(4.0, 0.1, 5.4), seat(a.lerp(b, t) + Vector3(0, 0.07, 0)), dirt, yaw)


func _bridge(a: Vector3, b: Vector3) -> void:
	var mid := ((a + b) * 0.5).lerp(Vector3.ZERO, 0.15)
	var dir := b - a
	var yaw := atan2(dir.x, dir.z)
	var length := 18.0
	var deck_y := seat(mid).y + 1.4
	var plank := pbr_mat("tropic_wood", 0.4, Color(0.66, 0.52, 0.36), 0.85)
	solid_box(Vector3(3.4, 0.3, length), Vector3(mid.x, deck_y, mid.z), plank, yaw)
	for side in [-1.0, 1.0]:
		railing(length, Vector3(mid.x, deck_y + 0.15, mid.z) + Vector3(side * 1.7, 0, 0)
			.rotated(Vector3.UP, yaw), yaw, plank, Color.TRANSPARENT, 0.9)
		for e in [-1.0, 1.0]:
			glb_prop("dock_post", Vector3(mid.x, deck_y - 2.6, mid.z)
				+ Vector3(side * 1.7, 0, e * length * 0.5).rotated(Vector3.UP, yaw), 1.4)


func _spawns() -> void:
	for d in _districts:
		var c: Vector3 = d[0]
		if c == Vector3.ZERO:
			continue
		# Spawn just outside each outer district, facing the hub.
		var toward := -Vector3(c.x, 0, c.z).normalized()
		add_spawn(seat(c - toward * (d[1] as float + 8.0) + Vector3(0, 0.2, 0)), c)
