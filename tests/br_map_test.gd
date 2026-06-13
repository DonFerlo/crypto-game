extends Node3D
## Headless BR map invariants. Task 3 exercises a stub kit map; Task 6 points
## `_make_map()` at the real NeonBasin.
## Run: $G --headless --path . res://tests/br_map_test.tscn

var fails := 0

func _make_map() -> BrMapKit:
	return NeonBasin.new()

func _ready() -> void:
	var map := _make_map()
	add_child(map)
	# Navmesh + physics need a few frames to sync with their servers
	for i in 20:
		await get_tree().physics_frame
	_check("loot spawns recorded", map.loot_spawn_points.size() >= 2)
	_check("navmesh has polygons",
		map.nav_region.navigation_mesh.get_polygon_count() > 0)
	_check("water kill plane set", map.kill_y > -10.0 and map.kill_y < 0.0)
	_check("spawn points exist", map.spawn_points.size() >= 1)
	var grounded := 0
	for p: Vector3 in map.loot_spawn_points:
		if _ground_under(map, p):
			grounded += 1
	_check("all loot spawns above ground (%d/%d)"
		% [grounded, map.loot_spawn_points.size()],
		grounded == map.loot_spawn_points.size())
	_check("basin has plenty of loot spawns (got %d)" % map.loot_spawn_points.size(),
		map.loot_spawn_points.size() >= 12)  # raised to 80 in Task 6
	var in_bounds := true
	for p: Vector3 in map.loot_spawn_points:
		if absf(p.x) > map.map_size * 0.5 or absf(p.z) > map.map_size * 0.5:
			in_bounds = false
	_check("loot spawns inside playable square", in_bounds)
	if fails == 0:
		print("[br-map] PASS")
		get_tree().quit(0)
	else:
		print("[br-map] FAIL (%d)" % fails)
		get_tree().quit(1)

func _check(label: String, ok: bool) -> void:
	print("[br-map] %s: %s" % [label, "ok" if ok else "FAIL"])
	if not ok:
		fails += 1

func _ground_under(map: Node3D, p: Vector3) -> bool:
	var space := map.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5,
		p + Vector3.DOWN * 4.0, 1)
	return not space.intersect_ray(q).is_empty()
