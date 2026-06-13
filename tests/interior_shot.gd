extends Node3D
## Visual check for furnished interiors: eye-level shots inside the Neon Core
## shop, Foundry warehouse (both on Neon Basin), and the Icy Outpost building.
## Run windowed: godot --path . res://tests/interior_shot.tscn -> /tmp/dv_int_*.png

var _camera: Camera3D
var _step := 0
var _wait := 2.5
var _map: Node3D

func _ready() -> void:
	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 70.0
	add_child(_camera)
	_map = load("res://scripts/maps/br/neon_basin.gd").new()
	add_child(_map)

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	match _step:
		0:
			# Inside shop 1 (district center origin, shop at (-12, 0, 10.8))
			_camera.look_at_from_position(Vector3(-12, 1.6, 13.5), Vector3(-13, 1.1, 8.5), Vector3.UP)
			_wait = 0.6
		1:
			_shoot("shop")
			# Warehouse interior (Foundry Yard at (-60,0,-55), w offset (-6.3,-5.4))
			_camera.look_at_from_position(Vector3(-66.3, 1.7, -55.5), Vector3(-66.3, 1.4, -63), Vector3.UP)
			_wait = 0.6
		2:
			_shoot("warehouse")
			_map.queue_free()
			_map = load("res://scripts/maps/icy_outpost.gd").new()
			add_child(_map)
			_wait = 2.5
		3:
			# Inside the outpost looking from the back wall toward the door
			_camera.look_at_from_position(Vector3(1.5, 1.6, 22.8), Vector3(-0.5, 1.0, 16), Vector3.UP)
			_wait = 0.6
		4:
			_shoot("outpost")
			get_tree().quit()
	_step += 1

func _shoot(label: String) -> void:
	var path := "/tmp/dv_int_%s.png" % label
	get_viewport().get_texture().get_image().save_png(path)
	print("[int-shot] saved ", path)
