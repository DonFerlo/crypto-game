class_name SolarCourtyard
extends MapBase
## "SOLAR COURTYARD — Clean sightlines. Mid-range duels."
## Fantasy: sun-bleached market plaza — stone arcades, fabric stall canopies,
## a fountain, planters. Hero landmark: the SOL banner tower. Callouts:
## "fountain", "stalls", "arcade", "monument".

const SOLANA_GREEN := Color(0.08, 0.94, 0.65)
const SOLANA_PURPLE := Color(0.6, 0.35, 1.0)
const ORANGE := Color(0.95, 0.55, 0.15)

var _stone: StandardMaterial3D
var _trim: StandardMaterial3D

func _ready() -> void:
	_stone = pbr_mat("concrete034", 0.3, Color(0.88, 0.86, 0.82), 0.95)
	_trim = mat(Color(0.62, 0.45, 0.3), 0.8)
	_environment()
	_ground()
	_perimeter()
	_monument()
	_cover()
	_cover_pass()
	_arcade_access()
	_fountain()
	_market_stalls()
	_palms()
	# Pickups: vitals on the two arcade roofs (high-ground reward), ammo by
	# the fountain, overdrive in the open lane north of the monument
	add_pickup(Pickup.Type.HEALTH, Vector3(-20, 4.1, 0))
	add_pickup(Pickup.Type.SHIELD, Vector3(20, 4.1, 0))
	add_pickup(Pickup.Type.AMMO, Vector3(0, 0, 18.2))
	add_pickup(Pickup.Type.OVERDRIVE, Vector3(0, 0, -8))
	_spawns_and_waypoints()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.5, 0.85)
	sky_mat.sky_horizon_color = Color(0.85, 0.85, 0.8)
	sky_mat.ground_bottom_color = Color(0.5, 0.5, 0.45)
	sky_mat.ground_horizon_color = Color(0.85, 0.85, 0.8)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.1
	setup_environment(env, Color(1.0, 0.95, 0.85), 1.5, Vector3(-0.6, -0.75, -0.45))

func _ground() -> void:
	var paving := pbr_mat("pavingstones070", 0.3, Color(0.95, 0.93, 0.88), 0.95)
	solid_box(Vector3(52, 1, 52), Vector3(0, -0.5, 0), paving)
	# Border bands of darker stone framing the plaza quadrants
	var band := pbr_mat("pavingstones070", 0.18, Color(0.6, 0.55, 0.5), 0.95)
	for i in range(-2, 3):
		deco_box(Vector3(48, 0.025, 0.6), Vector3(0, 0.013, i * 10.0), band)
		deco_box(Vector3(0.6, 0.025, 48), Vector3(i * 10.0, 0.013, 0), band)
	# Central plaza medallion ring around the monument
	var medallion := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 6.5
	disc.bottom_radius = 6.5
	disc.height = 0.03
	medallion.mesh = disc
	medallion.material_override = pbr_mat("pavingstones070", 0.12, Color(0.75, 0.65, 0.52), 0.95)
	add_child(medallion)
	medallion.position = Vector3(0, 0.014, 0)

func _perimeter() -> void:
	# Arcaded courtyard walls: plinth, pilastered face, cornice, orange cap —
	# with shaded doorway alcoves so the edges feel inhabited.
	var wall := pbr_mat("concrete034", 0.28, Color(0.92, 0.9, 0.85), 0.95)
	var accent := mat(Color(0.68, 0.6, 0.5), 0.85)
	for side in 4:
		var yaw := side * PI / 2
		var offset := Vector3(0, 0, -26).rotated(Vector3.UP, yaw)
		perimeter_wall(53.0, 6.0, offset, yaw, wall, accent, ORANGE, 6.6)
		# Doorway alcoves: dark inset + lintel + step, between pilasters
		for along in [-13.2, 0.0, 13.2]:
			if side % 2 == 1 and along == 0.0:
				continue
			deco_box(Vector3(1.8, 2.6, 0.3),
				offset + Vector3(along, 1.3, 0.6).rotated(Vector3.UP, yaw),
				mat(Color(0.15, 0.12, 0.1), 0.95), yaw)
			deco_box(Vector3(2.3, 0.35, 0.5),
				offset + Vector3(along, 2.78, 0.62).rotated(Vector3.UP, yaw), accent, yaw)
			deco_box(Vector3(2.2, 0.12, 0.9),
				offset + Vector3(along, 0.06, 0.9).rotated(Vector3.UP, yaw), accent, yaw)
		# Hanging fabric shades draped from the cap on the sunny sides
		if side % 2 == 0:
			for along in [-6.6, 6.6]:
				var shade := deco_box(Vector3(4.2, 0.08, 2.0),
					offset + Vector3(along, 5.2, 1.4).rotated(Vector3.UP, yaw),
					pbr_mat("fabric030", 0.7, Color(0.9, 0.6, 0.35), 0.95), yaw)
				shade.rotation.x = 0.22

