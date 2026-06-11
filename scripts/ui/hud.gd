class_name HUD
extends CanvasLayer
## In-match UI matching the key art: loadout slots + health/shield bottom-left,
## score/timer/skull-pips top-center, SOL pot, crosshair, kill feed, hitmarkers.

const BG := Color(0.04, 0.05, 0.12, 0.82)
const ACCENT := Color(0.6, 0.35, 1.0)
const CYAN := Color(0.2, 0.85, 1.0)
const GREEN := Color(0.25, 0.85, 0.35)
const BLUE := Color(0.25, 0.55, 1.0)
const SOLANA := Color(0.08, 0.94, 0.65)
const RED := Color(1.0, 0.3, 0.25)

var mm: MatchManager

var _hp_bar: ProgressBar
var _shield_bar: ProgressBar
var _slot_panels: Array[PanelContainer] = []
var _slot_ammo: Array[Label] = []
var _item_labels: Array[Label] = []
var _score_player: Label
var _score_bot: Label
var _timer_label: Label
var _skulls_player: Label
var _skulls_bot: Label
var _ammo_label: Label
var _reload_label: Label
var _pot_label: Label
var _crosshair: Control
var _hitmarker: Label
var _kill_feed: VBoxContainer
var _center_msg: Label
var _vignette: ColorRect
var _pause_menu: Control
var _end_screen: Control

func setup(manager: MatchManager) -> void:
	mm = manager
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	_build()
	mm.player.vitals_changed.connect(_refresh_vitals)
	mm.player.items_changed.connect(_refresh_items)
	mm.player.damaged.connect(_on_player_damaged)
	mm.player.weapons.ammo_changed.connect(_refresh_ammo)
	mm.player.weapons.weapon_changed.connect(func(_i: int) -> void: _refresh_slots())
	mm.player.weapons.hit_confirmed.connect(_on_hit_confirmed)
	_refresh_vitals()
	_refresh_ammo()
	_refresh_slots()
	_refresh_items()
	refresh_score()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and mm.paused:
		mm._toggle_pause()

func _process(_delta: float) -> void:
	if mm.phase == MatchManager.Phase.COUNTDOWN:
		_center_msg.text = str(int(ceil(mm.countdown))) if mm.countdown > 0.3 else "FIGHT!"
		_center_msg.visible = true
	elif mm.phase == MatchManager.Phase.FIGHT:
		_center_msg.text = "FIGHT!"
		_center_msg.visible = mm.time_left > GameState.match_time_limit - 1.0
	else:
		_center_msg.visible = false
	var t := int(mm.time_left)
	_timer_label.text = "%02d:%02d" % [floori(t / 60.0), t % 60]
	if mm.player.weapons.is_reloading():
		_reload_label.text = "RELOADING %d%%" % int(mm.player.weapons.reload_progress() * 100)
		_reload_label.visible = true
	else:
		_reload_label.visible = false
	_crosshair.queue_redraw()

# --- Build ----------------------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_vignette = ColorRect.new()
	_vignette.color = Color(1, 0, 0, 0)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_vignette)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_crosshair = Control.new()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	root.add_child(_crosshair)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)

	_hitmarker = _label("", 26, Color(1, 1, 1, 0))
	root.add_child(_hitmarker)
	_hitmarker.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hitmarker.position += Vector2(14, -42)

	_center_msg = _label("3", 84, Color.WHITE)
	_center_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_center_msg)
	_center_msg.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_center_msg.position.y = 150

	_build_top_panel(root)
	_build_bottom_left(root)
	_build_kill_feed(root)
	_build_pause_menu(root)
	_build_end_screen(root)

