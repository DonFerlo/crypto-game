class_name NeonCity
extends MapBase
## "NEON CITY — Close quarters. Fast fights."
## Fantasy: rainy arcade backstreet boxed in by shopfronts. Hero landmark: the
## DUELVERSE mega-sign over the north catwalk. Secondary callouts: "containers",
## "alley", "kiosk", "noodle shop".

const PURPLE := Color(0.65, 0.3, 1.0)
const MAGENTA := Color(1.0, 0.2, 0.75)
const CYAN := Color(0.15, 0.85, 1.0)
const SOLANA_GREEN := Color(0.08, 0.94, 0.65)

func _ready() -> void:
	_environment()
	_ground()
	_facades()
	_skyline()
	_arena_cover()
	_cover_pass()
	_rooftop_walkway()
	_back_alley()
	_street_props()
	_signage()
	_streetlights()
	add_rain()
	# Pickups: health rewards holding the rooftop, overdrive sits exposed on
	# the center platform, shield in the alley, ammo in the open quadrant
	add_pickup(Pickup.Type.HEALTH, Vector3(0, 4.25, -24.5))
	add_pickup(Pickup.Type.SHIELD, Vector3(0, 0, 22))
	add_pickup(Pickup.Type.AMMO, Vector3(14, 0, -14))
	add_pickup(Pickup.Type.OVERDRIVE, Vector3(2.8, 1.2, 0))
	_spawns_and_waypoints()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.01, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.26, 0.55)
	env.ambient_light_energy = 2.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.18, 0.08, 0.35)
	env.fog_density = 0.007
	setup_environment(env, Color(0.65, 0.55, 1.0), 0.8)
	add_ambience("amb_hum", -15.0)  # city electrical hum

func _ground() -> void:
	# Wet asphalt: mirror-low roughness so SSR reflects every neon sign
	var asphalt := pbr_mat("asphalt010", 0.22, Color(0.62, 0.64, 0.84), 0.25, 0.15)
	solid_box(Vector3(56, 1, 56), Vector3(0, -0.5, 0), asphalt)
	# Sidewalk curb band hugging each facade (paving, slightly raised)
	var paving := pbr_mat("pavingstones070", 0.3, Color(0.42, 0.44, 0.6), 0.6)
	for side in 4:
		var yaw := side * PI / 2
		deco_box(Vector3(54, 0.14, 3.4),
			Vector3(0, 0.07, -25.6).rotated(Vector3.UP, yaw), paving, yaw)
		deco_box(Vector3(54, 0.18, 0.25),
			Vector3(0, 0.09, -23.85).rotated(Vector3.UP, yaw),
			mat(Color(0.3, 0.31, 0.42), 0.7), yaw)
	# Glowing street grid lines
	for i in range(-2, 3):
		deco_box(Vector3(52, 0.02, 0.1), Vector3(0, 0.012, i * 11.0), glow(PURPLE, 1.6))
		deco_box(Vector3(0.1, 0.02, 52), Vector3(i * 11.0, 0.012, 0), glow(CYAN, 1.2))
	# Manhole covers + drain grates along the center street
	for p in [Vector3(-8, 0.011, 2.5), Vector3(8, 0.011, -2.5), Vector3(2.5, 0.011, 8)]:
		var lid := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.55
		disc.bottom_radius = 0.55
		disc.height = 0.025
		lid.mesh = disc
		lid.material_override = mat(Color(0.16, 0.17, 0.2), 0.5, 0.7)
		add_child(lid)
		lid.position = p