func _monument() -> void:
	# Hero landmark: the SOL banner tower — layered plinth, banner faces,
	# gradient bars, cornice cap.
	solid_box(Vector3(7.5, 0.6, 3.5), Vector3(0, 0.3, 0), _stone)
	deco_box(Vector3(7.9, 0.18, 3.9), Vector3(0, 0.66, 0), _trim)
	solid_box(Vector3(6, 12, 2), Vector3(0, 6.3, 0), _stone)
	for x in [-2.85, 2.85]:
		deco_box(Vector3(0.4, 11.6, 2.2), Vector3(x, 6.3, 0), mat(Color(0.7, 0.62, 0.52), 0.9))
	deco_box(Vector3(6.6, 0.5, 2.6), Vector3(0, 12.5, 0), _trim)
	deco_box(Vector3(6.2, 0.4, 2.2), Vector3(0, 12.2, 0), mat(ORANGE, 0.6))
	var banner := mat(Color(0.07, 0.09, 0.16), 0.5)
	deco_box(Vector3(4.6, 8, 0.2), Vector3(0, 6.7, -1.15), banner)
	deco_box(Vector3(4.6, 8, 0.2), Vector3(0, 6.7, 1.15), banner)
	# Solana gradient bars + SOL text on both faces
	for z in [-1.3, 1.3]:
		var yaw := 0.0 if z < 0 else PI
		deco_box(Vector3(2.6, 0.5, 0.05), Vector3(0, 9.5, z), glow(SOLANA_GREEN, 1.8))
		deco_box(Vector3(2.6, 0.5, 0.05), Vector3(0, 8.7, z), glow(SOLANA_PURPLE, 1.8))
		deco_box(Vector3(2.6, 0.5, 0.05), Vector3(0, 7.9, z), glow(Color(0.3, 0.6, 1.0), 1.8))
		neon_sign("SOL", Vector3(0, 5.9, z), Color.WHITE, 280, yaw)

func _cover() -> void:
	# Planter blocks giving mid-range angles: stone rim + soil + hedge top
	var soil := mat(Color(0.25, 0.18, 0.12), 0.95)
	var hedge := bumpy_mat(Color(0.17, 0.32, 0.16), 0.9, 0.0, 0.8, 6.0)
	for s in [[Vector3(-10, 0, -10), 0.2], [Vector3(10, 0, 10), 0.2],
			[Vector3(-10, 0, 10), -0.3], [Vector3(10, 0, -10), -0.3]]:
		var pos := s[0] as Vector3
		var yaw := s[1] as float
		solid_box(Vector3(3.2, 1.1, 1.6), pos + Vector3(0, 0.55, 0), _stone, yaw)
		deco_box(Vector3(3.35, 0.2, 1.75), pos + Vector3(0, 1.12, 0), _trim, yaw)
		deco_box(Vector3(2.9, 0.12, 1.3), pos + Vector3(0, 1.2, 0), soil, yaw)
		deco_box(Vector3(2.7, 0.5, 1.1), pos + Vector3(0, 1.45, 0), hedge, yaw)
	# Supply crate stacks
	for c in [Vector3(-16, 0, 2), Vector3(16, 0, -2), Vector3(3, 0, -16),
			Vector3(-3, 0, 16)]:
		crate_prop(c, 1.5, randf() * 0.5, Color(1.0, 0.92, 0.8))
		crate_prop(c + Vector3(1.4, 0, 0.4), 1.1, randf() * 0.5, Color(1.0, 0.7, 0.4))
	# Side arcades (covered walkways) with real columns
	for x in [-20.0, 20.0]:
		for z in [-8.0, 0.0, 8.0]:
			column_prop(Vector3(x, 0, z), 3.6, _stone, _trim, 0.9)
		solid_box(Vector3(2.4, 0.5, 20), Vector3(x, 3.85, 0), _stone)
		deco_box(Vector3(2.7, 0.22, 20.3), Vector3(x, 3.62, 0), _trim)
		# Arch suggestion: shallow beams spanning between column tops
		for z in [-4.0, 4.0]:
			deco_box(Vector3(1.6, 0.5, 1.2), Vector3(x, 3.35, z), _stone)

