class_name IcyOutpost
extends MapBase
## "ICY OUTPOST — Long lanes. Precision wins."
## Fantasy: polar research station built around a frozen SOL monolith dig
## site. Hero landmark: the glowing monolith + its scaffold. Callouts:
## "outpost", "towers", "lanes", "dig site".

const ICE_BLUE := Color(0.55, 0.78, 0.95)
const SOLANA_GREEN := Color(0.08, 0.94, 0.65)
const SOLANA_PURPLE := Color(0.6, 0.35, 1.0)

var _ice: StandardMaterial3D
var _ice_dark: StandardMaterial3D
var _steel: StandardMaterial3D
var _snow_cap: StandardMaterial3D

func _ready() -> void:
	_ice = pbr_mat("ice004", 0.3, Color(0.6, 0.8, 1.0), 0.25)
	_ice_dark = pbr_mat("ice004", 0.4, Color(0.3, 0.48, 0.75), 0.45)
	_steel = mat(Color(0.35, 0.4, 0.48), 0.55, 0.6)
	_snow_cap = pbr_mat("snow006", 0.5, Color(0.95, 0.97, 1.0), 0.7)
	_environment()
	_ground()
	_lanes()
	_cover_pass()
	_monolith()
	_outpost_building()
	_watchtowers()
	_glacier_walls()
	_aurora()
	_snow_details()
	# Pickups: overdrive dead-center in the sniper lane (crossing it is the
	# play), health on the outpost roof, shield up the watchtower
	add_pickup(Pickup.Type.OVERDRIVE, Vector3(0, 0, 0))
	add_pickup(Pickup.Type.HEALTH, Vector3(0, 3.6, 20))
	add_pickup(Pickup.Type.SHIELD, Vector3(-18, 3.4, -18))
	add_pickup(Pickup.Type.AMMO, Vector3(-10, 0, 0))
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
	add_ambience("amb_wind", -12.0)  # cold gusts
	footstep_surface = "snow"
	add_rain(56.0, 14.0, 250)  # light snow-ish drizzle

func _ground() -> void:
	# Packed snow with icy (reflective) patches and vehicle track grooves
	var snow := pbr_mat("snow006", 0.3, Color(0.85, 0.9, 1.0), 0.7)
	solid_box(Vector3(56, 1, 56), Vector3(0, -0.5, 0), snow)
	var slick := mat(Color(0.7, 0.85, 0.95), 0.06, 0.1)
	for p in [Vector3(-8, 0.01, 4), Vector3(9, 0.01, -6), Vector3(0, 0.01, 14)]:
		deco_box(Vector3(7, 0.02, 5), p, slick)
	# Sled/vehicle tracks running toward the outpost
	var track := mat(Color(0.6, 0.68, 0.82), 0.8)
	for dx in [-0.8, 0.8]:
		deco_box(Vector3(0.35, 0.015, 30), Vector3(2.5 + dx, 0.012, 8), track)

func _lanes() -> void:
	# Two long parallel walls create the sniper lanes from the key art —
	# built as stacked ice blocks with seams and snow caps, not flat slabs.
	for x in [-7.0, 7.0]:
		for seg in 3:
			var z := -14.0 + seg * 14.0
			panel_wall(Vector3(8, 2.6, 2.2), Vector3(x, 1.3, z), _ice,
				mat(Color(0.45, 0.62, 0.85), 0.5), PI / 2, 2.0)
			deco_box(Vector3(2.5, 0.22, 8.2), Vector3(x, 2.72, z), _snow_cap)
			deco_box(Vector3(2.3, 0.15, 8.1), Vector3(x, 2.86, z), glow(ICE_BLUE, 2.2))
	# Cross cover: ice blocks with chipped-edge framing
	for c in [Vector3(0, 0, -8), Vector3(0, 0, 8), Vector3(-15, 0, 0),
			Vector3(15, 0, 0)]:
		solid_box(Vector3(3.0, 1.8, 1.8), c + Vector3(0, 0.9, 0), _ice_dark)
		deco_box(Vector3(3.15, 0.18, 1.95), c + Vector3(0, 1.85, 0), _snow_cap)
	# Frozen supply crates
	for c in [Vector3(-12, 0, -12), Vector3(12, 0, 12), Vector3(-12, 0, 12),
			Vector3(12, 0, -12), Vector3(-18, 0, 6), Vector3(18, 0, -6)]:
		crate_prop(c, 1.5, randf() * 0.5, Color(0.75, 0.85, 1.0))