func _panel(parent: Control) -> PanelContainer:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = BG
	style.border_color = Color(ACCENT, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	p.add_theme_stylebox_override("panel", style)
	parent.add_child(p)
	return p

func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _build_top_panel(root: Control) -> void:
	var panel := _panel(root)
	panel.custom_minimum_size = Vector2(300, 0)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(v)
	var title := _label("1V1 DUEL — FIRST TO %d" % GameState.kills_to_win, 13, Color(0.8, 0.82, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_score_player = _label("0", 40, BLUE)
	_timer_label = _label("05:00", 26, Color.WHITE)
	_score_bot = _label("0", 40, RED)
	h.add_child(_score_player)
	h.add_child(_timer_label)
	h.add_child(_score_bot)
	var skulls := HBoxContainer.new()
	skulls.alignment = BoxContainer.ALIGNMENT_CENTER
	skulls.add_theme_constant_override("separation", 30)
	v.add_child(skulls)
	_skulls_player = _label("", 16, BLUE)
	_skulls_bot = _label("", 16, RED)
	skulls.add_child(_skulls_player)
	skulls.add_child(_skulls_bot)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP,
		Control.PRESET_MODE_MINSIZE, 12)

func _build_bottom_left(root: Control) -> void:
	var panel := _panel(root)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)

	v.add_child(_label("LOADOUT", 12, Color(0.7, 0.72, 0.95)))
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 6)
	v.add_child(slots)
	var defs := WeaponDB.all()
	for i in defs.size():
		var sp := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.08, 0.09, 0.18, 0.9)
		style.border_color = defs[i].tint
		style.set_border_width_all(1)
		style.set_corner_radius_all(6)
		style.content_margin_left = 8.0
		style.content_margin_right = 8.0
		style.content_margin_top = 5.0
		style.content_margin_bottom = 5.0
		sp.add_theme_stylebox_override("panel", style)
		slots.add_child(sp)
		var sv := VBoxContainer.new()
		sp.add_child(sv)
		var name_l := _label(defs[i].name, 10, Color(0.85, 0.86, 1.0))
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sv.add_child(name_l)
		var key_l := _label("[%d]" % (i + 1), 12, defs[i].tint)
		key_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sv.add_child(key_l)
		var ammo_l := _label("", 11, Color(0.7, 0.7, 0.85))
		ammo_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sv.add_child(ammo_l)
		_slot_panels.append(sp)
		_slot_ammo.append(ammo_l)
	# Items row
	var items := HBoxContainer.new()
	items.add_theme_constant_override("separation", 12)
	v.add_child(items)
	for item in [["SHIELD POTION [Q]", CYAN], ["HEAL KIT [F]", GREEN]]:
		var l := _label("", 12, item[1])
		items.add_child(l)
		_item_labels.append(l)

	# Bars
	_shield_bar = _bar(BLUE)
	v.add_child(_shield_bar)
	_hp_bar = _bar(GREEN)
	v.add_child(_hp_bar)

	# Ammo + pot row
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 20)
	v.add_child(bottom)
	_ammo_label = _label("30 / 120", 20, Color.WHITE)
	bottom.add_child(_ammo_label)
	_pot_label = _label("◎ %.2f SOL POT" % GameState.pot(), 16, SOLANA)
	bottom.add_child(_pot_label)
	_reload_label = _label("RELOADING", 14, Color(1.0, 0.8, 0.3))
	v.add_child(_reload_label)
	_reload_label.visible = false
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT,
		Control.PRESET_MODE_MINSIZE, 16)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN

func _bar(color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(320, 14)
	bar.show_percentage = false
	bar.max_value = 100.0
	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.1, 0.1, 0.18, 0.9)
	bg_style.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg_style)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

func _build_kill_feed(root: Control) -> void:
	_kill_feed = VBoxContainer.new()
	_kill_feed.custom_minimum_size = Vector2(310, 0)
	_kill_feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	_kill_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_kill_feed)
	_kill_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT,
		Control.PRESET_MODE_MINSIZE, 16)
	_kill_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN

func _build_pause_menu(root: Control) -> void:
	_pause_menu = _overlay(root, "PAUSED")
	var v: VBoxContainer = _pause_menu.get_meta("vbox")
	_menu_button(v, "RESUME", func() -> void: mm._toggle_pause())
	_menu_button(v, "QUIT TO MENU", func() -> void: mm.return_to_menu())
	_pause_menu.visible = false

func _build_end_screen(root: Control) -> void:
	_end_screen = _overlay(root, "")
	var v: VBoxContainer = _end_screen.get_meta("vbox")
	_menu_button(v, "REMATCH", func() -> void: mm.rematch())
	_menu_button(v, "BACK TO LOBBY", func() -> void: mm.return_to_menu())
	_end_screen.visible = false

func _overlay(root: Control, title: String) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.05, 0.75)
	root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)
	var t := _label(title, 56, Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.name = "Title"
	v.add_child(t)
	var sub := _label("", 22, SOLANA)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.name = "Subtitle"
	v.add_child(sub)
	dim.set_meta("vbox", v)
	dim.set_meta("title", t)
	dim.set_meta("subtitle", sub)
	return dim

func _menu_button(parent: Control, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 46)
	b.add_theme_font_size_override("font_size", 18)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.08, 0.22)
	style.border_color = ACCENT
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.bg_color = Color(0.18, 0.12, 0.35)
	b.add_theme_stylebox_override("hover", hover)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b