func _facades() -> void:
	# Street-level shopfronts on all four edges: layered facade walls with
	# lit windows, awnings, vents, and AC units — the arena reads as a street.
	var brick := pbr_mat("concrete034", 0.3, Color(0.32, 0.32, 0.5), 0.95)
	var dark_trim := mat(Color(0.05, 0.05, 0.1), 0.6, 0.3)
	for side in 4:
		var yaw := side * PI / 2
		var offset := Vector3(0, 0, -28).rotated(Vector3.UP, yaw)
		perimeter_wall(57.0, 8.0, offset, yaw, brick, dark_trim,
			[MAGENTA, CYAN, PURPLE, SOLANA_GREEN][side], 7.0)
		# Shopfront window strips at eye level, between the pilasters
		for i in range(-3, 4):
			if i == 0 and side == 0:
				continue  # the north center bay stays clear for the catwalk
			var along := i * 7.0
			var c := [MAGENTA, CYAN, PURPLE, Color(1.0, 0.75, 0.3)][absi(i + side) % 4] as Color
			deco_box(Vector3(4.6, 1.7, 0.2),
				offset + Vector3(along, 1.7, 0.62).rotated(Vector3.UP, yaw),
				window_mat(c, Vector2(9, 3), 0.4, float(i * 13 + side)), yaw)
			# Awning over every other shopfront
			if absi(i) % 2 == 1:
				var awn := deco_box(Vector3(4.8, 0.1, 1.3),
					offset + Vector3(along, 2.85, 1.2).rotated(Vector3.UP, yaw),
					pbr_mat("fabric030", 0.8, c.lightened(0.1), 0.95), yaw)
				awn.rotation.x = 0.18
			# Upper-floor windows + AC boxes
			deco_box(Vector3(3.6, 2.6, 0.2),
				offset + Vector3(along, 5.4, 0.62).rotated(Vector3.UP, yaw),
				window_mat(c, Vector2(6, 5), 0.3, float(i * 7 + side * 3)), yaw)
			if absi(i) % 2 == 0:
				deco_box(Vector3(0.8, 0.7, 0.5),
					offset + Vector3(along + 1.6, 4.0, 0.85).rotated(Vector3.UP, yaw),
					mat(Color(0.55, 0.58, 0.62), 0.5, 0.6), yaw)
				vent_prop(offset + Vector3(along - 1.8, 3.9, 0.7).rotated(Vector3.UP, yaw), yaw)

func _skyline() -> void:
	# Towers outside the playable area, faces covered in lit window grids
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for i in 30:
		var ang := TAU * i / 30.0 + rng.randf_range(-0.08, 0.08)
		var dist := rng.randf_range(36.0, 72.0)
		var pos := Vector3(cos(ang) * dist, 0, sin(ang) * dist)
		var h := rng.randf_range(16.0, 48.0)
		var w := rng.randf_range(5.0, 12.0)
		var c := [PURPLE, MAGENTA, CYAN, Color(1.0, 0.75, 0.3)][rng.randi_range(0, 3)] as Color
		var wm := window_mat(c, Vector2(roundf(w * 0.8), roundf(h * 0.7)),
			rng.randf_range(0.3, 0.55), float(i) * 3.7)
		deco_box(Vector3(w, h, w), pos + Vector3(0, h / 2, 0), wm)
		# Rooftop neon crown + antenna on the tallest towers
		if h > 34.0:
			deco_box(Vector3(w + 0.3, 0.25, w + 0.3),
				pos + Vector3(0, h + 0.1, 0), glow(c, 2.5))
			antenna_prop(pos + Vector3(0, h + 0.2, 0), 4.0)
		# A few holographic billboards floating on tower faces
		if i % 6 == 0:
			var board := neon_sign(["SOL", "◎", "DUEL", "EARN"][rng.randi_range(0, 3)],
				pos + Vector3(0, h * 0.7, 0)
				- Vector3(cos(ang), 0, sin(ang)) * (w * 0.5 + 0.4),
				c, 300, atan2(-cos(ang), -sin(ang)))
			flicker(board)