func _cover_pass() -> void:
	# The center corridor stays a deliberate sniper lane; the outer fields get
	# a low/mid mix so crossing them isn't suicide.
	for m in [[Vector3(-12, 0, -6), 0.4], [Vector3(12, 0, 6), 0.4],
			[Vector3(-12, 0, 8), -0.5], [Vector3(12, 0, -8), -0.5]]:
		cover_mid(m[0], m[1], _ice_dark, 2.8)
		deco_box(Vector3(2.9, 0.16, 0.75),
			(m[0] as Vector3) + Vector3(0, 1.43, 0), _snow_cap, m[1])
	for l in [[Vector3(-6, 0, -18), 1.2], [Vector3(6, 0, 18), 1.2],
			[Vector3(-18, 0, -10), 0.2], [Vector3(18, 0, 10), 0.2],
			[Vector3(0, 0, -17), 0.0], [Vector3(0, 0, 17), 0.0]]:
		cover_low(l[0], l[1], _ice, 2.4)
	# Frozen supply sleds: angled full-cover anchors in the far corners —
	# steel runners + crate load + lashing straps
	for f in [[Vector3(-20, 0, 14), 0.7], [Vector3(20, 0, -14), 0.7]]:
		var pos := f[0] as Vector3
		var yaw := f[1] as float
		cover_full(pos, yaw, _ice_dark, 2.6)
		for dz in [-0.5, 0.5]:
			deco_box(Vector3(3.0, 0.18, 0.14),
				pos + Vector3(0, 0.09, dz).rotated(Vector3.UP, yaw), _steel, yaw)
		deco_box(Vector3(2.7, 0.1, 0.95),
			pos + Vector3(0, 2.66, 0).rotated(Vector3.UP, yaw), glow(ICE_BLUE, 1.4), yaw)
		deco_box(Vector3(0.12, 2.7, 1.0),
			pos + Vector3(0.6, 1.3, 0).rotated(Vector3.UP, yaw),
			mat(Color(0.7, 0.45, 0.2), 0.85), yaw)
	# Collapsed ice-wall corners to hide inside
	l_wall(Vector3(-10, 0, 16), -0.4, _ice_dark, 4.0, 3.0)
	l_wall(Vector3(10, 0, -16), PI - 0.4, _ice_dark, 4.0, 3.0)
	# Fuel barrels clustered near the outpost approach
	barrel_prop(Vector3(-7.5, 0, 19), Color(0.75, 0.3, 0.15))
	barrel_prop(Vector3(-8.3, 0, 20.1), Color(0.3, 0.38, 0.5))
	barrel_prop(Vector3(-6.7, 0, 20.3), Color(0.75, 0.3, 0.15))
	# Ice-block scatter across the outer fields; the center sniper lane and
	# the outpost approach stay clear on purpose
	scatter_cover(_ice, 4242, 14, 6.0, 22.0, [
		Vector3(0, 0, -16), Vector3(0, 0, -8), Vector3(0, 0, 0),
		Vector3(0, 0, 8), Vector3(0, 0, 16), Vector3(0, 0, 20),
		Vector3(0, 0, -20), Vector3(-18, 0, -18), Vector3(18, 0, 18),
		Vector3(-14, 0, 22), Vector3(6, 0, 26), Vector3(-22, 0, 0),
		Vector3(22, 0, 0), Vector3(-10, 0, 0)])

