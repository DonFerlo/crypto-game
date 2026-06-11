class_name NetMatchClient
extends Node3D
## Client side of an online duel. Exposes the same surface as MatchManager so
## the HUD works unchanged ("bot" = the remote opponent's puppet).
##
## Own body: LOCAL control, predicted with the normal movement code, softly
## corrected toward server positions. Opponent: PUPPET interpolated ~100 ms
## behind the newest snapshots. All damage/score/phase truth arrives as events.

const CORRECT_AT := 0.75   # m of divergence before we start correcting
const SNAP_AT := 3.0       # m of divergence -> hard teleport
const INTERP_DELAY := 0.1  # puppet renders this far in the past

var map: MapBase
var player: DuelPlayer
var bot: DuelPlayer        # the puppet (HUD naming kept from offline mode)
var hud: HUD

var my_slot := 0
var phase := MatchManager.Phase.COUNTDOWN
var countdown := 3.0
var time_left := 300.0
var paused := false        # only a local overlay; the server never pauses
var player_kills := 0
var bot_kills := 0
var player_stats := MatchManager._blank_stats()
var bot_stats := MatchManager._blank_stats()

var _seq := 0
var _snaps: Array = []     # puppet history: {t, pos, yaw, pitch}

# Test harness: --netbot makes a BotBrain pilot this client (headless e2e test)
var bot_pilot := false
var _bot_fired := false

func _ready() -> void:
	bot_pilot = OS.get_cmdline_user_args().has("--netbot")
	var pm: Dictionary = Net.pending_match
	my_slot = pm.slot
	time_left = GameState.match_time_limit
	map = MapBase.create(pm.map)
	add_child(map)

	player = DuelPlayer.new()
	player.name = "Player"
	player.display_name = pm.names[my_slot]
	player.team_color = Color(0.25, 0.55, 1.0)
	player.arena = map
	add_child(player)
	player.set_character_model(
		CharacterFactory.penguin() if my_slot == 0 else CharacterFactory.frog())
	player.weapons.damage_enabled = false  # cosmetic fire; server is truth
	player.respawn(map.spawn_points[my_slot])

	bot = DuelPlayer.new()
	bot.name = "Opponent"
	bot.is_bot = true  # no camera
	bot.control_mode = DuelPlayer.ControlMode.PUPPET
	bot.display_name = pm.names[1 - my_slot]
	bot.team_color = Color(1.0, 0.3, 0.25)
	bot.arena = map
	add_child(bot)
	bot.set_character_model(
		CharacterFactory.frog() if my_slot == 0 else CharacterFactory.penguin())
	bot.weapons.damage_enabled = false
	bot.respawn(map.spawn_points[1 - my_slot])

	hud = HUD.new()
	hud.setup(self)
	add_child(hud)

	if bot_pilot:
		player.control_mode = DuelPlayer.ControlMode.DRIVEN
		var brain := BotBrain.new()
		brain.setup(player, bot, map.waypoints, GameState.bot_difficulty)
		player.add_child(brain)
		player.weapons.fired.connect(func() -> void: _bot_fired = true)

	_set_combat_enabled(false)
	Net.net_snapshot.connect(_on_snapshot)
	Net.net_event.connect(_on_event)
	Net.disconnected.connect(_on_server_gone)
	if not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false

func _set_combat_enabled(enabled: bool) -> void:
	player.set_physics_process(enabled)

func _exit_tree() -> void:
	Net.net_snapshot.disconnect(_on_snapshot)
	Net.net_event.disconnect(_on_event)
	Net.disconnected.disconnect(_on_server_gone)

func _process(delta: float) -> void:
	if phase == MatchManager.Phase.COUNTDOWN:
		countdown = maxf(0.0, countdown - delta)
	_interpolate_puppet()