func _cover_pass() -> void:
	# Density pass: hedges are stand-and-shoot-over mid cover, planter benches
	# are low cover, pillar pairs anchor the quadrants as full cover.
	var hedge := bumpy_mat(Color(0.16, 0.31, 0.15), 0.9, 0.0, 0.8, 6.0)
	var stone := pbr_mat("concrete034", 0.35, Color(0.85, 0.83, 0.78), 0.95)
	var wood := pbr_mat("planks021", 0.5, Color(0.85, 0.75, 0.6), 0.9)
	for h in [[Vector3(-8, 0, 5), 1.3], [Vector3(8, 0, -5), 1.3],
			[Vector3(-5, 0, -12), 0.4], [Vector3(5, 0, 12), 0.4],
			[Vector3(-14, 0, 7), 0.0], [Vector3(14, 0, -7), 0.0]]:
		cover_mid(h[0], h[1], hedge, 3.2)
		# Stone planter base under each hedge
		solid_box(Vector3(3.4, 0.35, 0.8),
			(h[0] as Vector3) + Vector3(0, 0.175, 0), stone, h[1])
	# Benches around the fountain plaza: slat tops + stone feet
	for b in [[Vector3(0, 0, 10.2), 0.0], [Vector3(-4.2, 0, 14), PI / 2],
			[Vector3(4.2, 0, 14), PI / 2]]:
		var pos := b[0] as Vector3
		var yaw := b[1] as float
		cover_low(pos, yaw, wood, 2.0)
		for dx in [-0.8, 0.8]:
			deco_box(Vector3(0.25, 0.4, 0.7),
				pos + Vector3(dx, 0.2, 0).rotated(Vector3.UP, yaw), stone, yaw)
	# Freestanding colonnade columns: full cover anchors mid-quadrant
	for p in [Vector3(-14, 0, -6), Vector3(14, 0, 6), Vector3(-6, 0, -14)]:
		column_prop(p, 2.8, stone, _trim, 1.0)
	# Pallet stacks by the market stalls
	cover_low(Vector3(-10.5, 0, 7.5), 0.6, wood, 1.6)
	cover_low(Vector3(10.5, 0, -7.5), 0.6, wood, 1.6)
	# Corner planters so spawn approaches have a first duck spot
	for c in [Vector3(-15, 0, -15), Vector3(15, 0, 15), Vector3(-15, 0, 15),
			Vector3(15, 0, -15)]:
		cover_mid(c, atan2(-c.x, c.z), hedge, 2.8)
		solid_box(Vector3(3.0, 0.35, 0.8), c + Vector3(0, 0.175, 0), stone,
			atan2(-c.x, c.z))
	# Garden ruin walls: enclosed corners to hide in
	l_wall(Vector3(-11, 0, 13), -0.3, stone, 4.0, 3.0)
	l_wall(Vector3(11, 0, -13), PI - 0.3, stone, 4.0, 3.0)
	# Crate + rubble scatter across the plaza
	scatter_cover(wood, 777, 14, 6.0, 18.0, [
		Vector3(0, 0, 14), Vector3(-13, 0, 5), Vector3(13, 0, -5),
		Vector3(5, 0, -13), Vector3(-10, 0, -10), Vector3(10, 0, 10),
		Vector3(-10, 0, 10), Vector3(10, 0, -10), Vector3(0, 0, -8),
		Vector3(0, 0, 18.2)])