func _monolith() -> void:
	# Hero landmark: the frozen SOL monolith, staged as an active dig site —
	# stepped excavation plinth, scaffold frame, floodlights, warning line.
	solid_box(Vector3(5.4, 0.5, 5.4), Vector3(0, 0.25, -20), _ice_dark)
	solid_box(Vector3(3.4, 7, 3.4), Vector3(0, 3.75, -20), _ice)
	deco_box(Vector3(2.2, 5, 2.2), Vector3(0, 3.2, -20), glow(SOLANA_GREEN, 1.0))
	neon_sign("SOL", Vector3(0, 4.4, -18.2), SOLANA_GREEN, 240)
	deco_box(Vector3(3.5, 0.3, 3.5), Vector3(0, 7.45, -20), glow(SOLANA_PURPLE, 1.6))
	# Research scaffold hugging two faces
	for s in [[Vector3(-2.0, 0, -20), 0.0], [Vector3(0, 0, -22.0), PI / 2]]:
		var pos := s[0] as Vector3
		var yaw := s[1] as float
		for dz in [-1.6, 1.6]:
			deco_box(Vector3(0.14, 5.6, 0.14),
				pos + Vector3(0, 2.8, dz).rotated(Vector3.UP, yaw), _steel, yaw)
		for y in [1.8, 3.6, 5.4]:
			deco_box(Vector3(0.5, 0.08, 3.4), pos + Vector3(0, y, 0), _steel, yaw)
	# Floodlights aimed at the monolith
	for fl in [Vector3(-3.5, 0, -16.5), Vector3(3.5, 0, -16.5)]:
		deco_box(Vector3(0.16, 2.4, 0.16), fl + Vector3(0, 1.2, 0), _steel)
		deco_box(Vector3(0.45, 0.3, 0.35), fl + Vector3(0, 2.5, 0), _steel)
		deco_box(Vector3(0.35, 0.2, 0.06), fl + Vector3(0, 2.5, -0.18), glow(Color(1, 0.95, 0.8), 2.4))
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.95, 0.8)
		l.light_energy = 3.0
		l.spot_range = 9.0
		l.spot_angle = 28.0
		add_child(l)
		l.position = fl + Vector3(0, 2.5, 0)
		l.basis = Basis.looking_at((Vector3(0, 3.5, -20) - (fl + Vector3(0, 2.5, 0))).normalized(), Vector3.UP)
	hazard_stripe(5.6, Vector3(0, 0.52, -17.2), 0.0, 0.3)

func _outpost_building() -> void:
	# The actual outpost: enterable insulated module at the south end. Roof is
	# a sniper nest reachable by outside stairs; doorways are the counter-route.
	var wall := pbr_mat("concrete034", 0.3, Color(0.7, 0.78, 0.88), 0.95)
	var trim := mat(Color(0.85, 0.45, 0.15), 0.7)
	# Front wall (faces the lanes) with a central doorway
	panel_wall(Vector3(4, 3.2, 0.5), Vector3(-3, 1.6, 16), wall, _steel, 0.0, 1.6)
	panel_wall(Vector3(4, 3.2, 0.5), Vector3(3, 1.6, 16), wall, _steel, 0.0, 1.6)
	solid_box(Vector3(2, 1.0, 0.5), Vector3(0, 2.7, 16), wall)
	# Doorway frame + lamp over the door
	for dx in [-1.05, 1.05]:
		deco_box(Vector3(0.18, 2.3, 0.6), Vector3(dx, 1.15, 16), trim)
	deco_box(Vector3(2.3, 0.18, 0.6), Vector3(0, 2.28, 16), trim)
	wall_light(Vector3(0, 3.0, 15.6), 0.0, Color(1.0, 0.8, 0.5), 1.3, 7.0)
	# West wall with a side doorway
	solid_box(Vector3(0.5, 3.2, 3), Vector3(-5, 1.6, 17.5), wall)
	solid_box(Vector3(0.5, 3.2, 3), Vector3(-5, 1.6, 22.5), wall)
	solid_box(Vector3(0.5, 1.0, 2), Vector3(-5, 2.7, 20), wall)
	# East wall with a firing-slit window
	solid_box(Vector3(0.5, 1.2, 8), Vector3(5, 0.6, 20), wall)
	solid_box(Vector3(0.5, 1.0, 8), Vector3(5, 2.7, 20), wall)
	# Back wall + walkable roof with glowing trim
	panel_wall(Vector3(10, 3.2, 0.5), Vector3(0, 1.6, 24), wall, _steel, 0.0, 2.0)
	solid_box(Vector3(10.5, 0.4, 8.5), Vector3(0, 3.4, 20), wall)
	deco_box(Vector3(10.7, 0.14, 8.7), Vector3(0, 3.18, 20), _steel)
	deco_box(Vector3(10.6, 0.1, 0.2), Vector3(0, 3.65, 15.8), glow(ICE_BLUE, 1.8))
	# Roof parapet on the lane-facing edge (crouch cover for the nest)
	solid_box(Vector3(10.5, 0.7, 0.3), Vector3(0, 3.95, 15.9), wall)
	hazard_stripe(10.0, Vector3(0, 4.32, 15.9), 0.0, 0.28)
	# Roof gear: comms antenna, vent stack, snow piles
	antenna_prop(Vector3(-3.6, 3.6, 22.5), 4.0)
	deco_box(Vector3(0.8, 1.1, 0.8), Vector3(3.4, 4.1, 22.8), _steel)
	vent_prop(Vector3(3.4, 4.2, 22.35), 0.0, 0.7, 0.6)
	deco_box(Vector3(2.6, 0.18, 2.0), Vector3(-1.5, 3.7, 21.5), _snow_cap)
	# Outside stairs up the east flank
	stairway(Vector3(6.1, 0, 25.8), 0.0, 7, 0.5, 0.95, 1.7, _ice_dark, _steel)
	# Furnished interior (doorway faces -Z toward the lanes at z=16, so the
	# room's local +Z is world -Z: yaw PI)
	interior_pass(Vector3(0, 0, 20), Vector3(10, 3.2, 8), PI, "outpost")
	# Interior brazier light so the inside isn't a black box
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.4)
	l.light_energy = 1.6
	l.omni_range = 8.0
	add_child(l)
	l.position = Vector3(0, 2.2, 20)

