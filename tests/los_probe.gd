extends Node3D
## Objective line-of-sight audit for TropicAtoll (the user's #1 complaint: two
## players must NOT see each other across the map). Builds the map, then raycasts
## eye-to-eye (1.6m) between every spawn pair against world collision (layer 1).
## A clear long-range ray = a sniping lane that shouldn't exist.
## Run: $G --headless --path . res://tests/los_probe.tscn

const EYE := 1.6


func _ready() -> void:
	var map: BrMapKit = load("res://scripts/maps/br/tropic_atoll.gd").new()
	add_child(map)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var spawns: Array = []
	for t in map.spawn_points:
		spawns.append((t as Transform3D).origin + Vector3(0, EYE, 0))
	var pairs := 0
	var clear := 0
	var clear_long := 0
	var worst := 0.0
	for i in spawns.size():
		for j in range(i + 1, spawns.size()):
			pairs += 1
			var a: Vector3 = spawns[i]
			var b: Vector3 = spawns[j]
			var dist := a.distance_to(b)
			var q := PhysicsRayQueryParameters3D.create(a, b, 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				clear += 1
				if dist > 60.0:
					clear_long += 1
					worst = maxf(worst, dist)
					print("[los] CLEAR LANE %.0fm between spawn %d and %d" % [dist, i, j])
	print("[los] %d spawn pairs: %d clear, %d clear & long(>60m). worst clear lane=%.0fm"
		% [pairs, clear, clear_long, worst])
	print("[los] %s" % ("PASS — no long cross-map sightlines" if clear_long == 0
		else "FAIL — %d cross-map sniping lanes" % clear_long))
	get_tree().quit()
