extends Node3D
## Manual playtest: skydive into Neon Basin and free-roam. No bots, no zone.
## Run WINDOWED: $G --path . res://tests/br_roam.tscn   (Esc releases mouse)

var fps_accum := 0.0
var fps_frames := 0

func _ready() -> void:
	var full := OS.get_environment("DUELVERSE_BR") == "full"
	var map: BrMapKit = DuelverseIsland.new() if full else NeonBasin.new()
	add_child(map)
	var p := DuelPlayer.new()
	p.arena = map
	p.fall_damage_enabled = true
	add_child(p)
	p.set_character_model(CharacterFactory.selected())
	p.start_drop(Vector3(0, map.drop_height, 0))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	fps_accum += delta
	fps_frames += 1
	if fps_accum >= 5.0:
		print("[br-roam] avg fps over 5s: %.1f" % (fps_frames / fps_accum))
		fps_accum = 0.0
		fps_frames = 0

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
