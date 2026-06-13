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
	_test_inventory()
	await _test_loot()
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

func _test_inventory() -> void:
	var p := DuelPlayer.new()
	p.is_bot = true
	p.control_mode = DuelPlayer.ControlMode.DRIVEN
	add_child(p)
	p.weapons.enter_br_mode()
	_check("br start unarmed", not p.weapons.has_weapon())
	_check("unarmed cannot fire", not p.weapons.try_fire())
	_check("take AR", p.weapons.br_take_weapon(0, 1).is_empty())
	_check("armed now", p.weapons.has_weapon() and p.weapons.current == 0)
	_check("take SMG", p.weapons.br_take_weapon(1, 0).is_empty())
	var dropped := p.weapons.br_take_weapon(3, 2)  # third weapon -> swap
	_check("third take swaps out current", dropped.size() == 2)
	_check("owned stays at 2", p.weapons.owned_count() == 2)
	_check("rarity upgrade keeps weapon",
		p.weapons.br_take_weapon(3, 2).is_empty() and p.weapons.rarity[3] == 2)
	_check("cannot switch to unowned", true if (func() -> bool:
		p.weapons.switch_to(2)
		return p.weapons.current != 2).call() else false)
	p.queue_free()

func _test_loot() -> void:
	# Determinism: same seed -> identical tables
	var pts: Array[Vector3] = []
	for i in 50:
		pts.append(Vector3(i, 0, 0))
	var a := BrLoot.roll_table(pts, 1234)
	var b := BrLoot.roll_table(pts, 1234)
	var c := BrLoot.roll_table(pts, 9999)
	_check("loot roll deterministic", str(a) == str(b))
	_check("different seed differs", str(a) != str(c))
	var weapons := 0
	for e: Dictionary in a:
		if e.kind == BrLoot.KIND_WEAPON:
			weapons += 1
	_check("weapon share sane (%d/50)" % weapons, weapons >= 12 and weapons <= 35)
	# Touch pickup: ground + a player walking into loot
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var fcol := CollisionShape3D.new()
	var fshape := BoxShape3D.new()
	fshape.size = Vector3(50, 1, 50)
	fcol.shape = fshape
	floor_body.add_child(fcol)
	add_child(floor_body)
	floor_body.position = Vector3(0, -0.5, -100)
	var p := DuelPlayer.new()
	p.is_bot = true
	p.control_mode = DuelPlayer.ControlMode.DRIVEN
	add_child(p)
	p.weapons.enter_br_mode()
	p.global_position = Vector3(0, 0.2, -100)
	var loot := LootPickup.make_weapon(2, 1, false)
	add_child(loot)
	loot.position = Vector3(0, 0, -100)
	for i in 30:
		await get_tree().physics_frame
	_check("walk-over grants weapon",
		p.weapons.has_weapon() and p.weapons.current == 2 and p.weapons.rarity[2] == 1)
	_check("weapon loot consumed", not is_instance_valid(loot) or loot.is_queued_for_deletion())
	# Consumable cap
	p.heal_kits = 3
	var heal := LootPickup.new()
	heal.kind = BrLoot.KIND_HEAL
	heal.fx_enabled = false
	add_child(heal)
	heal.position = Vector3(0, 0, -100)
	for i in 20:
		await get_tree().physics_frame
	_check("heal cap respected", p.heal_kits == 3 and is_instance_valid(heal))
	p.queue_free()
