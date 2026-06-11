class_name IcyOutpost
extends MapBase
## "ICY OUTPOST — Long lanes. Precision wins."
## Glacial base: ice-block walls, long sniper lanes, frozen SOL monolith.

const ICE_BLUE := Color(0.55, 0.78, 0.95)
const SOLANA_GREEN := Color(0.08, 0.94, 0.65)
const SOLANA_PURPLE := Color(0.6, 0.35, 1.0)

var _ice: StandardMaterial3D
var _ice_dark: StandardMaterial3D

func _ready() -> void:
	_ice = pbr_mat("ice004", 0.3, Color(0.6, 0.8, 1.0), 0.25)
	_ice_dark = pbr_mat("ice004", 0.4, Color(0.3, 0.48, 0.75), 0.45)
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
	add_rain(56.0, 14.0, 250)  # light snow-ish drizzle

func _ground() -> void:
	# Packed snow with icy (reflective) patches
	var snow := pbr_mat("snow006", 0.3, Color(0.85, 0.9, 1.0), 0.7)
	solid_box(Vector3(56, 1, 56), Vector3(0, -0.5, 0), snow)
	var slick := mat(Color(0.7, 0.85, 0.95), 0.06, 0.1)
	for p in [Vector3(-8, 0.01, 4), Vector3(9, 0.01, -6), Vector3(0, 0.01, 14)]:
		deco_box(Vector3(7, 0.02, 5), p, slick)

func _lanes() -> void:
	# Two long parallel walls create the sniper lanes from the key art
	for x in [-7.0, 7.0]:
		for seg in 3:
			var z := -14.0 + seg * 14.0
			solid_box(Vector3(2.2, 2.6, 8), Vector3(x, 1.3, z), _ice)
			deco_box(Vector3(2.3, 0.15, 8.1), Vector3(x, 2.7, z), glow(ICE_BLUE, 2.2))
	# Cross cover
	for c in [Vector3(0, 0.9, -8), Vector3(0, 0.9, 8), Vector3(-15, 0.9, 0),
			Vector3(15, 0.9, 0)]:
		solid_box(Vector3(3.0, 1.8, 1.8), c, _ice_dark)
	# Ice crates
	for c in [Vector3(-12, 0.75, -12), Vector3(12, 0.75, 12), Vector3(-12, 0.75, 12),
			Vector3(12, 0.75, -12), Vector3(-18, 0.75, 6), Vector3(18, 0.75, -6)]:
		solid_box(Vector3(1.5, 1.5, 1.5), c, _ice, randf() * 0.5)

func _cover_pass() -> void:
	# The center corridor stays a deliberate sniper lane; the outer fields get
	# a low/mid mix so crossing them isn't suicide.
	for m in [[Vector3(-12, 0, -6), 0.4], [Vector3(12, 0, 6), 0.4],
			[Vector3(-12, 0, 8), -0.5], [Vector3(12, 0, -8), -0.5]]:
		cover_mid(m[0], m[1], _ice_dark, 2.8)
	for l in [[Vector3(-6, 0, -18), 1.2], [Vector3(6, 0, 18), 1.2],
			[Vector3(-18, 0, -10), 0.2], [Vector3(18, 0, 10), 0.2],
			[Vector3(0, 0, -17), 0.0], [Vector3(0, 0, 17), 0.0]]:
		cover_low(l[0], l[1], _ice, 2.4)
	# Frozen supply sleds: angled full-cover anchors in the far corners
	for f in [[Vector3(-20, 0, 14), 0.7], [Vector3(20, 0, -14), 0.7]]:
		cover_full(f[0], f[1], _ice_dark, 2.6)
		deco_box(Vector3(2.7, 0.1, 0.95),
			(f[0] as Vector3) + Vector3(0, 2.66, 0), glow(ICE_BLUE, 1.4), f[1])
	# Collapsed ice-wall corners to hide inside
	l_wall(Vector3(-10, 0, 16), -0.4, _ice_dark, 4.0, 3.0)
	l_wall(Vector3(10, 0, -16), PI - 0.4, _ice_dark, 4.0, 3.0)
	# Ice-block scatter across the outer fields; the center sniper lane and
	# the outpost approach stay clear on purpose
	scatter_cover(_ice, 4242, 14, 6.0, 22.0, [
		Vector3(0, 0, -16), Vector3(0, 0, -8), Vector3(0, 0, 0),
		Vector3(0, 0, 8), Vector3(0, 0, 16), Vector3(0, 0, 20),
		Vector3(0, 0, -20), Vector3(-18, 0, -18), Vector3(18, 0, 18),
		Vector3(-14, 0, 22), Vector3(6, 0, 26), Vector3(-22, 0, 0),
		Vector3(22, 0, 0), Vector3(-10, 0, 0)])

