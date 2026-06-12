# Fortnite-Style Lobby + Settings (Phase 1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild the main menu as the approved Fortnite-style lobby and add a persistent settings system (sensitivity, audio, video quality, key rebinding).

**Architecture:** A new `Settings` autoload owns persistence (`user://settings.cfg`) and applies values to the engine (audio buses, viewport AA, InputMap). A shared `UiKit` class provides the styled widgets both the lobby and the new `SettingsMenu` overlay use. `main_menu.gd` is rebuilt to the approved mockup; all existing networking logic is kept.

**Tech Stack:** Godot 4.6 (GDScript, code-built UI). Godot binary: `/Applications/Godot.app/Contents/MacOS/Godot`.

**Verification harness (from project memory):**
- Headless sim: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/sim_test.tscn` → prints `[sim] PASS`.
- Screenshots: `/Applications/Godot.app/Contents/MacOS/Godot --path . res://tests/screenshot_test.tscn` → `/tmp/dv_*.png`.
- **After adding any new `class_name` script, run `--headless --path . --import` first** or dependent scripts fail to compile and tests hang.
- Never pipe sim output through buffering filters.

**Out of scope (later phases):** wallet login, vault program, web title screen, LOCKER/WALLET/LEADERBOARD tab contents (tabs render disabled), pause-menu settings reuse.

---

### Task 1: GameState additions (`reset_inputs`, placeholder vault balance)

**Files:**
- Modify: `scripts/autoload/game_state.gd`

- [ ] **Step 1: Add placeholder balance + input reset**

After the `var bot_difficulty` line add:

```gdscript
var vault_sol: float = 4.20  # placeholder until wallet login (Phase 3)
```

After `_setup_inputs()` definition add:

```gdscript
## Wipe and re-register every action's default events (used by Settings
## before re-applying the player's rebinds).
func reset_inputs() -> void:
	for action: String in ["move_forward", "move_back", "move_left", "move_right",
			"jump", "sprint", "crouch", "reload", "slot_1", "slot_2", "slot_3",
			"slot_4", "use_shield", "use_heal", "pause", "fire", "aim"]:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
	_setup_inputs()
```

- [ ] **Step 2: Compile check**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/sim_test.tscn`
Expected: `[sim] PASS`

- [ ] **Step 3: Commit**

```bash
git add scripts/autoload/game_state.gd
git commit -m "feat(state): reset_inputs + placeholder vault balance"
```

### Task 2: Settings autoload (TDD)

**Files:**
- Create: `scripts/autoload/settings.gd`
- Create: `tests/settings_test.gd`, `tests/settings_test.tscn`
- Modify: `project.godot` (autoload section)

- [ ] **Step 1: Write the failing test**

`tests/settings_test.gd`:

```gdscript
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
```

`tests/settings_test.tscn` (same shape as `tests/sim_test.tscn` — a root `Node` with the script attached):

```
[gd_scene load_steps=2 format=3 uid="uid://settingstest1"]

[ext_resource type="Script" path="res://tests/settings_test.gd" id="1"]

[node name="SettingsTest" type="Node"]
script = ExtResource("1")
```

- [ ] **Step 2: Run test to verify it fails**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/settings_test.tscn`
Expected: FAIL — parse errors (`Settings` autoload does not exist yet).

- [ ] **Step 3: Implement `scripts/autoload/settings.gd`**

```gdscript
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
```

- [ ] **Step 4: Register the autoload**

In `project.godot`, the `[autoload]` section becomes (Settings AFTER GameState, before Net):

```ini
[autoload]

GameState="*res://scripts/autoload/game_state.gd"
Settings="*res://scripts/autoload/settings.gd"
Net="*res://scripts/net/net.gd"
```

- [ ] **Step 5: Run test to verify it passes**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/settings_test.tscn`
Expected: `[settings] PASS`, exit 0.

Also run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/sim_test.tscn` → `[sim] PASS` (no regressions).

- [ ] **Step 6: Commit**