func _physics_process(_delta: float) -> void:
	if phase != MatchManager.Phase.FIGHT or not player.alive:
		return
	_seq += 1
	var mv := Vector2.ZERO
	var buttons := 0
	if bot_pilot:
		mv = player.intent_move
		buttons = _buttons_from_intents()
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mv = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		buttons = NetMsg.buttons_from_input(player.weapons)
	Net.rpc_id(1, "rpc_input",
		NetMsg.pack_input(_seq, mv, player.look_yaw, player.look_pitch, buttons))

func _buttons_from_intents() -> int:
	var b := 0
	if player.intent_jump:
		b |= NetMsg.BTN_JUMP
	if player.intent_sprint:
		b |= NetMsg.BTN_SPRINT
	if player.intent_crouch:
		b |= NetMsg.BTN_CROUCH
	if player.intent_aim:
		b |= NetMsg.BTN_AIM
	if _bot_fired:
		b |= NetMsg.BTN_FIRE
		_bot_fired = false
	b |= (player.weapons.current + 1) << NetMsg.SLOT_SHIFT
	return b

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and phase != MatchManager.Phase.OVER:
		_toggle_pause()
	elif event is InputEventMouseButton and not paused and phase != MatchManager.Phase.OVER:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# --- snapshots --------------------------------------------------------------

func _on_snapshot(data: Array) -> void:
	if data.size() < 4:
		return
	time_left = data[3]
	_apply_own(data[1 + my_slot])
	_apply_puppet(data[1 + (1 - my_slot)])

func _apply_own(d: Array) -> void:
	var server_pos: Vector3 = d[0]
	var server_alive: bool = int(d[4]) & NetMsg.F_DEAD == 0
	if server_alive and not player.alive:
		var t := Transform3D(Basis().rotated(Vector3.UP, d[2]), server_pos)
		player.respawn(t)
		hud.hide_death_screen()
	elif not server_alive and player.alive:
		player.die(null)
	if player.alive:
		var err := player.global_position.distance_to(server_pos)
		if err > SNAP_AT:
			player.global_position = server_pos
			player.velocity = d[1]
		elif err > CORRECT_AT:
			player.global_position = player.global_position.lerp(server_pos, 0.15)
	# authoritative vitals + ammo
	player.health = d[5]
	player.shield = d[6]
	if player.weapons.current == d[7]:
		player.weapons.mags[d[7]] = d[8]
		player.weapons.reserves[d[7]] = d[9]
	player.shield_potions = d[10]
	player.heal_kits = d[11]
	player.vitals_changed.emit()
	player.items_changed.emit()
	player.weapons.ammo_changed.emit()

func _apply_puppet(d: Array) -> void:
	_snaps.append({"t": Time.get_ticks_msec() / 1000.0,
		"pos": d[0], "yaw": d[2], "pitch": d[3]})
	if _snaps.size() > 20:
		_snaps.pop_front()
	var server_alive: bool = int(d[4]) & NetMsg.F_DEAD == 0
	if server_alive and not bot.alive:
		bot.respawn(Transform3D(Basis().rotated(Vector3.UP, d[2]), d[0]))
		_snaps = [_snaps.back()]
	elif not server_alive and bot.alive:
		bot.die(null)
	var flags: int = d[4]
	bot.intent_crouch = flags & NetMsg.F_CROUCH != 0
	bot.intent_aim = flags & NetMsg.F_AIM != 0
	bot.health = d[5]
	bot.shield = d[6]
	if bot.weapons.current != d[7]:
		bot.weapons.switch_to(d[7])
	bot.weapons.mags[d[7]] = d[8]

