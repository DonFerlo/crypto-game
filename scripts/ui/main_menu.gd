extends Control
## Duelverse lobby (Fortnite-style): full-bleed 3D scene with the character
## center stage, tab bar + wallet chips on top, mode card + FIND DUEL bottom
## left, party slots bottom right. Online quick-match logic lives below.

const ACCENT := UiKit.ACCENT
const CYAN := UiKit.CYAN
const SOLANA := UiKit.SOLANA
const SkinArtPreviewScript := preload("res://scripts/ui/skin_art_preview.gd")

var _penguin: Node3D
var _map_buttons: Array[Button] = []
var _stake_label: Label
var _stakes := [0.1, 0.25, 0.5, 1.0, 2.5, 5.0]
var _stake_idx := 3

var _map_panel: PanelContainer
var _map_name_label: Label
var _map_tag_label: Label
var _pot_label: Label
var _balance_chip: PanelContainer
var _name_chip: PanelContainer
var _advanced_panel: PanelContainer
var _wallet_panel: PanelContainer
var _wallet_status: Label
var _duel_btn: Button
var _duel_hint: Label
var _connect_btn: Button
var _skin_panel: Control

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_penguin = MenuBackdrop.build(self)
	_build_ui()
	if Wallet.available():
		Wallet.vault_updated.connect(_refresh_wallet_chips)
		Wallet.tx_done.connect(_on_wallet_tx)
		Wallet.wallet_connected.connect(func(_pk: String) -> void:
			_connect_btn.visible = false
			_balance_chip.visible = true
			Wallet.refresh_vault())
		if Wallet.is_connected_wallet():
			Wallet.refresh_vault()
	_update_duel_gate()

func _refresh_wallet_chips() -> void:
	(_balance_chip.get_child(0) as Label).text = "◎ %.2f SOL" % GameState.vault_sol
	if not Wallet.username.is_empty():
		(_name_chip.get_child(0) as Label).text = "🐧 " + Wallet.username
	_update_duel_gate()

## On web, staked duels need a connected wallet whose vault covers the
## stake; FIND DUEL greys out until then. Desktop play is ungated.
func _update_duel_gate() -> void:
	if _duel_btn == null:
		return
	var gated := false
	if Wallet.available():
		if not Wallet.is_connected_wallet():
			gated = true
			_duel_hint.text = "CONNECT PHANTOM (TOP RIGHT) TO PLAY"
		elif Wallet.spendable_sol < GameState.stake_sol:
			gated = true
			_duel_hint.text = "DEPOSIT ◎ %.2f IN THE WALLET TAB TO PLAY" \
				% (GameState.stake_sol - Wallet.spendable_sol)
	_duel_btn.disabled = gated
	_duel_hint.visible = gated

func _on_wallet_tx(ok: bool, what: String, detail: String) -> void:
	if what == "connect" and not ok:
		_connect_btn.text = "👻 CONNECT PHANTOM"
		_online_status.text = "PHANTOM NOT FOUND — INSTALL IT TO PLAY STAKED" \
			if detail.contains("PHANTOM_NOT_FOUND") \
			else ("CONNECT FAILED: %s" % detail).to_upper().left(80)
		return
	if _wallet_status == null:
		return
	if what in ["deposit", "withdraw", "create_vault", "set_username"]:
		if ok:
			_wallet_status.text = "%s CONFIRMED" % what.to_upper()
			Wallet.refresh_vault()
		else:
			_wallet_status.text = ("%s FAILED: %s" % [what, detail]).to_upper().left(70)

func _process(delta: float) -> void:
	if _penguin:
		_penguin.rotation.y += delta * 0.25

func _build_ui() -> void:
	_build_top_bar()
	_build_bottom_left()
	_build_map_panel()
	_build_party_slots()
	_build_advanced_panel()
	_build_wallet_panel()
	_build_skin_panel()

