extends MapBase
## Hidden prototype map. Visuals come from the Blender-authored GLB; this
## script supplies gameplay collision, spawns, waypoints, pickups, and lighting.

const MAP_SCENE: PackedScene = preload("res://assets/maps/foundry_crossing.glb")

func _ready() -> void:
	name = "FoundryCrossing"
	kill_y = -12.0
	_environment()
	_add_visual_model()
	_collision()
	_pickups()
	_spawns_and_waypoints()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.045, 0.055, 0.065)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.48, 0.54)
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.45, 0.56, 0.62)
	env.fog_density = 0.003
	setup_environment(env, Color(0.78, 0.86, 1.0), 0.85, Vector3(-0.7, -0.55, -0.35))
	add_embers(46.0, Color(1.0, 0.55, 0.16))

func _add_visual_model() -> void:
	var model := MAP_SCENE.instantiate()
	model.name = "BlenderModel"
	add_child(model)
	for n in model.find_children("*", "Camera3D", true, false):
		(n as Camera3D).current = false

func _collision() -> void:
	_perimeter_collision()
	_center_collision()
	_east_factory_collision()
	_west_tunnel_collision()
	_north_catwalk_collision()
	_south_service_collision()
	_cover_collision()

func _pickups() -> void:
	add_pickup(Pickup.Type.OVERDRIVE, Vector3(0, 1.1, 0))
	add_pickup(Pickup.Type.HEALTH, Vector3(21, 4.0, -18))
	add_pickup(Pickup.Type.SHIELD, Vector3(-22, 0.2, 0))
	add_pickup(Pickup.Type.AMMO, Vector3(0, 2.9, 24))

func _spawns_and_waypoints() -> void:
	add_spawn(Vector3(-24, 0.2, 24), Vector3.ZERO)
	add_spawn(Vector3(24, 0.2, -24), Vector3.ZERO)
	add_spawn(Vector3(-24, 0.2, -24), Vector3.ZERO)
	add_spawn(Vector3(24, 0.2, 24), Vector3.ZERO)
	waypoints = [
		Vector3(0, 1.1, 0), Vector3(-14, 0.2, -14), Vector3(14, 0.2, 14),
		Vector3(-14, 0.2, 14), Vector3(14, 0.2, -14), Vector3(0, 0.2, -18),
		Vector3(0, 0.2, 18), Vector3(-20, 0.2, 0), Vector3(20, 0.2, 0),
		Vector3(-27, 0.2, 0), Vector3(-17, 0.2, 0),
		Vector3(21, 0.2, -12), Vector3(21, 0.2, -24), Vector3(21, 4.0, -18),
		Vector3(27, 0.2, -6), Vector3(27, 4.0, -14),
		Vector3(-20, 4.7, -26), Vector3(0, 4.7, -27), Vector3(20, 4.7, -26),
		Vector3(-20, 0.2, -21), Vector3(20, 0.2, -21),
		Vector3(-10, 0.2, 22), Vector3(0, 2.9, 24), Vector3(10, 0.2, 26),
	]

func _perimeter_collision() -> void:
	_col_box(Vector3(64, 1, 64), Vector3(0, -0.5, 0))
	_col_box(Vector3(65, 8, 1.2), Vector3(0, 4, -32))
	_col_box(Vector3(65, 8, 1.2), Vector3(0, 4, 32))
	_col_box(Vector3(1.2, 8, 65), Vector3(-32, 4, 0))
	_col_box(Vector3(1.2, 8, 65), Vector3(32, 4, 0))

func _center_collision() -> void:
	_col_box(Vector3(11, 0.9, 11), Vector3(0, 0.45, 0))
	for c in [[Vector3(-6.8, 0.72, -2.5), 0.35], [Vector3(6.8, 0.72, 2.5), -0.35],
			[Vector3(-2.5, 0.72, 6.8), 0.35], [Vector3(2.5, 0.72, -6.8), -0.35]]:
		_col_box(Vector3(2.8, 1.44, 1.1), c[0], c[1])
	for z in [-13.0, 13.0]:
		_col_box(Vector3(4.2, 2.5, 0.55), Vector3(-3.2, 1.25, z), 0.08)
		_col_box(Vector3(3.0, 1.44, 0.55), Vector3(3.6, 0.72, z), -0.12)

func _east_factory_collision() -> void:
	for x in [17.0, 25.0]:
		_col_box(Vector3(0.55, 3.4, 8), Vector3(x, 1.7, -13))
		_col_box(Vector3(0.55, 3.4, 8), Vector3(x, 1.7, -23))
	_col_box(Vector3(8.6, 3.4, 0.55), Vector3(21, 1.7, -27))
	_col_box(Vector3(8.6, 1.1, 0.55), Vector3(21, 2.85, -9))
	_col_box(Vector3(9, 0.5, 18), Vector3(21, 3.6, -18))
	_col_box(Vector3(2.0, 0.45, 2.4), Vector3(25.8, 3.6, -14.4))
	_col_box(Vector3(9, 1.0, 0.35), Vector3(21, 4.15, -8.8))
	_col_box(Vector3(0.35, 0.9, 17.5), Vector3(16.65, 4.1, -18))
	_stair_collision(Vector3(26.2, 0, -6.0), 0.0, 8, 0.45, 0.95, 2.1)

func _west_tunnel_collision() -> void:
	_col_box(Vector3(14, 0.16, 4.2), Vector3(-22, 0.08, 0))
	_col_box(Vector3(14, 0.35, 4.2), Vector3(-22, 1.55, 0))
	_col_box(Vector3(14, 1.7, 0.35), Vector3(-22, 0.85, -2.15))
	_col_box(Vector3(14, 1.7, 0.35), Vector3(-22, 0.85, 2.15))
	for x in [-28.0, -24.0, -20.0, -16.0]:
		_col_box(Vector3(0.35, 2.3, 0.28), Vector3(x, 1.15, -2.35))
		_col_box(Vector3(0.35, 2.3, 0.28), Vector3(x, 1.15, 2.35))

