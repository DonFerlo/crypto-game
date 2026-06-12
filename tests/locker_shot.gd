extends Node
## One-off visual check: open the lobby, open the LOCKER skin panel,
## screenshot each skin. Run windowed: godot --path . res://tests/locker_shot.tscn

var step := 0
var wait := 2.0
var menu: Control

func _process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	match step:
		0:
			var scene: PackedScene = load("res://scenes/main_menu.tscn")
			menu = scene.instantiate()
			add_child(menu)
			wait = 2.0
		1:
			_shoot("/tmp/dv_lobby.png")
			menu._open_locker()
			wait = 1.0
		2:
			_shoot("/tmp/dv_locker_penguin.png")
			menu._skin_panel._set_skin("frog")
			wait = 1.0
		3:
			_shoot("/tmp/dv_locker_frog.png")
			menu._skin_panel._equip()
			menu._skin_panel._close()
			wait = 1.0
		4:
			_shoot("/tmp/dv_lobby_frog.png")
			Settings.selected_skin = "penguin"
			Settings.save_settings()
			get_tree().quit()
	step += 1

func _shoot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[shot] saved ", path)
