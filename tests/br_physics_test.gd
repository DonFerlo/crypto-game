extends Node3D
## Headless BR physics check: fall-damage table + drop/glide state machine.
## Run as a SCENE: $G --headless --path . res://tests/br_physics_test.tscn

var fails := 0

func _ready() -> void:
	_build_ground()
	await _test_fall_damage()
	await _test_drop_glide()
	if fails == 0:
		print("[br-phys] PASS")
		get_tree().quit(0)
	else:
		print("[br-phys] FAIL (%d)" % fails)
		get_tree().quit(1)

func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(400, 1, 400)
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.position = Vector3(0, -0.5, 0)

func _make_player() -> DuelPlayer:
	var p := DuelPlayer.new()
	p.is_bot = true
	p.control_mode = DuelPlayer.ControlMode.DRIVEN
	add_child(p)
	return p

func _check(label: String, ok: bool) -> void:
	print("[br-phys] %s: %s" % [label, "ok" if ok else "FAIL"])
	if not ok:
		fails += 1

## Drop a player from `h` meters, wait for landing, return damage taken.
func _drop_from(p: DuelPlayer, h: float, crouch := false) -> float:
	p.health = p.max_health
	p.shield = 0.0
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(randf_range(-50, 50), h, randf_range(-50, 50))
	p.intent_crouch = crouch
	for i in 600:
		await get_tree().physics_frame
		if p.is_on_floor() and absf(p.velocity.y) < 0.1:
			break
	# settle a frame so landing logic ran
	await get_tree().physics_frame
	return p.max_health - p.health

func _test_fall_damage() -> void:
	var p := _make_player()
	p.fall_damage_enabled = true
	var d3 := await _drop_from(p, 3.0)
	_check("3m fall no damage (got %.1f)" % d3, d3 == 0.0)
	var d10 := await _drop_from(p, 10.0)
	_check("10m fall damages (got %.1f)" % d10, d10 > 5.0 and d10 < 70.0)
	var d40 := await _drop_from(p, 40.0)
	_check("40m fall capped at 70 (got %.1f)" % d40, absf(d40 - 70.0) < 0.01)
	_check("max fall never lethal", p.alive)
	var dc := await _drop_from(p, 10.0, true)
	_check("crouch-land halves (%.1f vs %.1f)" % [dc, d10],
		dc < d10 * 0.6 and dc > 0.0)
	# Gate: same fall with the flag off does nothing
	p.fall_damage_enabled = false
	var doff := await _drop_from(p, 40.0)
	_check("flag off -> no damage (got %.1f)" % doff, doff == 0.0)
	p.queue_free()

func _test_drop_glide() -> void:
	var p := _make_player()
	p.fall_damage_enabled = true
	p.health = p.max_health
	p.shield = 0.0
	p.start_drop(Vector3(0, 150, 0))
	_check("start_drop -> DROPPING", p.move_state == DuelPlayer.MoveState.DROPPING)
	var saw_glide := false
	var glide_fall_ok := true
	var deploy_height := -1.0
	for i in 60 * 60:
		await get_tree().physics_frame
		if p.move_state == DuelPlayer.MoveState.GLIDING:
			if not saw_glide:
				deploy_height = p.global_position.y
			saw_glide = true
			if -p.velocity.y > DuelPlayer.GLIDE_FALL_SPEED + 1.0:
				glide_fall_ok = false
		if p.move_state == DuelPlayer.MoveState.NORMAL and p.is_on_floor():
			break
	_check("glide deployed", saw_glide)
	_check("deployed near 30m (at %.1f)" % deploy_height,
		deploy_height > 20.0 and deploy_height < 40.0)
	_check("glide descent clamped", glide_fall_ok)
	_check("landed back to NORMAL", p.move_state == DuelPlayer.MoveState.NORMAL)
	_check("no damage from glide landing", p.health == p.max_health)
	# Steering: drop again, hold forward, expect horizontal travel
	p.look_yaw = 0.0
	p.start_drop(Vector3(0, 120, 0))
	p.intent_move = Vector2(0, -1)  # forward
	var start_z := p.global_position.z
	for i in 90:
		await get_tree().physics_frame
	_check("freefall steerable", absf(p.global_position.z - start_z) > 5.0)
	p.intent_move = Vector2.ZERO
	# Weapons locked while airborne
	_check("weapons locked in drop", not p.weapons.try_fire())
	p.queue_free()
