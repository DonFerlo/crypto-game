extends Node
## Headless test: Settings save/load roundtrip, defaults reset, and key
## rebinding applied to the InputMap.
## Run: godot --headless --path . res://tests/settings_test.tscn

var fails := 0

func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))

	Settings.player_name = "TESTPENG"
	Settings.sensitivity = 0.005
	Settings.ads_mult = 0.3
	Settings.master_volume = 0.5
	Settings.sfx_volume = 0.25
	Settings.video_quality = 0
	Settings.set_bind("jump", KEY_J)
	Settings.save_settings()

	Settings.reset_to_defaults()
	_check(Settings.player_name == "PLAYER", "reset name")
	_check(is_equal_approx(Settings.sensitivity, Settings.DEFAULT_SENSITIVITY), "reset sens")
	_check(Settings.binds.is_empty(), "reset binds")
	_check(_key_for("jump") == KEY_SPACE, "reset restores default jump key")

	Settings.load_settings()
	_check(Settings.player_name == "TESTPENG", "load name")
	_check(is_equal_approx(Settings.sensitivity, 0.005), "load sens")
	_check(is_equal_approx(Settings.ads_mult, 0.3), "load ads")
	_check(is_equal_approx(Settings.master_volume, 0.5), "load master")
	_check(is_equal_approx(Settings.sfx_volume, 0.25), "load sfx")
	_check(Settings.video_quality == 0, "load quality")
	_check(_key_for("jump") == KEY_J, "load applies rebind to InputMap")
	_check(AudioServer.get_bus_index("SFX") != -1, "SFX bus exists")

	# leave no trace: the cfg is the real user's settings file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))
	Settings.reset_to_defaults()

	print("[settings] %s" % ("PASS" if fails == 0 else "FAIL"))
	get_tree().quit(0 if fails == 0 else 1)

func _key_for(action: String) -> int:
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return (ev as InputEventKey).physical_keycode
	return 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		push_error("FAIL: " + what)
