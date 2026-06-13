class_name TropicAtoll
extends BrMapKit
## Mini Royale map (spec 2026-06-13-tropic-maps-design.md §A), built from the
## mini-arena concept art and tuned HARD for cover + broken sightlines: with
## walk-only movement, an open field is just an aim duel, so the island is shaped
## so you can almost never see across it.
##
## Layout: a raised central temple massif blocks the middle; six rock-and-jungle
## ridges wall the island into six connected combat "wedges" (each with a POI and
## dense cover), joined by an inner ring path around the massif and a mid-ridge
## flank gate; the shore is a jungle belt. No straight line crosses the map.

const SEED := 0x70A7

## Six wedge POIs, evenly spaced, sitting between the ridges. [angle°, kind, tint].
var _pois := [
	[30.0, "longhouse", Color(0.30, 0.55, 0.95)],
	[90.0, "village", Color(0.86, 0.30, 0.24)],
	[150.0, "camp", Color(0.34, 0.68, 0.34)],
	[210.0, "stilt", Color(0.72, 0.60, 0.36)],
	[270.0, "tower", Color(0.80, 0.80, 0.86)],
	[330.0, "market", Color(0.86, 0.78, 0.5)],
]

const POI_R := 56.0
const MASSIF_R := 22.0

var _grass: Material
var _wall: Material
var _stone: Material
var _rock: Material
var _hedge: Material
var _dirt: Material


func _ready() -> void:
	name = "TropicAtoll"
	map_size = 200.0
	_grass = pbr_mat("grass_tropic", 0.12, Color(0.74, 0.82, 0.58))
	_wall = pbr_mat("tropic_wood", 0.4, Color(0.74, 0.58, 0.4), 0.85)
	_stone = pbr_mat("temple_stone", 0.18, Color(0.74, 0.72, 0.66))
	_rock = pbr_mat("rock035", 0.2, Color(0.56, 0.58, 0.52), 0.95)
	_hedge = pbr_mat("grass_tropic", 0.3, Color(0.22, 0.4, 0.16), 0.95)
	_dirt = pbr_mat("dirt_path", 0.16, Color(0.7, 0.6, 0.46))
	_environment()
	var pads: Array = [[Vector3.ZERO, MASSIF_R + 4.0]]
	for poi in _pois:
		pads.append([_dir(poi[0]) * POI_R, 15.0])
	build_relief_ground(_grass, 3.0, SEED, pads)
	build_relief_water(-5.5, -9.5, true)
	_shore_belt()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_massif(Vector3.ZERO)
	for poi in _pois:
		_build_poi(poi, rng)
	for poi in _pois:
		_ridge((poi[0] as float) + 30.0, rng)   # ridge sits between two POIs
	_ring_and_paths()
	_cover(rng)
	_foliage(rng)
	_spawns()
	# Tight cull: on a 200m island you never see past ~95m at eye level (foliage +
	# fog hide the cutoff), so far cover/foliage stops drawing — the big perf win
	# that keeps the dense map running smooth. Big structures (huts, massif) stay.
	apply_distance_culling(78.0, 10.0)
	bake_navmesh()


func _environment() -> void:
	tropic_atmosphere(Environment.new(), 0.0009)
	add_ambience("amb_wind", -16.0)


## Unit XZ direction for a compass angle (0°=+Z, 90°=+X), matching the yaw
## convention atan2(x, z) used by solid_box/deco_box.
func _dir(deg: float) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(sin(a), 0.0, cos(a))


# --- central temple massif (blocks all cross-map sightlines) ------------------

