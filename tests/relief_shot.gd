extends Node3D
## Screenshot harness for the relief demo: overview + eye-level stills.
## Run windowed: godot --path . res://tests/relief_shot.tscn -> /tmp/dv_relief_*.png

var _camera: Camera3D
var _step := 0
var _wait := 2.0

func _ready() -> void:
	add_child(load("res://tests/relief_demo.gd").new())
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
			_camera.look_at_from_position(Vector3(55, 45, 70), Vector3(0, 2, 0), Vector3.UP)
			_wait = 0.6
		1:
			_shoot("overview")
			_camera.look_at_from_position(Vector3(-30, 6.5, 35), Vector3(0, 6, -5), Vector3.UP)
			_wait = 0.6
		2:
			_shoot("hill")
			_camera.look_at_from_position(Vector3(4, 2.3, 22), Vector3(-5, 4, -10), Vector3.UP)
			_wait = 0.6
		3:
			_shoot("street")
			get_tree().quit()
	_step += 1

func _shoot(label: String) -> void:
	var path := "/tmp/dv_relief_%s.png" % label
	get_viewport().get_texture().get_image().save_png(path)
	print("[relief-shot] saved ", path)
