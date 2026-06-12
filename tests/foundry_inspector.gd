extends Node3D
## Developer-only map pass: run windowed and walk the hidden prototype map
## with the real DuelPlayer controller.

var _map: MapBase
var _player: DuelPlayer
var _overlay: Label

func _ready() -> void:
	_map = load("res://scripts/maps/foundry_crossing.gd").new()
	add_child(_map)

	_player = DuelPlayer.new()
	_player.name = "DevInspector"
	_player.display_name = "DEV"
	_player.arena = _map
	add_child(_player)
	_player.set_character_model(CharacterFactory.selected())
	_player.respawn(_map.spawn_points[0])

	_build_overlay()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_F2:
				_player.respawn(_map.spawn_points[0])
			KEY_F3:
				_player.global_position = Vector3(-22, 0.2, 0)
			KEY_F4:
				_player.global_position = Vector3(21, 4.2, -18)
			KEY_F5:
				_player.global_position = Vector3(0, 4.7, -27)

func _process(_delta: float) -> void:
	_overlay.text = "FOUNDRY CROSSING DEV PASS\nWASD move  SPACE jump  SHIFT sprint  CTRL/C crouch\nF2 spawn  F3 tunnel  F4 factory roof  F5 catwalk  ESC mouse"

func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_overlay = Label.new()
	_overlay.add_theme_font_size_override("font_size", 16)
	_overlay.add_theme_color_override("font_color", Color(0.82, 1.0, 0.95))
	_overlay.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_overlay.add_theme_constant_override("shadow_offset_x", 2)
	_overlay.add_theme_constant_override("shadow_offset_y", 2)
	_overlay.position = Vector2(16, 14)
	layer.add_child(_overlay)
