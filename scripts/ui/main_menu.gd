extends Control
## Duelverse lobby: rotating character podium in 3D behind a UI overlay with
## map select, SOL stake, and the DUEL button.

const ACCENT := Color(0.6, 0.35, 1.0)
const CYAN := Color(0.2, 0.85, 1.0)
const SOLANA := Color(0.08, 0.94, 0.65)
const BG := Color(0.04, 0.05, 0.12, 0.85)

var _podium_root: Node3D
var _penguin: Node3D
var _map_buttons: Array[Button] = []
var _stake_label: Label
var _stakes := [0.1, 0.25, 0.5, 1.0, 2.5, 5.0]
var _stake_idx := 3

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_3d_backdrop()
	_build_ui()

func _process(delta: float) -> void:
	if _penguin:
		_penguin.rotation.y += delta * 0.6

func _build_3d_backdrop() -> void:
	var vp := SubViewportContainer.new()
	vp.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.stretch = true
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vp)
	var sub := SubViewport.new()
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.add_child(sub)
	_podium_root = Node3D.new()
	sub.add_child(_podium_root)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.015, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.22, 0.5)
	env.ambient_light_energy = 0.9
	env.glow_enabled = true
	env.glow_intensity = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.15, 0.08, 0.3)
	env.fog_density = 0.02
	var we := WorldEnvironment.new()
	we.environment = env
	_podium_root.add_child(we)

	var key := OmniLight3D.new()
	key.light_color = Color(0.8, 0.6, 1.0)
	key.light_energy = 3.0
	key.omni_range = 12.0
	key.position = Vector3(2, 3, 3)
	_podium_root.add_child(key)
	var rim := OmniLight3D.new()
	rim.light_color = CYAN
	rim.light_energy = 2.0
	rim.omni_range = 10.0
	rim.position = Vector3(-3, 2, -2)
	_podium_root.add_child(rim)

	# Podium
	var podium := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.1
	cyl.bottom_radius = 1.3
	cyl.height = 0.3
	podium.mesh = cyl
	podium.material_override = MapBase.mat(Color(0.08, 0.08, 0.15), 0.3, 0.6)
	podium.position = Vector3(1.2, -0.15, 0)
	_podium_root.add_child(podium)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.15
	torus.outer_radius = 1.3
	ring.mesh = torus
	ring.material_override = MapBase.glow(ACCENT, 2.5)
	ring.position = Vector3(1.2, 0.02, 0)
	_podium_root.add_child(ring)

	_penguin = CharacterFactory.penguin()
	_penguin.position = Vector3(1.2, 0.0, 0)
	_podium_root.add_child(_penguin)
	var gun := CharacterFactory.gun(WeaponDB.all()[0])
	gun.position = Vector3(0.12, 0.86, -0.48)
	_penguin.add_child(gun)

	# Floating neon panels behind
	for i in 7:
		var p := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.8, randf_range(1.5, 4.0), 0.1)
		p.mesh = bm
		p.material_override = MapBase.glow(
			[ACCENT, CYAN, Color(1.0, 0.2, 0.75)][i % 3], 1.2)
		p.position = Vector3(randf_range(-5, 6), randf_range(0, 3), randf_range(-6, -3))
		_podium_root.add_child(p)

	var cam := Camera3D.new()
	cam.position = Vector3(0.3, 1.3, 3.4)
	cam.fov = 55
	_podium_root.add_child(cam)
	cam.look_at(Vector3(1.0, 0.9, 0), Vector3.UP)
	cam.current = true

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 60)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_bottom", 40)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margin.add_child(v)

	var logo := _label("DUELVERSE", 64, Color.WHITE)
	v.add_child(logo)
	var tag := _label("PURE AIM. PURE MOVEMENT. PURE DUELS.", 16, CYAN)
	v.add_child(tag)
	var powered := _label("◎ POWERED BY SOLANA", 14, SOLANA)
	v.add_child(powered)
	v.add_child(_spacer(20))

	v.add_child(_label("SELECT MAP", 18, Color(0.8, 0.8, 1.0)))
	var maps := GridContainer.new()
	maps.columns = 3
	maps.add_theme_constant_override("h_separation", 10)
	maps.add_theme_constant_override("v_separation", 10)
	v.add_child(maps)
	for map_id: GameState.MapId in GameState.map_names.keys():
		var b := _button("%s\n%s" % [GameState.map_names[map_id], GameState.map_taglines[map_id]])
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(215, 64)
		b.pressed.connect(_select_map.bind(map_id))
		maps.add_child(b)
		_map_buttons.append(b)
	_select_map(GameState.selected_map)

	v.add_child(_spacer(10))
	v.add_child(_label("YOUR STAKE", 18, Color(0.8, 0.8, 1.0)))
	var stake_row := HBoxContainer.new()
	stake_row.add_theme_constant_override("separation", 12)
	v.add_child(stake_row)
	var minus := _button("−")
	minus.custom_minimum_size = Vector2(46, 46)
	minus.pressed.connect(_change_stake.bind(-1))
	stake_row.add_child(minus)
	_stake_label = _label("◎ %.2f SOL" % _stakes[_stake_idx], 28, SOLANA)
	stake_row.add_child(_stake_label)
	var plus := _button("+")
	plus.custom_minimum_size = Vector2(46, 46)
	plus.pressed.connect(_change_stake.bind(1))
	stake_row.add_child(plus)
	var pot_note := _label("Opponent matches your stake. Winner takes the pot.", 13,
		Color(0.65, 0.67, 0.85))
	v.add_child(pot_note)

	v.add_child(_spacer(16))
	var duel := _button("⚔  FIND DUEL")
	duel.custom_minimum_size = Vector2(456, 64)
	duel.add_theme_font_size_override("font_size", 26)
	duel.pressed.connect(_find_online_duel)
	v.add_child(duel)
	var practice := _button("🤖  PRACTICE VS BOT")
	practice.custom_minimum_size = Vector2(456, 40)
	practice.pressed.connect(_start_match)
	v.add_child(practice)
	var controls := _label(
		"WASD move · SHIFT sprint · CTRL slide · SPACE jump\nMOUSE aim · RMB ADS · R reload · 1-4 weapons · Q/F items",
		13, Color(0.6, 0.62, 0.8))
	v.add_child(controls)

	v.add_child(_spacer(12))
	_build_online_ui(v)

	var footer := _label("BUILD. SHOOT. EARN.  —  DUELVERSE.GG", 13, ACCENT)
	footer.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	v.add_child(_spacer(10))
	v.add_child(footer)