```bash
git add scripts/autoload/settings.gd tests/settings_test.gd tests/settings_test.tscn project.godot
git commit -m "feat(settings): persistent settings autoload with rebinds"
```

### Task 3: Wire settings into player, audio, and maps

**Files:**
- Modify: `scripts/player/player.gd` (sensitivity, ~lines 55 and 150-153)
- Modify: `scripts/weapons/fx.gd` (route SFX players to the SFX bus)
- Modify: `scripts/maps/map_base.gd` (glow ~line 101, sun shadow ~line 125)

- [ ] **Step 1: Player sensitivity**

In `scripts/player/player.gd`: first run `grep -n mouse_sensitivity scripts/player/player.gd scripts -r` to find all usages. Replace the declaration `var mouse_sensitivity := 0.0024` and the usage:

```gdscript
var sens := Settings.sensitivity * (Settings.ads_mult if intent_aim else 1.0)
```

Delete the `mouse_sensitivity` var if nothing else references it; otherwise update remaining references to `Settings.sensitivity`.

- [ ] **Step 2: SFX bus routing**

In `scripts/weapons/fx.gd`, every `AudioStreamPlayer`/`AudioStreamPlayer3D` the file constructs gets `p.bus = &"SFX"` right after creation (run `grep -n "AudioStreamPlayer" scripts/weapons/fx.gd` and patch each site; variable name may differ per site).

- [ ] **Step 3: Quality flags in maps**

In `scripts/maps/map_base.gd`:
- `env.glow_enabled = true` → `env.glow_enabled = Settings.glow_enabled()`
- `sun.shadow_enabled = true` → `sun.shadow_enabled = Settings.shadows_enabled()`

- [ ] **Step 4: Verify**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/sim_test.tscn`
Expected: `[sim] PASS`
Run settings test again: `[settings] PASS`.

- [ ] **Step 5: Commit**

```bash
git add scripts/player/player.gd scripts/weapons/fx.gd scripts/maps/map_base.gd
git commit -m "feat(settings): apply sensitivity, SFX bus, video flags in game"
```

### Task 4: UiKit shared widget helpers

**Files:**
- Create: `scripts/ui/ui_kit.gd`

- [ ] **Step 1: Implement**

Extract (not duplicate) the style logic currently in `main_menu.gd`'s `_label`/`_button` into statics, plus the new chip/panel/big-button styles from the approved mockup:

```gdscript
class_name UiKit
## Shared code-built UI widgets in the Duelverse style (dark space-purple,
## cyan, Solana green). Used by the lobby and the settings menu.

const ACCENT := Color(0.6, 0.35, 1.0)
const CYAN := Color(0.2, 0.85, 1.0)
const SOLANA := Color(0.08, 0.94, 0.65)
const BG := Color(0.04, 0.05, 0.12, 0.85)
const MUTED := Color(0.65, 0.67, 0.85)

static func label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 5)
	return l

static func spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c

static func flat_style(bg: Color, border: Color, border_w := 1, radius := 8,
		skew := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.skew = Vector2(skew, 0)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 8.0
	s.content_margin_bottom = 8.0
	return s

static func button(text: String, font_size := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	var style := flat_style(BG, ACCENT)
	b.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.15, 0.1, 0.3, 0.95)
	hover.border_color = CYAN
	b.add_theme_stylebox_override("hover", hover)
	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.2, 0.12, 0.4)
	pressed.border_color = SOLANA
	b.add_theme_stylebox_override("pressed", pressed)
	var disabled := style.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.05, 0.05, 0.1, 0.6)
	disabled.border_color = Color(0.25, 0.25, 0.4)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.46, 0.6))
	return b

## Big slanted call-to-action (the FIND DUEL button from the mockup).
static func cta_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", Color(0.02, 0.15, 0.1))
	b.add_theme_color_override("font_hover_color", Color(0.02, 0.15, 0.1))
	b.add_theme_color_override("font_pressed_color", Color(0.02, 0.15, 0.1))
	var style := flat_style(SOLANA, SOLANA, 1, 10, -0.07)
	b.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.3, 1.0, 0.78)
	b.add_theme_stylebox_override("hover", hover)
	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.05, 0.7, 0.5)
	b.add_theme_stylebox_override("pressed", pressed)
	return b