func _arcade_access() -> void:
	# Make the covered walkway roofs a real high-ground route: stairs at the
	# south ends, railings so you can hold the angle without sliding off.
	var frame := mat(Color(0.5, 0.42, 0.34), 0.8)
	for x: float in [-20.0, 20.0]:
		stairway(Vector3(x, 0, 18.4), 0.0, 8, 0.52, 0.95, 2.0, _stone, frame)
		# Inner railing with orange trim
		var inner := x - signf(x) * 1.1
		solid_box(Vector3(0.2, 0.7, 20), Vector3(inner, 4.45, 0), _stone)
		deco_box(Vector3(0.24, 0.1, 20), Vector3(inner, 4.85, 0), mat(ORANGE, 0.6))
		# Solar panels angled on the roofs (the courtyard's namesake)
		for z in [-6.0, 0.0, 6.0]:
			var panel := deco_box(Vector3(1.9, 0.08, 2.6), Vector3(x, 4.55, z),
				mat(Color(0.1, 0.16, 0.3), 0.25, 0.4))
			panel.rotation.z = 0.32 * signf(x)
			deco_box(Vector3(0.18, 0.32, 0.18), Vector3(x + 0.7 * signf(x), 4.25, z),
				mat(Color(0.3, 0.3, 0.32), 0.6, 0.6))

func _fountain() -> void:
	# Plaza fountain: octagonal basin, glassy water, light spray
	var stone := pbr_mat("concrete034", 0.35, Color(0.85, 0.83, 0.78), 0.95)
	var center := Vector3(0, 0, 14)
	for i in 8:
		var yaw := i * PI / 4
		solid_box(Vector3(2.3, 0.8, 0.5), center + Vector3(0, 0.4, -2.6)
			.rotated(Vector3.UP, yaw), stone, yaw)
		deco_box(Vector3(2.4, 0.18, 0.62), center + Vector3(0, 0.85, -2.6)
			.rotated(Vector3.UP, yaw), _trim, yaw)
	var water := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.4
	cyl.bottom_radius = 2.4
	cyl.height = 0.5
	water.mesh = cyl
	water.material_override = mat(Color(0.3, 0.7, 0.9, 0.85), 0.05, 0.2)
	water.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	add_child(water)
	water.position = center + Vector3(0, 0.3, 0)
	# Tiered center column with a bowl
	solid_box(Vector3(0.6, 1.6, 0.6), center + Vector3(0, 0.8, 0), stone)
	var bowl := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.9
	bm.bottom_radius = 0.5
	bm.height = 0.3
	bowl.mesh = bm
	bowl.material_override = stone
	add_child(bowl)
	bowl.position = center + Vector3(0, 1.55, 0)
	var spray := GPUParticles3D.new()
	spray.amount = 40
	spray.lifetime = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 14.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0, -9.0, 0)
	spray.process_material = pm
	var drop := BoxMesh.new()
	drop.size = Vector3(0.05, 0.12, 0.05)
	var dm := mat(Color(0.75, 0.9, 1.0, 0.7), 0.1)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = dm
	spray.draw_pass_1 = drop
	add_child(spray)
	spray.position = center + Vector3(0, 1.7, 0)