func _arena_cover() -> void:
	# Central raised block with neon trim (the mid-fight platform)
	var plate := pbr_mat("metalplates006", 0.4, Color(0.55, 0.6, 0.85), 0.7, 0.6)
	solid_box(Vector3(8, 1.2, 8), Vector3(0, 0.6, 0), plate)
	for i in 4:
		deco_box(Vector3(8.1, 0.08, 0.14),
			Vector3(0, 1.22, -3.98).rotated(Vector3.UP, i * PI / 2),
			glow(SOLANA_GREEN, 2.2), i * PI / 2)
	hazard_stripe(7.6, Vector3(0, 1.23, -3.6), 0.0)
	hazard_stripe(7.6, Vector3(0, 1.23, 3.6), 0.0)
	crate_prop(Vector3(0, 1.2, 0), 2.4, 0.3, Color(0.5, 0.45, 0.75))
	# Shipping containers (long cover lanes), now ribbed with doors and frames
	var spots := [
		[Vector3(-12, 0, -8), 0.0, Color(0.35, 0.4, 0.65)],
		[Vector3(12, 0, 8), 0.0, Color(0.55, 0.3, 0.4)],
		[Vector3(-9, 0, 12), PI / 2, Color(0.3, 0.5, 0.55)],
		[Vector3(9, 0, -12), PI / 2, Color(0.35, 0.4, 0.65)],
		[Vector3(-18, 0, 4), PI / 2, Color(0.5, 0.42, 0.3)],
		[Vector3(18, 0, -4), PI / 2, Color(0.3, 0.5, 0.55)],
	]
	for s in spots:
		container_prop(s[0], s[1], s[2])
		var strip := [MAGENTA, CYAN, PURPLE][randi() % 3] as Color
		for dz in [-1.25, 1.25]:
			deco_box(Vector3(7.05, 0.06, 0.12), (s[0] as Vector3)
				+ Vector3(0, 2.56, dz).rotated(Vector3.UP, s[1] as float),
				glow(strip, 1.8), s[1])
	# Crates scattered for hop-up cover
	var crate_spots := [
		Vector3(-6, 0, 6), Vector3(6, 0, -6), Vector3(-15, 0, -15),
		Vector3(15, 0, 15), Vector3(4, 0, 16), Vector3(-4, 0, -16),
		Vector3(20, 0, 10), Vector3(-20, 0, -10),
	]
	for cs in crate_spots:
		crate_prop(cs, 1.5, randf() * 0.6, Color(0.5, 0.45, 0.75))
	# Side ramps to container tops
	_ramp(Vector3(-12, 0, -4.2), 0.0)
	_ramp(Vector3(12, 0, 4.2), PI)

