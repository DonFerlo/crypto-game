extends Node3D
## Visual check harness for the hidden Foundry Crossing prototype.
## Run windowed: godot --path . res://tests/foundry_shot.tscn

var _map: MapBase
var _camera: Camera3D
var _step := 0
var _wait := 1.2

func _ready() -> void:
	_map = load("res://scripts/maps/foundry_crossing.gd").new()
	add_child(_map)
	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 62.0
	add_child(_camera)

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	match _step:
		0:
			_set_camera(Vector3(35, 30, 42), Vector3.ZERO)
			_wait = 0.6
		1:
			_shoot("/tmp/dv_foundry_overview.png")
			_set_camera(Vector3(-29, 2.4, 0), Vector3(-20, 0.8, 0))
			_wait = 0.6
		2:
			_shoot("/tmp/dv_foundry_tunnel.png")
			_set_camera(Vector3(26, 6.4, -8), Vector3(21, 3.4, -19))
			_wait = 0.6
		3:
			_shoot("/tmp/dv_foundry_factory.png")
			_set_camera(Vector3(-3, 7.2, -20), Vector3(8, 4.5, -27))
			_wait = 0.6
		4:
			_shoot("/tmp/dv_foundry_catwalk.png")
			get_tree().quit()
	_step += 1

func _set_camera(pos: Vector3, target: Vector3) -> void:
	_camera.look_at_from_position(pos, target, Vector3.UP)

func _shoot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[foundry-shot] saved ", path)
