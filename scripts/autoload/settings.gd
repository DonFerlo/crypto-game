extends Node
## Persistent player settings (autoload "Settings"). Saved to
## user://settings.cfg; applies audio bus volumes, viewport AA, and key
## rebinds on load. Registered AFTER GameState (needs reset_inputs()).

signal changed

const PATH := "user://settings.cfg"
const DEFAULT_SENSITIVITY := 0.0024
const DEFAULT_ADS_MULT := 0.45
const QUALITY_NAMES: Array[String] = ["LOW", "MEDIUM", "HIGH"]
const REBINDABLE: Array[String] = ["move_forward", "move_back", "move_left",
	"move_right", "jump", "sprint", "crouch", "reload", "slot_1", "slot_2",
	"slot_3", "slot_4", "use_shield", "use_heal"]
const ACTION_LABELS := {
	"move_forward": "MOVE FORWARD", "move_back": "MOVE BACK",
	"move_left": "MOVE LEFT", "move_right": "MOVE RIGHT", "jump": "JUMP",
	"sprint": "SPRINT", "crouch": "CROUCH / SLIDE", "reload": "RELOAD",
	"slot_1": "WEAPON 1", "slot_2": "WEAPON 2", "slot_3": "WEAPON 3",
	"slot_4": "WEAPON 4", "use_shield": "USE SHIELD", "use_heal": "USE HEAL",
}

var player_name := "PLAYER"
var selected_skin := "penguin"  # "penguin" | "frog"
var sensitivity := DEFAULT_SENSITIVITY
var ads_mult := DEFAULT_ADS_MULT
var master_volume := 1.0  # linear 0..1
var sfx_volume := 1.0
var video_quality := 2    # index into QUALITY_NAMES
var binds := {}           # action -> physical keycode; overrides only

func _ready() -> void:
	_ensure_sfx_bus()
	load_settings()
	apply_all()

func _ensure_sfx_bus() -> void:
	if AudioServer.get_bus_index("SFX") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "SFX")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")

func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("profile", "name", player_name)
	cf.set_value("profile", "skin", selected_skin)
	cf.set_value("game", "sensitivity", sensitivity)
	cf.set_value("game", "ads_mult", ads_mult)
	cf.set_value("audio", "master", master_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("video", "quality", video_quality)
	for action: String in binds:
		cf.set_value("binds", action, binds[action])
	cf.save(PATH)

func load_settings() -> void:
	reset_to_defaults()
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return  # missing/corrupt -> defaults stand
	player_name = cf.get_value("profile", "name", player_name)
	selected_skin = cf.get_value("profile", "skin", selected_skin)
	sensitivity = cf.get_value("game", "sensitivity", sensitivity)
	ads_mult = cf.get_value("game", "ads_mult", ads_mult)
	master_volume = cf.get_value("audio", "master", master_volume)
	sfx_volume = cf.get_value("audio", "sfx", sfx_volume)
	video_quality = clampi(cf.get_value("video", "quality", video_quality), 0, 2)
	if cf.has_section("binds"):
		for action in cf.get_section_keys("binds"):
			if action in REBINDABLE:
				binds[action] = cf.get_value("binds", action)
	apply_all()

func reset_to_defaults() -> void:
	player_name = "PLAYER"
	selected_skin = "penguin"
	sensitivity = DEFAULT_SENSITIVITY
	ads_mult = DEFAULT_ADS_MULT
	master_volume = 1.0
	sfx_volume = 1.0
	video_quality = 2
	binds = {}
	apply_all()

func set_bind(action: String, keycode: Key) -> void:
	binds[action] = keycode
	_apply_bind(action, keycode)
	changed.emit()

func key_for(action: String) -> int:
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return (ev as InputEventKey).physical_keycode
	return 0

func apply_all() -> void:
	_set_bus_linear("Master", master_volume)
	_set_bus_linear("SFX", sfx_volume)
	apply_video(get_viewport())
	GameState.reset_inputs()
	for action: String in binds:
		_apply_bind(action, binds[action])
	changed.emit()

func apply_video(vp: Viewport) -> void:
	if vp == null:
		return
	match video_quality:
		0:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		1:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		_:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

func glow_enabled() -> bool:
	return video_quality >= 1

func shadows_enabled() -> bool:
	return video_quality >= 1

func _apply_bind(action: String, keycode: int) -> void:
	if not InputMap.has_action(action):
		return
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			InputMap.action_erase_event(action, ev)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode as Key
	InputMap.action_add_event(action, ev)

func _set_bus_linear(bus: String, vol: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, vol <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(vol, 0.001)))
