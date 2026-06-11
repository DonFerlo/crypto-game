extends Node
## Visual check harness: renders the menu and both maps, saving PNGs to /tmp.
## Run windowed (rendering required): godot --path . res://tests/screenshot_test.tscn

var step := 0
var wait := 2.0
var current: Node

func _process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	match step:
		0:
			_show("res://scenes/main_menu.tscn")
			wait = 2.0
		1:
			_shoot("/tmp/dv_menu.png")
			GameState.selected_map = GameState.MapId.NEON_CITY
			_show("res://scenes/match.tscn")
			wait = 5.0
		2:
			_shoot("/tmp/dv_neon.png")
			GameState.selected_map = GameState.MapId.SKY_PLATFORM
			_show("res://scenes/match.tscn")
			wait = 5.0
		3:
			_shoot("/tmp/dv_sky.png")
			GameState.selected_map = GameState.MapId.SOLAR_COURTYARD
			_show("res://scenes/match.tscn")
			wait = 5.0
		4:
			_shoot("/tmp/dv_solar.png")
			GameState.selected_map = GameState.MapId.ICY_OUTPOST
			_show("res://scenes/match.tscn")
			wait = 5.0
		5:
			_shoot("/tmp/dv_icy.png")
			GameState.selected_map = GameState.MapId.LAVA_PIT
			_show("res://scenes/match.tscn")
			wait = 5.0
		6:
			_shoot("/tmp/dv_lava.png")
			get_tree().quit()
	step += 1

func _show(path: String) -> void:
	if current:
		current.queue_free()
	var scene: PackedScene = load(path)
	current = scene.instantiate()
	add_child(current)

func _shoot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[shot] saved ", path)
