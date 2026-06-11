class_name MatchManager
extends Node3D
## Owns a 1v1 duel: spawns map + fighters, tracks score, respawns,
## win condition (first to GameState.kills_to_win), and the HUD.

enum Phase { COUNTDOWN, FIGHT, OVER }

var map: MapBase
var player: DuelPlayer
var bot: DuelPlayer
var hud: HUD

var player_kills := 0
var bot_kills := 0
var player_stats := _blank_stats()
var bot_stats := _blank_stats()
var time_left := 300.0
var phase := Phase.COUNTDOWN
var countdown := 3.0
var paused := false
var _brain: BotBrain

func _ready() -> void:
	time_left = GameState.match_time_limit
	_build_map()
	_spawn_fighters()
	hud = HUD.new()
	hud.setup(self)
	add_child(hud)
	for p in map.pickups:
		p.taken.connect(func(by: DuelPlayer, t: Pickup.Type) -> void:
			hud.push_pickup_feed(Pickup.NAMES[t], by == player, Pickup.COLORS[t]))
	if not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	phase = Phase.COUNTDOWN
	countdown = 3.0
	get_tree().paused = false

func _build_map() -> void:
	match GameState.selected_map:
		GameState.MapId.SKY_PLATFORM:
			map = SkyPlatform.new()
		GameState.MapId.SOLAR_COURTYARD:
			map = SolarCourtyard.new()
		GameState.MapId.ICY_OUTPOST:
			map = IcyOutpost.new()
		GameState.MapId.LAVA_PIT:
			map = LavaPit.new()
		_:
			map = NeonCity.new()
	add_child(map)
	# Bots contest items: pickup pads become roam targets
	for p in map.pickups:
		map.waypoints.append(p.position + Vector3(0, 0.2, 0))

func _spawn_fighters() -> void:
	player = DuelPlayer.new()
	player.name = "Player"
	player.display_name = "YOU"
	player.team_color = Color(0.25, 0.55, 1.0)
	player.arena = map
	add_child(player)
	player.set_character_model(CharacterFactory.penguin())
	player.respawn(map.spawn_points[0])

	bot = DuelPlayer.new()
	bot.name = "Bot"
	bot.is_bot = true
	bot.display_name = "KEK_SNIPER"
	bot.team_color = Color(1.0, 0.3, 0.25)
	bot.arena = map
	add_child(bot)
	bot.set_character_model(CharacterFactory.frog())
	bot.respawn(map.spawn_points[1])

	_brain = BotBrain.new()
	_brain.setup(bot, player, map.waypoints, GameState.bot_difficulty)
	bot.add_child(_brain)

	player.died.connect(_on_death)
	bot.died.connect(_on_death)

	for f: DuelPlayer in [player, bot]:
		var s := stats_for(f)
		f.weapons.fired.connect(func() -> void: s.shots += 1)
		f.weapons.hit_confirmed.connect(
			func(dmg: float, _killed: bool, headshot: bool) -> void:
				s.hits += 1
				s.damage += dmg
				if headshot:
					s.headshots += 1)

static func _blank_stats() -> Dictionary:
	return {"shots": 0, "hits": 0, "damage": 0.0, "headshots": 0,
		"streak": 0, "best_streak": 0}

func stats_for(p: DuelPlayer) -> Dictionary:
	return player_stats if p == player else bot_stats

func _process(delta: float) -> void:
	match phase:
		Phase.COUNTDOWN:
			countdown -= delta
			_set_combat_enabled(false)
			if countdown <= 0.0:
				phase = Phase.FIGHT
				_set_combat_enabled(true)
				FX.play_2d(self, "res://audio/round_start.wav")
		Phase.FIGHT:
			time_left -= delta
			if time_left <= 0.0:
				time_left = 0.0
				_end_match(player_kills >= bot_kills)
		Phase.OVER:
			pass

func _set_combat_enabled(enabled: bool) -> void:
	player.set_physics_process(enabled)
	bot.set_physics_process(enabled)
	if _brain:
		_brain.set_physics_process(enabled)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and phase != Phase.OVER:
		_toggle_pause()
	elif event is InputEventMouseButton and not paused and phase != Phase.OVER:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _toggle_pause() -> void:
	paused = not paused
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	hud.show_pause(paused)

func _on_death(victim: DuelPlayer, killer: DuelPlayer) -> void:
	if phase != Phase.FIGHT:
		return
	var killer_name: String = killer.display_name if killer else "THE VOID"
	hud.push_kill_feed(killer_name, victim.display_name, killer == player)
	stats_for(victim).streak = 0
	if killer and killer != victim:
		var ks := stats_for(killer)
		ks.streak += 1
		ks.best_streak = maxi(ks.best_streak, ks.streak)
	if victim == bot:
		player_kills += 1
		FX.play_2d(self, "res://audio/kill.wav")
	else:
		bot_kills += 1
	hud.refresh_score()

	if player_kills >= GameState.kills_to_win:
		_end_match(true)
		return
	if bot_kills >= GameState.kills_to_win:
		_end_match(false)
		return

	if victim == bot:
		hud.show_kill_banner(victim.display_name, player_stats.streak)

	var respawn_in := 2.5
	if victim == player:
		hud.show_death_screen(killer_name, respawn_in)
	get_tree().create_timer(respawn_in).timeout.connect(func() -> void:
		if phase == Phase.FIGHT:
			victim.respawn(_pick_spawn(victim))
			if victim == player:
				hud.hide_death_screen())

func _pick_spawn(for_player: DuelPlayer) -> Transform3D:
	# Spawn far from the opponent
	var enemy := bot if for_player == player else player
	var best := map.spawn_points[0]
	var best_d := -1.0
	for sp in map.spawn_points:
		var d := sp.origin.distance_to(enemy.global_position)
		if d > best_d:
			best_d = d
			best = sp
	return best

func _end_match(player_won: bool) -> void:
	phase = Phase.OVER
	_set_combat_enabled(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player_won:
		GameState.duel_tokens += int(GameState.pot() * 100)
	FX.play_2d(self, "res://audio/victory.wav" if player_won else "res://audio/defeat.wav")
	hud.show_match_end(player_won)

func return_to_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func rematch() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
