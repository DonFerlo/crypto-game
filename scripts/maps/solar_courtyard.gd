class_name SolarCourtyard
extends MapBase
## "SOLAR COURTYARD — Clean sightlines. Mid-range duels."
## Sunlit concrete plaza, central Solana monument, palm trees, orange accents.

const SOLANA_GREEN := Color(0.08, 0.94, 0.65)
const SOLANA_PURPLE := Color(0.6, 0.35, 1.0)
const ORANGE := Color(0.95, 0.55, 0.15)

func _ready() -> void:
	_environment()
	_ground()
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
	var concrete := pbr_mat("pavingstones070", 0.3, Color(0.95, 0.93, 0.88), 0.95)
	solid_box(Vector3(52, 1, 52), Vector3(0, -0.5, 0), concrete)
	# Tile seams
	var seam := mat(Color(0.45, 0.43, 0.4), 0.9)
	for i in range(-2, 3):
		deco_box(Vector3(48, 0.02, 0.15), Vector3(0, 0.012, i * 10.0), seam)
		deco_box(Vector3(0.15, 0.02, 48), Vector3(i * 10.0, 0.012, 0), seam)
	# Perimeter walls with orange trim
	var wall := pbr_mat("concrete034", 0.28, Color(0.92, 0.9, 0.85), 0.95)
	for side in 4:
		var yaw := side * PI / 2
		var offset := Vector3(0, 0, -26).rotated(Vector3.UP, yaw)
		solid_box(Vector3(53, 6, 1), offset + Vector3(0, 3, 0), wall, yaw)
		deco_box(Vector3(53, 0.3, 1.05), offset + Vector3(0, 6.1, 0), mat(ORANGE, 0.6), yaw)

func _monument() -> void:
	# The big SOL banner tower from the key art
	var concrete := pbr_mat("concrete034", 0.3, Color(0.88, 0.86, 0.82), 0.95)
	solid_box(Vector3(6, 12, 2), Vector3(0, 6, 0), concrete)
	deco_box(Vector3(6.2, 0.4, 2.2), Vector3(0, 12.2, 0), mat(ORANGE, 0.6))
	var banner := mat(Color(0.07, 0.09, 0.16), 0.5)
	deco_box(Vector3(4.6, 8, 0.2), Vector3(0, 6.4, -1.15), banner)
	deco_box(Vector3(4.6, 8, 0.2), Vector3(0, 6.4, 1.15), banner)
	# Solana gradient bars + SOL text on both faces
	for z in [-1.3, 1.3]:
		var yaw := 0.0 if z < 0 else PI
		deco_box(Vector3(2.6, 0.5, 0.05), Vector3(0, 9.2, z), glow(SOLANA_GREEN, 1.8))
		deco_box(Vector3(2.6, 0.5, 0.05), Vector3(0, 8.4, z), glow(SOLANA_PURPLE, 1.8))
		deco_box(Vector3(2.6, 0.5, 0.05), Vector3(0, 7.6, z), glow(Color(0.3, 0.6, 1.0), 1.8))
		neon_sign("SOL", Vector3(0, 5.6, z), Color.WHITE, 280, yaw)

func _cover() -> void:
	var crate_o := pbr_mat("corrugatedsteel005", 0.5, Color(1.0, 0.6, 0.2), 0.7, 0.3)
	var crate_w := pbr_mat("planks021", 0.5, Color(1.0, 0.92, 0.8), 0.95)
	var concrete := pbr_mat("concrete034", 0.3, Color(0.88, 0.86, 0.82), 0.95)
	# Low planters / blocks giving mid-range angles
	for s in [[Vector3(-10, 0.7, -10), 0.2], [Vector3(10, 0.7, 10), 0.2],
			[Vector3(-10, 0.7, 10), -0.3], [Vector3(10, 0.7, -10), -0.3]]:
		solid_box(Vector3(3.2, 1.4, 1.6), s[0], concrete, s[1])
	# Crate stacks
	for c in [Vector3(-16, 0.75, 2), Vector3(16, 0.75, -2), Vector3(3, 0.75, -16),
			Vector3(-3, 0.75, 16)]:
		solid_box(Vector3(1.5, 1.5, 1.5), c, crate_w, randf() * 0.5)
		solid_box(Vector3(1.2, 1.2, 1.2),
			c + Vector3(1.3, -0.15, 0.4), crate_o, randf() * 0.5)
	# Side arcades (covered walkways)
	for x in [-20.0, 20.0]:
		for z in [-8.0, 0.0, 8.0]:
			solid_box(Vector3(1.0, 3.6, 1.0), Vector3(x, 1.8, z), concrete)
		solid_box(Vector3(2.4, 0.5, 20), Vector3(x, 3.85, 0), concrete)

