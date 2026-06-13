extends Node
## One-off visual check of the first-person view: hip, sprint, ADS (AR),
## and sniper scope. Run windowed:
## godot --path . res://tests/fp_shot.tscn -> /tmp/dv_fp_*.png

var mm: MatchManager
var step := 0
var wait := 2.0

func _ready() -> void:
	GameState.selected_map = GameState.MapId.SKY_PLATFORM
	var scene: PackedScene = load("res://scenes/match.tscn")
	mm = scene.instantiate()
	add_child(mm)
	# MatchManager captures the mouse, which makes _gather_human_intents()
	# overwrite our scripted intents every physics tick — release it.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Face the opponent so the stills show the open arena, not a spawn wall.
	var to_bot := mm.bot.global_position - mm.player.global_position
	mm.player.look_yaw = atan2(-to_bot.x, -to_bot.z)

func _process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	var p: DuelPlayer = mm.player
	match step:
		0:
			_shoot("/tmp/dv_fp_hip.png")
			p.intent_move = Vector2(0, -1)
			p.intent_sprint = true
			wait = 0.6
		1:
			_shoot("/tmp/dv_fp_sprint.png")
			p.intent_move = Vector2.ZERO
			p.intent_sprint = false
			p.intent_aim = true
			wait = 0.6
		2:
			_shoot("/tmp/dv_fp_ads_ar.png")
			p.weapons.switch_to(3)  # sniper
			wait = 0.8
		3:
			_shoot("/tmp/dv_fp_scope.png")
			get_tree().quit()
	step += 1

func _shoot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[fp_shot] saved ", path)