func _cover_pass() -> void:
	# Density pass: low/mid/full cover mix so no quadrant is an open field
	# and no sightline crosses the whole map except the two street axes.
	var dark := mat(Color(0.07, 0.07, 0.13), 0.6)
	var steel := pbr_mat("metalplates006", 0.4, Color(0.5, 0.55, 0.8), 0.75, 0.5)
	# Parked hover cars: body, glass cabin, light bars, neon underglow
	var glass := mat(Color(0.1, 0.16, 0.25, 0.7), 0.1, 0.3)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for car in [[Vector3(-15, 0, -2), 0.35, CYAN], [Vector3(15, 0, 2), -0.25, MAGENTA],
			[Vector3(2, 0, 13), 1.25, PURPLE]]:
		var pos := car[0] as Vector3
		var yaw := car[1] as float
		solid_box(Vector3(2.8, 1.05, 1.35), pos + Vector3(0, 0.7, 0), steel, yaw)
		deco_box(Vector3(1.6, 0.55, 1.2), pos + Vector3(0, 1.5, 0), glass, yaw)
		deco_box(Vector3(0.1, 0.12, 1.3), pos + Vector3(1.42, 0.8, 0).rotated(Vector3.UP, yaw),
			glow(Color(1.0, 0.95, 0.8), 2.2), yaw)
		deco_box(Vector3(0.1, 0.12, 1.3), pos + Vector3(-1.42, 0.8, 0).rotated(Vector3.UP, yaw),
			glow(Color(1.0, 0.2, 0.15), 2.2), yaw)
		deco_box(Vector3(2.85, 0.06, 1.4), pos + Vector3(0, 0.18, 0), glow(car[2], 1.8), yaw)
	# Jersey barriers: low cover guarding the lane mouths
	var barrier := pbr_mat("concrete034", 0.35, Color(0.5, 0.52, 0.68), 0.95)
	for b in [[Vector3(-5, 0, -11), 0.2], [Vector3(5, 0, 11), 0.2],
			[Vector3(-11, 0, 5), 1.4], [Vector3(11, 0, -5), 1.4],
			[Vector3(-2, 0, -6), 0.9], [Vector3(2, 0, 6), 0.9]]:
		cover_low(b[0], b[1], barrier)
		hazard_stripe(2.3, (b[0] as Vector3) + Vector3(0, 1.07, 0), b[1] as float, 0.55)
	# Street kiosks: full cover anchors in the outer corners
	for k in [[Vector3(-19, 0, -8), 0.3, MAGENTA], [Vector3(19, 0, 8), -0.3, CYAN]]:
		cover_full(k[0], k[1], dark)
		deco_box(Vector3(2.3, 0.5, 0.06),
			(k[0] as Vector3) + Vector3(0, 2.1, 0.48).rotated(Vector3.UP, k[1]),
			glow(k[2], 2.0), k[1])
		deco_box(Vector3(2.4, 0.12, 1.1),
			(k[0] as Vector3) + Vector3(0, 2.66, 0).rotated(Vector3.UP, k[1]),
			mat(Color(0.1, 0.1, 0.16), 0.6), k[1])
	# Ruined building shells: corners you can fully disappear into
	var shell := pbr_mat("concrete034", 0.3, Color(0.4, 0.42, 0.65), 0.95)
	l_wall(Vector3(10, 0, 14), PI + 0.2, shell, 4.5, 3.5)
	l_wall(Vector3(-10, 0, -14), 0.2, shell, 4.5, 3.5)
	# Dense junk scatter: crates and wall chunks through the whole arena
	var crate := pbr_mat("planks021", 0.5, Color(0.5, 0.45, 0.75), 0.9)
	scatter_cover(crate, 2024, 16, 6.0, 21.0, [
		Vector3(-22, 0, -22), Vector3(22, 0, 22), Vector3(-22, 0, 22),
		Vector3(22, 0, -22), Vector3(-19, 0, -21), Vector3(19, 0, -21),
		Vector3(-16.5, 0, 8.2), Vector3(16.5, 0, -8.2), Vector3(-12, 0, -4.2),
		Vector3(12, 0, 4.2), Vector3(14, 0, -14), Vector3(0, 0, 22)])

func _rooftop_walkway() -> void:
	# Elevated service catwalk hugging the north facades: high-ground route
	# with braced supports, guard rails, and work lights under the deck.
	var deck := pbr_mat("metalplates006", 0.4, Color(0.45, 0.5, 0.8), 0.7, 0.6)
	var dark := mat(Color(0.06, 0.06, 0.11), 0.6)
	var frame := mat(Color(0.12, 0.13, 0.2), 0.55, 0.6)
	solid_box(Vector3(44, 0.5, 4.5), Vector3(0, 4.0, -24.5), deck)
	deco_box(Vector3(44.2, 0.16, 4.7), Vector3(0, 3.7, -24.5), frame)
	# Support pillars with cross-bracing between them
	for x in [-20.0, -10.0, 0.0, 10.0, 20.0]:
		solid_box(Vector3(0.5, 4.0, 0.5), Vector3(x, 2.0, -24.5), dark)
		deco_box(Vector3(0.62, 0.3, 0.62), Vector3(x, 0.15, -24.5), frame)
	for x in [-15.0, -5.0, 5.0, 15.0]:
		var brace := deco_box(Vector3(0.12, 0.12, 10.4), Vector3(x, 2.0, -24.5), frame)
		brace.rotation.x = PI / 2
		brace.rotation.y = 0.38
	# Guard railing on the arena-facing edge (solid base blocks falls)
	solid_box(Vector3(44, 0.9, 0.15), Vector3(0, 4.7, -22.4), dark)
	railing(44.0, Vector3(0, 4.25, -22.4), 0.0, frame, CYAN, 1.0)
	railing(44.0, Vector3(0, 4.25, -26.6), 0.0, frame, Color.TRANSPARENT, 1.0)
	# Work lights under the deck washing the street below
	for x in [-14.0, 0.0, 14.0]:
		wall_light(Vector3(x, 3.6, -23.8), 0.0, Color(1.0, 0.8, 0.5), 1.2, 7.0)
	# Stairs up at both ends, with stringers + handrails
	stairway(Vector3(-19.2, 0, -19.0), 0.0, 8, 0.5, 0.95, 2.6, dark, frame)
	stairway(Vector3(19.2, 0, -19.0), 0.0, 8, 0.5, 0.95, 2.6, dark, frame)
	# Cover crates on the catwalk so it isn't a free sniper perch
	crate_prop(Vector3(-6, 4.25, -24.8), 1.3, 0.3, Color(0.5, 0.45, 0.75))
	crate_prop(Vector3(7, 4.25, -24.6), 1.3, -0.2, Color(0.5, 0.45, 0.75))

