class_name SkinArtPreview
extends Control
## Lobby locker: a live, rotating view of the equipped in-game character model.
## Pick a skin, see the actual GLB, and equip it.

signal closed
signal skin_equipped

const SKINS := {
	"penguin": {
		"title": "Penguin SOL Hoodie",
		"silhouette": "Wide hoodie, compact duelist stance",
		"materials": "Matte white fabric, glossy glasses, rubber sneakers"
	},
	"frog": {
		"title": "Frog Dark Tech",
		"silhouette": "Broad head, heavy hoodie, grounded shooter stance",
		"materials": "Gloss frog skin, black fabric, gold chain, neon trims"
	}
}

var _skin_id := "penguin"
var _title: Label
var _skin_buttons: Dictionary = {}
var _silhouette: Label
var _materials: Label
var _equip_btn: Button
var _stage_model: Node3D
var _stage_root: Node3D
var _stage_skin := ""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	_refresh()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_close()

func _build() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.54)
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for m in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(m, 34)
	add_child(margin)

	var panel := UiKit.panel(UiKit.CYAN)
	margin.add_child(panel)

	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 18)
	panel.add_child(root)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(310, 0)
	side.add_theme_constant_override("separation", 10)
	root.add_child(side)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	side.add_child(head)
	var heading := UiKit.label("LOCKER", 22, Color.WHITE)
	head.add_child(heading)
	head.add_child(UiKit.spacer(0))
	var close := UiKit.button("X", 16)
	close.custom_minimum_size = Vector2(42, 38)
	close.pressed.connect(_close)
	head.add_child(close)

	side.add_child(UiKit.label("Your equipped duelist, shown live in-game. Pick a skin and equip it.", 12, UiKit.MUTED))
	side.add_child(UiKit.spacer(4))
	side.add_child(UiKit.label("SKIN", 12, UiKit.MUTED))

	var skin_row := HBoxContainer.new()
	skin_row.add_theme_constant_override("separation", 8)
	side.add_child(skin_row)
	_add_skin_button(skin_row, "penguin")
	_add_skin_button(skin_row, "frog")

	side.add_child(UiKit.spacer(2))
	_equip_btn = UiKit.button("USE THIS SKIN", 15)
	_equip_btn.custom_minimum_size = Vector2(298, 48)
	_equip_btn.pressed.connect(_equip)
	side.add_child(_equip_btn)

	side.add_child(UiKit.spacer(8))
	side.add_child(UiKit.label("SILHOUETTE", 12, UiKit.MUTED))
	_silhouette = UiKit.label("", 13, Color.WHITE)
	_silhouette.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_silhouette)
	side.add_child(UiKit.label("MATERIALS", 12, UiKit.MUTED))
	_materials = UiKit.label("", 13, Color.WHITE)
	_materials.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_materials)

	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 12)
	root.add_child(main)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	main.add_child(title_row)
	_title = UiKit.label("", 34, Color.WHITE)
	title_row.add_child(_title)
	title_row.add_child(UiKit.spacer(0))
	title_row.add_child(UiKit.label("EQUIPPED LOOK", 15, UiKit.ACCENT))

	# The live rotating 3D model is the hero, filling the rest of the panel.
	main.add_child(_build_stage())

## Live rotating view of the actual in-game glb model — the locker's hero.
func _build_stage() -> Control:
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_theme_constant_override("separation", 6)
	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vpc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(vpc)
	var sub := SubViewport.new()
	sub.own_world_3d = true
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.transparent_bg = true
	sub.msaa_3d = Viewport.MSAA_4X            # crisp edges, no jaggies
	sub.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vpc.add_child(sub)
	_stage_root = Node3D.new()
	sub.add_child(_stage_root)
	var key := OmniLight3D.new()
	key.light_color = Color(0.95, 0.92, 1.0)
	key.light_energy = 2.6
	key.omni_range = 10.0
	key.position = Vector3(1.6, 2.4, 2.2)
	_stage_root.add_child(key)
	var rim := OmniLight3D.new()
	rim.light_color = UiKit.CYAN
	rim.light_energy = 1.8
	rim.omni_range = 8.0
	rim.position = Vector3(-2.0, 1.5, -1.6)
	_stage_root.add_child(rim)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.9
	dm.bottom_radius = 0.9
	dm.height = 0.02
	disc.mesh = dm
	disc.material_override = MapBase.glow(UiKit.ACCENT, 1.4)
	disc.position.y = -0.01
	_stage_root.add_child(disc)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.05, 3.0)
	cam.fov = 45
	# Built in _init (not yet in tree), so aim via basis instead of look_at()
	cam.basis = Basis.looking_at(Vector3(0, 0.75, 0) - cam.position)
	_stage_root.add_child(cam)
	cam.current = true
	_set_stage_model()
	return holder

func _set_stage_model() -> void:
	if _stage_model:
		_stage_model.queue_free()
	_stage_model = CharacterFactory.by_id(_skin_id)
	_stage_model.rotation.y = PI
	_stage_root.add_child(_stage_model)
	_stage_skin = _skin_id

func _process(delta: float) -> void:
	if visible and _stage_model:
		_stage_model.rotation.y += delta * 0.6

func _equip() -> void:
	Settings.selected_skin = _skin_id
	Settings.save_settings()
	_refresh()
	FX.play_2d(self, "res://audio/ui_equip.wav")
	skin_equipped.emit()

func _add_skin_button(row: HBoxContainer, skin_id: String) -> void:
	var b := UiKit.button(SKINS[skin_id].title, 13)
	b.custom_minimum_size = Vector2(145, 48)
	b.pressed.connect(_set_skin.bind(skin_id))
	row.add_child(b)
	_skin_buttons[skin_id] = b

func _set_skin(skin_id: String) -> void:
	_skin_id = skin_id
	_refresh()

func _refresh() -> void:
	var skin: Dictionary = SKINS[_skin_id]
	_title.text = skin.title
	_silhouette.text = skin.silhouette
	_materials.text = skin.materials
	if _stage_root and _stage_skin != _skin_id:
		_set_stage_model()
	var equipped := Settings.selected_skin == _skin_id
	_equip_btn.text = "EQUIPPED" if equipped else "USE THIS SKIN"
	_equip_btn.disabled = equipped

	for skin_id in _skin_buttons.keys():
		var b := _skin_buttons[skin_id] as Button
		b.button_pressed = skin_id == _skin_id
		var style := b.get_theme_stylebox("normal") as StyleBoxFlat
		style.border_color = UiKit.CYAN if skin_id == _skin_id else UiKit.ACCENT
		style.set_border_width_all(2 if skin_id == _skin_id else 1)

func _close() -> void:
	visible = false
	closed.emit()