func _build_wallet_panel() -> void:
	_wallet_panel = UiKit.panel(SOLANA)
	_wallet_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_wallet_panel.position += Vector2(-150, 70)
	_wallet_panel.visible = false
	add_child(_wallet_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_wallet_panel.add_child(v)
	v.add_child(UiKit.label("VAULT", 16, Color(0.8, 0.8, 1.0)))
	_wallet_status = UiKit.label("", 12, CYAN)
	v.add_child(_wallet_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var amount := LineEdit.new()
	amount.text = "0.5"
	amount.custom_minimum_size = Vector2(90, 38)
	row.add_child(amount)
	row.add_child(UiKit.label("SOL", 14, SOLANA))
	var dep := UiKit.button("DEPOSIT", 13)
	dep.pressed.connect(func() -> void:
		var sol := amount.text.strip_edges().to_float()
		if sol > 0.0:
			_wallet_status.text = "CONFIRM IN PHANTOM…"
			if Wallet.vault_exists:
				Wallet.deposit(sol)
			else:
				Wallet.create_vault(sol))
	row.add_child(dep)
	var wd := UiKit.button("WITHDRAW", 13)
	wd.pressed.connect(func() -> void:
		var sol := amount.text.strip_edges().to_float()
		if sol > 0.0:
			_wallet_status.text = "CONFIRM IN PHANTOM…"
			Wallet.withdraw(sol))
	row.add_child(wd)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	v.add_child(name_row)
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "USERNAME (A-Z 0-9 _)"
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(180, 38)
	name_row.add_child(name_edit)
	var claim := UiKit.button("CLAIM NAME", 13)
	claim.pressed.connect(func() -> void:
		var n := name_edit.text.strip_edges().to_upper()
		if RegEx.create_from_string("^[A-Z0-9_]{3,16}$").search(n) == null:
			_wallet_status.text = "NAME MUST BE 3-16 CHARS OF A-Z 0-9 _"
			return
		_wallet_status.text = "CONFIRM IN PHANTOM…"
		Wallet.set_username(n))
	name_row.add_child(claim)

func _build_top_bar() -> void:
	var bar := MarginContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	for m in ["margin_left", "margin_right", "margin_top"]:
		bar.add_theme_constant_override(m, 18)
	add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	bar.add_child(h)

	var logo := UiKit.label("DUELVERSE", 24, Color.WHITE)
	h.add_child(logo)
	h.add_child(UiKit.spacer(0))

	var play := UiKit.button("PLAY", 17)
	play.add_theme_stylebox_override("normal",
		UiKit.flat_style(Color.WHITE, Color.WHITE, 1, 8, -0.1))
	play.add_theme_color_override("font_color", Color(0.05, 0.04, 0.14))
	h.add_child(play)
	var locker := UiKit.button("LOCKER", 15)
	locker.pressed.connect(_open_locker)
	h.add_child(locker)
	var wallet_tab := UiKit.button("WALLET", 15)
	if Wallet.available():
		wallet_tab.pressed.connect(func() -> void:
			_wallet_panel.visible = not _wallet_panel.visible)
	else:
		wallet_tab.disabled = true
		wallet_tab.tooltip_text = "WEB BUILD ONLY"
	h.add_child(wallet_tab)
	var board := UiKit.button("LEADERBOARD", 15)
	board.disabled = true
	board.tooltip_text = "COMING SOON"
	h.add_child(board)

	var stretch := Control.new()
	stretch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(stretch)

	_connect_btn = UiKit.button("👻 CONNECT PHANTOM", 15)
	_connect_btn.add_theme_color_override("font_color", SOLANA)
	_connect_btn.pressed.connect(func() -> void:
		_connect_btn.text = "OPENING PHANTOM…"
		Wallet.connect_wallet())
	h.add_child(_connect_btn)
	_balance_chip = UiKit.chip("◎ %.2f SOL" % GameState.vault_sol, SOLANA, SOLANA)
	h.add_child(_balance_chip)
	_name_chip = UiKit.chip("🐧 " + Settings.player_name, ACCENT, Color.WHITE)
	h.add_child(_name_chip)
	var wallet_connected := Wallet.available() and Wallet.is_connected_wallet()
	_connect_btn.visible = Wallet.available() and not Wallet.is_connected_wallet()
	_balance_chip.visible = not Wallet.available() or wallet_connected
	var gear := UiKit.button("⚙", 17)
	gear.pressed.connect(_open_settings)
	h.add_child(gear)

func _build_skin_panel() -> void:
	_skin_panel = SkinArtPreviewScript.new()
	_skin_panel.visible = false
	_skin_panel.skin_equipped.connect(_on_skin_equipped)
	add_child(_skin_panel)

## Swap the center-stage character for the newly equipped skin.
func _on_skin_equipped() -> void:
	if _penguin == null:
		return
	var stage := _penguin.get_parent()
	var xf := _penguin.transform
	_penguin.queue_free()
	_penguin = CharacterFactory.selected()
	_penguin.transform = xf
	stage.add_child(_penguin)
	var gun := CharacterFactory.gun(WeaponDB.all()[0])
	gun.position = Vector3(0.12, 0.86, -0.48)
	_penguin.add_child(gun)

func _open_locker() -> void:
	FX.play_2d(self, "res://audio/ui_click.wav")
	_skin_panel.visible = true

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

	_online_status = UiKit.label("", 14, CYAN)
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
	_map_tag_label = UiKit.label("", 13, CYAN)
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
	_stake_label = UiKit.label("STAKE ◎ %.2f" % _stakes[_stake_idx], 18, SOLANA)
	stake_row.add_child(_stake_label)
	var plus := UiKit.button("+")
	plus.pressed.connect(_change_stake.bind(1))
	stake_row.add_child(plus)
	_pot_label = UiKit.label("Winner takes ◎ %.2f pot" % GameState.pot(), 11, UiKit.MUTED)
	cv.add_child(_pot_label)

	_duel_btn = UiKit.cta_button("FIND DUEL")
	_duel_btn.custom_minimum_size = Vector2(300, 62)
	_duel_btn.pressed.connect(_find_online_duel)
	box.add_child(_duel_btn)
	_duel_hint = UiKit.label("", 12, Color(1.0, 0.75, 0.3))
	_duel_hint.visible = false
	box.add_child(_duel_hint)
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

func _build_map_panel() -> void:
	_map_panel = UiKit.panel(CYAN)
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

func _build_party_slots() -> void:
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	h.position -= Vector2(18, 18)
	h.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	h.grow_vertical = Control.GROW_DIRECTION_BEGIN
	h.add_theme_constant_override("separation", 8)
	add_child(h)
	var me := UiKit.panel(CYAN)
	var mv := VBoxContainer.new()
	me.add_child(mv)
	mv.add_child(UiKit.label(Settings.player_name, 15, Color.WHITE))
	mv.add_child(UiKit.label("READY", 11, SOLANA))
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

# --- Online lobby -----------------------------------------------------------

var _online_panel: VBoxContainer
var _lobby_panel: VBoxContainer
var _challenge_list: VBoxContainer
var _online_status: Label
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
	Net.connect_to(parts[0], port, Settings.player_name)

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
	_online_panel = VBoxContainer.new()
	_online_panel.add_theme_constant_override("separation", 8)
	v.add_child(_online_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_online_panel.add_child(row)
	_addr_edit = LineEdit.new()
	_addr_edit.text = _default_server()
	_addr_edit.custom_minimum_size = Vector2(190, 40)
	row.add_child(_addr_edit)
	var connect_btn := UiKit.button("CONNECT")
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
	var create_btn := UiKit.button("CREATE CHALLENGE (USES SELECTED MAP)")
	create_btn.pressed.connect(func() -> void:
		Net.client_create_challenge(GameState.selected_map)
		_online_status.text = "CHALLENGE UP — WAITING FOR AN OPPONENT…")
	lobby_row.add_child(create_btn)
	var leave_btn := UiKit.button("DISCONNECT")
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
	Net.connect_to(parts[0], port, Settings.player_name)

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
		_challenge_list.add_child(UiKit.label("NO OPEN CHALLENGES — CREATE ONE", 13,
			UiKit.MUTED))
		return
	for ch: Dictionary in challenge_list:
		var b := UiKit.button("JOIN  %s  —  %s" % [ch.host_name,
			GameState.map_names.get(ch.map as GameState.MapId, "?")])
		b.pressed.connect(func() -> void: Net.client_join_challenge(ch.id))
		_challenge_list.add_child(b)

func _select_map(map_id: GameState.MapId) -> void:
	GameState.selected_map = map_id
	for i in _map_buttons.size():
		var selected := i == int(map_id)
		_map_buttons[i].button_pressed = selected
		var style := _map_buttons[i].get_theme_stylebox("normal") as StyleBoxFlat
		style.border_color = SOLANA if selected else ACCENT
		style.set_border_width_all(2 if selected else 1)
	_map_name_label.text = GameState.map_names[map_id]
	_map_tag_label.text = GameState.map_taglines[map_id]

func _change_stake(dir: int) -> void:
	_stake_idx = clampi(_stake_idx + dir, 0, _stakes.size() - 1)
	GameState.stake_sol = _stakes[_stake_idx]
	GameState.enemy_stake_sol = _stakes[_stake_idx]
	_stake_label.text = "STAKE ◎ %.2f" % _stakes[_stake_idx]
	_pot_label.text = "Winner takes ◎ %.2f pot" % GameState.pot()
	_update_duel_gate()

func _start_match() -> void:
	FX.play_2d(self, "res://audio/ui_click.wav")
	get_tree().change_scene_to_file("res://scenes/match.tscn")