func _massif(c: Vector3) -> void:
	var trim := mat(Color(0.4, 0.38, 0.34), 0.7)
	# Three solid stone terraces -> a hill you must go around or over. Each tier's
	# top is walkable; ramps/stairs climb three faces so the high ground is fair.
	var tiers := [[44.0, 3.0], [33.0, 6.0], [24.0, 8.5]]  # [side, top_y]
	var prev := 0.0
	for t in tiers:
		var side: float = t[0]
		var top: float = t[1]
		solid_box(Vector3(side, top - prev + 0.2, side), c + Vector3(0, (top + prev) * 0.5, 0), _stone)
		deco_box(Vector3(side + 0.5, 0.4, side + 0.5), c + Vector3(0, top, 0), trim)
		# Parapet cover around each terrace lip so the climb has fighting positions.
		for i in 8:
			var ang := TAU * i / 8.0
			cover_low(c + Vector3(cos(ang) * (side * 0.5 - 1.0), top, sin(ang) * (side * 0.5 - 1.0)),
				ang, _stone)
		prev = top
	# Grand staircases up three faces: start OUTSIDE the base tier (r~29) and climb
	# INWARD + up to the summit (18 x 0.48 = 8.64m, run 0.95 -> ~17m, landing at the
	# r12 summit edge). yaw = atan2(d.x, d.z) so -Z of the stair points at the
	# center (earlier they were buried in the tier and climbed outward into the
	# field — the "stairs to nowhere").
	for deg in [30.0, 150.0, 270.0]:
		var d := _dir(deg)
		stairway(c + d * 29.0, atan2(d.x, d.z), 18, 0.48, 0.95, 3.2, _stone, trim)
	# Temple on the summit: columns, terracotta roof, glowing totem core.
	var top_y := 8.7
	for i in 8:
		var ang := TAU * i / 8.0
		column_prop(c + Vector3(cos(ang) * 6.4, top_y, sin(ang) * 6.4), 4.4, _stone, trim, 0.8)
	# Solid roof + totem (was deco -> you could phase/shoot through the temple top).
	glb_prop("temple_roof", c + Vector3(0, top_y + 4.4, 0), 7.0, 0.0, null, true)
	solid_box(Vector3(1.8, 1.4, 1.8), c + Vector3(0, top_y + 0.7, 0), _stone)
	glb_prop("totem_crystal", c + Vector3(0, top_y + 1.4, 0), 1.7, 0.0, null, true)
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 0.75, 1.0)
	l.light_energy = 2.4
	l.omni_range = 20.0
	add_child(l)
	l.position = c + Vector3(0, top_y + 2.6, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED ^ 0x1111
	loot_cluster(c + Vector3(0, top_y, 0), 5, 5.0, rng)
	loot_cluster(c + Vector3(0, 6.0, 0), 4, 14.0, rng)  # mid-terrace loot


# --- radial sightline ridges --------------------------------------------------

## A rock-and-jungle ridge along a radial, ~4m tall (blocks standing LOS) and
## solid (blocks movement), with a mid gate so adjacent wedges have a flank route.
## Inner end stops short of the massif so the ring path stays open.
func _ridge(deg: float, rng: RandomNumberGenerator) -> void:
	var d := _dir(deg)
	var perp := d.cross(Vector3.UP)
	var base_yaw := atan2(d.x, d.z)
	var r := 30.0
	while r < 86.0:
		# Ridges run solid from the inner ring (r30) to the shore (r86) — no mid
		# gate. Wedges connect via the inner ring path (r27, inside the ridges),
		# so rotation still works while NO straight tangential line crosses the map
		# (the open mid-gate was the cross-map sniping lane the LOS audit caught).
		# Snake the ridge sideways so it reads as a natural rock/jungle spine, not
		# a straight wall, and tilt each segment slightly to follow the curve.
		var snake := sin(r * 0.22) * 3.0 + rng.randf_range(-1.0, 1.0)
		var p := seat(d * r + perp * snake)
		var rocky := rng.randf() < 0.5
		var h := rng.randf_range(3.4, 4.4)
		var yaw := base_yaw + rng.randf_range(-0.25, 0.25)
		# Solid collidable core (LOS + movement block), fully wrapped in organic
		# props so the box itself is never the silhouette.
		solid_box(Vector3(3.0, h, 6.4), p + Vector3(0, h * 0.5, 0),
			_rock if rocky else _hedge, yaw)
		if rocky:
			# Wrap the long collision box at both ends + base so its boxy
			# silhouette is fully masked by rock (reads as a cliff spine).
			var along := Vector3(0, 0, 2.6).rotated(Vector3.UP, yaw)
			glb_prop("crag_a", p + along + Vector3(0, -0.3, 0),
				rng.randf_range(3.8, 5.0), rng.randf() * TAU, _rock)
			glb_prop("crag_b", p - along + Vector3(0, -0.3, 0),
				rng.randf_range(3.6, 4.8), rng.randf() * TAU, _rock)
			glb_prop("boulder_a", p + Vector3(0, -0.2, 0),
				rng.randf_range(2.6, 3.4), rng.randf() * TAU, _rock)
		else:
			# Jungle hedge: trees + bushes hiding the green collision box.
			glb_prop("jungle_tree", p + Vector3(0, 0, 1.8).rotated(Vector3.UP, yaw),
				rng.randf_range(1.2, 1.6), rng.randf() * TAU)
			glb_prop("jungle_tree", p - Vector3(0, 0, 1.8).rotated(Vector3.UP, yaw),
				rng.randf_range(1.2, 1.6), rng.randf() * TAU)
			glb_prop("fern_bush", p, rng.randf_range(1.0, 1.4), rng.randf() * TAU)
		r += 7.0


# --- POIs (one per wedge) -----------------------------------------------------

func _build_poi(poi: Array, rng: RandomNumberGenerator) -> void:
	var c := seat(_dir(poi[0]) * POI_R)
	var kind: String = poi[1]
	var tint: Color = poi[2]
	var yaw := atan2(-c.x, -c.z)   # face the island center
	match kind:
		"village":
			_village(c, yaw, rng)
		"camp":
			_camp(c, yaw, rng)
		"stilt":
			_stilt(c, yaw, rng)
		"tower":
			_watchtower(c, tint)
		"market":
			_market(c, yaw, rng)
		_:
			tropic_hut(c, Vector3(9.0, 3.2, 8.0), yaw, _wall, tint, true)
			_courtyard_cover(c, yaw)
	loot_cluster(c, 5, 11.0, rng)


## Low stone perimeter + crates ringing a hut, turning each POI into a defensible
## courtyard rather than a lone box in a field.
func _courtyard_cover(c: Vector3, yaw: float) -> void:
	# Low stone garden walls (read as a wall, not a floating slab) on two sides +
	# crate/barrel/foliage clutter so the courtyard is full of believable cover.
	for arm in [[Vector3(7, 0, 5), 0.0], [Vector3(-7, 0, -5), PI]]:
		l_wall(c + (arm[0] as Vector3).rotated(Vector3.UP, yaw), yaw + (arm[1] as float),
			_stone, 4.0, 3.0, 1.4)
	cover_mid(c + Vector3(0, 0, 9).rotated(Vector3.UP, yaw), yaw, _stone)
	crate_prop(c + Vector3(4, 0, 8).rotated(Vector3.UP, yaw), 1.3, yaw, Color(0.8, 0.72, 0.5))
	crate_prop(c + Vector3(-5, 0, 7).rotated(Vector3.UP, yaw), 1.2, yaw + 0.4, Color(0.78, 0.7, 0.48))
	barrel_prop(c + Vector3(6, 0, -3).rotated(Vector3.UP, yaw), Color(0.5, 0.4, 0.25))
	glb_prop("fern_bush", c + Vector3(-6, 0, 4).rotated(Vector3.UP, yaw), 1.2, yaw)
	glb_prop("jungle_tree", c + Vector3(8, 0, -6).rotated(Vector3.UP, yaw), 1.3, yaw)


## A tight cluster of three colored-roof huts around a dirt alley — CQB POI.
func _village(c: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	deco_box(Vector3(30, 0.06, 26), c + Vector3(0, 0.03, 0), _dirt, yaw)
	var tints := [Color(0.86, 0.3, 0.24), Color(0.9, 0.74, 0.3), Color(0.5, 0.35, 0.8)]
	var spots := [Vector3(-8, 0, -3), Vector3(9, 0, -4), Vector3(0, 0, 8)]
	for i in 3:
		tropic_hut(c + (spots[i] as Vector3).rotated(Vector3.UP, yaw),
			Vector3(8.0, 3.0, 7.0), yaw + (PI if i == 2 else 0.0) + rng.randf_range(-0.2, 0.2),
			_wall, tints[i], true)
	# Alley cover + market clutter between the huts.
	cover_mid(c + Vector3(0, 0, 1).rotated(Vector3.UP, yaw), yaw, _wall)
	l_wall(c + Vector3(-2, 0, -9).rotated(Vector3.UP, yaw), yaw, _wall)
	for i in 3:
		crate_prop(c + Vector3(rng.randf_range(-9, 9), 0, rng.randf_range(-7, 7))
			.rotated(Vector3.UP, yaw), 1.3, rng.randf() * TAU, Color(0.8, 0.72, 0.5))
	barrel_prop(c + Vector3(3, 0, 2).rotated(Vector3.UP, yaw), Color(0.5, 0.4, 0.25))


## A canopy camp: market tents (sightline breakers) + crate cover + foliage.
func _camp(c: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	deco_box(Vector3(26, 0.06, 24), c + Vector3(0, 0.03, 0), _grass, yaw)
	var cols := [Color(0.9, 0.3, 0.5), Color(0.3, 0.7, 0.9), Color(0.34, 0.68, 0.34)]
	var spots := [Vector3(-7, 0, -4), Vector3(7, 0, -2), Vector3(0, 0, 7)]
	for i in 3:
		_tent(c + (spots[i] as Vector3).rotated(Vector3.UP, yaw), yaw + i * 0.5, cols[i])
	# Stacked-crate market stall instead of a bare slab.
	_crate_stack(c + Vector3(-9, 0, 4).rotated(Vector3.UP, yaw), rng)
	cover_low(c + Vector3(8, 0, 5).rotated(Vector3.UP, yaw), yaw, _wall)
	for i in 5:
		glb_prop("fern_bush", c + Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-9, 9)),
			rng.randf_range(0.9, 1.4), rng.randf() * TAU)
	glb_prop("jungle_tree", c + Vector3(-6, 0, -8).rotated(Vector3.UP, yaw), 1.3, 0.0)
	glb_prop("jungle_tree", c + Vector3(7, 0, -7).rotated(Vector3.UP, yaw), 1.2, 1.0)


## Market tent: poles + tilted colored canopy (LOS breaker). Low crate cover.
func _tent(c: Vector3, yaw: float, color: Color) -> void:
	var pole := mat(Color(0.4, 0.32, 0.22), 0.8)
	var canvas := pbr_mat("thatch_roof", 0.5, color, 0.7)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			deco_box(Vector3(0.16, 2.6, 0.16),
				c + Vector3(cx * 2.2, 1.3, cz * 2.2).rotated(Vector3.UP, yaw), pole, yaw)
	collider_box(Vector3(4.6, 1.05, 4.6), c + Vector3(0, 0.52, 0), yaw)  # crouch cover under it
	var top := deco_box(Vector3(5.6, 0.12, 5.6), c + Vector3(0, 2.85, 0), canvas, yaw)
	top.rotation.x = 0.16
	crate_prop(c, 1.2, yaw, Color(0.8, 0.72, 0.5))


## Two stilt huts over a shallow pond with a connecting deck — risky water-side loot.
func _stilt(c: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var plank := pbr_mat("tropic_wood", 0.4, Color(0.62, 0.5, 0.36), 0.85)
	for spot in [Vector3(-6, 0.6, 0), Vector3(6, 0.6, 2)]:
		var p := c + (spot as Vector3).rotated(Vector3.UP, yaw)
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				glb_prop("dock_post", p + Vector3(cx * 3.0, -1.0, cz * 2.6).rotated(Vector3.UP, yaw), 1.2)
		solid_box(Vector3(7.0, 0.3, 6.0), p + Vector3(0, 0.0, 0), plank, yaw)
		tropic_hut(p + Vector3(0, 0.15, 0), Vector3(6.4, 2.8, 5.4), yaw + PI, _wall,
			Color(0.72, 0.6, 0.36), true)
	# Connecting deck + railings.
	solid_box(Vector3(4.0, 0.3, 3.0), c + Vector3(0, 0.6, 1).rotated(Vector3.UP, yaw), plank, yaw)
	railing(7.0, c + Vector3(0, 0.75, -2.5).rotated(Vector3.UP, yaw), yaw, plank, Color.TRANSPARENT, 0.9)
	crate_prop(c + Vector3(0, 0.6, 4).rotated(Vector3.UP, yaw), 1.2, yaw, Color(0.78, 0.7, 0.48))


func _market(c: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	deco_box(Vector3(24, 0.06, 22), c + Vector3(0, 0.03, 0), pbr_mat("sand_beach", 0.16,
		Color(0.92, 0.86, 0.66)), yaw)
	_palapa(c)
	var cols := [Color(0.9, 0.3, 0.5), Color(0.95, 0.75, 0.2)]
	for i in 2:
		_tent(c + Vector3((i * 2 - 1) * 8.0, 0, -6).rotated(Vector3.UP, yaw), yaw, cols[i])
	for i in 5:
		crate_prop(c + Vector3(rng.randf_range(-9, 9), 0, rng.randf_range(-8, 8))
			.rotated(Vector3.UP, yaw), rng.randf_range(1.1, 1.4), rng.randf() * TAU,
			Color(0.8, 0.72, 0.5))
	cover_mid(c + Vector3(-7, 0, 6).rotated(Vector3.UP, yaw), yaw, _wall)
	glb_prop("palm", c + Vector3(9, 0, 7), 1.1, 0.0)


## NE watchtower: stilted thatch platform + a jump pad at its foot. High ground.
func _watchtower(c: Vector3, _tint: Color) -> void:
	var post := mat(Color(0.4, 0.3, 0.2), 0.85)
	var deck_h := 6.0
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			solid_box(Vector3(0.4, deck_h, 0.4), c + Vector3(cx * 2.4, deck_h * 0.5, cz * 2.4), post)
	solid_box(Vector3(6.2, 0.4, 6.2), c + Vector3(0, deck_h, 0), _wall)
	railing(5.6, c + Vector3(0, deck_h + 0.2, -2.8), 0.0, post, Color(0.3, 0.8, 1.0))
	railing(5.6, c + Vector3(0, deck_h + 0.2, 2.8), 0.0, post, Color(0.3, 0.8, 1.0))
	gable_roof(c + Vector3(0, deck_h + 2.4, 0), 6.4, 6.4, 0.0,
		pbr_mat("thatch_roof", 0.4, Color(0.85, 0.72, 0.45)), post, _wall, 0.5)
	# Stairs land on the deck's near (+Z) edge (z=3.1): 12 x 0.5 = 6m up, run 0.85
	# -> base at z = 3.1 + 10.2 ~= 13.3, centered, climbing -Z onto the deck.
	stairway(c + Vector3(0, 0, 13.3), 0.0, 12, 0.5, 0.85, 1.6, _wall, post)
	add_jump_pad(c + Vector3(-5.0, 0, 0), 13.0, Color(0.3, 0.85, 1.0))
	# Ground-level cover at the base so the tower isn't an exposed pillar: a
	# little wood shack + rock outcrop + crate stack (not bare slabs).
	tropic_hut(c + Vector3(7, 0, -5), Vector3(5.0, 2.6, 4.4), 0.6, _wall,
		Color(0.7, 0.6, 0.36), false)
	var trng := RandomNumberGenerator.new()
	trng.seed = SEED ^ int(c.x)
	_rock_cover(c + Vector3(-6, 0, 5), trng)
	_crate_stack(c + Vector3(3, 0, 6), trng)
	add_loot_spawn(c + Vector3(0, deck_h + 0.6, 0))


func _palapa(c: Vector3) -> void:
	var post := mat(Color(0.42, 0.32, 0.2), 0.85)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			solid_box(Vector3(0.34, 3.2, 0.34), c + Vector3(cx * 3.0, 1.6, cz * 3.0), post)
	gable_roof(c + Vector3(0, 3.2, 0), 7.6, 7.6, 0.4,
		pbr_mat("thatch_roof", 0.4, Color(0.86, 0.74, 0.46)), post, _wall, 0.45)


# --- ring path, cover, foliage, spawns ----------------------------------------

## A dirt ring path circling the massif (primary rotation) + short spokes to the
## inner end of each wedge.
func _ring_and_paths() -> void:
	var steps := 32
	for i in steps:
		var a := TAU * i / steps
		var p := seat(Vector3(cos(a) * 27.0, 0.07, sin(a) * 27.0))
		deco_box(Vector3(5.0, 0.1, 4.4), p, _dirt, a + PI * 0.5)
	for poi in _pois:
		var d := _dir(poi[0])
		var yaw := atan2(d.x, d.z)
		for r in [34.0, 40.0, 46.0]:
			deco_box(Vector3(4.0, 0.1, 5.0), seat(d * r + Vector3(0, 0.07, 0)), _dirt, yaw)


## Dense, terrain-aware cover filling every wedge so no open lane survives. This
## is the core fix for "you can see across the map".
func _cover(rng: RandomNumberGenerator) -> void:
	var keep: Array = [Vector3.ZERO]
	for poi in _pois:
		keep.append(_dir(poi[0]) * POI_R)
	# Scatter of rocks + cover blocks across the open grass (the cull range keeps
	# this affordable; near-player density is what matters).
	scatter_terrain_cover(_grass, _rock, SEED ^ 0x2222, 22, 26.0, 84.0, keep, 12.0)
	# Extra hand-broken sightlines: natural rock outcrops + crate stacks staggered
	# in each wedge between the ridges (no bare gray slabs — every full-cover piece
	# is dressed to read as a real object).
	for poi in _pois:
		var d := _dir((poi[0] as float))
		for off in [[38.0, 8.0], [50.0, -10.0], [68.0, 9.0], [74.0, -7.0]]:
			var r: float = off[0]
			var lateral: float = off[1]
			var p := seat(d * r + d.cross(Vector3.UP) * lateral)
			var roll := rng.randf()
			if roll < 0.55:
				_rock_cover(p, rng)
			elif roll < 0.8:
				_crate_stack(p, rng)
			else:
				glb_prop("jungle_tree", p, rng.randf_range(1.1, 1.5), rng.randf() * TAU)
				glb_prop("fern_bush", p + Vector3(1.4, 0, 0.6), rng.randf_range(0.9, 1.3),
					rng.randf() * TAU)
				cover_low(p + Vector3(-1.2, 0, 0.4), rng.randf() * TAU, _rock)


## A natural rock outcrop that fully hides a standing player. The collision box
## is INVISIBLE and kept smaller than the boulders piled around it, so the
## silhouette is all rounded rock — never a bare slab.
func _rock_cover(p: Vector3, rng: RandomNumberGenerator) -> void:
	var h := rng.randf_range(2.0, 2.6)
	collider_box(Vector3(1.6, h, 1.6), p + Vector3(0, h * 0.5, 0), rng.randf() * TAU)
	# A tall crag centerpiece + a ring of boulders overlapping it and each other.
	glb_prop("crag_a" if rng.randf() < 0.5 else "crag_b", p + Vector3(0, -0.3, 0),
		h + rng.randf_range(0.3, 0.9), rng.randf() * TAU, _rock)
	var n := rng.randi_range(3, 4)
	for i in n:
		var ang := TAU * i / n + rng.randf_range(-0.4, 0.4)
		var rad := rng.randf_range(0.7, 1.1)
		glb_prop("boulder_a" if i % 2 == 0 else "boulder_b",
			p + Vector3(cos(ang) * rad, -0.2, sin(ang) * rad),
			rng.randf_range(2.4, 3.4), rng.randf() * TAU, _rock)


## A stack of crates: a couple side by side with one on top — chest/standing cover.
func _crate_stack(p: Vector3, rng: RandomNumberGenerator) -> void:
	var yaw := rng.randf() * TAU
	var tint := Color(0.8, 0.72, 0.5)
	crate_prop(p + Vector3(-0.7, 0, 0).rotated(Vector3.UP, yaw), 1.4, yaw, tint)
	crate_prop(p + Vector3(0.8, 0, 0.2).rotated(Vector3.UP, yaw), 1.3, yaw + 0.15, tint)
	crate_prop(p + Vector3(-0.1, 1.4, 0.1).rotated(Vector3.UP, yaw), 1.2, yaw + 0.3, tint)


## Palms, jungle trees, ferns, bamboo, driftwood — a dense perimeter belt (no
## beach sniping lane) plus inland clumps that further break sightlines.
func _foliage(rng: RandomNumberGenerator) -> void:
	var keep: Array = [Vector3.ZERO]
	for poi in _pois:
		keep.append(_dir(poi[0]) * POI_R)
	var placed := 0
	var attempts := 0
	while placed < 60 and attempts < 1500:
		attempts += 1
		var ang := rng.randf() * TAU
		# Bias toward the shore belt (75-94) and mid-ground clumps.
		var r := rng.randf_range(28.0, 94.0)
		var p := Vector3(cos(ang) * r, 0, sin(ang) * r)
		var ok := true
		for ctr: Vector3 in keep:
			if Vector2(p.x, p.z).distance_to(Vector2(ctr.x, ctr.z)) < 9.0:
				ok = false
				break
		if not ok:
			continue
		placed += 1
		var id: String
		if r > 80.0:
			id = ["palm", "jungle_tree", "fern_bush", "palm"][rng.randi_range(0, 3)]
		else:
			id = ["palm", "jungle_tree", "fern_bush", "bamboo"][rng.randi_range(0, 3)]
		glb_prop(id, seat(p + Vector3(0, -0.1, 0)), rng.randf_range(0.9, 1.5), rng.randf() * TAU)


## Sand shore band so the island edge reads as beach (under the jungle belt).
func _shore_belt() -> void:
	var sand := pbr_mat("sand_beach", 0.16, Color(0.95, 0.9, 0.74))
	for i in 44:
		var ang := TAU * i / 44.0
		var p := seat(Vector3(cos(ang) * 90.0, 0.06, sin(ang) * 90.0))
		var q := deco_box(Vector3(22.0, 0.12, 22.0), p, sand, ang)
		q.rotation.x = -0.04


## Eight drop/spawn points, one per wedge edge, behind cover and facing the
## center massif (you wade into the map, you don't snipe spawn-to-spawn).
func _spawns() -> void:
	# Wedge-center angles (the POIs sit at 30,90,... ; ridges at 0,60,...), so
	# spawns never land on a ridge and players wade in from behind cover.
	for deg in [30.0, 90.0, 150.0, 210.0, 270.0, 330.0, 110.0, 290.0]:
		add_spawn(seat(_dir(deg) * 70.0 + Vector3(0, 0.2, 0)), Vector3.ZERO)
