class_name SkyPlatform
extends MapBase
## "SKY PLATFORM — High ground. Open angles."
## Fantasy: an engineered maintenance platform floating above the clouds —
## trussed underside, warning-painted drop edges, vent housings, glass rails.
## Hero landmark: the central control spire. Callouts: "pods", "islands",
## "ring", "spire".

const PURPLE := Color(0.6, 0.3, 1.0)
const CYAN := Color(0.2, 0.9, 1.0)
const SOLANA_GREEN := Color(0.08, 0.94, 0.65)

var _deck: StandardMaterial3D
var _dark: StandardMaterial3D
var _frame: StandardMaterial3D

func _ready() -> void:
	_deck = pbr_mat("metalplates006", 0.35, Color(0.95, 0.97, 1.1), 0.75, 0.4)
	_dark = pbr_mat("metalplates006", 0.5, Color(0.52, 0.55, 0.75), 0.85, 0.5)
	_frame = mat(Color(0.2, 0.22, 0.32), 0.55, 0.7)
	_environment()
	_platform()
	_underside()
	_spire()
	_cover()
	_islands()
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
	env.ambient_light_energy = 1.8
	setup_environment(env, Color(1.0, 0.96, 0.88), 1.6, Vector3(-0.7, -0.8, -0.3))
	add_ambience("amb_wind", -13.0)  # open sky
	footstep_surface = "metal"  # plated deck

func _platform() -> void:
	# Hex-ish main deck out of rotated slabs, with panel seams and rim paint
	solid_box(Vector3(34, 2, 34), Vector3(0, -1, 0), _deck)
	solid_box(Vector3(34, 2, 34), Vector3(0, -1, 0), _deck, PI / 4)
	# Panel seam grid scored into the deck surface
	for i in range(-3, 4):
		deco_box(Vector3(33, 0.015, 0.08), Vector3(0, 0.012, i * 4.5), _frame)
		deco_box(Vector3(0.08, 0.015, 33), Vector3(i * 4.5, 0.012, 0), _frame)
	# Warning paint + neon rim marking every drop edge of the octagon
	for i in 8:
		var yaw := i * PI / 4
		hazard_stripe(13.0, Vector3(0, 0.025, -16.0).rotated(Vector3.UP, yaw), yaw, 0.5)
		deco_box(Vector3(15, 0.15, 0.15),
			Vector3(0, 0.05, -16.6).rotated(Vector3.UP, yaw), glow(PURPLE, 2.5), yaw)
	# Corner sub-platform pods: landing pads with pylon, ring light, antenna
	for i in 4:
		var yaw := i * PI / 2 + PI / 4
		var pos := Vector3(0, 0, -19.5).rotated(Vector3.UP, yaw)
		solid_box(Vector3(7, 1.2, 7), pos + Vector3(0, -0.6, 0), _deck, yaw)
		deco_box(Vector3(7.1, 0.2, 7.1), pos + Vector3(0, -1.15, 0), _frame, yaw)
		hazard_stripe(6.4, pos + Vector3(0, 0.02, -3.2).rotated(Vector3.UP, yaw), yaw, 0.4)
		solid_box(Vector3(1.2, 3.2, 1.2), pos + Vector3(0, 1.6, 0), _dark, yaw)
		deco_box(Vector3(1.5, 0.4, 1.5), pos + Vector3(0, 0.2, 0), _frame, yaw)
		deco_box(Vector3(1.35, 0.18, 1.35), pos + Vector3(0, 2.6, 0), glow(PURPLE, 2.2), yaw)
		deco_box(Vector3(0.6, 1.2, 0.6), pos + Vector3(0, 3.6, 0), glow(PURPLE, 3.0), yaw)
		antenna_prop(pos + Vector3(0, 4.1, 0), 2.4, CYAN)
	# High-ground ring platforms with railings and proper stair access
	for i in 4:
		var yaw := i * PI / 2
		var pos := Vector3(0, 2.8, -11).rotated(Vector3.UP, yaw)
		solid_box(Vector3(5, 0.5, 3), pos, _deck, yaw)
		deco_box(Vector3(5.1, 0.18, 3.1), pos + Vector3(0, -0.3, 0), _frame, yaw)
		railing(5.0, pos + Vector3(0, 0.25, -1.4).rotated(Vector3.UP, yaw), yaw, _frame, CYAN)
		stairway(Vector3(0, 0, -5.5).rotated(Vector3.UP, yaw), yaw, 5, 0.55, 0.8, 2.0,
			_dark, _frame)
		# Support columns holding the ring platform up
		for dx in [-2.0, 2.0]:
			deco_box(Vector3(0.35, 2.6, 0.35),
				pos + Vector3(dx, -1.55, 0).rotated(Vector3.UP, yaw), _frame, yaw)
	# Jump pads: vertical boost up to the high-ground ring
	add_jump_pad(Vector3(-6, 0, 6), 13.0, PURPLE)
	add_jump_pad(Vector3(6, 0, -6), 13.0, PURPLE)