func _interpolate_puppet() -> void:
	if _snaps.is_empty() or not bot.alive:
		return
	var render_t := Time.get_ticks_msec() / 1000.0 - INTERP_DELAY
	var prev: Dictionary = _snaps[0]
	var next: Dictionary = _snaps[-1]
	for i in range(_snaps.size() - 1):
		if _snaps[i].t <= render_t and _snaps[i + 1].t >= render_t:
			prev = _snaps[i]
			next = _snaps[i + 1]
			break
	var span: float = maxf(0.001, next.t - prev.t)
	var f: float = clampf((render_t - prev.t) / span, 0.0, 1.0)
	bot.global_position = prev.pos.lerp(next.pos, f)
	bot.look_yaw = lerp_angle(prev.yaw, next.yaw, f)
	bot.look_pitch = lerpf(prev.pitch, next.pitch, f)

# --- events ------------------------------------------------------------------

func _on_event(kind: int, args: Array) -> void:
	match kind:
		NetMsg.Evt.PHASE:
			phase = args[0]
			countdown = args[1]
			if phase == MatchManager.Phase.FIGHT:
				_set_combat_enabled(true)
				FX.play_2d(self, "res://audio/round_start.wav")
		NetMsg.Evt.FIRED:
			stats_for_slot(args[0]).shots += 1
			if args[0] != my_slot and bot.alive:
				bot.weapons.try_fire()  # cosmetic tracer/sound from the puppet
		NetMsg.Evt.HIT:
			var s: Dictionary = stats_for_slot(args[0])
			s.hits += 1
			s.damage += args[1]
			if args[2]:
				s.headshots += 1
			if args[0] == my_slot:
				player.weapons.hit_confirmed.emit(args[1], false, args[2])
			else:
				player.damaged.emit(args[1], bot)
		NetMsg.Evt.DEATH:
			_on_death_event(args[0], args[1])
		NetMsg.Evt.SCORE:
			player_kills = args[my_slot]
			bot_kills = args[1 - my_slot]
			hud.refresh_score()
		NetMsg.Evt.PICKUP:
			hud.push_pickup_feed(Pickup.NAMES[args[1]], args[0] == my_slot,
				Pickup.COLORS[args[1]])
		NetMsg.Evt.OPPONENT_LEFT:
			hud.push_pickup_feed("OPPONENT DISCONNECTED", false, Color(1, 0.4, 0.3))
		NetMsg.Evt.RESULT:
			_on_result(args[0])

func stats_for_slot(slot: int) -> Dictionary:
	return player_stats if slot == my_slot else bot_stats

func stats_for(p: DuelPlayer) -> Dictionary:
	return player_stats if p == player else bot_stats

func _on_death_event(v_slot: int, k_slot: int) -> void:
	var victim := player if v_slot == my_slot else bot
	var killer: DuelPlayer = null
	if k_slot != -1:
		killer = player if k_slot == my_slot else bot
	var killer_name: String = killer.display_name if killer else "THE VOID"
	hud.push_kill_feed(killer_name, victim.display_name, k_slot == my_slot)
	stats_for_slot(v_slot).streak = 0
	if k_slot != -1 and k_slot != v_slot:
		var ks := stats_for_slot(k_slot)
		ks.streak += 1
		ks.best_streak = maxi(ks.best_streak, ks.streak)
	if v_slot == my_slot:
		hud.show_death_screen(killer_name, NetMatchServer.RESPAWN_DELAY)
	else:
		FX.play_2d(self, "res://audio/kill.wav")
		hud.show_kill_banner(victim.display_name, player_stats.streak)

func _on_result(winner_slot: int) -> void:
	phase = MatchManager.Phase.OVER
	_set_combat_enabled(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var won := winner_slot == my_slot
	if won:
		GameState.duel_tokens += int(GameState.pot() * 100)
	FX.play_2d(self, "res://audio/victory.wav" if won else "res://audio/defeat.wav")
	hud.show_match_end(won)

func _on_server_gone() -> void:
	return_to_menu()

# --- HUD-facing calls (same names as MatchManager) ---------------------------

func _toggle_pause() -> void:
	paused = not paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	hud.show_pause(paused)

func return_to_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func rematch() -> void:
	return_to_menu()  # Phase 1: rematch = back to the lobby