func _north_catwalk_collision() -> void:
	_col_box(Vector3(38, 0.45, 3.2), Vector3(0, 4.2, -27.4))
	for x in [-17.0, -8.5, 0.0, 8.5, 17.0]:
		_col_box(Vector3(0.42, 4.2, 0.42), Vector3(x, 2.1, -27.4))
	_col_box(Vector3(31.0, 1.0, 0.25), Vector3(0, 4.95, -25.7))
	_col_box(Vector3(38, 1.0, 0.25), Vector3(0, 4.95, -29.1))
	_stair_collision(Vector3(-18.5, 0, -14.8), 0.0, 11, 0.38, 1.0, 2.0)
	_stair_collision(Vector3(18.5, 0, -14.8), 0.0, 11, 0.38, 1.0, 2.0)
	_col_box(Vector3(1.7, 1.4, 1.4), Vector3(-7.5, 4.9, -27.3), 0.3)
	_col_box(Vector3(1.7, 1.4, 1.4), Vector3(8.2, 4.9, -27.3), -0.25)

func _south_service_collision() -> void:
	_col_box(Vector3(18, 2.5, 5), Vector3(0, 1.25, 24))
	_col_box(Vector3(17.5, 0.8, 0.25), Vector3(0, 3.05, 21.35))
	_stair_collision(Vector3(-10.5, 0, 21.5), -PI / 2.0, 5, 0.5, 0.9, 2.0)
	_stair_collision(Vector3(10.5, 0, 26.5), PI / 2.0, 5, 0.5, 0.9, 2.0)

func _cover_collision() -> void:
	for c in [[Vector3(-15, 0.72, -13), 0.4], [Vector3(15, 0.72, 13), 0.4],
			[Vector3(-13, 0.72, 14), -0.4], [Vector3(13, 0.72, -13), -0.4],
			[Vector3(0, 0.72, -18), PI / 2.0], [Vector3(0, 0.72, 18), PI / 2.0]]:
		_col_box(Vector3(3.1, 1.44, 0.65), c[0], c[1])
	for c in [[Vector3(-24, 1.3, -17), 0.2], [Vector3(24, 1.3, 17), 0.2],
			[Vector3(-18, 1.3, 20), 1.0], [Vector3(18, 1.3, -21), 1.0]]:
		_col_box(Vector3(2.3, 2.6, 2.0), c[0], c[1])
	for x in [-11.0, 11.0]:
		_col_cylinder(0.65, 7.0, Vector3(x, 3.5, 0))
	_tall_cover_collision()

func _tall_cover_collision() -> void:
	for c in [
			[Vector3(-9.5, 1.65, 7.8), Vector3(5.4, 3.3, 0.75), 0.58],
			[Vector3(9.5, 1.65, -7.8), Vector3(5.4, 3.3, 0.75), -0.58],
			[Vector3(-4.4, 1.55, -15.6), Vector3(0.85, 3.1, 5.4), -0.18],
			[Vector3(4.4, 1.55, 15.6), Vector3(0.85, 3.1, 5.4), -0.18],
			[Vector3(-16.6, 1.55, 4.8), Vector3(4.2, 3.1, 0.7), 1.05],
			[Vector3(16.6, 1.55, -4.8), Vector3(4.2, 3.1, 0.7), 1.05],
	]:
		_col_box(c[1], c[0], c[2])
	for c in [
			[Vector3(-21.5, 1.75, -10.5), 0.18], [Vector3(21.5, 1.75, 10.5), -0.18],
			[Vector3(-8.5, 1.75, 21.0), -0.3], [Vector3(8.5, 1.75, -21.0), 0.3],
			[Vector3(-22.5, 1.75, 11.5), 0.65], [Vector3(22.5, 1.75, -11.5), -0.65],
	]:
		_col_box(Vector3(3.4, 3.5, 2.4), c[0], c[1])
	for p in [Vector3(-7.4, 1.8, -7.4), Vector3(7.4, 1.8, 7.4),
			Vector3(-1.5, 1.8, 13.0), Vector3(1.5, 1.8, -13.0)]:
		_col_cylinder(1.05, 3.6, p)
	for c in [
			[Vector3(-13.5, 1.65, 0.0), 0.0], [Vector3(13.5, 1.65, 0.0), 0.0],
			[Vector3(0.0, 1.65, -10.2), PI / 2.0], [Vector3(0.0, 1.65, 10.2), PI / 2.0],
	]:
		_col_box(Vector3(2.6, 3.3, 2.0), c[0], c[1])

func _col_box(size: Vector3, pos: Vector3, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "CollisionBox"
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.position = pos
	body.rotation.y = yaw
	return body

func _col_cylinder(radius: float, height: float, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "CollisionCylinder"
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.position = pos
	return body

func _stair_collision(base: Vector3, yaw: float, count: int, rise: float,
		run: float, width: float) -> void:
	var total_rise := count * rise
	var total_run := count * run
	var length := sqrt(total_rise * total_rise + total_run * total_run)
	var body := StaticBody3D.new()
	body.name = "StairRampCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, 0.28, length)
	col.shape = shape
	col.rotation.x = atan2(total_rise, total_run)
	body.add_child(col)
	add_child(body)
	body.position = base + Vector3(0, total_rise * 0.5 - 0.1, -total_run * 0.5).rotated(Vector3.UP, yaw)
	body.rotation.y = yaw