func _back_alley() -> void:
	# Container row near the south wall carves out a flanking alley lane
	for s in [[Vector3(-10, 0, 18), 0.0, Color(0.3, 0.5, 0.55)],
			[Vector3(0, 0, 18), 0.0, Color(0.5, 0.35, 0.3)],
			[Vector3(10, 0, 18), 0.0, Color(0.3, 0.42, 0.6)]]:
		container_prop(s[0], s[1], s[2])
		deco_box(Vector3(7.05, 0.06, 0.12), (s[0] as Vector3) + Vector3(0, 2.56, -1.25),
			glow([MAGENTA, CYAN][randi() % 2], 1.6), s[1])
	# Alley clutter: barrels and stacked trash bags read as a lived-in lane
	barrel_prop(Vector3(-14.5, 0, 20.5), Color(0.2, 0.35, 0.3))
	barrel_prop(Vector3(-13.6, 0, 21.4), Color(0.45, 0.25, 0.1))
	barrel_prop(Vector3(15.2, 0, 21.0), Color(0.2, 0.25, 0.4))
	# Alley mood: dim warm lights strung along the wall
	for x in [-12.0, 0.0, 12.0]:
		wall_light(Vector3(x, 3.4, 23.0), PI, Color(1.0, 0.6, 0.3), 1.2, 7.0)

func _street_props() -> void:
	# Vending machines: glowing front panels tucked against cover
	var body := mat(Color(0.08, 0.09, 0.16), 0.5, 0.3)
	for v in [[Vector3(-16.5, 0.9, 8.2), PI / 2, CYAN], [Vector3(16.5, 0.9, -8.2), -PI / 2, MAGENTA],
			[Vector3(-3.2, 0.9, -16.2), 0.0, SOLANA_GREEN]]:
		var pos := v[0] as Vector3
		var yaw := v[1] as float
		solid_box(Vector3(1.0, 1.8, 0.8), pos, body, yaw)
		deco_box(Vector3(0.7, 1.4, 0.06), pos + Vector3(0, 0.1, -0.41).rotated(Vector3.UP, yaw),
			glow(v[2], 1.8), yaw)
		# Item rows behind the glass + coin slot panel
		for row in 3:
			deco_box(Vector3(0.6, 0.08, 0.04),
				pos + Vector3(0, 0.55 - row * 0.35, -0.44).rotated(Vector3.UP, yaw),
				mat(Color(0.9, 0.9, 0.95), 0.4), yaw)
		deco_box(Vector3(0.2, 0.5, 0.05),
			pos + Vector3(0.35, -0.2, -0.43).rotated(Vector3.UP, yaw),
			mat(Color(0.18, 0.2, 0.25), 0.4, 0.6), yaw)
	# Fabric awnings over the vending spots
	for a in [[Vector3(-16.5, 2.2, 8.2), PI / 2], [Vector3(16.5, 2.2, -8.2), -PI / 2]]:
		var awn := deco_box(Vector3(1.8, 0.08, 1.4), (a[0] as Vector3) + Vector3(0, 0, -0.3)
			.rotated(Vector3.UP, a[1]), pbr_mat("fabric030", 0.8, Color(0.7, 0.15, 0.35), 0.95), a[1])
		awn.rotation.x = 0.15
	# Floating holo ad boards inside the arena edges
	for h in [[Vector3(-20, 6.5, -10), PI / 2, "ボーナス", CYAN, Vector3(0.16, 0, 0)],
			[Vector3(20, 7.5, 12), -PI / 2, "勝利", MAGENTA, Vector3(-0.16, 0, 0)]]:
		deco_box(Vector3(0.08, 1.8, 3.4), h[0], glow(Color(h[3], 0.25), 1.2))
		flicker(neon_sign(h[2], (h[0] as Vector3) + (h[4] as Vector3), h[3], 180, h[1]))