# --- Online lobby -----------------------------------------------------------

var _online_panel: VBoxContainer
var _lobby_panel: VBoxContainer
var _challenge_list: VBoxContainer
var _online_status: Label
var _name_edit: LineEdit
var _addr_edit: LineEdit

# FIND DUEL = quick-match: connect to the default server, join the first open
# challenge from another player, or host one and wait.
var _quickmatch := false
var _created_challenge := false

func _default_server() -> String:
	if OS.has_feature("web"):
		# game server runs next to whatever host serves the page
		var page_host: Variant = JavaScriptBridge.eval("window.location.hostname", true)
		if page_host is String and not (page_host as String).is_empty():
			return "%s:%d" % [page_host, Net.DEFAULT_PORT]
	return "127.0.0.1:%d" % Net.DEFAULT_PORT

func _find_online_duel() -> void:
	FX.play_2d(self, "res://audio/ui_click.wav")
	_quickmatch = true
	_created_challenge = false
	if Net.is_client():
		Net.client_request_lobby()
		return
	_online_status.text = "CONNECTING…"
	var parts := _addr_edit.text.strip_edges().split(":")
	var port := Net.DEFAULT_PORT
	if parts.size() > 1 and parts[1].is_valid_int():
		port = parts[1].to_int()
	Net.connect_to(parts[0], port, _name_edit.text)

func _try_quickmatch(challenge_list: Array) -> void:
	var my_id := multiplayer.get_unique_id()
	for ch: Dictionary in challenge_list:
		if ch.host_id != my_id:
			Net.client_join_challenge(ch.id)
			_online_status.text = "OPPONENT FOUND — JOINING…"
			return
	if not _created_challenge:
		Net.client_create_challenge(GameState.selected_map)
		_created_challenge = true
		_online_status.text = "WAITING FOR AN OPPONENT TO JOIN…"