func _underside() -> void:
	# Engineering that explains why the platform flies: keel trusses, struts,
	# and four glowing thruster housings under the deck.
	for i in 4:
		var yaw := i * PI / 2
		var beam := deco_box(Vector3(2.2, 1.6, 30), Vector3(0, -2.7, 0).rotated(Vector3.UP, yaw),
			_dark, yaw)
		beam.rotation.y = yaw + PI / 4
	for i in 4:
		var yaw := i * PI / 2 + PI / 4
		var pos := Vector3(0, -3.4, -10).rotated(Vector3.UP, yaw)
		var housing := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.8
		cyl.bottom_radius = 1.3
		cyl.height = 2.4
		housing.mesh = cyl
		housing.material_override = _dark
		add_child(housing)
		housing.position = pos
		var jet := MeshInstance3D.new()
		var jm := CylinderMesh.new()
		jm.top_radius = 1.0
		jm.bottom_radius = 0.6
		jm.height = 0.5
		jet.mesh = jm
		jet.material_override = glow(CYAN, 3.5)
		add_child(jet)
		jet.position = pos + Vector3(0, -1.4, 0)
		var l := OmniLight3D.new()
		l.light_color = CYAN
		l.light_energy = 1.6
		l.omni_range = 10.0
		add_child(l)
		l.position = pos + Vector3(0, -2.2, 0)

func _spire() -> void:
	# Hero landmark: central control spire — layered base, glowing core,
	# dish + antenna crown. Visible from every lane.
	solid_box(Vector3(4, 1.0, 4), Vector3(0, 0.5, 0), _dark)
	deco_box(Vector3(4.4, 0.25, 4.4), Vector3(0, 1.1, 0), _frame)
	hazard_stripe(3.8, Vector3(0, 1.02, -2.05), 0.0, 0.35)
	hazard_stripe(3.8, Vector3(0, 1.02, 2.05), 0.0, 0.35)
	solid_box(Vector3(1.4, 5.0, 1.4), Vector3(0, 3.0, 0), _dark)
	for y in [2.2, 3.4, 4.6]:
		deco_box(Vector3(1.55, 0.12, 1.55), Vector3(0, y, 0), glow(SOLANA_GREEN, 2.0))
	for side in 4:
		var yaw := side * PI / 2
		vent_prop(Vector3(0, 1.9, -0.74).rotated(Vector3.UP, yaw), yaw, 0.9, 0.7)
	deco_box(Vector3(1.5, 0.5, 1.5), Vector3(0, 5.6, 0), glow(SOLANA_GREEN, 3.0))
	antenna_prop(Vector3(0, 5.85, 0), 3.2, Color(1.0, 0.3, 0.25))
	neon_sign("D", Vector3(0, 6.6, 0.85), PURPLE, 380)

