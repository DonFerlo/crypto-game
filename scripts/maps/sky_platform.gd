class_name SkyPlatform
extends MapBase
## "SKY PLATFORM — High ground. Open angles."
## Floating hex arena above the clouds, purple pylons, fall = death.

const PURPLE := Color(0.6, 0.3, 1.0)
const CYAN := Color(0.2, 0.9, 1.0)
const SOLANA_GREEN := Color(0.08, 0.94, 0.65)

func _ready() -> void:
	_environment()
	_platform()
	_clouds()
	# Pickups: vitals out on the bridge islands (risk the crossing), ammo on
	# high ground, overdrive at the exposed center monument
	add_pickup(Pickup.Type.HEALTH, Vector3(0, 0, 25))
	add_pickup(Pickup.Type.SHIELD, Vector3(0, 0, -25))
	add_pickup(Pickup.Type.AMMO, Vector3(11, 3.05, 0))
	add_pickup(Pickup.Type.OVERDRIVE, Vector3(-3.4, 0, 0))
	_spawns_and_waypoints()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.15, 0.3, 0.65)
	sky_mat.sky_horizon_color = Color(0.75, 0.78, 0.95)
	sky_mat.ground_bottom_color = Color(0.4, 0.45, 0.7)
	sky_mat.ground_horizon_color = Color(0.75, 0.78, 0.95)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	setup_environment(env, Color(1.0, 0.96, 0.88), 1.3, Vector3(-0.7, -0.8, -0.3))

func _platform() -> void:
	var deck := pbr_mat("metalplates006", 0.35, Color(0.75, 0.78, 0.95), 0.75, 0.5)
	var dark := pbr_mat("metalplates006", 0.5, Color(0.3, 0.3, 0.5), 0.85, 0.6)
	# Hex-ish main deck out of rotated slabs
	solid_box(Vector3(34, 2, 34), Vector3(0, -1, 0), deck)
	solid_box(Vector3(34, 2, 34), Vector3(0, -1, 0), deck, PI / 4)
	# Neon rim
	for i in 8:
		var yaw := i * PI / 4
		deco_box(Vector3(15, 0.15, 0.15),
			Vector3(0, 0.05, -16.6).rotated(Vector3.UP, yaw), glow(PURPLE, 2.5), yaw)
	# Corner sub-platforms with pylons (like the key art pods)
	for i in 4:
		var yaw := i * PI / 2 + PI / 4
		var pos := Vector3(0, 0, -19.5).rotated(Vector3.UP, yaw)
		solid_box(Vector3(7, 1.2, 7), pos + Vector3(0, -0.6, 0), deck, yaw)
		solid_box(Vector3(1.2, 3.2, 1.2), pos + Vector3(0, 1.6, 0), dark, yaw)
		deco_box(Vector3(0.6, 1.2, 0.6), pos + Vector3(0, 3.6, 0), glow(PURPLE, 3.0), yaw)
	# Center monument: glowing pillar + SOL sign
	solid_box(Vector3(4, 1.0, 4), Vector3(0, 0.5, 0), dark)
	solid_box(Vector3(1.4, 5.0, 1.4), Vector3(0, 3.0, 0), dark)
	deco_box(Vector3(1.5, 0.5, 1.5), Vector3(0, 5.6, 0), glow(SOLANA_GREEN, 3.0))
	neon_sign("D", Vector3(0, 6.6, 0), PURPLE, 380)
	# Mid cover blocks
	for s in [Vector3(-8, 0.8, 0), Vector3(8, 0.8, 0), Vector3(0, 0.8, -8), Vector3(0, 0.8, 8)]:
		solid_box(Vector3(2.4, 1.6, 2.4), s, dark)
		deco_box(Vector3(2.45, 0.07, 2.45), s + Vector3(0, 0.82, 0), glow(CYAN, 1.8))
	# High-ground ring platforms
	for i in 4:
		var yaw := i * PI / 2
		var pos := Vector3(0, 2.8, -11).rotated(Vector3.UP, yaw)
		solid_box(Vector3(5, 0.5, 3), pos, deck, yaw)
		_stairs(pos, yaw)
	# Outer islands at the cardinals, linked by narrow bridges — falling off
	# mid-crossing is death, but the island gives a wide flank angle
	for i in 4:
		var yaw := i * PI / 2
		var island := Vector3(0, -0.5, -25).rotated(Vector3.UP, yaw)
		solid_box(Vector3(5, 1, 5), island, deck, yaw)
		deco_box(Vector3(5.1, 0.1, 5.1), island + Vector3(0, 0.55, 0), glow(CYAN, 1.4), yaw)
		solid_box(Vector3(1.4, 0.3, 6.5), Vector3(0, -0.15, -19.75).rotated(Vector3.UP, yaw),
			dark, yaw)
		# Low cover on each island
		solid_box(Vector3(1.8, 1.1, 0.6), island + Vector3(0, 1.05, -1.4).rotated(Vector3.UP, yaw),
			dark, yaw)
	# Jump pads: vertical boost up to the high-ground ring
	add_jump_pad(Vector3(-6, 0, 6), 13.0, PURPLE)
	add_jump_pad(Vector3(6, 0, -6), 13.0, PURPLE)
	# Cover pass: mid barricades on the free diagonal, low cover breaking the
	# deck's open quarters (every approach to center now has a duck spot)
	for m in [[Vector3(-6, 0, -6), PI / 4], [Vector3(6, 0, 6), PI / 4]]:
		cover_mid(m[0], m[1], dark, 2.8)
		deco_box(Vector3(2.9, 0.08, 0.65),
			(m[0] as Vector3) + Vector3(0, 1.39, 0), glow(CYAN, 1.6), m[1])
	for l in [[Vector3(-11, 0, 4), 0.3], [Vector3(11, 0, -4), 0.3],
			[Vector3(-4, 0, 11), 1.3], [Vector3(4, 0, -11), 1.3]]:
		cover_low(l[0], l[1], dark, 2.6)
	# Cargo scatter over the deck so every push has a duck spot
	scatter_cover(dark, 909, 10, 4.0, 13.0, [
		Vector3(-6, 0, 6), Vector3(6, 0, -6), Vector3(-8, 0, 0),
		Vector3(8, 0, 0), Vector3(0, 0, -8), Vector3(0, 0, 8),
		Vector3(-3.4, 0, 0)], 3.2)
	# Extra rim cover so the rim isn't a free sniper highway
	for i in 8:
		var yaw := i * PI / 4 + PI / 8
		solid_box(Vector3(3, 1.1, 0.5), Vector3(0, 0.55, -14).rotated(Vector3.UP, yaw), dark, yaw)

