extends Node3D
## Headless BR-2 logic checks: zone, inventory mode, loot roll.
## Run: $G --headless --path . res://tests/br_loop_test.tscn

var fails := 0

func _check(label: String, ok: bool) -> void:
	print("[br-loop] %s: %s" % [label, "ok" if ok else "FAIL"])
	if not ok:
		fails += 1

func _ready() -> void:
	await _test_zone()
	if fails == 0:
		print("[br-loop] PASS")
		get_tree().quit(0)
	else:
		print("[br-loop] FAIL (%d)" % fails)
		get_tree().quit(1)

func _test_zone() -> void:
	var zone := BrZone.new()
	add_child(zone)
	zone.set_physics_process(false)  # stepped manually below
	zone.start(BrConfig.mini(), 42)
	_check("zone starts covering map", zone.radius >= 140.0)
	var total := 0.0
	while not zone.finished and total < 300.0:
		zone._physics_process(1.0 / 60.0)
		total += 1.0 / 60.0
	_check("zone finishes inside table time (%.0fs)" % total,
		zone.finished and total < 230.0)
	_check("zone collapsed to zero", zone.radius < 1.0)
	# Damage tick: fighter outside loses health at dps
	var zone2 := BrZone.new()
	add_child(zone2)
	zone2.set_physics_process(false)
	zone2.start(BrConfig.mini(), 7)
	var f := DuelPlayer.new()
	f.is_bot = true
	f.control_mode = DuelPlayer.ControlMode.DRIVEN
	add_child(f)
	f.set_physics_process(false)
	f.global_position = Vector3(500, 0, 0)  # far outside
	f.shield = 0.0
	zone2.fighters = [f]
	for i in 61 * 3:
		zone2._physics_process(1.0 / 60.0)
	_check("zone ticks damage outside (hp=%.0f)" % f.health,
		f.health <= 100.0 - 3.0)
	f.queue_free()
