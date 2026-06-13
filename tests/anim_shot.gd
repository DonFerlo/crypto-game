extends Node
## Animation proof: drives the match bot (a real opponent DuelPlayer) through
## look-pitch, walk, and flinch poses and screenshots each, so the procedural
## head-tracking / leg-swing / squash actually show in motion (not just a
## static locker render). Run windowed:
##   godot --path . res://tests/anim_shot.tscn -> /tmp/dv_anim_*.png

var mm: MatchManager
var cam: Camera3D
var bot: DuelPlayer
var step := 0
var wait := 1.5
var settle := 0

func _ready() -> void:
	GameState.selected_map = GameState.MapId.SOLAR_COURTYARD
	mm = load("res://scenes/match.tscn").instantiate()
	add_child(mm)
	cam = Camera3D.new()
	cam.fov = 45.0
	cam.current = true
	add_child(cam)

func _frame_bot(_pitch: float) -> void:
	# Park the camera in front-right of the bot's actual facing, head height,
	# so the head pitch and limb swing read in three-quarter view.
	var b := bot.global_position
	var fwd := -bot.global_transform.basis.z
	var right := bot.global_transform.basis.x
	cam.global_position = b + fwd * 2.8 + right * 1.1 + Vector3(0, 1.5, 0)
	cam.look_at(b + Vector3(0, 1.1, 0), Vector3.UP)

func _process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	# Players are frozen during the 3s COUNTDOWN; wait for FIGHT so _animate runs.
	if mm.phase != MatchManager.Phase.FIGHT or not mm.bot or not mm.bot.model:
		wait = 0.2
		return
	bot = mm.bot
	# Re-assert every frame: entering FIGHT re-enabled the brain, which would
	# otherwise overwrite the pose we're driving.
	if mm._brain:
		mm._brain.set_physics_process(false)
	bot.set_physics_process(true)
	bot.look_yaw = PI  # face roughly toward the camera
	# Keep driving the chosen pose every frame (bot._physics_process consumes it)
	match step:
		0:
			bot.intent_move = Vector2.ZERO
			bot.look_pitch = 0.9          # head tilts up
		1:
			bot.look_pitch = -0.9         # head tilts down
		2:
			bot.look_pitch = 0.0
			bot.intent_move = Vector2(0, 1)  # walking (legs swing, bob)
		3:
			bot.intent_move = Vector2.ZERO
			bot.take_damage(5.0, null)    # flinch squash pulse
		4:
			if bot.overdrive_left <= 0.0:
				bot.start_overdrive(5.0)  # magenta aura
	_frame_bot(bot.look_pitch)
	settle += 1
	var need := 30 if step == 4 else 8  # aura particles need time to fill in
	if settle < need:  # let the lerps + physics catch up before the shot
		return
	settle = 0
	const NAMES := ["look_up", "look_down", "walk", "flinch", "overdrive"]
	if step < NAMES.size():
		_shoot(NAMES[step])
	step += 1
	if step > NAMES.size():
		get_tree().quit()

func _shoot(label: String) -> void:
	var path := "/tmp/dv_anim_%s.png" % label
	get_viewport().get_texture().get_image().save_png(path)
	# head.x should be ~+0.49 looking up, ~-0.49 down; scale.y ~0.87 on flinch
	var head: Node3D = bot.model.get_node_or_null("Head")
	print("[anim-shot] saved %s | look_pitch=%.2f head.x=%.3f scale.y=%.3f"
		% [path, bot.look_pitch, head.rotation.x if head else -99.0,
		bot.model.scale.y])
