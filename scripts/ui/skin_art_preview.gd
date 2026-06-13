class_name SkinArtPreview
extends Control
## Lobby-only skin concept viewer. These are imported 2D skin references,
## not gameplay-ready 3D character meshes.

signal closed
signal skin_equipped

const SKINS := {
	"penguin": {
		"title": "Penguin SOL Hoodie",
		"base": "res://assets/skins/penguin-sol-skin-sheet",
		"silhouette": "Wide hoodie, compact duelist stance",
		"materials": "Matte white fabric, glossy glasses, rubber sneakers"
	},
	"frog": {
		"title": "Frog Dark Tech",
		"base": "res://assets/skins/frog-sol-skin-sheet",
		"silhouette": "Broad head, heavy hoodie, grounded shooter stance",
		"materials": "Gloss frog skin, black fabric, gold chain, neon trims"
	}
}

const VIEWS := [
	{"label": "FRONT", "suffix": "front"},
	{"label": "3/4", "suffix": "three-quarter"},
	{"label": "SIDE", "suffix": "side"},
	{"label": "BACK", "suffix": "back"}
]

var _skin_id := "penguin"
var _view_idx := 0
var _title: Label
var _view_label: Label
var _hero: TextureRect
var _sheet: TextureRect
var _skin_buttons: Dictionary = {}
var _view_buttons: Array[Button] = []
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
	var heading := UiKit.label("SKIN CONCEPTS", 22, Color.WHITE)
	head.add_child(heading)
	head.add_child(UiKit.spacer(0))
	var close := UiKit.button("X", 16)
	close.custom_minimum_size = Vector2(42, 38)
	close.pressed.connect(_close)
	head.add_child(close)

	side.add_child(UiKit.label("Imported concept art for lobby review. Full 3D gameplay models still need a model pass.", 12, UiKit.MUTED))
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

	side.add_child(UiKit.spacer(4))
	side.add_child(UiKit.label("VIEW", 12, UiKit.MUTED))
	var view_grid := GridContainer.new()
	view_grid.columns = 2
	view_grid.add_theme_constant_override("h_separation", 8)
	view_grid.add_theme_constant_override("v_separation", 8)
	side.add_child(view_grid)
	for i in VIEWS.size():
		var b := UiKit.button(VIEWS[i].label, 14)
		b.custom_minimum_size = Vector2(145, 42)
		b.pressed.connect(_set_view.bind(i))
		view_grid.add_child(b)
		_view_buttons.append(b)

	side.add_child(UiKit.spacer(8))
	side.add_child(UiKit.label("SILHOUETTE", 12, UiKit.MUTED))
	_silhouette = UiKit.label("", 13, Color.WHITE)
	_silhouette.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_silhouette)
	side.add_child(UiKit.label("MATERIALS", 12, UiKit.MUTED))
	_materials = UiKit.label("", 13, Color.WHITE)
	_materials.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_materials)
	side.add_child(UiKit.spacer(0))
	side.add_child(UiKit.label("NOTE: exact 3D import requires converting this sheet into meshes/materials.", 11, Color(1.0, 0.78, 0.32)))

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
	_view_label = UiKit.label("", 15, UiKit.SOLANA)
	title_row.add_child(_view_label)

	var stage_row := HBoxContainer.new()
	stage_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_row.add_theme_constant_override("separation", 14)
	main.add_child(stage_row)

	_hero = TextureRect.new()
	_hero.custom_minimum_size = Vector2(480, 430)
	_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hero.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	_hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stage_row.add_child(_hero)
	stage_row.add_child(_build_stage())

	main.add_child(UiKit.label("FULL MODEL SHEET", 13, UiKit.MUTED))
	_sheet = TextureRect.new()
	_sheet.custom_minimum_size = Vector2(780, 210)
	_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	_sheet.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	main.add_child(_sheet)

## Live rotating view of the actual in-game glb model.
func _build_stage() -> Control:
	var holder := VBoxContainer.new()
	holder.custom_minimum_size = Vector2(330, 0)
	holder.add_theme_constant_override("separation", 6)
	holder.add_child(UiKit.label("IN-GAME 3D MODEL", 13, UiKit.MUTED))
	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(vpc)
	var sub := SubViewport.new()
	sub.own_world_3d = true
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.transparent_bg = true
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

func _set_view(view_idx: int) -> void:
	_view_idx = view_idx
	_refresh()

func _refresh() -> void:
	var skin: Dictionary = SKINS[_skin_id]
	var view: Dictionary = VIEWS[_view_idx]
	_title.text = skin.title
	_view_label.text = view.label + " VIEW"
	_silhouette.text = skin.silhouette
	_materials.text = skin.materials
	_hero.texture = load("%s-%s.png" % [skin.base, view.suffix])
	_sheet.texture = load("%s.png" % skin.base)
	if _stage_root and _stage_skin != _skin_id:
		_set_stage_model()
	var equipped := Settings.selected_skin == _skin_id
	_equip_btn.text = "EQUIPPED" if equipped else "USE THIS SKIN"
	_equip_btn.disabled = equipped

	for skin_id in _skin_buttons.keys():
		var b := _skin_buttons[skin_id] as Button
		b.button_pressed = skin_id == _skin_id
		var style := b.get_theme_stylebox("normal") as StyleBoxFlat
		style.border_color = UiKit.SOLANA if skin_id == _skin_id else UiKit.ACCENT
		style.set_border_width_all(2 if skin_id == _skin_id else 1)

	for i in _view_buttons.size():
		var b := _view_buttons[i]
		b.button_pressed = i == _view_idx
		var style := b.get_theme_stylebox("normal") as StyleBoxFlat
		style.border_color = UiKit.SOLANA if i == _view_idx else UiKit.ACCENT
		style.set_border_width_all(2 if i == _view_idx else 1)

func _close() -> void:
	visible = false
	closed.emit()