## Small bordered status chip ("◎ 4.20 SOL", username) for the top bar.
static func chip(text: String, border: Color, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",
		flat_style(Color(0.02, 0.015, 0.07, 0.7), border, 1, 8))
	var l := label(text, 14, color)
	p.add_child(l)
	return p

static func panel(border := ACCENT) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",
		flat_style(Color(0.03, 0.02, 0.1, 0.85), border, 1, 12))
	return p

static func slider(value: float, min_v: float, max_v: float, step: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(260, 24)
	return s
```

- [ ] **Step 2: Regenerate class cache + compile check**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import`
Then: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/sim_test.tscn` → `[sim] PASS`

- [ ] **Step 3: Commit**

```bash
git add scripts/ui/ui_kit.gd scripts/ui/ui_kit.gd.uid
git commit -m "feat(ui): shared UiKit widget helpers"
```

### Task 5: Settings menu overlay

**Files:**
- Create: `scripts/ui/settings_menu.gd`

- [ ] **Step 1: Implement the overlay**

```gdscript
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
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.04, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var panel := UiKit.panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(640, 560)
	add_child(panel)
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
		var name: String = ["GAME", "AUDIO", "VIDEO", "CONTROLS"][i]
		var b := UiKit.button(name)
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
		_capture_button.text = OS.get_keycode_string(
			DisplayServer.keyboard_get_keycode_from_physical(
				Settings.key_for(_capture_action) as Key))
		_capture_action = ""
		_capture_button = null
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		_close()
		get_viewport().set_input_as_handled()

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
		var b := UiKit.button(OS.get_keycode_string(
			DisplayServer.keyboard_get_keycode_from_physical(
				Settings.key_for(action) as Key)))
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
```

- [ ] **Step 2: Regenerate class cache + compile check**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import`
Then: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/sim_test.tscn` → `[sim] PASS`

- [ ] **Step 3: Commit**

```bash
git add scripts/ui/settings_menu.gd scripts/ui/settings_menu.gd.uid
git commit -m "feat(ui): settings overlay (game/audio/video/controls)"
```

### Task 6: Lobby rebuild — 3D scene

**Files:**
- Modify: `scripts/ui/main_menu.gd` (`_build_3d_backdrop`, `_process`)

- [ ] **Step 1: Rework the backdrop to the approved mockup**

Penguin large center-stage on a glow disc, neon skyline behind, no podium. Replace `_build_3d_backdrop`'s podium/ring/penguin/panels/camera section (keep the SubViewport + WorldEnvironment + lights setup) with:

```gdscript
	# Floor glow disc under the penguin (replaces the podium)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.4
	dm.bottom_radius = 1.4
	dm.height = 0.02
	disc.mesh = dm
	disc.material_override = MapBase.glow(ACCENT, 1.6)
	disc.position = Vector3(0, -0.01, 0.6)
	_podium_root.add_child(disc)

	_penguin = CharacterFactory.penguin()
	_penguin.position = Vector3(0, 0, 0.6)
	_penguin.scale = Vector3.ONE * 1.45
	_podium_root.add_child(_penguin)
	var gun := CharacterFactory.gun(WeaponDB.all()[0])
	gun.position = Vector3(0.12, 0.86, -0.48)
	_penguin.add_child(gun)

	# Neon skyline: vertical glow slabs across the back
	for i in 12:
		var p := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(0.5, 1.1), randf_range(1.5, 5.0), 0.1)
		p.mesh = bm
		p.material_override = MapBase.glow(
			[ACCENT, CYAN, Color(1.0, 0.2, 0.75)][i % 3], 1.1)
		p.position = Vector3(randf_range(-8, 8), randf_range(0.5, 2.5), randf_range(-8, -5))
		_podium_root.add_child(p)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.15, 3.6)
	cam.fov = 50
	_podium_root.add_child(cam)
	cam.look_at(Vector3(0, 0.95, 0.6), Vector3.UP)
	cam.current = true
