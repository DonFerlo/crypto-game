extends Node3D
## Headless collision probe: spawns bare capsule bodies (player collision_mask =
## 1|2) and shoves each toward a structure, reporting whether it was blocked. No
## character model, so it's independent of the penguin glb.
##   DUELVERSE_BR_MAP=atoll|archipelago $G --headless --path . res://tests/collision_probe.tscn

const MAPS := {
	"atoll": "res://scripts/maps/br/tropic_atoll.gd",
	"archipelago": "res://scripts/maps/br/duelverse_archipelago.gd",
}

var tests: Array = []
var map: BrMapKit


func _ready() -> void:
	var which := OS.get_environment("DUELVERSE_BR_MAP")
	if which not in MAPS:
		which = "atoll"
	map = load(MAPS[which]).new()
	add_child(map)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if which == "archipelago":
		_probe_archipelago()
	else:
		_probe_atoll()
	_report()


func _probe_atoll() -> void:
	# Test every POI/structure type. POIs sit at _dir(deg)*56, seated on terrain.
	_at_poi("longhouse_wall", 30.0, 56.0, Vector3(0, 1.0, 0), Vector3(8, 0, 0))
	_at_poi("village_hut", 90.0, 56.0, Vector3(-8, 1.0, -3), Vector3(0, 0, -8))
	_at_poi("camp_tent", 150.0, 56.0, Vector3(-7, 1.0, -4), Vector3(0, 0, -6))
	_at_poi("stilt_deck", 210.0, 56.0, Vector3(-6, 1.2, 0), Vector3(-8, 0, 0))
	_at_poi("tower_deck", 270.0, 56.0, Vector3(0, 6.5, 0), Vector3(0, -8, 0))
	_at_poi("market_palapa", 330.0, 56.0, Vector3(0, 4.0, 0), Vector3(0, -8, 0))
	var hut := _dir(30.0) * 56.0
	_probe("hut_roof", Vector3(hut.x, map.ground_y(hut.x, hut.z) + 6.0, hut.z), Vector3(0, -8, 0))
	_probe("massif_wall", Vector3(16, map.ground_y(16, 0) + 1.5, 0), Vector3(12, 0, 0))
	var rd := _dir(60.0)
	_probe("ridge", rd * 30.0 + Vector3(0, 1.0, 0), rd * 12.0)
	_probe("temple_roof", Vector3(0, 11.0, 0), Vector3(0, 8, 0))
	_probe("temple_totem", Vector3(2.5, 10.6, 0), Vector3(-8, 0, 0))


## Archipelago district centers (mirror duelverse_archipelago.gd _districts).
func _probe_archipelago() -> void:
	var grove := Vector3(0, 0, 0)
	var peak := Vector3(-120, 0, -120)
	var volcano := Vector3(125, 0, -120)
	var solar := Vector3(125, 0, 85)
	var town := Vector3(-132, 0, -8)
	var harbor := Vector3(-108, 0, 128)
	var canyon := Vector3(118, 0, 122)
	_at_center("grove_rotunda", grove, Vector3(0, 5.2, 0), Vector3(0, -8, 0))  # roof from above
	_at_center("volcano_terrace", volcano, Vector3(20, 1.5, 0), Vector3(-10, 0, 0))
	_at_center("solar_structure", solar, Vector3(0, 1.5, 0), Vector3(8, 0, 0))
	_at_center("town_house", town, Vector3(-16, 1.0, -14), Vector3(8, 0, 6))
	_at_center("harbor_deck", harbor, Vector3(0, 2.6, 8), Vector3(0, -8, 0))   # stand on deck
	_at_center("harbor_warehouse", harbor, Vector3(-8, 2.5, 0), Vector3(0, 0, -8))
	_at_center("canyon_ringwall", canyon, Vector3(0, 1.5, -18), Vector3(0, 0, 8))
	_at_center("canyon_drum_cap", canyon, Vector3(0, 5.0, 0), Vector3(0, -8, 0))  # was deco cap
	_at_center("peak_lookout", peak, Vector3(0, 1.5, 18), Vector3(0, 0, -8))


func _dir(deg: float) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(sin(a), 0, cos(a))


## Probe at a POI on a radial: `local` is offset from the POI floor center.
func _at_poi(label: String, deg: float, radius: float, local: Vector3, push: Vector3) -> void:
	_at_center(label, _dir(deg) * radius, local, push)


## Probe relative to a district center (seated on terrain at that XZ).
func _at_center(label: String, center: Vector3, local: Vector3, push: Vector3) -> void:
	var floor_y := map.ground_y(center.x, center.z)
	_probe(label, Vector3(center.x + local.x, floor_y + local.y, center.z + local.z), push)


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
