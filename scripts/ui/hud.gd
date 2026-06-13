class_name HUD
extends CanvasLayer
## In-match UI matching the key art: loadout slots + health/shield bottom-left,
## score/timer/skull-pips top-center, SOL pot, crosshair, kill feed, hitmarkers,
## directional damage indicators, kill banners, death screen, Tab scoreboard.

const BG := Color(0.04, 0.05, 0.12, 0.82)
const ACCENT := Color(0.6, 0.35, 1.0)
const CYAN := Color(0.2, 0.85, 1.0)
const GREEN := Color(0.25, 0.85, 0.35)
const BLUE := Color(0.25, 0.55, 1.0)
const SOLANA := Color(0.08, 0.94, 0.65)
const RED := Color(1.0, 0.3, 0.25)
const LOW_HP := 30.0

# Duck-typed: MatchManager offline, NetMatchClient online. Both expose
# player/bot/phase/countdown/time_left/paused/scores/stats + the menu calls.
var mm

var _hp_bar: ProgressBar
var _shield_bar: ProgressBar
var _hp_val: Label
var _shield_val: Label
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
var _scope: Control
var _crosshair_hot := false
var _kill_flash := 0.0
var _hitmarker: Label
var _kill_feed: VBoxContainer
var _center_msg: Label
var _vignette: ColorRect
var _flash_a := 0.0
var _dmg_ring: Control
var _dmg_events: Array[Dictionary] = []
var _banner_label: Label
var _streak_label: Label
var _overdrive_label: Label
var _death_panel: Control
var _death_killer: Label
var _death_count: Label
var _respawn_left := 0.0
var _scoreboard: Control
var _sb_cells := {}
var _fps_label: Label
var _fps_timer := 0.0
var _pause_menu: Control
var _end_screen: Control

func setup(manager) -> void:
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

func _process(delta: float) -> void:
	if mm.phase == MatchManager.Phase.COUNTDOWN:
		_center_msg.text = str(int(ceil(mm.countdown))) if mm.countdown > 0.3 else "FIGHT!"
		_center_msg.visible = true
	elif mm.phase == MatchManager.Phase.FIGHT:
		_center_msg.text = "FIGHT!"
		_center_msg.visible = mm.time_left > GameState.match_time_limit - 1.0
	else:
		_center_msg.visible = false
	var t: int = int(mm.time_left)
	_timer_label.text = "%02d:%02d" % [floori(t / 60.0), t % 60]
	if mm.player.overdrive_left > 0.0:
		_overdrive_label.text = "⚡ OVERDRIVE %.1f" % mm.player.overdrive_left
		_overdrive_label.visible = true
	else:
		_overdrive_label.visible = false
	_update_ammo_state()
	_update_vignette(delta)
	_update_dmg_ring(delta)
	_update_crosshair_state(delta)
	_update_death_screen(delta)
	_update_scoreboard()
	_update_fps(delta)
	_crosshair.queue_redraw()
	_scope.visible = mm.player.scoped and mm.player.alive
	if _scope.visible:
		_scope.queue_redraw()

# --- Per-frame state --------------------------------------------------------

func _update_ammo_state() -> void:
	var w: WeaponManager = mm.player.weapons
	if w.is_reloading():
		_reload_label.text = "RELOADING %d%%" % int(w.reload_progress() * 100)
		_reload_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.3))
		_reload_label.visible = true
	elif w.mag_ammo() == 0:
		_reload_label.text = "RELOAD [R]"
		_reload_label.add_theme_color_override("font_color", RED)
		_reload_label.visible = true
	else:
		_reload_label.visible = false
	var frac := float(w.mag_ammo()) / maxf(1.0, float(w.current_def().mag))
	var col := Color.WHITE
	if w.mag_ammo() == 0:
		col = RED
	elif frac <= 0.3:
		col = Color(1.0, 0.85, 0.3)
	_ammo_label.add_theme_color_override("font_color", col)

func _update_vignette(delta: float) -> void:
	_flash_a = maxf(0.0, _flash_a - delta * 1.4)
	var base := 0.0
	if mm.player.alive and mm.player.health < LOW_HP and mm.phase == MatchManager.Phase.FIGHT:
		base = 0.10 + 0.07 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.007))
	_vignette.color = Color(1.0, 0.08, 0.08, maxf(base, _flash_a))

