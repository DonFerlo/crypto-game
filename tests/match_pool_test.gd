extends Node
## NetMatchPool world isolation: two pool worlds hold a body at the SAME
## coordinates; a ray in each world must hit only that world's body, and
## neither world may leak into the main viewport's world. Run as a scene:
##   godot --headless --path . res://tests/match_pool_test.tscn

func _ready() -> void:
	var a := NetMatchPool.make_isolated_world()
	var b := NetMatchPool.make_isolated_world()
	add_child(a)
	add_child(b)
	_add_box(a, "BoxA")
	_add_box(b, "BoxB")
	# Let the physics server ingest the new spaces/bodies
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hit_a := _ray_hit(a)
	var hit_b := _ray_hit(b)
	var distinct := a.find_world_3d() != b.find_world_3d() \
		and a.find_world_3d() != get_viewport().find_world_3d() \
		and b.find_world_3d() != get_viewport().find_world_3d()
	var ok := hit_a == "BoxA" and hit_b == "BoxB" and distinct
	print("[pool] world A ray hit=%s, world B ray hit=%s, worlds distinct=%s"
		% [hit_a, hit_b, str(distinct)])
	print("[pool] PASS" if ok else "[pool] FAIL")
	get_tree().quit(0 if ok else 1)

func _add_box(vp: SubViewport, body_name: String) -> void:
	var body := StaticBody3D.new()
	body.name = body_name
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE
	col.shape = shape
	body.add_child(col)
	vp.add_child(body)
	body.position = Vector3.ZERO

func _ray_hit(vp: SubViewport) -> String:
	var q := PhysicsRayQueryParameters3D.create(Vector3(0, 0, -5), Vector3(0, 0, 5))
	var res := vp.find_world_3d().direct_space_state.intersect_ray(q)
	return String(res.collider.name) if res else "(miss)"