func _cover_pass() -> void:
	# Density pass: hedges are stand-and-shoot-over mid cover, planter benches
	# are low cover, pillar pairs anchor the quadrants as full cover.
	var hedge := mat(Color(0.22, 0.45, 0.2), 0.9)
	var stone := pbr_mat("concrete034", 0.35, Color(0.85, 0.83, 0.78), 0.95)
	var wood := pbr_mat("planks021", 0.5, Color(0.85, 0.75, 0.6), 0.9)
	for h in [[Vector3(-8, 0, 5), 1.3], [Vector3(8, 0, -5), 1.3],
			[Vector3(-5, 0, -12), 0.4], [Vector3(5, 0, 12), 0.4],
			[Vector3(-14, 0, 7), 0.0], [Vector3(14, 0, -7), 0.0]]:
		cover_mid(h[0], h[1], hedge, 3.2)
		# Stone planter base under each hedge
		solid_box(Vector3(3.4, 0.35, 0.8),
			(h[0] as Vector3) + Vector3(0, 0.175, 0), stone, h[1])
	# Benches around the fountain plaza
	for b in [[Vector3(0, 0, 10.2), 0.0], [Vector3(-4.2, 0, 14), PI / 2],
			[Vector3(4.2, 0, 14), PI / 2]]:
		cover_low(b[0], b[1], wood, 2.0)
	# Freestanding colonnade pillar pairs: full cover anchors mid-quadrant
	for p in [Vector3(-14, 0, -6), Vector3(14, 0, 6), Vector3(-6, 0, -14)]:
		solid_box(Vector3(1.0, 2.8, 1.0), p + Vector3(0, 1.4, 0), stone)
		deco_box(Vector3(1.2, 0.25, 1.2), p + Vector3(0, 2.9, 0), mat(ORANGE, 0.6))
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
	var concrete := pbr_mat("concrete034", 0.3, Color(0.88, 0.86, 0.82), 0.95)
	for x: float in [-20.0, 20.0]:
		stair_steps(Vector3(x, 0, 18.4), 0.0, 8, 0.52, 0.95, 2.0, concrete)
		# Inner railing with orange trim
		var inner := x - signf(x) * 1.1
		solid_box(Vector3(0.2, 0.7, 20), Vector3(inner, 4.45, 0), concrete)
		deco_box(Vector3(0.24, 0.1, 20), Vector3(inner, 4.85, 0), mat(ORANGE, 0.6))

func _fountain() -> void:
	# Plaza fountain: octagonal basin, glassy water, light spray
	var stone := pbr_mat("concrete034", 0.35, Color(0.85, 0.83, 0.78), 0.95)
	var center := Vector3(0, 0, 14)
	for i in 8:
		var yaw := i * PI / 4
		solid_box(Vector3(2.3, 0.8, 0.5), center + Vector3(0, 0.4, -2.6)
			.rotated(Vector3.UP, yaw), stone, yaw)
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
	solid_box(Vector3(0.6, 1.6, 0.6), center + Vector3(0, 0.8, 0), stone)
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
	var wood := pbr_mat("planks021", 0.5, Color(0.85, 0.75, 0.6), 0.9)
	for s in [[Vector3(-13, 0, 5), 0.3, ORANGE], [Vector3(13, 0, -5), -0.4, SOLANA_GREEN],
			[Vector3(5, 0, -13), 0.8, SOLANA_PURPLE]]:
		var base := s[0] as Vector3
		var yaw := s[1] as float
		for corner in [Vector3(-1.1, 0, -0.9), Vector3(1.1, 0, -0.9),
				Vector3(-1.1, 0, 0.9), Vector3(1.1, 0, 0.9)]:
			solid_box(Vector3(0.15, 2.2, 0.15),
				base + corner.rotated(Vector3.UP, yaw) + Vector3(0, 1.1, 0), wood, yaw)
		deco_box(Vector3(2.8, 0.12, 2.2), base + Vector3(0, 2.3, 0), mat(s[2], 0.7), yaw)
		solid_box(Vector3(1.8, 0.9, 0.9), base + Vector3(0, 0.45, 0), wood, yaw)

func _palms() -> void:
	var trunk := mat(Color(0.45, 0.33, 0.2), 0.9)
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