func _update_dmg_ring(delta: float) -> void:
	for e in _dmg_events:
		e.ttl -= delta
	_dmg_events = _dmg_events.filter(func(e: Dictionary) -> bool: return e.ttl > 0.0)
	_dmg_ring.queue_redraw()

func _update_crosshair_state(delta: float) -> void:
	_kill_flash = maxf(0.0, _kill_flash - delta * 4.0)
	_crosshair_hot = false
	var cam: Camera3D = mm.player.camera
	if cam and mm.player.alive:
		var space: PhysicsDirectSpaceState3D = mm.player.get_world_3d().direct_space_state
		var from: Vector3 = cam.global_position
		var to: Vector3 = from - cam.global_transform.basis.z * 300.0
		var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2, [mm.player.get_rid()])
		var res: Dictionary = space.intersect_ray(q)
		_crosshair_hot = res and res.collider is DuelPlayer and res.collider.alive

func _update_death_screen(delta: float) -> void:
	if not _death_panel.visible:
		return
	_respawn_left = maxf(0.0, _respawn_left - delta)
	_death_count.text = "RESPAWNING IN %.1f" % _respawn_left

func _update_scoreboard() -> void:
	var show: bool = Input.is_physical_key_pressed(KEY_TAB) \
		and mm.phase != MatchManager.Phase.OVER and not mm.paused
	_scoreboard.visible = show
	if not show:
		return
	_fill_sb_row("you", mm.player_kills, mm.player_stats)
	_fill_sb_row("bot", mm.bot_kills, mm.bot_stats)

func _fill_sb_row(row: String, kills: int, s: Dictionary) -> void:
	var cells: Array = _sb_cells[row]
	cells[0].text = str(kills)
	cells[1].text = str(int(s.damage))
	cells[2].text = "%d%%" % mini(100, int(100.0 * s.hits / maxi(1, s.shots)))
	cells[3].text = str(s.headshots)
	cells[4].text = str(s.best_streak)

func _update_fps(delta: float) -> void:
	_fps_timer -= delta
	if _fps_timer <= 0.0:
		_fps_timer = 0.25
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()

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

	_dmg_ring = Control.new()
	_dmg_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dmg_ring.draw.connect(_draw_dmg_ring)
	root.add_child(_dmg_ring)
	_dmg_ring.set_anchors_and_offsets_preset(Control.PRESET_CENTER)

	_crosshair = Control.new()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	root.add_child(_crosshair)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)

	_scope = Control.new()
	_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope.draw.connect(_draw_scope)
	root.add_child(_scope)
	_scope.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scope.visible = false

	_hitmarker = _label("", 26, Color(1, 1, 1, 0))
	root.add_child(_hitmarker)
	_hitmarker.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hitmarker.position += Vector2(14, -42)

	_center_msg = _label("3", 84, Color.WHITE)
	_center_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_center_msg)
	_center_msg.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_center_msg.position.y = 150

	_build_kill_banner(root)
	_build_death_screen(root)
	_build_top_panel(root)
	_build_bottom_left(root)
	_build_kill_feed(root)
	_build_fps(root)
	_build_scoreboard(root)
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

func _build_kill_banner(root: Control) -> void:
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	v.position.y += 110
	_banner_label = _label("", 30, Color(1.0, 0.9, 0.4))
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_banner_label)
	_streak_label = _label("", 22, RED)
	_streak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_streak_label)
	_banner_label.modulate.a = 0.0
	_streak_label.modulate.a = 0.0
	_overdrive_label = _label("", 20, Color(1.0, 0.2, 0.75))
	_overdrive_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_overdrive_label)
	_overdrive_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_overdrive_label.position.y += 70
	_overdrive_label.visible = false

func _build_death_screen(root: Control) -> void:
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	v.position.y = 230
	_death_killer = _label("ELIMINATED BY KEK_SNIPER", 38, RED)
	_death_killer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_death_killer)
	_death_count = _label("RESPAWNING IN 2.5", 20, Color(0.85, 0.86, 1.0))
	_death_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_death_count)
	_death_panel = v
	v.visible = false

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
	var hint := _label("HOLD [TAB] FOR STATS", 10, Color(0.6, 0.62, 0.85))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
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

	# Bars with numeric values
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 8)
	v.add_child(sh)
	_shield_bar = _bar(BLUE)
	sh.add_child(_shield_bar)
	_shield_val = _label("100", 13, BLUE)
	_shield_val.custom_minimum_size = Vector2(34, 0)
	sh.add_child(_shield_val)
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 8)
	v.add_child(hh)
	_hp_bar = _bar(GREEN)
	hh.add_child(_hp_bar)
	_hp_val = _label("100", 13, GREEN)
	_hp_val.custom_minimum_size = Vector2(34, 0)
	hh.add_child(_hp_val)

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
	_kill_feed.position.y += 26
	_kill_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN

func _build_fps(root: Control) -> void:
	_fps_label = _label("0 FPS", 12, Color(0.65, 0.68, 0.9))
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_fps_label)
	_fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT,
		Control.PRESET_MODE_MINSIZE, 8)
	_fps_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN

func _build_scoreboard(root: Control) -> void:
	var panel := _panel(root)
	panel.custom_minimum_size = Vector2(520, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var title := _label("MATCH STATS", 18, Color(0.85, 0.86, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	for head in ["", "KILLS", "DMG", "ACC", "HS", "STREAK"]:
		var h := _label(head, 13, Color(0.6, 0.62, 0.85))
		grid.add_child(h)
	for row in [["you", "YOU", BLUE], ["bot", mm.bot.display_name, RED]]:
		var name_l := _label(row[1], 15, row[2])
		grid.add_child(name_l)
		var cells: Array = []
		for i in 5:
			var c := _label("0", 15, Color.WHITE)
			grid.add_child(c)
			cells.append(c)
		_sb_cells[row[0]] = cells
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.visible = false
	_scoreboard = panel

func _build_pause_menu(root: Control) -> void:
	_pause_menu = _overlay(root, "PAUSED")
	var v: VBoxContainer = _pause_menu.get_meta("vbox")
	_menu_button(v, "RESUME", func() -> void: mm._toggle_pause())
	_menu_button(v, "QUIT TO MENU", func() -> void: mm.return_to_menu())
	_pause_menu.visible = false

func _build_end_screen(root: Control) -> void:
	_end_screen = _overlay(root, "")
	var v: VBoxContainer = _end_screen.get_meta("vbox")
	var stats := _label("", 16, Color(0.8, 0.82, 1.0))
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.name = "Stats"
	v.add_child(stats)
	_end_screen.set_meta("stats", stats)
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
	_hp_val.text = str(int(ceil(mm.player.health)))
	_shield_val.text = str(int(ceil(mm.player.shield)))

func _refresh_ammo() -> void:
	var w: WeaponManager = mm.player.weapons
	_ammo_label.text = "%d / %d" % [w.mag_ammo(), w.reserve_ammo()]
	for i in _slot_ammo.size():
		_slot_ammo[i].text = "%d/%d" % [w.mags[i], w.reserves[i]]

func _refresh_slots() -> void:
	var w: WeaponManager = mm.player.weapons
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

func push_pickup_feed(item: String, by_player: bool, color: Color) -> void:
	var who: String = "YOU" if by_player else mm.bot.display_name
	var l := _label("%s  ◆  %s" % [who, item], 14, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kill_feed.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)

func show_kill_banner(victim: String, streak: int) -> void:
	_kill_flash = 1.0
	_banner_label.text = "⚔  ELIMINATED %s" % victim
	var names := {2: "DOUBLE KILL", 3: "TRIPLE KILL", 4: "KILLING SPREE"}
	_streak_label.text = names.get(streak, "UNSTOPPABLE" if streak >= 5 else "")
	for l: Label in [_banner_label, _streak_label]:
		l.modulate.a = 1.0
		l.scale = Vector2(1.25, 1.25)
		l.pivot_offset = l.size / 2.0
		var tw := l.create_tween()
		tw.tween_property(l, "scale", Vector2.ONE, 0.12) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(1.6)
		tw.tween_property(l, "modulate:a", 0.0, 0.4)

func show_death_screen(killer_name: String, respawn_in: float) -> void:
	_death_killer.text = "ELIMINATED BY %s" % killer_name
	_respawn_left = respawn_in
	_death_panel.visible = true

func hide_death_screen() -> void:
	_death_panel.visible = false

func _on_hit_confirmed(dmg: float, killed: bool, headshot: bool) -> void:
	_hitmarker.text = "✕" if not killed else "☠"
	_hitmarker.add_theme_color_override("font_color",
		Color(1.0, 0.85, 0.2) if headshot else Color.WHITE)
	_hitmarker.modulate = Color(1, 1, 1, 1)
	var tw := _hitmarker.create_tween()
	tw.tween_property(_hitmarker, "modulate:a", 0.0, 0.25)

func _on_player_damaged(amount: float, from: DuelPlayer) -> void:
	_flash_a = clampf(0.22 + amount * 0.004, 0.0, 0.4)
	if from and from != mm.player:
		_dmg_events.append({"pos": from.global_position, "ttl": 1.2})

func show_pause(p: bool) -> void:
	_pause_menu.visible = p

func show_match_end(player_won: bool) -> void:
	var title: Label = _end_screen.get_meta("title")
	var sub: Label = _end_screen.get_meta("subtitle")
	var stats: Label = _end_screen.get_meta("stats")
	if player_won:
		title.text = "VICTORY"
		title.add_theme_color_override("font_color", SOLANA)
		sub.text = "◎ +%.2f SOL  —  POT CLAIMED" % GameState.pot()
	else:
		title.text = "DEFEAT"
		title.add_theme_color_override("font_color", RED)
		sub.text = "◎ -%.2f SOL  —  POT LOST" % GameState.stake_sol
	var s: Dictionary = mm.player_stats
	stats.text = "K/D %d/%d   ·   DMG %d   ·   ACC %d%%   ·   HS %d   ·   BEST STREAK %d" % [
		mm.player_kills, mm.bot_kills, int(s.damage),
		mini(100, int(100.0 * s.hits / maxi(1, s.shots))), s.headshots, s.best_streak]
	_end_screen.visible = true

# --- Drawing ----------------------------------------------------------------

func _draw_crosshair() -> void:
	if mm.phase == MatchManager.Phase.OVER or mm.paused or not mm.player.alive:
		return
	var w: WeaponManager = mm.player.weapons
	var spread_px := 6.0 + w._current_spread_rad(w.current_def()) * 600.0 + _kill_flash * 10.0
	var col := Color(1.0, 0.25, 0.2, 0.95) if _crosshair_hot else Color(1, 1, 1, 0.9)
	var seg := 7.0
	if mm.player.scoped:
		return  # full scope overlay owns the screen
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_crosshair.draw_line(dir * spread_px, dir * (spread_px + seg), col, 2.0)
	_crosshair.draw_circle(Vector2.ZERO, 1.5, col)

func _draw_scope() -> void:
	var s := _scope.size
	var c := s / 2.0
	var r := minf(s.x, s.y) * 0.42
	var black := Color(0.01, 0.01, 0.02, 0.99)
	# Blacked-out surround: one fat annulus stroke from the scope edge out
	# past the screen corners (cheaper than masking).
	var outer := s.length()
	_scope.draw_arc(c, r + outer / 2.0, 0, TAU, 96, black, outer)
	# Scope ring + cyan accent
	_scope.draw_arc(c, r, 0, TAU, 96, Color(0.05, 0.05, 0.07), 6.0)
	_scope.draw_arc(c, r - 5.0, 0, TAU, 96, Color(UiKit.CYAN, 0.4), 2.0)
	# Reticle: hairline cross + mil ticks
	var ret := Color(0, 0, 0, 0.9)
	_scope.draw_line(c - Vector2(r, 0), c + Vector2(r, 0), ret, 1.5)
	_scope.draw_line(c - Vector2(0, r), c + Vector2(0, r), ret, 1.5)
	for frac: float in [0.25, 0.5, 0.75]:
		var t := r * frac
		for off: Vector2 in [Vector2(t, 0), Vector2(-t, 0), Vector2(0, t), Vector2(0, -t)]:
			var perp := Vector2(off.y, off.x).normalized() * 7.0
			_scope.draw_line(c + off - perp, c + off + perp, ret, 1.5)
	_scope.draw_circle(c, 2.0, Color(UiKit.CYAN, 0.9))

func _draw_dmg_ring() -> void:
	if not mm.player.alive:
		return
	for e in _dmg_events:
		var local: Vector3 = mm.player.global_transform.basis.inverse() \
			* (e.pos - mm.player.global_position)
		var ang := atan2(local.x, -local.z) - PI / 2.0
		var a: float = clampf(e.ttl / 1.2, 0.0, 1.0)
		_dmg_ring.draw_arc(Vector2.ZERO, 72.0, ang - 0.35, ang + 0.35, 14,
			Color(1.0, 0.15, 0.1, 0.85 * a), 7.0)