func _build_online_ui(v: VBoxContainer) -> void:
	v.add_child(_label("ONLINE 1V1", 18, Color(0.8, 0.8, 1.0)))
	_online_status = _label("", 13, CYAN)
	v.add_child(_online_status)

	_online_panel = VBoxContainer.new()
	_online_panel.add_theme_constant_override("separation", 8)
	v.add_child(_online_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_online_panel.add_child(row)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "YOUR NAME"
	_name_edit.text = "PLAYER"
	_name_edit.max_length = Net.MAX_NAME_LEN
	_name_edit.custom_minimum_size = Vector2(150, 40)
	row.add_child(_name_edit)
	_addr_edit = LineEdit.new()
	_addr_edit.text = _default_server()
	_addr_edit.custom_minimum_size = Vector2(190, 40)
	row.add_child(_addr_edit)
	var connect_btn := _button("CONNECT")
	connect_btn.pressed.connect(_connect_online)
	row.add_child(connect_btn)

	_lobby_panel = VBoxContainer.new()
	_lobby_panel.add_theme_constant_override("separation", 8)
	_lobby_panel.visible = false
	v.add_child(_lobby_panel)
	_challenge_list = VBoxContainer.new()
	_challenge_list.add_theme_constant_override("separation", 6)
	_lobby_panel.add_child(_challenge_list)
	var lobby_row := HBoxContainer.new()
	lobby_row.add_theme_constant_override("separation", 8)
	_lobby_panel.add_child(lobby_row)
	var create_btn := _button("CREATE CHALLENGE (USES SELECTED MAP)")
	create_btn.pressed.connect(func() -> void:
		Net.client_create_challenge(GameState.selected_map)
		_online_status.text = "CHALLENGE UP — WAITING FOR AN OPPONENT…")
	lobby_row.add_child(create_btn)
	var leave_btn := _button("DISCONNECT")
	leave_btn.pressed.connect(_leave_online)
	lobby_row.add_child(leave_btn)

	Net.connected.connect(_on_net_connected)
	Net.connection_failed.connect(func(reason: String) -> void:
		_quickmatch = false
		_online_status.text = "CONNECTION FAILED: " + reason.to_upper())
	Net.disconnected.connect(func() -> void:
		_quickmatch = false
		_show_online_connect("SERVER CLOSED THE CONNECTION"))
	Net.lobby_updated.connect(_on_lobby_updated)
	Net.match_ready.connect(func(_map: int, _slot: int, _names: Array) -> void:
		get_tree().change_scene_to_file("res://scenes/net_match.tscn"))
	if Net.is_client():  # back from an online match
		_show_lobby("CONNECTED")
		Net.client_request_lobby()

func _connect_online() -> void:
	var parts := _addr_edit.text.strip_edges().split(":")
	var port := Net.DEFAULT_PORT
	if parts.size() > 1 and parts[1].is_valid_int():
		port = parts[1].to_int()
	if parts[0].is_empty():
		_online_status.text = "ENTER A SERVER ADDRESS"
		return
	_online_status.text = "CONNECTING…"
	Net.connect_to(parts[0], port, _name_edit.text)

func _on_net_connected() -> void:
	_show_lobby("CONNECTED — JOIN OR CREATE A CHALLENGE")

func _show_lobby(status: String) -> void:
	_online_panel.visible = false
	_lobby_panel.visible = true
	_online_status.text = status

func _show_online_connect(status: String) -> void:
	_online_panel.visible = true
	_lobby_panel.visible = false
	_online_status.text = status

func _leave_online() -> void:
	_quickmatch = false
	Net.leave()
	_show_online_connect("")

func _on_lobby_updated(challenge_list: Array) -> void:
	if _quickmatch:
		_try_quickmatch(challenge_list)
	for c in _challenge_list.get_children():
		c.queue_free()
	if challenge_list.is_empty():
		_challenge_list.add_child(_label("NO OPEN CHALLENGES — CREATE ONE", 13,
			Color(0.65, 0.67, 0.85)))
		return
	for ch: Dictionary in challenge_list:
		var b := _button("JOIN  %s  —  %s" % [ch.host_name,
			GameState.map_names.get(ch.map as GameState.MapId, "?")])
		b.pressed.connect(func() -> void: Net.client_join_challenge(ch.id))
		_challenge_list.add_child(b)

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 5)
	return l

func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c

func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 16)
	var style := StyleBoxFlat.new()
	style.bg_color = BG
	style.border_color = ACCENT
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	b.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.15, 0.1, 0.3, 0.95)
	hover.border_color = CYAN
	b.add_theme_stylebox_override("hover", hover)
	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.2, 0.12, 0.4)
	pressed.border_color = SOLANA
	b.add_theme_stylebox_override("pressed", pressed)
	return b

func _select_map(map_id: GameState.MapId) -> void:
	GameState.selected_map = map_id
	for i in _map_buttons.size():
		var selected := i == int(map_id)
		_map_buttons[i].button_pressed = selected
		var style := _map_buttons[i].get_theme_stylebox("normal") as StyleBoxFlat
		style.border_color = SOLANA if selected else ACCENT
		style.set_border_width_all(2 if selected else 1)

func _change_stake(dir: int) -> void:
	_stake_idx = clampi(_stake_idx + dir, 0, _stakes.size() - 1)
	GameState.stake_sol = _stakes[_stake_idx]
	GameState.enemy_stake_sol = _stakes[_stake_idx]
	_stake_label.text = "◎ %.2f SOL" % _stakes[_stake_idx]

func _start_match() -> void:
	FX.play_2d(self, "res://audio/ui_click.wav")
	get_tree().change_scene_to_file("res://scenes/match.tscn")
