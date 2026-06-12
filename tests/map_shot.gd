extends Node3D
## Visual check harness for any arena map: overview + two eye-level shots.
## Run windowed: DUELVERSE_MAP=neon|sky|solar|icy|lava|foundry \
##   godot --path . res://tests/map_shot.tscn

const MAPS := {
	"neon": "res://scripts/maps/neon_city.gd",
	"sky": "res://scripts/maps/sky_platform.gd",
	"solar": "res://scripts/maps/solar_courtyard.gd",
	"icy": "res://scripts/maps/icy_outpost.gd",
	"lava": "res://scripts/maps/lava_pit.gd",
	"foundry": "res://scripts/maps/foundry_crossing.gd",
}

var _map_id := "neon"
var _camera: Camera3D
var _step := 0
var _wait := 1.5

func _ready() -> void:
	var env_map := OS.get_environment("DUELVERSE_MAP")
	if env_map in MAPS:
		_map_id = env_map
	var map: MapBase = load(MAPS[_map_id]).new()
	add_child(map)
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
			_set_camera(Vector3(30, 26, 36), Vector3.ZERO)
			_wait = 0.6
		1:
			_shoot("overview")
			_set_camera(Vector3(-20, 1.7, -20), Vector3(0, 1.2, 0))
			_wait = 0.6
		2:
			_shoot("eye_sw")
			_set_camera(Vector3(18, 1.7, 6), Vector3(-10, 1.6, -10))
			_wait = 0.6
		3:
			_shoot("eye_e")
			get_tree().quit()
	_step += 1

func _set_camera(pos: Vector3, target: Vector3) -> void:
	_camera.look_at_from_position(pos, target, Vector3.UP)

func _shoot(label: String) -> void:
	var path := "/tmp/dv_map_%s_%s.png" % [_map_id, label]
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[map-shot] saved ", path)
