extends Node3D
## Headless collision probe for TropicAtoll: spawns bare capsule bodies (player
## collision_mask = 1|2) and shoves each toward a structure, reporting whether it
## was blocked. No character model, so it's independent of the penguin glb.
## Run: $G --headless --path . res://tests/collision_probe.tscn

var tests: Array = []
var map: BrMapKit


func _ready() -> void:
	map = load("res://scripts/maps/br/tropic_atoll.gd").new()
	add_child(map)
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Test every POI/structure type. POIs sit at _dir(deg)*56, seated on terrain,
	# so sample at the seated floor height + 1m and shove into the structure.
	_at_poi("longhouse_wall", 30.0, Vector3(0, 1.0, 0), Vector3(8, 0, 0))
	_at_poi("village_hut", 90.0, Vector3(-8, 1.0, -3), Vector3(0, 0, -8))
	_at_poi("camp_tent", 150.0, Vector3(-7, 1.0, -4), Vector3(0, 0, -6))
	_at_poi("stilt_deck", 210.0, Vector3(-6, 1.2, 0), Vector3(-8, 0, 0))
	_at_poi("tower_deck", 270.0, Vector3(0, 6.5, 0), Vector3(0, -8, 0))
	_at_poi("market_palapa", 330.0, Vector3(0, 4.0, 0), Vector3(0, -8, 0))
	# Hut roof + central massif wall + a ridge.
	var hut := _dir(30.0) * 56.0
	_probe("hut_roof", Vector3(hut.x, map.ground_y(hut.x, hut.z) + 6.0, hut.z), Vector3(0, -8, 0))
	_probe("massif_wall", Vector3(16, map.ground_y(16, 0) + 1.5, 0), Vector3(12, 0, 0))
	var rd := _dir(60.0)
	_probe("ridge", rd * 30.0 + Vector3(0, 1.0, 0), rd * 12.0)
	# Temple summit (massif top ~8.7): roof is ~4.4m above, totem ~1.4m above.
	# Push UP into the roof, and sideways into the totem.
	_probe("temple_roof", Vector3(0, 11.0, 0), Vector3(0, 8, 0))
	_probe("temple_totem", Vector3(2.5, 10.6, 0), Vector3(-8, 0, 0))
	_report()


func _dir(deg: float) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(sin(a), 0, cos(a))


## Probe at a POI: `local` is offset from the POI floor center (seated on terrain).
func _at_poi(label: String, deg: float, local: Vector3, push: Vector3) -> void:
	var c := _dir(deg) * 56.0
	var floor_y := map.ground_y(c.x, c.z)
	_probe(label, Vector3(c.x + local.x, floor_y + local.y, c.z + local.z), push)


func _probe(label: String, start: Vector3, push: Vector3) -> void:
	var body := CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1 | 2
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.55
	col.shape = cap
	body.add_child(col)
	add_child(body)
	body.global_position = start
	tests.append({"label": label, "body": body, "start": start, "push": push})


func _report() -> void:
	# Drive each body toward its target for ~40 physics frames.
	for i in 40:
		for t in tests:
			var b: CharacterBody3D = t.body
			b.velocity = (t.push as Vector3).normalized() * 9.0
			b.move_and_slide()
		await get_tree().physics_frame
	for t in tests:
		var b: CharacterBody3D = t.body
		var intended: Vector3 = t.push
		var moved := b.global_position - (t.start as Vector3)
		# Projection of actual movement onto the push direction.
		var along := moved.dot(intended.normalized())
		var want := intended.length()
		var blocked := along < want * 0.6
		print("[collide] %-16s pushed %.0fm, moved %.1fm along axis -> %s"
			% [t.label, want, along, "BLOCKED (solid)" if blocked else "PHASED THROUGH"])
	get_tree().quit()