```

In `_process`, slow the idle spin: `_penguin.rotation.y += delta * 0.25`.

- [ ] **Step 2: Visual check**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --path . res://tests/screenshot_test.tscn`, then Read `/tmp/dv_menu.png`. Penguin centered, glow disc, skyline visible.

- [ ] **Step 3: Commit**

```bash
git add scripts/ui/main_menu.gd
git commit -m "feat(lobby): center-stage character scene"
```

### Task 7: Lobby rebuild — UI overlay

**Files:**
- Modify: `scripts/ui/main_menu.gd` (replace `_build_ui` and widget placement; keep ALL existing online logic: `_default_server`, `_find_online_duel`, `_try_quickmatch`, `_connect_online`, `_on_net_connected`, `_leave_online`, `_on_lobby_updated`, signal wiring)

- [ ] **Step 1: Replace `_build_ui` with the mockup layout**

Delete the old `_build_ui`, `_label`, `_spacer`, `_button` helpers (use `UiKit.*`; update every call site, including `_build_online_ui` internals and `_on_lobby_updated`). Remove the `ACCENT/CYAN/SOLANA/BG` consts and reference `UiKit.ACCENT` etc. (keep local aliases `const ACCENT := UiKit.ACCENT` if fewer edits). New members and layout:

```gdscript
var _map_panel: PanelContainer
var _map_name_label: Label
var _map_tag_label: Label
var _balance_chip: PanelContainer
var _name_chip: PanelContainer

func _build_ui() -> void:
	_build_top_bar()
	_build_bottom_left()
	_build_map_panel()
	_build_party_slots()
	_build_advanced_panel()

func _build_top_bar() -> void:
	var bar := MarginContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	for m in ["margin_left", "margin_right", "margin_top"]:
		bar.add_theme_constant_override(m, 18)
	add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	bar.add_child(h)

	var play := UiKit.button("PLAY", 17)
	play.add_theme_stylebox_override("normal",
		UiKit.flat_style(Color.WHITE, Color.WHITE, 1, 8, -0.1))
	play.add_theme_color_override("font_color", Color(0.05, 0.04, 0.14))
	h.add_child(play)
	for tab_name in ["LOCKER", "WALLET", "LEADERBOARD"]:
		var t := UiKit.button(tab_name, 15)
		t.disabled = true
		t.tooltip_text = "COMING SOON"
		h.add_child(t)

	var stretch := Control.new()
	stretch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(stretch)

	_balance_chip = UiKit.chip("◎ %.2f SOL" % GameState.vault_sol, UiKit.SOLANA, UiKit.SOLANA)
	h.add_child(_balance_chip)
	_name_chip = UiKit.chip("🐧 " + Settings.player_name, UiKit.ACCENT, Color.WHITE)
	h.add_child(_name_chip)
	var gear := UiKit.button("⚙", 17)
	gear.pressed.connect(_open_settings)
	h.add_child(gear)

func _open_settings() -> void:
	FX.play_2d(self, "res://audio/ui_click.wav")
	var menu := SettingsMenu.new()
	menu.closed.connect(func() -> void:
		(_name_chip.get_child(0) as Label).text = "🐧 " + Settings.player_name)
	add_child(menu)

func _build_bottom_left() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	box.position = Vector2(18, 0)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.add_theme_constant_override("separation", 10)
	add_child(box)

	_online_status = UiKit.label("", 14, UiKit.CYAN)
	box.add_child(_online_status)

	var card := UiKit.panel()
	card.custom_minimum_size = Vector2(300, 0)
	box.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	card.add_child(cv)
	cv.add_child(UiKit.label("RANKED DUEL · 1V1", 11, UiKit.MUTED))
	_map_name_label = UiKit.label("", 22, Color.WHITE)
	cv.add_child(_map_name_label)
	var tag_row := HBoxContainer.new()
	tag_row.add_theme_constant_override("separation", 10)
	cv.add_child(tag_row)
	_map_tag_label = UiKit.label("", 13, UiKit.CYAN)
	tag_row.add_child(_map_tag_label)
	var change := UiKit.button("▸ CHANGE MAP", 12)
	change.pressed.connect(func() -> void: _map_panel.visible = not _map_panel.visible)
	tag_row.add_child(change)

	cv.add_child(UiKit.spacer(6))
	var stake_row := HBoxContainer.new()
	stake_row.add_theme_constant_override("separation", 12)
	cv.add_child(stake_row)
	var minus := UiKit.button("−")
	minus.pressed.connect(_change_stake.bind(-1))
	stake_row.add_child(minus)
	_stake_label = UiKit.label("STAKE ◎ %.2f" % _stakes[_stake_idx], 18, UiKit.SOLANA)
	stake_row.add_child(_stake_label)
	var plus := UiKit.button("+")
	plus.pressed.connect(_change_stake.bind(1))
	stake_row.add_child(plus)
	_pot_label = UiKit.label("Winner takes ◎ %.2f pot" % GameState.pot(), 11, UiKit.MUTED)
	cv.add_child(_pot_label)

	var duel := UiKit.cta_button("⚔  FIND DUEL")
	duel.custom_minimum_size = Vector2(300, 62)
	duel.pressed.connect(_find_online_duel)
	box.add_child(duel)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	box.add_child(row2)
	var practice := UiKit.button("🤖  PRACTICE", 14)
	practice.pressed.connect(_start_match)
	row2.add_child(practice)
	var advanced := UiKit.button("SERVER…", 12)
	advanced.pressed.connect(func() -> void:
		_advanced_panel.visible = not _advanced_panel.visible)
	row2.add_child(advanced)
	box.add_child(UiKit.spacer(14))
```

