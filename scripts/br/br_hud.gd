class_name BrHud
extends CanvasLayer
## Mini Royale HUD (spec §12): alive/kill counters, zone timer + banner,
## inventory strip, death/placement screen, victory screen. UiKit style.

## Duck-typed: BrMatchManager offline or NetBrClient online — both expose
## human/fighters/kills/zone/phase/spectate_next/return_to_menu.
var mm: Node
var _alive_label: Label
var _minimap: Control
var _minimap_tex: TextureRect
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
	_build_minimap()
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

# --- minimap (spec §12) -------------------------------------------------------
# One frozen top-down ortho render of the map (UPDATE_ONCE = zero per-frame
# cost) + an overlay drawing only self and the zone rings. No enemy blips.

const MINIMAP_PX := 190.0

func _build_minimap() -> void:
	var map_size: float = mm.map.map_size
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 256)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = map_size
	cam.near = 5.0
	cam.far = 130.0  # camera at y=120 sees down to y=-10; airborne droppers don't
	vp.add_child(cam)
	cam.position = Vector3(0, 120, 0)
	cam.basis = Basis.looking_at(Vector3.DOWN, Vector3.FORWARD)
	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_TOP_LEFT)
	frame.position = Vector2(14, 14)
	frame.add_theme_stylebox_override("panel",
		UiKit.flat_style(Color(0.02, 0.03, 0.08, 0.65), UiKit.CYAN, 1, 6))
	add_child(frame)
	_minimap_tex = TextureRect.new()
	_minimap_tex.clip_contents = true  # zone rings stay inside the frame
	_minimap_tex.texture = vp.get_texture()
	_minimap_tex.custom_minimum_size = Vector2(MINIMAP_PX, MINIMAP_PX)
	_minimap_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.add_child(_minimap_tex)
	_minimap = MinimapOverlay.new()
	_minimap.hud = self
	_minimap_tex.add_child(_minimap)
	_minimap.set_anchors_preset(Control.PRESET_FULL_RECT)

func minimap_uv(world: Vector3) -> Vector2:
	var map_size: float = mm.map.map_size
	return (Vector2(world.x, world.z) / map_size + Vector2(0.5, 0.5)) \
		* MINIMAP_PX

class MinimapOverlay:
	extends Control
	var hud: BrHud

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var mm: Node = hud.mm
		# Zone rings: current (violet) + next (white) once the zone is live
		if mm.zone and mm.zone.config and mm.zone.radius < mm.map.map_size:
			var scale_f: float = BrHud.MINIMAP_PX / mm.map.map_size
			draw_arc(hud.minimap_uv(mm.zone.center), mm.zone.radius * scale_f,
				0, TAU, 48, Color(0.6, 0.35, 1.0, 0.9), 2.0)
			if mm.zone.next_radius > 0.5 and mm.zone.next_radius < mm.zone.radius:
				draw_arc(hud.minimap_uv(mm.zone.next_center),
					mm.zone.next_radius * scale_f, 0, TAU, 48,
					Color(1, 1, 1, 0.7), 1.0)
		# Self: a heading triangle
		if mm.human and mm.human.alive:
			var p: Vector2 = hud.minimap_uv(mm.human.global_position)
			var yaw: float = mm.human.look_yaw
			var fwd := Vector2(-sin(yaw), -cos(yaw))
			var side := Vector2(-fwd.y, fwd.x)
			draw_colored_polygon(PackedVector2Array([
				p + fwd * 7.0, p - fwd * 3.5 + side * 4.0,
				p - fwd * 3.5 - side * 4.0]), UiKit.SOLANA)

func show_stake_banner(entry_fee: float) -> void:
	_banner.text = "STAKED MATCH %.2f SOL — SIGN ENTRY IN PHANTOM" % entry_fee
	_banner.visible = true
	_banner_timer = 12.0

func show_stake_result(ok: bool, detail: String) -> void:
	if ok:
		_banner.text = "ENTRY CONFIRMED — YOU'RE IN THE POOL"
		_banner.add_theme_color_override("font_color", UiKit.SOLANA)
	else:
		_banner.text = "ENTRY FAILED — %s" % detail.to_upper().left(40)
		_banner.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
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