func _cover() -> void:
	# Mid cover blocks are vent/server housings, not plain cubes
	for s in [Vector3(-8, 0, 0), Vector3(8, 0, 0), Vector3(0, 0, -8), Vector3(0, 0, 8)]:
		solid_box(Vector3(2.4, 1.6, 2.4), s + Vector3(0, 0.8, 0), _dark)
		deco_box(Vector3(2.5, 0.14, 2.5), s + Vector3(0, 1.62, 0), _frame)
		deco_box(Vector3(2.46, 0.07, 2.46), s + Vector3(0, 1.72, 0), glow(CYAN, 1.8))
		for side in 2:
			var yaw := side * PI
			vent_prop(s + Vector3(0, 0.85, -1.24).rotated(Vector3.UP, yaw), yaw, 1.6, 0.9)
	# Mid barricades on the free diagonal
	for m in [[Vector3(-6, 0, -6), PI / 4], [Vector3(6, 0, 6), PI / 4]]:
		cover_mid(m[0], m[1], _dark, 2.8)
		deco_box(Vector3(2.9, 0.08, 0.65),
			(m[0] as Vector3) + Vector3(0, 1.39, 0), glow(CYAN, 1.6), m[1])
		hazard_stripe(2.7, (m[0] as Vector3) + Vector3(0, 1.44, 0), m[1] as float, 0.5)
	for l in [[Vector3(-11, 0, 4), 0.3], [Vector3(11, 0, -4), 0.3],
			[Vector3(-4, 0, 11), 1.3], [Vector3(4, 0, -11), 1.3]]:
		cover_low(l[0], l[1], _dark, 2.6)
	# Cargo scatter over the deck so every push has a duck spot
	scatter_cover(_dark, 909, 10, 4.0, 13.0, [
		Vector3(-6, 0, 6), Vector3(6, 0, -6), Vector3(-8, 0, 0),
		Vector3(8, 0, 0), Vector3(0, 0, -8), Vector3(0, 0, 8),
		Vector3(-3.4, 0, 0)], 3.2)
	# Rim cover: crates + barrels so the rim isn't a free sniper highway
	for i in 8:
		var yaw := i * PI / 4 + PI / 8
		var pos := Vector3(0, 0, -14).rotated(Vector3.UP, yaw)
		if i % 2 == 0:
			crate_prop(pos, 1.4, yaw, Color(0.7, 0.72, 0.9))
		else:
			solid_box(Vector3(3, 1.1, 0.5), pos + Vector3(0, 0.55, 0), _dark, yaw)
			barrel_prop(pos + Vector3(1.9, 0, 0).rotated(Vector3.UP, yaw), Color(0.3, 0.4, 0.6))

func _islands() -> void:
	# Outer islands at the cardinals, linked by narrow trussed bridges —
	# falling off mid-crossing is death, but the island gives a flank angle.
	for i in 4:
		var yaw := i * PI / 2
		var island := Vector3(0, -0.5, -25).rotated(Vector3.UP, yaw)
		solid_box(Vector3(5, 1, 5), island, _deck, yaw)
		deco_box(Vector3(5.15, 0.3, 5.15), island + Vector3(0, -0.6, 0), _frame, yaw)
		deco_box(Vector3(5.1, 0.1, 5.1), island + Vector3(0, 0.55, 0), glow(CYAN, 1.4), yaw)
		hazard_stripe(4.6, island + Vector3(0, 0.62, -2.3).rotated(Vector3.UP, yaw), yaw, 0.35)
		# Beacon post marking the island from across the map
		deco_box(Vector3(0.18, 1.6, 0.18), island + Vector3(-2.1, 1.3, -2.1)
			.rotated(Vector3.UP, yaw), _frame, yaw)
		deco_box(Vector3(0.26, 0.26, 0.26), island + Vector3(-2.1, 2.2, -2.1)
			.rotated(Vector3.UP, yaw), glow(PURPLE, 3.0))
		# Bridge deck + side trusses + underside keel
		solid_box(Vector3(1.4, 0.3, 6.5), Vector3(0, -0.15, -19.75).rotated(Vector3.UP, yaw),
			_dark, yaw)
		for dx in [-0.75, 0.75]:
			deco_box(Vector3(0.1, 0.5, 6.5),
				Vector3(dx, -0.05, -19.75).rotated(Vector3.UP, yaw), _frame, yaw)
		deco_box(Vector3(0.5, 0.7, 5.8),
			Vector3(0, -0.7, -19.75).rotated(Vector3.UP, yaw), _frame, yaw)
		# Low cover on each island
		solid_box(Vector3(1.8, 1.1, 0.6), island + Vector3(0, 1.05, -1.4).rotated(Vector3.UP, yaw),
			_dark, yaw)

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