Also: add `var _pot_label: Label` and `var _advanced_panel: PanelContainer` members; `_change_stake` additionally updates `_pot_label.text = "Winner takes ◎ %.2f pot" % GameState.pot()` and `_stake_label.text = "STAKE ◎ %.2f" % _stakes[_stake_idx]`.

- [ ] **Step 2: Map slide-out panel + selection**

```gdscript
func _build_map_panel() -> void:
	_map_panel = UiKit.panel(UiKit.CYAN)
	_map_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_map_panel.position += Vector2(330, 0)
	_map_panel.visible = false
	add_child(_map_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_map_panel.add_child(v)
	v.add_child(UiKit.label("SELECT MAP", 16, Color(0.8, 0.8, 1.0)))
	for map_id: GameState.MapId in GameState.map_names.keys():
		var b := UiKit.button("%s\n%s" % [GameState.map_names[map_id],
			GameState.map_taglines[map_id]], 14)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(250, 56)
		b.pressed.connect(func() -> void:
			_select_map(map_id)
			_map_panel.visible = false)
		v.add_child(b)
		_map_buttons.append(b)
	_select_map(GameState.selected_map)
```

`_select_map` keeps its border-highlight logic and additionally updates the mode card:

```gdscript
	_map_name_label.text = GameState.map_names[map_id]
	_map_tag_label.text = GameState.map_taglines[map_id]
```

- [ ] **Step 3: Party slots + advanced server panel + logo**

```gdscript
func _build_party_slots() -> void:
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	h.position -= Vector2(18, 18)
	h.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	h.grow_vertical = Control.GROW_DIRECTION_BEGIN
	h.add_theme_constant_override("separation", 8)
	add_child(h)
	var me := UiKit.panel(UiKit.CYAN)
	var mv := VBoxContainer.new()
	me.add_child(mv)
	mv.add_child(UiKit.label(Settings.player_name, 15, Color.WHITE))
	mv.add_child(UiKit.label("READY", 11, UiKit.SOLANA))
	h.add_child(me)
	var opp := UiKit.panel(Color(0.25, 0.25, 0.4))
	opp.modulate.a = 0.55
	var ov := VBoxContainer.new()
	opp.add_child(ov)
	ov.add_child(UiKit.label("?", 15, Color.WHITE))
	ov.add_child(UiKit.label("OPPONENT", 11, UiKit.MUTED))
	h.add_child(opp)

func _build_advanced_panel() -> void:
	_advanced_panel = UiKit.panel(Color(0.25, 0.25, 0.4))
	_advanced_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_advanced_panel.position -= Vector2(0, 90)
	_advanced_panel.visible = false
	add_child(_advanced_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_advanced_panel.add_child(v)
	v.add_child(UiKit.label("SERVER (ADVANCED)", 13, UiKit.MUTED))
	_build_online_ui(v)
```