func _market_stalls() -> void:
	# Stalls: posts, scalloped fabric canopy, counter, goods crates, hung sign
	var wood := pbr_mat("planks021", 0.5, Color(0.85, 0.75, 0.6), 0.9)
	for s in [[Vector3(-13, 0, 5), 0.3, ORANGE], [Vector3(13, 0, -5), -0.4, SOLANA_GREEN],
			[Vector3(5, 0, -13), 0.8, SOLANA_PURPLE]]:
		var base := s[0] as Vector3
		var yaw := s[1] as float
		var c := s[2] as Color
		for corner in [Vector3(-1.1, 0, -0.9), Vector3(1.1, 0, -0.9),
				Vector3(-1.1, 0, 0.9), Vector3(1.1, 0, 0.9)]:
			solid_box(Vector3(0.15, 2.2, 0.15),
				base + corner.rotated(Vector3.UP, yaw) + Vector3(0, 1.1, 0), wood, yaw)
		# Two-tone fabric canopy, pitched
		var canopy_a := deco_box(Vector3(2.9, 0.1, 1.25), base + Vector3(0, 2.35, -0.6)
			.rotated(Vector3.UP, yaw), pbr_mat("fabric030", 0.6, c, 0.95), yaw)
		canopy_a.rotation.x = 0.2
		var canopy_b := deco_box(Vector3(2.9, 0.1, 1.25), base + Vector3(0, 2.35, 0.6)
			.rotated(Vector3.UP, yaw), pbr_mat("fabric030", 0.6, c.lightened(0.35), 0.95), yaw)
		canopy_b.rotation.x = -0.2
		# Counter with goods on top
		solid_box(Vector3(1.8, 0.9, 0.9), base + Vector3(0, 0.45, 0), wood, yaw)
		deco_box(Vector3(0.5, 0.3, 0.4), base + Vector3(-0.4, 1.05, 0.1)
			.rotated(Vector3.UP, yaw), mat(c.lightened(0.2), 0.8), yaw)
		deco_box(Vector3(0.4, 0.22, 0.4), base + Vector3(0.45, 1.01, -0.15)
			.rotated(Vector3.UP, yaw), mat(Color(0.8, 0.3, 0.2), 0.8), yaw)
		crate_prop(base + Vector3(1.7, 0, 0.7).rotated(Vector3.UP, yaw), 0.9, yaw,
			Color(0.9, 0.8, 0.65))

func _palms() -> void:
	var trunk := bumpy_mat(Color(0.45, 0.33, 0.2), 0.9, 0.0, 0.7, 3.0)
	var frond := mat(Color(0.2, 0.5, 0.2), 0.8)
	for p in [Vector3(-14, 0, -18), Vector3(14, 0, 18), Vector3(-18, 0, 14),
			Vector3(18, 0, -14), Vector3(6, 0, -20), Vector3(-6, 0, 20)]:
		var h := randf_range(4.5, 6.0)
		var t := StaticBody3D.new()
		t.collision_layer = 1
		add_child(t)
		t.position = p
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.14
		cyl.bottom_radius = 0.22
		cyl.height = h
		mi.mesh = cyl
		mi.material_override = trunk
		mi.position = Vector3(0, h / 2, 0)
		t.add_child(mi)
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.25
		shape.height = h
		col.shape = shape
		col.position = Vector3(0, h / 2, 0)
		t.add_child(col)
		# Stone ring planter at the base
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.75
		rm.bottom_radius = 0.85
		rm.height = 0.35
		ring.mesh = rm
		ring.material_override = _stone
		ring.position = Vector3(0, 0.18, 0)
		t.add_child(ring)
		for i in 6:
			var leaf := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.5, 0.06, 2.2)
			leaf.mesh = lm
			leaf.material_override = frond
			leaf.position = Vector3(0, h + 0.1, 0)
			leaf.rotation.y = TAU * i / 6.0
			leaf.rotation.x = -0.45
			t.add_child(leaf)

func _spawns_and_waypoints() -> void:
	add_spawn(Vector3(-20, 0.2, -20), Vector3.ZERO)
	add_spawn(Vector3(20, 0.2, 20), Vector3.ZERO)
	add_spawn(Vector3(-20, 0.2, 20), Vector3.ZERO)
	add_spawn(Vector3(20, 0.2, -20), Vector3.ZERO)
	waypoints = [
		Vector3(-10, 0.2, -10), Vector3(10, 0.2, 10), Vector3(-10, 0.2, 10),
		Vector3(10, 0.2, -10), Vector3(0, 0.2, -18), Vector3(0, 0.2, 18),
		Vector3(-18, 0.2, 0), Vector3(18, 0.2, 0), Vector3(-5, 0.2, -5),
		Vector3(5, 0.2, 5), Vector3(-16, 0.2, 16), Vector3(16, 0.2, -16),
		# Arcade rooftops + stair approaches
		Vector3(-20, 4.3, -6), Vector3(-20, 4.3, 6), Vector3(20, 4.3, -6),
		Vector3(20, 4.3, 6), Vector3(-20, 0.2, 20), Vector3(20, 0.2, 20),
	]