func _watchtowers() -> void:
	var wood := pbr_mat("planks021", 0.5, Color(0.75, 0.7, 0.75), 0.9)
	var frame := mat(Color(0.4, 0.34, 0.3), 0.85)
	for t: Vector3 in [Vector3(-18, 0, -18), Vector3(18, 0, 18)]:
		for corner in [Vector3(-1.2, 0, -1.2), Vector3(1.2, 0, -1.2),
				Vector3(-1.2, 0, 1.2), Vector3(1.2, 0, 1.2)]:
			solid_box(Vector3(0.3, 3.0, 0.3), t + corner + Vector3(0, 1.5, 0), wood)
		# Cross-bracing on two faces so the tower reads as built, not floated
		for side in [-1.0, 1.0]:
			var brace := deco_box(Vector3(0.12, 0.12, 3.3),
				t + Vector3(side * 1.2, 1.5, 0), frame)
			brace.rotation.x = 0.7
			var brace2 := deco_box(Vector3(0.12, 0.12, 3.3),
				t + Vector3(side * 1.2, 1.5, 0), frame)
			brace2.rotation.x = -0.7
		solid_box(Vector3(3.2, 0.4, 3.2), t + Vector3(0, 3.2, 0), wood)
		deco_box(Vector3(3.4, 0.14, 3.4), t + Vector3(0, 3.0, 0), frame)
		solid_box(Vector3(3.2, 0.6, 0.2), t + Vector3(0, 3.7, -1.5), wood)
		solid_box(Vector3(3.2, 0.6, 0.2), t + Vector3(0, 3.7, 1.5), wood)
		# Corner roof posts + sloped snow-capped roof
		for corner in [Vector3(-1.4, 0, -1.4), Vector3(1.4, 0, -1.4),
				Vector3(-1.4, 0, 1.4), Vector3(1.4, 0, 1.4)]:
			deco_box(Vector3(0.14, 1.6, 0.14), t + corner + Vector3(0, 4.2, 0), frame)
		deco_box(Vector3(3.6, 0.18, 3.6), t + Vector3(0, 5.05, 0), wood)
		deco_box(Vector3(3.4, 0.16, 3.4), t + Vector3(0, 5.2, 0), _snow_cap)
		wall_light(Vector3(t.x, 4.6, t.z), 0.0, ICE_BLUE, 1.6, 10.0)
		# Crate steps up the side
		var toward := -t.normalized()
		solid_box(Vector3(1.4, 0.9, 1.4), t + toward * 3.4 + Vector3(0, 0.45, 0), _ice)
		solid_box(Vector3(1.4, 1.8, 1.4), t + toward * 2.2 + Vector3(0, 0.9, 0), _ice)
		solid_box(Vector3(1.4, 2.7, 1.4), t + toward * 1.0 + Vector3(0, 1.35, 0), _ice)

func _aurora() -> void:
	# Northern lights: huge translucent emissive ribbons drifting overhead
	for a in [[Color(0.2, 1.0, 0.5), Vector3(0, 38, -40), 0.2, 0.25],
			[Color(0.5, 0.3, 1.0), Vector3(-15, 44, -48), -0.15, 0.35],
			[Color(0.2, 0.8, 0.9), Vector3(20, 41, -44), 0.3, 0.2]]:
		var m := glow(a[0], 1.6)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(a[0], 0.25)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var ribbon := deco_box(Vector3(75, 6, 0.3), a[1], m, a[2])
		ribbon.rotation.x = a[3]

