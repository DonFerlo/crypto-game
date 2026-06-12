extends Node
## Headless traversal sanity test for the hidden Foundry Crossing prototype.

var _map: MapBase
var _player: DuelPlayer

func _ready() -> void:
	Engine.max_fps = 0
	_map = load("res://scripts/maps/foundry_crossing.gd").new()
	add_child(_map)
	_player = DuelPlayer.new()
	_player.name = "AccessTester"
	_player.arena = _map
	add_child(_player)
	_player.set_character_model(CharacterFactory.selected())
	await get_tree().physics_frame

	var ok := true
	ok = await _route("crouch tunnel", Vector3(-29, 0.2, 0), Vector3(-15.5, 0.2, 0), true, 5.5) and ok
	ok = await _route("catwalk stairs", Vector3(-18.5, 0.2, -14.0), Vector3(-18.5, 4.2, -25.7), false, 8.0) and ok
	ok = await _route("catwalk deck", Vector3(-18.5, 4.25, -25.7), Vector3(-18.5, 4.45, -27.4), false, 3.0) and ok
	ok = await _route("factory roof stairs", Vector3(26.2, 0.2, -5.5), Vector3(26.2, 3.85, -13.5), false, 6.5) and ok
	ok = await _route("factory roof deck", Vector3(25.8, 3.85, -14.4), Vector3(21, 3.95, -18), false, 4.5) and ok
	if ok:
		print("[foundry-access] PASS")
	else:
		print("[foundry-access] FAIL")
	get_tree().quit(0 if ok else 1)

func _route(label: String, start: Vector3, target: Vector3, crouch: bool,
		limit: float) -> bool:
	_player.global_position = start
	_player.velocity = Vector3.ZERO
	_player.intent_crouch = crouch
	_player.intent_sprint = not crouch
	_player.intent_jump = false
	await get_tree().physics_frame
	var elapsed := 0.0
	while elapsed < limit:
		var flat := Vector2(target.x - _player.global_position.x, target.z - _player.global_position.z)
		var dist := flat.length()
		if dist < 0.85 and absf(_player.global_position.y - target.y) < 1.0:
			_player.intent_move = Vector2.ZERO
			_player.intent_sprint = false
			_player.intent_crouch = false
			print("[foundry-access] %s ok at %s" % [label, _player.global_position])
			return true
		var dir := target - _player.global_position
		_player.look_yaw = atan2(-dir.x, -dir.z)
		_player.intent_move = Vector2(0, -1)
		_player.intent_crouch = crouch
		_player.intent_sprint = not crouch
		await get_tree().physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
	_player.intent_move = Vector2.ZERO
	_player.intent_sprint = false
	_player.intent_crouch = false
	print("[foundry-access] %s blocked at %s target %s" % [label, _player.global_position, target])
	return false