func _stairs(top: Vector3, yaw: float) -> void:
	var m := pbr_mat("metalplates006", 0.5, Color(0.55, 0.57, 0.75), 0.8, 0.5)
	for i in 5:
		solid_box(Vector3(2.0, 0.5, 0.9),
			top + Vector3(0, -0.5 - i * 0.55, 1.8 + i * 0.8).rotated(Vector3.UP, yaw), m, yaw)

func _clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var cloud := mat(Color(1, 1, 1, 0.85), 1.0)
	cloud.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 18:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(6.0, 14.0)
		sm.height = sm.radius * 0.7
		mi.mesh = sm
		mi.material_override = cloud
		add_child(mi)
		var ang := TAU * i / 18.0
		mi.position = Vector3(cos(ang) * rng.randf_range(30, 70),
			rng.randf_range(-14, -7), sin(ang) * rng.randf_range(30, 70))

func _spawns_and_waypoints() -> void:
	add_spawn(Vector3(0, 0.2, -19.5).rotated(Vector3.UP, PI / 4), Vector3.ZERO)
	add_spawn(Vector3(0, 0.2, -19.5).rotated(Vector3.UP, PI + PI / 4), Vector3.ZERO)
	add_spawn(Vector3(-12, 0.2, 0), Vector3.ZERO)
	add_spawn(Vector3(12, 0.2, 0), Vector3.ZERO)
	waypoints = [
		Vector3(0, 0.2, -12), Vector3(0, 0.2, 12), Vector3(-12, 0.2, 0),
		Vector3(12, 0.2, 0), Vector3(-8, 0.2, -8), Vector3(8, 0.2, 8),
		Vector3(0, 3.2, -11), Vector3(0, 3.2, 11), Vector3(-11, 3.2, 0),
		Vector3(11, 3.2, 0), Vector3(-6, 0.2, 6), Vector3(6, 0.2, -6),
		# Outer islands across the bridges
		Vector3(0, 0.4, -25), Vector3(0, 0.4, 25), Vector3(-25, 0.4, 0),
		Vector3(25, 0.4, 0),
	]