func _snow_details() -> void:
	var snow := mat(Color(0.92, 0.95, 1.0), 0.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	# Snowdrifts piled against walls and cover
	for i in 14:
		var ang := TAU * i / 14.0 + rng.randf_range(-0.2, 0.2)
		var drift := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(1.2, 2.6)
		sm.height = sm.radius * 0.5
		drift.mesh = sm
		drift.material_override = snow
		add_child(drift)
		drift.position = Vector3(cos(ang) * 26.5, 0.1, sin(ang) * 26.5)
	# Icicles hanging from the perimeter wall tops
	for i in 26:
		var ang := TAU * i / 26.0 + rng.randf_range(-0.08, 0.08)
		var side := roundf(ang / (PI / 2)) * PI / 2
		var icicle := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = rng.randf_range(0.15, 0.3)
		cyl.bottom_radius = 0.02
		cyl.height = rng.randf_range(1.2, 2.6)
		icicle.mesh = cyl
		icicle.material_override = _ice
		add_child(icicle)
		var along := rng.randf_range(-24.0, 24.0)
		icicle.position = Vector3(along, 9.0 - cyl.height / 2, -27.1).rotated(Vector3.UP, side)
	# Perimeter antenna masts: the station's comms line against the aurora
	for a in [Vector3(-24, 0, -24), Vector3(24, 0, 24), Vector3(-24, 0, 24)]:
		antenna_prop(a, 7.0, Color(1.0, 0.3, 0.25))

func _glacier_walls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for side in 4:
		var yaw := side * PI / 2
		var offset := Vector3(0, 0, -28).rotated(Vector3.UP, yaw)
		solid_box(Vector3(57, 9, 1.5), offset + Vector3(0, 4.5, 0), _ice_dark, yaw)
		# Stacked-block relief + snow cornice so the walls read as glacier cuts
		for i in range(-4, 5):
			deco_box(Vector3(0.4, 9, 1.7),
				offset + Vector3(i * 6.3, 4.5, 0).rotated(Vector3.UP, yaw),
				mat(Color(0.38, 0.55, 0.78), 0.5), yaw)
		deco_box(Vector3(57.2, 0.5, 1.9), offset + Vector3(0, 9.1, 0), _snow_cap, yaw)
	# Jagged glacier spires outside the arena: crag meshes wearing the ice PBR
	for i in 18:
		var ang := TAU * i / 18.0 + rng.randf_range(-0.1, 0.1)
		var dist := rng.randf_range(34.0, 55.0)
		var h := rng.randf_range(8.0, 26.0)
		glb_prop("crag_a" if i % 3 != 0 else "crag_b",
			Vector3(cos(ang) * dist, -1.0, sin(ang) * dist), h,
			rng.randf() * TAU, _ice if i % 2 == 0 else _ice_dark)

func _spawns_and_waypoints() -> void:
	add_spawn(Vector3(-14, 0.2, 22), Vector3.ZERO)
	add_spawn(Vector3(0, 0.2, -24), Vector3.ZERO)
	add_spawn(Vector3(-22, 0.2, 0), Vector3.ZERO)
	add_spawn(Vector3(22, 0.2, 0), Vector3.ZERO)
	waypoints = [
		Vector3(0, 0.2, -14), Vector3(0, 0.2, 14), Vector3(-12, 0.2, 0),
		Vector3(12, 0.2, 0), Vector3(-3.5, 0.2, -8), Vector3(3.5, 0.2, 8),
		Vector3(-12, 0.2, -12), Vector3(12, 0.2, 12), Vector3(-12, 0.2, 12),
		Vector3(12, 0.2, -12), Vector3(-18, 0.2, 6), Vector3(18, 0.2, -6),
		Vector3(0, 0.2, 0),
		# Outpost building: inside, roof nest, and the stair approach
		Vector3(0, 0.2, 20), Vector3(0, 0.2, 13), Vector3(0, 3.8, 20),
		Vector3(6.1, 0.2, 26), Vector3(-10, 0.2, 20),
		# Watchtower platforms
		Vector3(-18, 3.6, -18), Vector3(18, 3.6, 18),
	]