func _ramp(pos: Vector3, yaw: float) -> void:
	var m := mat(Color(0.07, 0.07, 0.13), 0.6)
	var frame := mat(Color(0.12, 0.13, 0.2), 0.55, 0.6)
	stairway(pos, yaw, 5, 0.5, 0.9, 2.4, m, frame)

func _streetlights() -> void:
	var pole := mat(Color(0.05, 0.05, 0.08), 0.4, 0.7)
	for p in [Vector3(-11, 0, 0), Vector3(11, 0, 0), Vector3(0, 0, -11), Vector3(0, 0, 11),
			Vector3(-22, 0, 11), Vector3(22, 0, -11)]:
		solid_box(Vector3(0.22, 4.6, 0.22), p + Vector3(0, 2.3, 0), pole)
		deco_box(Vector3(0.34, 0.2, 0.34), p + Vector3(0, 0.1, 0), pole)
		# Curved arm + lamp head hanging over the street
		deco_box(Vector3(1.1, 0.12, 0.16), p + Vector3(0.5, 4.55, 0), pole)
		deco_box(Vector3(0.55, 0.14, 0.3), p + Vector3(1.0, 4.45, 0),
			mat(Color(0.12, 0.12, 0.16), 0.4, 0.6))
		deco_box(Vector3(0.45, 0.06, 0.24), p + Vector3(1.0, 4.36, 0),
			glow(Color(0.85, 0.9, 1.0), 2.4))
		var l := OmniLight3D.new()
		l.light_color = Color(0.8, 0.85, 1.0)
		l.light_energy = 2.2
		l.omni_range = 11.0
		add_child(l)
		l.position = p + Vector3(1.0, 4.2, 0)

func _signage() -> void:
	# Hero landmark: the DUELVERSE mega-sign on a braced billboard frame
	var frame := mat(Color(0.1, 0.11, 0.18), 0.55, 0.6)
	deco_box(Vector3(15, 4.4, 0.3), Vector3(0, 13.6, -27.6), mat(Color(0.04, 0.04, 0.09), 0.7))
	deco_box(Vector3(15.4, 0.25, 0.5), Vector3(0, 15.9, -27.6), frame)
	deco_box(Vector3(15.4, 0.25, 0.5), Vector3(0, 11.4, -27.6), frame)
	for x in [-6.5, 0.0, 6.5]:
		deco_box(Vector3(0.25, 3.6, 0.7), Vector3(x, 9.6, -27.7), frame)
	var dv := neon_sign("DUELVERSE", Vector3(0, 13.7, -27.3), MAGENTA, 320)
	flicker(dv)
	neon_sign("SOL", Vector3(0, 5.5, 1.45), SOLANA_GREEN, 260)
	neon_sign("SOL", Vector3(0, 5.5, -1.45), SOLANA_GREEN, 260, PI)
	flicker(neon_sign("ネオン", Vector3(-27.4, 10, 6), CYAN, 240, PI / 2))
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
		# Rooftop walkway route
		Vector3(-19, 4.45, -22), Vector3(-10, 4.45, -24.5), Vector3(0, 4.45, -24.5),
		Vector3(10, 4.45, -24.5), Vector3(19, 4.45, -22),
		# Back alley lane
		Vector3(-14, 0.2, 22), Vector3(0, 0.2, 22), Vector3(14, 0.2, 22),
	]
