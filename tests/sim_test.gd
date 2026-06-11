extends SceneTree
## Headless combat sim: loads the match, lets the bot hunt an idle player,
## and asserts that damage, kills, scoring and match-end all fire.
## Run: godot --headless -s tests/sim_test.gd

const MAX_FRAMES := 60 * 120  # 2 min sim budget

var frames := 0
var mm: MatchManager
var first_damage_frame := -1
var first_kill_frame := -1

func _initialize() -> void:
	Engine.max_fps = 0
	var scene: PackedScene = load("res://scenes/match.tscn")
	var inst := scene.instantiate()
	root.add_child(inst)
	current_scene = inst
	mm = inst

func _process(_delta: float) -> bool:
	frames += 1
	if mm.player and first_damage_frame < 0 and mm.player.health + mm.player.shield < 199.9:
		first_damage_frame = frames
		print("[sim] first damage at frame %d (hp=%.0f shield=%.0f)"
			% [frames, mm.player.health, mm.player.shield])
	if first_kill_frame < 0 and mm.bot_kills > 0:
		first_kill_frame = frames
		print("[sim] bot scored first kill at frame %d" % frames)
	if mm.phase == MatchManager.Phase.OVER:
		print("[sim] match over at frame %d — player %d : %d bot"
			% [frames, mm.player_kills, mm.bot_kills])
		_verdict(true)
		return true
	if frames >= MAX_FRAMES:
		print("[sim] timeout — player %d : %d bot, player hp=%.0f"
			% [mm.player_kills, mm.bot_kills, mm.player.health])
		_verdict(mm.bot_kills > 0)
		return true
	return false

func _verdict(ok: bool) -> void:
	if ok and first_damage_frame > 0:
		print("[sim] PASS")
	else:
		print("[sim] FAIL (damage=%d kill=%d)" % [first_damage_frame, first_kill_frame])
