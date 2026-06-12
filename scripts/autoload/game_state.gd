extends Node
## Global game state + runtime input map registration.

enum MapId { NEON_CITY, SKY_PLATFORM, SOLAR_COURTYARD, ICY_OUTPOST, LAVA_PIT }

var selected_map: MapId = MapId.NEON_CITY
var stake_sol: float = 1.0
var enemy_stake_sol: float = 1.0
var duel_tokens: int = 2450
var kills_to_win: int = 5
var match_time_limit: float = 300.0
var bot_difficulty: float = 0.55  # 0..1
var vault_sol: float = 4.20  # placeholder until wallet login (Phase 3)

var map_names := {
	MapId.NEON_CITY: "NEON CITY",
	MapId.SKY_PLATFORM: "SKY PLATFORM",
	MapId.SOLAR_COURTYARD: "SOLAR COURTYARD",
	MapId.ICY_OUTPOST: "ICY OUTPOST",
	MapId.LAVA_PIT: "LAVA PIT",
}
var map_taglines := {
	MapId.NEON_CITY: "Close quarters. Fast fights.",
	MapId.SKY_PLATFORM: "High ground. Open angles.",
	MapId.SOLAR_COURTYARD: "Clean sightlines. Mid-range duels.",
	MapId.ICY_OUTPOST: "Long lanes. Precision wins.",
	MapId.LAVA_PIT: "Low ground. High pressure.",
}

func pot() -> float:
	return stake_sol + enemy_stake_sol

func _enter_tree() -> void:
	_setup_inputs()

func _setup_inputs() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("jump", KEY_SPACE)
	_key("sprint", KEY_SHIFT)
	_key("crouch", KEY_CTRL)
	_key("crouch", KEY_C)
	_key("reload", KEY_R)
	_key("slot_1", KEY_1)
	_key("slot_2", KEY_2)
	_key("slot_3", KEY_3)
	_key("slot_4", KEY_4)
	_key("use_shield", KEY_Q)
	_key("use_heal", KEY_F)
	_key("pause", KEY_ESCAPE)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_mouse("aim", MOUSE_BUTTON_RIGHT)

## Wipe and re-register every action's default events (used by Settings
## before re-applying the player's rebinds).
func reset_inputs() -> void:
	for action: String in ["move_forward", "move_back", "move_left", "move_right",
			"jump", "sprint", "crouch", "reload", "slot_1", "slot_2", "slot_3",
			"slot_4", "use_shield", "use_heal", "pause", "fire", "aim"]:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
	_setup_inputs()

func _key(action: String, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action, ev)

func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
