class_name BrHud
extends CanvasLayer
## Mini Royale HUD (spec §12): alive/kill counters, zone timer + banner,
## inventory strip, death/placement screen, victory screen. UiKit style.

## Duck-typed: BrMatchManager offline or NetBrClient online — both expose
## human/fighters/kills/zone/phase/spectate_next/return_to_menu.
var mm: Node
var _alive_label: Label
var _kills_label: Label
var _zone_label: Label
var _banner: Label
var _vitals: Label
var _inv_label: Label
var _death_panel: PanelContainer
var _victory_panel: PanelContainer
var _spectate_label: Label
var _banner_timer := 0.0

func setup(p_mm: Node) -> void:
	mm = p_mm

func _ready() -> void:
	layer = 10
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top.position = Vector2(-260, 14)
	top.add_theme_constant_override("separation", 18)
	add_child(top)
	_alive_label = UiKit.label("ALIVE 8", 22, UiKit.CYAN)
	top.add_child(_alive_label)
	_kills_label = UiKit.label("KILLS 0", 22, UiKit.SOLANA)
	top.add_child(_kills_label)
	_zone_label = UiKit.label("", 18, UiKit.MUTED)
	_zone_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_zone_label.position = Vector2(-90, 16)
	add_child(_zone_label)
	_banner = UiKit.label("", 30, Color(0.7, 0.45, 1.0))
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.position = Vector2(-140, 70)
	_banner.visible = false
	add_child(_banner)
	_vitals = UiKit.label("", 20, Color(0.95, 0.97, 1.0))
	_vitals.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_vitals.position = Vector2(18, -80)
	add_child(_vitals)
	_inv_label = UiKit.label("UNARMED", 18, UiKit.MUTED)
	_inv_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_inv_label.position = Vector2(18, -46)
	add_child(_inv_label)
	_spectate_label = UiKit.label("", 18, UiKit.MUTED)
	_spectate_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_spectate_label.position = Vector2(-140, -60)
	add_child(_spectate_label)
	if mm.human:
		mm.human.vitals_changed.connect(_refresh_vitals)
		mm.human.items_changed.connect(_refresh_vitals)
		mm.human.weapons.ammo_changed.connect(_refresh_inventory)
		mm.human.weapons.weapon_changed.connect(
			func(_i: int) -> void: _refresh_inventory())
	mm.zone.phase_changed.connect(on_zone_phase)
	_refresh_vitals()
	_refresh_inventory()

func _process(delta: float) -> void:
	if mm.phase == 0:
		_zone_label.text = "DROPPING..."
	elif not mm.zone.finished:
		var verb := "SHRINKING" if mm.zone.shrinking else "NEXT ZONE"
		_zone_label.text = "%s %d:%02d" % [verb,
			int(mm.zone.phase_time_left) / 60, int(mm.zone.phase_time_left) % 60]
	else:
		_zone_label.text = "ZONE CLOSED"
	if _banner.visible:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner.visible = false

func on_zone_phase(_phase: int, shrinking: bool) -> void:
	_banner.text = "ZONE SHRINKING" if shrinking else "NEW ZONE MARKED"
	_banner.visible = true
	_banner_timer = 2.5

func on_elimination(victim: DuelPlayer, killer: DuelPlayer, alive: int) -> void:
	_alive_label.text = "ALIVE %d" % alive
	if killer == mm.human:
		_kills_label.text = "KILLS %d" % int(mm.kills.get(mm.human, 0))
		_banner.text = "ELIMINATED %s" % victim.display_name
		_banner.visible = true
		_banner_timer = 2.0

func _refresh_vitals() -> void:
	if not mm.human:
		return
	_vitals.text = "HP %d  SH %d   [Q]x%d [F]x%d" % [int(mm.human.health),
		int(mm.human.shield), mm.human.shield_potions, mm.human.heal_kits]

func _refresh_inventory() -> void:
	if not mm.human:
		return
	var w: WeaponManager = mm.human.weapons
	if not w.has_weapon():
		_inv_label.text = "UNARMED — find a weapon!"
		_inv_label.add_theme_color_override("font_color", UiKit.MUTED)
		return
	var parts: PackedStringArray = []
	for i in w.defs.size():
		if w.owned[i]:
			var tag := str(w.defs[i].name).to_upper()
			if i == w.current:
				tag = "[%s %d/%d]" % [tag, w.mags[i], w.reserves[i]]
			parts.append(tag)
	_inv_label.text = " ".join(parts)
	_inv_label.add_theme_color_override("font_color",
		BrLoot.RARITY_COLORS[w.rarity[w.current]])

func show_stake_banner(entry_fee: float) -> void:
	_banner.text = "STAKED MATCH — ◎%.2f ENTRY" % entry_fee
	_banner.visible = true
	_banner_timer = 6.0

func set_spectate_name(n: String) -> void:
	_spectate_label.text = "SPECTATING %s — click to cycle" % n

func show_death_screen(placement: int, kill_count: int) -> void:
	_death_panel = _end_panel("ELIMINATED", Color(1.0, 0.35, 0.3),
		"#%d OF %d   ·   %d KILLS" % [placement, mm.fighters.size(), kill_count],
		"SPECTATE", func() -> void:
			_death_panel.visible = false
			mm.spectate_next())
	add_child(_death_panel)

func show_victory(kill_count: int) -> void:
	if _death_panel:
		_death_panel.visible = false
	_victory_panel = _end_panel("VICTORY", UiKit.SOLANA,
		"#1 OF %d   ·   %d KILLS" % [mm.fighters.size(), kill_count],
		"", Callable())
	add_child(_victory_panel)

func _end_panel(title: String, title_color: Color, subtitle: String,
		extra_btn: String, extra_cb: Callable) -> PanelContainer:
	var panel := UiKit.panel(title_color)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-190, -120)
	panel.custom_minimum_size = Vector2(380, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(UiKit.label(title, 40, title_color))
	box.add_child(UiKit.label(subtitle, 20, Color(0.92, 0.94, 1.0)))
	box.add_child(UiKit.spacer(6))
	if extra_btn != "":
		var b := UiKit.button(extra_btn)
		b.pressed.connect(extra_cb)
		box.add_child(b)
	var leave := UiKit.button("LEAVE")
	leave.pressed.connect(mm.return_to_menu)
	box.add_child(leave)
	return panel

func _unhandled_input(event: InputEvent) -> void:
	# Click cycles spectate targets after death
	if mm.human and not mm.human.alive and mm.phase != 2 \
			and event is InputEventMouseButton and event.pressed \
			and (_death_panel == null or not _death_panel.visible):
		mm.spectate_next()