A top-left DUELVERSE logo is gone from the old column — re-add small branding inside `_build_top_bar` is NOT needed (tabs carry the identity); instead `_build_party_slots` stays as above and the logo moves to the top bar's left edge BEFORE the PLAY tab:

```gdscript
	var logo := UiKit.label("DUELVERSE", 24, Color.WHITE)
	h.add_child(logo)
	h.add_child(UiKit.spacer(0))
```

(insert before the PLAY button; `spacer(0)` gives the 8px separation gap.)

- [ ] **Step 4: Rewire `_build_online_ui` to the new world**

Inside `_build_online_ui` (now parented in the advanced panel):
- Delete the `_name_edit` LineEdit (name comes from `Settings.player_name`); replace its two usages (`Net.connect_to(parts[0], port, _name_edit.text)` in `_find_online_duel` and `_connect_online`) with `Net.connect_to(parts[0], port, Settings.player_name)`.
- Replace every `_label(...)`/`_button(...)` call in the file with `UiKit.label(...)`/`UiKit.button(...)`.
- The header line `v.add_child(_label("ONLINE 1V1", …))` is removed (the panel has its own title). `_online_status` is created in `_build_bottom_left` — remove its creation here.
- Challenge list (`_challenge_list`) stays in `_lobby_panel` inside the advanced panel; quick-match flow is unchanged.

- [ ] **Step 5: Compile + sim check**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import`
Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/sim_test.tscn` → `[sim] PASS`
Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/settings_test.tscn` → `[settings] PASS`

- [ ] **Step 6: Visual verification**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --path . res://tests/screenshot_test.tscn`
Read `/tmp/dv_menu.png` and check against the approved mockup: tabs top-left (PLAY white/skewed, 3 disabled), chips + gear top-right, mode card + green skewed FIND DUEL bottom-left, party slots bottom-right, penguin center. Iterate on spacing until it matches.

- [ ] **Step 7: Net smoke test (lobby logic unchanged)**

Bot-vs-bot e2e (confirms the Net lobby flow the menu depends on is unbroken):

```bash
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --headless --path . -- --netserver &
sleep 2
$G --headless --path . res://tests/net_client_bot.tscn -- --netbot host &
sleep 1
$G --headless --path . res://tests/net_client_bot.tscn -- --netbot join
kill %1 %2 2>/dev/null
```

Expected: both clients print `[netbot] RESULT win|lose|draw` and exit 0 (host runs in background; its output interleaves). The menu itself isn't exercised headless — its lobby wiring was compile-checked in Step 5 and visually checked in Step 6.

- [ ] **Step 8: Commit**

```bash
git add scripts/ui/main_menu.gd
git commit -m "feat(lobby): Fortnite-style lobby overlay"
```

### Task 8: Final verification sweep

- [ ] **Step 1: Full test pass**

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/settings_test.tscn
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/sim_test.tscn
DUELVERSE_MAP=lava /Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/sim_test.tscn
/Applications/Godot.app/Contents/MacOS/Godot --path . res://tests/screenshot_test.tscn
```

Expected: `[settings] PASS`, `[sim] PASS` ×2, screenshots written. Read `/tmp/dv_menu.png` + one map PNG (settings flags must not break map visuals).

- [ ] **Step 2: Commit any straggler fixes; update screenshots-based docs if needed**

```bash
git status   # should be clean except intended changes
```
