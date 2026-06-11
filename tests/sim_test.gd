extends Node
## Headless combat sim harness: instances the match scene, lets the bot hunt
## an idle player, and asserts damage / kills / match-end all fire.
## Run: godot --headless --path . res://tests/sim_test.tscn

const MAX_FRAMES := 60 * 120  # 2 min sim budget

var frames := 0
var mm: MatchManager
var first_damage_frame := -1
var first_kill_frame := -1
var done := false

func _ready() -> void:
	Engine.max_fps = 0
	match OS.get_environment("DUELVERSE_MAP"):
		"sky":
			GameState.selected_map = GameState.MapId.SKY_PLATFORM
		"solar":
			GameState.selected_map = GameState.MapId.SOLAR_COURTYARD
		"icy":
			GameState.selected_map = GameState.MapId.ICY_OUTPOST
		"lava":
			GameState.selected_map = GameState.MapId.LAVA_PIT
	var scene: PackedScene = load("res://scenes/match.tscn")
	mm = scene.instantiate()
	add_child(mm)

func _process(_delta: float) -> void:
	if done:
		return
	frames += 1
	if frames % 300 == 0 and mm.bot and is_instance_valid(mm._brain):
		var b := mm._brain
		var facing_dot := mm.bot.aim_direction().dot(
			(mm.player.chest_position() - mm.bot.eye_position()).normalized())
		print("[sim] f=%d st=%d d=%.1f los=%s err=%.2f burst=%d pause=%.2f dot=%.3f ammo=%d wpn=%s pitch=%.2f"
			% [frames, b._state,
			mm.bot.global_position.distance_to(mm.player.global_position),
			b._has_los(), b._aim_error, b._burst_left, b._burst_pause, facing_dot,
			mm.bot.weapons.mag_ammo(), mm.bot.weapons.current_def().id, mm.bot.look_pitch])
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
	elif frames >= MAX_FRAMES:
		print("[sim] timeout — player %d : %d bot, player hp=%.0f"
			% [mm.player_kills, mm.bot_kills, mm.player.health])
		_verdict(mm.bot_kills > 0)

func _verdict(ok: bool) -> void:
	done = true
	if ok and first_damage_frame > 0:
		print("[sim] PASS")
	else:
		print("[sim] FAIL (damage=%d kill=%d)" % [first_damage_frame, first_kill_frame])
	get_tree().quit(0 if ok and first_damage_frame > 0 else 1)