# --- Refresh --------------------------------------------------------------

func _refresh_vitals() -> void:
	_hp_bar.value = mm.player.health
	_shield_bar.value = mm.player.shield

func _refresh_ammo() -> void:
	var w := mm.player.weapons
	_ammo_label.text = "%d / %d" % [w.mag_ammo(), w.reserve_ammo()]
	for i in _slot_ammo.size():
		_slot_ammo[i].text = "%d/%d" % [w.mags[i], w.reserves[i]]

func _refresh_slots() -> void:
	var w := mm.player.weapons
	for i in _slot_panels.size():
		var style: StyleBoxFlat = _slot_panels[i].get_theme_stylebox("panel")
		style.set_border_width_all(3 if i == w.current else 1)
	_refresh_ammo()

func _refresh_items() -> void:
	_item_labels[0].text = "SHIELD x%d [Q]" % mm.player.shield_potions
	_item_labels[1].text = "HEAL x%d [F]" % mm.player.heal_kits

func refresh_score() -> void:
	_score_player.text = str(mm.player_kills)
	_score_bot.text = str(mm.bot_kills)
	var n := GameState.kills_to_win
	_skulls_player.text = "💀".repeat(mm.player_kills) + "·".repeat(n - mm.player_kills)
	_skulls_bot.text = "💀".repeat(mm.bot_kills) + "·".repeat(n - mm.bot_kills)

func push_kill_feed(killer: String, victim: String, by_player: bool) -> void:
	var l := _label("%s  🔫  %s" % [killer, victim], 14,
		Color(0.5, 0.8, 1.0) if by_player else Color(1.0, 0.5, 0.45))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kill_feed.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)

func _on_hit_confirmed(dmg: float, killed: bool, headshot: bool) -> void:
	_hitmarker.text = "✕" if not killed else "☠"
	_hitmarker.add_theme_color_override("font_color",
		Color(1.0, 0.85, 0.2) if headshot else Color.WHITE)
	_hitmarker.modulate = Color(1, 1, 1, 1)
	var tw := _hitmarker.create_tween()
	tw.tween_property(_hitmarker, "modulate:a", 0.0, 0.25)

func _on_player_damaged(_amount: float, _from: DuelPlayer) -> void:
	_vignette.color = Color(1, 0.1, 0.1, 0.18)
	var tw := _vignette.create_tween()
	tw.tween_property(_vignette, "color:a", 0.0, 0.35)

func show_pause(p: bool) -> void:
	_pause_menu.visible = p

func show_match_end(player_won: bool) -> void:
	var title: Label = _end_screen.get_meta("title")
	var sub: Label = _end_screen.get_meta("subtitle")
	if player_won:
		title.text = "VICTORY"
		title.add_theme_color_override("font_color", SOLANA)
		sub.text = "◎ +%.2f SOL  —  POT CLAIMED" % GameState.pot()
	else:
		title.text = "DEFEAT"
		title.add_theme_color_override("font_color", RED)
		sub.text = "◎ -%.2f SOL  —  POT LOST" % GameState.stake_sol
	_end_screen.visible = true

func _draw_crosshair() -> void:
	if mm.phase == MatchManager.Phase.OVER or mm.paused:
		return
	var w := mm.player.weapons
	var spread_px := 6.0 + w._current_spread_rad(w.current_def()) * 600.0
	var col := Color(1, 1, 1, 0.9)
	var seg := 7.0
	if mm.player.intent_aim and w.current_def().id == "sniper":
		# Sniper scope: circle + cross
		_crosshair.draw_arc(Vector2.ZERO, 60.0, 0, TAU, 48, Color(0, 0, 0, 0.9), 3.0)
		_crosshair.draw_line(Vector2(-60, 0), Vector2(60, 0), Color(0, 0, 0, 0.9), 1.5)
		_crosshair.draw_line(Vector2(0, -60), Vector2(0, 60), Color(0, 0, 0, 0.9), 1.5)
		return
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_crosshair.draw_line(dir * spread_px, dir * (spread_px + seg), col, 2.0)
	_crosshair.draw_circle(Vector2.ZERO, 1.5, col)