func _monolith() -> void:
	# Frozen SOL monolith glowing through the ice
	solid_box(Vector3(3.4, 7, 3.4), Vector3(0, 3.5, -20), _ice)
	deco_box(Vector3(2.2, 5, 2.2), Vector3(0, 3.0, -20), glow(SOLANA_GREEN, 1.0))
	neon_sign("SOL", Vector3(0, 4.2, -18.2), SOLANA_GREEN, 240)
	deco_box(Vector3(3.5, 0.3, 3.5), Vector3(0, 7.2, -20), glow(SOLANA_PURPLE, 1.6))

func _outpost_building() -> void:
	# The actual outpost: enterable hut at the south end. Roof is a sniper
	# nest reachable by outside stairs; the doorways are the counter-route.
	var wall := pbr_mat("concrete034", 0.3, Color(0.7, 0.78, 0.88), 0.95)
	# Front wall (faces the lanes) with a central doorway
	solid_box(Vector3(4, 3.2, 0.5), Vector3(-3, 1.6, 16), wall)
	solid_box(Vector3(4, 3.2, 0.5), Vector3(3, 1.6, 16), wall)
	solid_box(Vector3(2, 1.0, 0.5), Vector3(0, 2.7, 16), wall)
	# West wall with a side doorway
	solid_box(Vector3(0.5, 3.2, 3), Vector3(-5, 1.6, 17.5), wall)
	solid_box(Vector3(0.5, 3.2, 3), Vector3(-5, 1.6, 22.5), wall)
	solid_box(Vector3(0.5, 1.0, 2), Vector3(-5, 2.7, 20), wall)
	# East wall with a firing-slit window
	solid_box(Vector3(0.5, 1.2, 8), Vector3(5, 0.6, 20), wall)
	solid_box(Vector3(0.5, 1.0, 8), Vector3(5, 2.7, 20), wall)
	# Back wall + walkable roof with glowing trim
	solid_box(Vector3(10, 3.2, 0.5), Vector3(0, 1.6, 24), wall)
	solid_box(Vector3(10.5, 0.4, 8.5), Vector3(0, 3.4, 20), wall)
	deco_box(Vector3(10.6, 0.1, 0.2), Vector3(0, 3.65, 15.8), glow(ICE_BLUE, 1.8))
	# Roof parapet on the lane-facing edge (crouch cover for the nest)
	solid_box(Vector3(10.5, 0.7, 0.3), Vector3(0, 3.95, 15.9), wall)
	# Outside stairs up the east flank
	stair_steps(Vector3(6.1, 0, 25.8), 0.0, 7, 0.5, 0.95, 1.7, _ice_dark)
	# Interior brazier light so the inside isn't a black box
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.4)
	l.light_energy = 1.6
	l.omni_range = 8.0
	add_child(l)
	l.position = Vector3(0, 2.2, 20)

func _watchtowers() -> void:
	var wood := pbr_mat("planks021", 0.5, Color(0.75, 0.7, 0.75), 0.9)
	for t: Vector3 in [Vector3(-18, 0, -18), Vector3(18, 0, 18)]:
		for corner in [Vector3(-1.2, 0, -1.2), Vector3(1.2, 0, -1.2),
				Vector3(-1.2, 0, 1.2), Vector3(1.2, 0, 1.2)]:
			solid_box(Vector3(0.3, 3.0, 0.3), t + corner + Vector3(0, 1.5, 0), wood)
		solid_box(Vector3(3.2, 0.4, 3.2), t + Vector3(0, 3.2, 0), wood)
		solid_box(Vector3(3.2, 0.6, 0.2), t + Vector3(0, 3.7, -1.5), wood)
		solid_box(Vector3(3.2, 0.6, 0.2), t + Vector3(0, 3.7, 1.5), wood)
		deco_box(Vector3(0.4, 0.2, 0.4), t + Vector3(0, 3.5, 0), glow(ICE_BLUE, 2.5))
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

func _glacier_walls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for side in 4:
		var yaw := side * PI / 2
		var offset := Vector3(0, 0, -28).rotated(Vector3.UP, yaw)
		solid_box(Vector3(57, 9, 1.5), offset + Vector3(0, 4.5, 0), _ice_dark, yaw)
	# Jagged glacier spires outside the arena
	for i in 18:
		var ang := TAU * i / 18.0 + rng.randf_range(-0.1, 0.1)
		var dist := rng.randf_range(34.0, 55.0)
		var h := rng.randf_range(8.0, 26.0)
		var spire := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.4
		cyl.bottom_radius = rng.randf_range(2.5, 5.0)
		cyl.height = h
		spire.mesh = cyl
		spire.material_override = _ice if i % 2 == 0 else _ice_dark
		add_child(spire)
		spire.position = Vector3(cos(ang) * dist, h / 2 - 1.0, sin(ang) * dist)
		spire.rotation.z = rng.randf_range(-0.12, 0.12)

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
