class_name SettingsMenu
extends Control
## Full-screen settings overlay: GAME / AUDIO / VIDEO / CONTROLS tabs.
## Instantiated by the lobby gear button; emits `closed` when dismissed.

signal closed

var _tab_buttons: Array[Button] = []
var _tab_panels: Array[Control] = []
var _capture_action := ""        # action awaiting a key press, if any
var _capture_button: Button = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.04, 0.88)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := UiKit.panel()
	panel.custom_minimum_size = Vector2(640, 560)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	head.add_child(UiKit.label("SETTINGS", 30, Color.WHITE))
	var hs := Control.new()
	hs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hs)
	var close := UiKit.button("✕")
	close.pressed.connect(_close)
	head.add_child(close)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	for i in 4:
		var tab_name: String = ["GAME", "AUDIO", "VIDEO", "CONTROLS"][i]
		var b := UiKit.button(tab_name)
		b.toggle_mode = true
		b.pressed.connect(_show_tab.bind(i))
		tabs.add_child(b)
		_tab_buttons.append(b)

	_tab_panels = [_build_game(), _build_audio(), _build_video(), _build_controls()]
	for p in _tab_panels:
		v.add_child(p)
	_show_tab(0)

func _close() -> void:
	Settings.save_settings()
	closed.emit()
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if not _capture_action.is_empty() and event is InputEventKey and event.pressed:
		var key := event as InputEventKey
		if key.physical_keycode != KEY_ESCAPE:
			Settings.set_bind(_capture_action, key.physical_keycode)
		_capture_button.text = _key_name(_capture_action)
		_capture_action = ""
		_capture_button = null
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		_close()
		get_viewport().set_input_as_handled()

func _key_name(action: String) -> String:
	return OS.get_keycode_string(
		DisplayServer.keyboard_get_keycode_from_physical(
			Settings.key_for(action) as Key))

func _show_tab(idx: int) -> void:
	for i in _tab_panels.size():
		_tab_panels[i].visible = i == idx
		_tab_buttons[i].button_pressed = i == idx

func _row(parent: Control, text: String, ctl: Control, value_label: Label = null) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	parent.add_child(h)
	var l := UiKit.label(text, 15, UiKit.MUTED)
	l.custom_minimum_size = Vector2(190, 0)
	h.add_child(l)
	h.add_child(ctl)
	if value_label:
		h.add_child(value_label)

func _build_game() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	var name_edit := LineEdit.new()
	name_edit.text = Settings.player_name
	name_edit.max_length = Net.MAX_NAME_LEN
	name_edit.custom_minimum_size = Vector2(260, 36)
	name_edit.text_changed.connect(func(t: String) -> void:
		Settings.player_name = t.strip_edges().to_upper())
	_row(v, "PLAYER NAME", name_edit)

	var sens_val := UiKit.label("%.1f" % (Settings.sensitivity * 1000.0), 15, UiKit.CYAN)
	var sens := UiKit.slider(Settings.sensitivity * 1000.0, 0.5, 10.0, 0.1)
	sens.value_changed.connect(func(val: float) -> void:
		Settings.sensitivity = val / 1000.0
		sens_val.text = "%.1f" % val)
	_row(v, "MOUSE SENSITIVITY", sens, sens_val)

	var ads_val := UiKit.label("%d%%" % roundi(Settings.ads_mult * 100), 15, UiKit.CYAN)
	var ads := UiKit.slider(Settings.ads_mult * 100.0, 10.0, 100.0, 5.0)
	ads.value_changed.connect(func(val: float) -> void:
		Settings.ads_mult = val / 100.0
		ads_val.text = "%d%%" % roundi(val))
	_row(v, "ADS SENSITIVITY", ads, ads_val)
	return v

func _build_audio() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	for cfg: Array in [["MASTER VOLUME", "master_volume"], ["SFX VOLUME", "sfx_volume"]]:
		var prop: String = cfg[1]
		var val_label := UiKit.label("%d%%" % roundi(Settings.get(prop) * 100), 15, UiKit.CYAN)
		var s := UiKit.slider(Settings.get(prop) * 100.0, 0.0, 100.0, 1.0)
		s.value_changed.connect(func(val: float) -> void:
			Settings.set(prop, val / 100.0)
			Settings.apply_all()
			val_label.text = "%d%%" % roundi(val))
		_row(v, cfg[0], s, val_label)
	return v

func _build_video() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var buttons: Array[Button] = []
	for i in Settings.QUALITY_NAMES.size():
		var b := UiKit.button(Settings.QUALITY_NAMES[i])
		b.toggle_mode = true
		b.button_pressed = Settings.video_quality == i
		b.pressed.connect(func() -> void:
			Settings.video_quality = i
			Settings.apply_all()
			for j in buttons.size():
				buttons[j].button_pressed = j == i)
		buttons.append(b)
		h.add_child(b)
	_row(v, "QUALITY", h)
	v.add_child(UiKit.label("LOW disables glow, shadows and AA.\nChanges apply to maps on next match.", 13, UiKit.MUTED))
	return v

func _build_controls() -> Control:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 330)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	scroll.add_child(v)
	for action: String in Settings.REBINDABLE:
		var b := UiKit.button(_key_name(action))
		b.custom_minimum_size = Vector2(140, 0)
		b.pressed.connect(func() -> void:
			if _capture_button:
				return
			_capture_action = action
			_capture_button = b
			b.text = "PRESS A KEY…")
		_row(v, Settings.ACTION_LABELS[action], b)
	var reset := UiKit.button("RESET TO DEFAULTS")
	reset.pressed.connect(func() -> void:
		Settings.reset_to_defaults()
		Settings.save_settings()
		_rebuild_controls())
	v.add_child(UiKit.spacer(8))
	v.add_child(reset)
	return scroll

func _rebuild_controls() -> void:
	var old := _tab_panels[3]
	var parent := old.get_parent()
	var pos := old.get_index()
	old.queue_free()
	_tab_panels[3] = _build_controls()
	parent.add_child(_tab_panels[3])
	parent.move_child(_tab_panels[3], pos)
	_show_tab(3)
