class_name BrMatchManager
extends Node3D
## Offline Mini Royale (spec §7): drop -> live -> last alive wins.
## Owns the map, zone, loot, fighters, placement, spectate, and BrHud.
## `headless_bots_only` runs it with no human/HUD — the sim test path.

signal match_over(winner: DuelPlayer)

const BOT_NAMES := ["KEK_SNIPER", "MOON_BOI", "RUG_PULL", "DEGEN_DAN",
	"FOMO_FRED", "PUMP_CHAD", "DIAMOND_DEB"]

var headless_bots_only := false
## "mini" (Neon Basin, 8p) or "full" (Duelverse Island, 16p).
var variant := "mini"
var config: BrConfig
var map: BrMapKit
var zone: BrZone
var fighters: Array[DuelPlayer] = []
var human: DuelPlayer = null
var alive_count := 0
var placements: Array[DuelPlayer] = []  # filled in elimination order
var kills := {}  # DuelPlayer -> int
var hud: BrHud
var phase := 0  # 0 drop, 1 live, 2 over
var _zone_started := false
var _drop_cap := 25.0
var _spectate_i := 0

func _ready() -> void:
	if GameState.get("br_variant") is String and GameState.br_variant != "":
		variant = GameState.br_variant
	config = BrConfig.by_variant(variant)
	map = config.make_map()
	add_child(map)
	zone = BrZone.new()
	zone.visual = not headless_bots_only
	add_child(zone)
	_spawn_loot()
	_spawn_fighters()
	zone.fighters = fighters
	if not headless_bots_only:
		hud = BrHud.new()
		hud.setup(self)
		add_child(hud)
		if not OS.has_feature("web"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _spawn_loot() -> void:
	var loot_seed := randi()
	var table := BrLoot.roll_table(map.loot_spawn_points, loot_seed)
	for i in map.loot_spawn_points.size():
		var e: Dictionary = table[i]
		var l := LootPickup.new()
		l.kind = e.kind
		l.weapon = e.weapon
		l.rarity = e.rarity
		l.fx_enabled = not headless_bots_only
		l.add_to_group("br_loot")
		add_child(l)
		l.position = map.loot_spawn_points[i]

func _spawn_fighters() -> void:
	var n := config.max_players
	var drop_targets := _drop_targets()
	for slot in n:
		var f := DuelPlayer.new()
		var is_human := slot == 0 and not headless_bots_only
		f.name = "Fighter%d" % slot
		f.is_bot = not is_human
		f.control_mode = DuelPlayer.ControlMode.LOCAL if is_human \
			else DuelPlayer.ControlMode.DRIVEN
		f.display_name = "YOU" if is_human else BOT_NAMES[(slot - 1) % BOT_NAMES.size()]
		f.arena = map
		f.fall_damage_enabled = true
		f.shield = 0.0
		f.shield_potions = 0
		f.heal_kits = 0
		add_child(f)
		if not headless_bots_only:
			f.set_character_model(
				CharacterFactory.selected() if is_human else CharacterFactory.opponent())
		f.weapons.enter_br_mode()
		f.weapons.fx_enabled = not headless_bots_only
		kills[f] = 0
		f.died.connect(_on_death)
		# Spawn disc: ring over the map center
		var ang := TAU * slot / n
		var ring := config.map_size * 0.15
		f.start_drop(Vector3(cos(ang) * ring, config.drop_height, sin(ang) * ring))
		if is_human:
			human = f
		else:
			var brain := BrBotBrain.new()
			brain.setup(f, zone, fighters, GameState.bot_difficulty,
				drop_targets[slot % drop_targets.size()])
			f.add_child(brain)
		fighters.append(f)
	# Brains need the full roster, not the partial list they were built with
	for f in fighters:
		for c in f.get_children():
			if c is BrBotBrain:
				(c as BrBotBrain).all_fighters = fighters
	alive_count = fighters.size()

## POI centers scaled to the variant's map: bots spread across districts.
func _drop_targets() -> Array:
	if variant == "full":
		return [Vector3.ZERO, Vector3(-55, 0, -130), Vector3(130, 0, -120),
			Vector3(-130, 0, -20), Vector3(110, 0, 90), Vector3(-30, 0, 140),
			Vector3(60, 0, 0), Vector3(-60, 0, 60)]
	return [Vector3.ZERO, Vector3(-60, 0, -55), Vector3(55, 0, -60),
		Vector3(0, 0, 60), Vector3(-30, 0, 30), Vector3(30, 0, -20),
		Vector3(-50, 0, 10), Vector3(20, 0, 45)]

func _physics_process(delta: float) -> void:
	if phase == 2:
		return
	if phase == 0:
		_drop_cap -= delta
		var all_landed := true
		for f in fighters:
			if f.alive and f.move_state != DuelPlayer.MoveState.NORMAL:
				all_landed = false
				break
		if all_landed or _drop_cap <= 0.0:
			phase = 1
			zone.start(config, randi())
			if hud:
				hud.on_zone_phase(0, false)

func _on_death(victim: DuelPlayer, killer: DuelPlayer) -> void:
	if phase == 2:
		return
	placements.push_front(victim)
	alive_count -= 1
	if killer and killer != victim:
		kills[killer] = int(kills.get(killer, 0)) + 1
	_drop_death_loot(victim)
	victim.set_physics_process(false)
	if hud:
		hud.on_elimination(victim, killer, alive_count)
	if victim == human and hud:
		hud.show_death_screen(_placement_of(victim), kills.get(victim, 0) as int)
	if alive_count <= 1:
		_end_match()

func _drop_death_loot(victim: DuelPlayer) -> void:
	for i in victim.weapons.defs.size():
		if victim.weapons.owned[i]:
			var l := LootPickup.make_weapon(i, victim.weapons.rarity[i],
				not headless_bots_only)
			l.add_to_group("br_loot")
			add_child(l)
			l.position = victim.global_position + Vector3(randf_range(-0.8, 0.8),
				0, randf_range(-0.8, 0.8))

func _placement_of(f: DuelPlayer) -> int:
	# 1-based: winner is 1; first death is fighters.size()
	var idx := placements.find(f)
	if idx == -1:
		return 1
	return alive_count + 1 + idx

func _end_match() -> void:
	phase = 2
	var winner: DuelPlayer = null
	for f in fighters:
		if f.alive:
			winner = f
			break
	if winner:
		placements.push_front(winner)
	for f in fighters:
		f.set_physics_process(false)
	zone.set_physics_process(false)
	if hud:
		if winner == human:
			hud.show_victory(kills.get(human, 0) as int)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	match_over.emit(winner)

# --- Spectate ----------------------------------------------------------------

func spectate_next() -> void:
	var alive: Array[DuelPlayer] = []
	for f in fighters:
		if f.alive:
			alive.append(f)
	if alive.is_empty() or not human:
		return
	_spectate_i = (_spectate_i + 1) % alive.size()
	var target := alive[_spectate_i]
	if human.camera:
		human.cam_pivot.reparent(target)
		human.cam_pivot.position = Vector3(0, 2.2, 0)
	if hud:
		hud.set_spectate_name(target.display_name)

func return_to_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
