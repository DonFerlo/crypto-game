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

const SKIN_NAMES := {"penguin": "PENGUIN SOL HOODIE", "frog": "FROG DARK TECH"}

var _map_sel_label: Label
var _pot_label: Label
var _party_skin_label: Label
var _vault_status_label: Label
var _balance_chip: PanelContainer
var _name_chip: PanelContainer
var _advanced_panel: PanelContainer
var _wallet_panel: PanelContainer
var _wallet_status: Label
var _duel_btn: Button
var _duel_hint: Label
var _connect_btn: Button
var _skin_panel: Control
var _skin_pill_label: Label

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
	if _vault_status_label:
		if not Wallet.available():
			_vault_status_label.text = "LOCAL MODE — STAKES SIMULATED, NO WALLET NEEDED."
		elif not Wallet.is_connected_wallet():
			_vault_status_label.text = "CONNECT PHANTOM TO PLAY STAKED DUELS."
		elif gated:
			_vault_status_label.text = "VAULT SHORT ◎ %.2f FOR THE CURRENT STAKE." \
				% (GameState.stake_sol - Wallet.spendable_sol)
		else:
			_vault_status_label.text = "WALLET CONNECTED. VAULT COVERS THE CURRENT STAKE."

func _on_wallet_tx(ok: bool, what: String, detail: String) -> void:
	if what == "connect" and not ok:
		_connect_btn.text = "👻 CONNECT PHANTOM"
		_online_status.text = "PHANTOM NOT FOUND — INSTALL IT TO PLAY STAKED" \
			if detail.contains("PHANTOM_NOT_FOUND") \
			else ("CONNECT FAILED: %s" % detail).to_upper().left(80)
		return
	if what == "create_match_from_vault":
		if ok and _pending_chain_action == "create_challenge":
			Net.client_create_challenge(GameState.selected_map, GameState.onchain_match)
			_created_challenge = true
			_pending_chain_action = ""
			_online_status.text = "ESCROW LOCKED — WAITING FOR AN OPPONENT…"
		elif not ok:
			_pending_chain_action = ""
			_online_status.text = ("ESCROW CREATE FAILED: %s" % detail).to_upper().left(80)
		return
	if what == "join_match_from_vault":
		if ok and _pending_chain_action == "join_challenge" and _pending_join_challenge != -1:
			Net.client_join_challenge(_pending_join_challenge)
			_online_status.text = "ESCROW MATCHED — JOINING DUEL…"
		elif not ok:
			_online_status.text = ("ESCROW JOIN FAILED: %s" % detail).to_upper().left(80)
		_pending_chain_action = ""
		_pending_join_challenge = -1
		return
	if _wallet_status == null:
		return
	if what in ["deposit", "withdraw", "create_vault", "set_username", "cancel_vault_match"]:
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
	_build_left_rail()
	_build_right_rail()
	_build_dock()
	_build_skin_pill()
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

	var brand := HBoxContainer.new()
	brand.add_theme_constant_override("separation", 0)
	brand.add_child(UiKit.label("DUEL", 24, Color.WHITE))
	brand.add_child(UiKit.label("VERSE", 24, SOLANA))
	h.add_child(brand)
	h.add_child(UiKit.spacer(0))

	var play := UiKit.tab_button("PLAY", true)
	h.add_child(play)
	var locker := UiKit.tab_button("LOCKER")
	locker.pressed.connect(_open_locker)
	h.add_child(locker)
	var wallet_tab := UiKit.tab_button("WALLET")
	if Wallet.available():
		wallet_tab.pressed.connect(func() -> void:
			_wallet_panel.visible = not _wallet_panel.visible)
	else:
		wallet_tab.disabled = true
		wallet_tab.tooltip_text = "WEB BUILD ONLY"
	h.add_child(wallet_tab)
	var board := UiKit.tab_button("LEADERBOARD")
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
	_balance_chip = UiKit.pill("◎ %.2f SOL" % GameState.vault_sol, SOLANA, SOLANA)
	h.add_child(_balance_chip)
	_name_chip = UiKit.pill("🐧 " + Settings.player_name, ACCENT, Color.WHITE)
	h.add_child(_name_chip)
	var wallet_connected := Wallet.available() and Wallet.is_connected_wallet()
	_connect_btn.visible = Wallet.available() and not Wallet.is_connected_wallet()
	_balance_chip.visible = not Wallet.available() or wallet_connected
	var gear := UiKit.button("⚙", 17)
	gear.pressed.connect(_open_settings)
	h.add_child(gear)

## Equipped-skin label pill floating over the center stage, above the dock.
func _build_skin_pill() -> void:
	var pill := UiKit.pill("%s · EQUIPPED" % SKIN_NAMES.get(Settings.selected_skin, ""),
		SOLANA, SOLANA)
	pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pill.position -= Vector2(0, 132)
	add_child(pill)
	_skin_pill_label = pill.get_child(0) as Label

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
	if _party_skin_label:
		_party_skin_label.text = SKIN_NAMES.get(Settings.selected_skin, "")
	if _skin_pill_label:
		_skin_pill_label.text = "%s · EQUIPPED" % SKIN_NAMES.get(Settings.selected_skin, "")

func _open_locker() -> void:
	FX.play_2d(self, "res://audio/ui_click.wav")
	_skin_panel.visible = true

func _open_settings() -> void:
	FX.play_2d(self, "res://audio/ui_click.wav")
	var menu := SettingsMenu.new()
	menu.closed.connect(func() -> void:
		(_name_chip.get_child(0) as Label).text = "🐧 " + Settings.player_name)
	add_child(menu)

static func _hfill() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

## Left rail (Broadcast Hero): queue headline panel + duel party panel.
## Mode buttons, stake, and FIND DUEL live in the bottom dock.
func _build_left_rail() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	box.position = Vector2(18, 84)
	box.add_theme_constant_override("separation", 10)
	add_child(box)

	var card := UiKit.glass_panel()
	card.custom_minimum_size = Vector2(310, 0)
	box.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	card.add_child(cv)

	var eyebrow := HBoxContainer.new()
	cv.add_child(eyebrow)
	eyebrow.add_child(UiKit.label("RANKED QUEUE", 11, UiKit.MUTED))
	eyebrow.add_child(_hfill())
	eyebrow.add_child(UiKit.label("● LIVE", 11, SOLANA))

	cv.add_child(UiKit.label("PURE AIM.", 32, Color.WHITE))
	cv.add_child(UiKit.label("PURE DUELS.", 32, SOLANA))
	var copy := UiKit.label(
		"Stake SOL, lock a map, and enter a first-to-%d arena duel built around movement, tracking, and clean gunfights."
		% GameState.kills_to_win, 12, UiKit.MUTED)
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.custom_minimum_size = Vector2(280, 0)
	cv.add_child(copy)

	var party := UiKit.glass_panel()
	party.custom_minimum_size = Vector2(310, 0)
	box.add_child(party)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	party.add_child(pv)
	var phead := HBoxContainer.new()
	pv.add_child(phead)
	phead.add_child(UiKit.label("DUEL PARTY", 11, UiKit.MUTED))
	phead.add_child(_hfill())
	phead.add_child(UiKit.label("2 SLOTS", 11, UiKit.MUTED))
	var me := HBoxContainer.new()
	me.add_theme_constant_override("separation", 10)
	pv.add_child(me)
	me.add_child(_avatar_square("🐧"))
	var me_names := VBoxContainer.new()
	me.add_child(me_names)
	me_names.add_child(UiKit.label(Settings.player_name, 14, Color.WHITE))
	_party_skin_label = UiKit.label(SKIN_NAMES.get(Settings.selected_skin, ""), 10, SOLANA)
	me_names.add_child(_party_skin_label)
	me.add_child(_hfill())
	me.add_child(UiKit.label("READY", 12, SOLANA))
	var opp := HBoxContainer.new()
	opp.add_theme_constant_override("separation", 10)
	pv.add_child(opp)
	opp.add_child(_avatar_square("❓"))
	var opp_names := VBoxContainer.new()
	opp.add_child(opp_names)
	opp_names.add_child(UiKit.label("MATCHMAKING", 14, UiKit.MUTED))
	opp_names.add_child(UiKit.label("FINDING OPPONENT", 10, UiKit.MUTED))
	opp.add_child(_hfill())
	opp.add_child(UiKit.label("OPEN", 12, CYAN))

## Bordered square avatar glyph for the party slots.
static func _avatar_square(glyph: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.flat_style(
		Color(0.08, 0.94, 0.65, 0.14), Color(0.08, 0.94, 0.65, 0.35), 1, 8))
	p.custom_minimum_size = Vector2(40, 40)
	var l := UiKit.label(glyph, 18, Color.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p

## Right rail (Broadcast Hero): map pool panel + vault status panel.
func _build_right_rail() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.position += Vector2(-18, 84)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.add_theme_constant_override("separation", 10)
	add_child(box)

	var map_card := UiKit.glass_panel()
	map_card.custom_minimum_size = Vector2(330, 0)
	box.add_child(map_card)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	map_card.add_child(mv)
	var head := HBoxContainer.new()
	mv.add_child(head)
	head.add_child(UiKit.label("MAP POOL", 11, UiKit.MUTED))
	head.add_child(_hfill())
	_map_sel_label = UiKit.label("", 11, SOLANA)
	head.add_child(_map_sel_label)
	mv.add_child(UiKit.spacer(2))
	for map_id: GameState.MapId in GameState.map_names.keys():
		var b := UiKit.button("%s   ·   %s" % [GameState.map_names[map_id],
			GameState.map_taglines[map_id]], 12)
		b.add_theme_stylebox_override("normal", UiKit.flat_style(
			Color(0.02, 0.03, 0.09, 0.5), Color(1, 1, 1, 0.10), 1, 8))
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(300, 40)
		b.pressed.connect(_select_map.bind(map_id))
		mv.add_child(b)
		_map_buttons.append(b)
	_select_map(GameState.selected_map)

	var vault := UiKit.glass_panel()
	vault.custom_minimum_size = Vector2(330, 0)
	box.add_child(vault)
	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 4)
	vault.add_child(vv)
	var vhead := HBoxContainer.new()
	vv.add_child(vhead)
	vhead.add_child(UiKit.label("VAULT STATUS", 11, UiKit.MUTED))
	vhead.add_child(_hfill())
	vhead.add_child(UiKit.label("DEVNET" if Wallet.available() else "LOCAL", 11, CYAN))
	_vault_status_label = UiKit.label("", 11, Color.WHITE)
	_vault_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vault_status_label.custom_minimum_size = Vector2(300, 0)
	vv.add_child(_vault_status_label)

## Bottom action dock (Broadcast Hero): mode buttons, stake stepper, and the
## FIND DUEL CTA in one glass bar; online status line beneath it.
func _build_dock() -> void:
	var wrap := VBoxContainer.new()
	wrap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wrap.add_theme_constant_override("separation", 6)
	add_child(wrap)
	var margin := MarginContainer.new()
	for m in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(m, 18)
	wrap.add_child(margin)

	var dock := UiKit.glass_panel(16)
	margin.add_child(dock)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	dock.add_child(h)

	h.add_child(_mode_button("1V1 RANKED", "FIRST TO %d" % GameState.kills_to_win,
		true, Callable()))
	h.add_child(_mode_button("PRACTICE", "VS BOT", false, _start_match))
	h.add_child(_mode_button("MINI ROYALE", "8 PLAYERS", false, func() -> void:
		GameState.br_variant = "mini"
		get_tree().change_scene_to_file("res://scenes/br_match.tscn")))
	h.add_child(_mode_button("BATTLE ROYALE", "16 PLAYERS", false, func() -> void:
		GameState.br_variant = "full"
		get_tree().change_scene_to_file("res://scenes/br_match.tscn")))
	h.add_child(_mode_button("PRIVATE", "OWN SERVER", false, func() -> void:
		_advanced_panel.visible = not _advanced_panel.visible))

	h.add_child(_hfill())

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 0)
	h.add_child(sv)
	sv.add_child(UiKit.label("STAKE", 10, UiKit.MUTED))
	_stake_label = UiKit.label("◎ %.2f" % _stakes[_stake_idx], 24, Color.WHITE)
	sv.add_child(_stake_label)
	_pot_label = UiKit.label("WINNER TAKES ◎ %.2f" % GameState.pot(), 10, UiKit.MUTED)
	sv.add_child(_pot_label)
	var minus := UiKit.button("−", 18)
	minus.custom_minimum_size = Vector2(44, 44)
	minus.pressed.connect(_change_stake.bind(-1))
	h.add_child(minus)
	var plus := UiKit.button("+", 18)
	plus.custom_minimum_size = Vector2(44, 44)
	plus.pressed.connect(_change_stake.bind(1))
	h.add_child(plus)

	var cta_box := VBoxContainer.new()
	cta_box.add_theme_constant_override("separation", 4)
	h.add_child(cta_box)
	_duel_btn = UiKit.cta_button("FIND DUEL")
	_duel_btn.custom_minimum_size = Vector2(240, 62)
	_duel_btn.pressed.connect(_find_online_duel)
	cta_box.add_child(_duel_btn)
	_duel_hint = UiKit.label("", 12, Color(1.0, 0.75, 0.3))
	_duel_hint.visible = false
	cta_box.add_child(_duel_hint)

	_online_status = UiKit.label("", 13, CYAN)
	_online_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_online_status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wrap.add_child(_online_status)
	wrap.add_child(UiKit.spacer(8))

## Two-line dock mode button: bold title + muted sublabel. `on_press` may be
## an empty Callable for the always-active ranked mode.
func _mode_button(title: String, sub: String, active: bool, on_press: Callable) -> Button:
	var b := UiKit.button("%s\n%s" % [title, sub], 12)
	b.custom_minimum_size = Vector2(0, 52)
	if active:
		var style := UiKit.flat_style(Color(0.04, 0.28, 0.20, 0.9), SOLANA, 2, 10)
		b.add_theme_stylebox_override("normal", style)
		b.add_theme_stylebox_override("hover", style)
	if not on_press.is_null():
		b.pressed.connect(on_press)
	return b

func _build_advanced_panel() -> void:
	_advanced_panel = UiKit.panel(Color(0.25, 0.25, 0.4))
	_advanced_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_advanced_panel.position -= Vector2(0, 220)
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
var _pending_chain_action := ""
var _pending_join_challenge := -1

func _default_server() -> String:
	if OS.has_feature("web"):
		# game server runs next to whatever host serves the page
		var page_host: Variant = JavaScriptBridge.eval("window.location.hostname", true)
		if page_host is String and not (page_host as String).is_empty():
			return "%s:%d" % [page_host, Net.default_port_for(page_host)]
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
	var port := Net.default_port_for(parts[0])
	if parts.size() > 1 and parts[1].is_valid_int():
		port = parts[1].to_int()
	Net.connect_to(parts[0], port, Settings.player_name)

func _try_quickmatch(challenge_list: Array) -> void:
	var my_id := multiplayer.get_unique_id()
	for ch: Dictionary in challenge_list:
		if ch.host_id != my_id:
			_join_challenge_with_wager(ch)
			return
	if not _created_challenge:
		_create_challenge_with_wager()

func _real_wagers_enabled() -> bool:
	return Wallet.available() and Wallet.is_connected_wallet()

func _create_challenge_with_wager() -> void:
	if not _real_wagers_enabled():
		Net.client_create_challenge(GameState.selected_map)
		_created_challenge = true
		_online_status.text = "WAITING FOR AN OPPONENT TO JOIN…"
		return
	_pending_chain_action = "create_challenge"
	_online_status.text = "LOCKING ◎ %.2f STAKE IN PHANTOM…" % GameState.stake_sol
	Wallet.create_match_from_vault(GameState.stake_sol)

func _join_challenge_with_wager(ch: Dictionary) -> void:
	if not _real_wagers_enabled():
		Net.client_join_challenge(ch.id)
		_online_status.text = "OPPONENT FOUND — JOINING…"
		return
	var wager: Dictionary = ch.get("wager", {})
	if wager.is_empty() or not wager.has("host") or not wager.has("seed"):
		_online_status.text = "HOST CHALLENGE HAS NO ON-CHAIN ESCROW"
		return
	_pending_chain_action = "join_challenge"
	_pending_join_challenge = int(ch.id)
	_online_status.text = "MATCHING ◎ %.2f STAKE IN PHANTOM…" % GameState.stake_sol
	Wallet.join_match_from_vault(str(wager.host), str(wager.seed))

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
		_create_challenge_with_wager())
	lobby_row.add_child(create_btn)
	var royale_btn := UiKit.button("ROYALE QUEUE")
	royale_btn.tooltip_text = "8-player Mini Royale — bots fill empty slots"
	royale_btn.pressed.connect(func() -> void:
		Net.client_join_br_queue()
		_online_status.text = "IN ROYALE QUEUE — WAITING FOR PLAYERS…")
	lobby_row.add_child(royale_btn)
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
	Net.br_match_ready.connect(func(_slot: int, _names: Array, _seed: int, _total: int) -> void:
		get_tree().change_scene_to_file("res://scenes/net_br_match.tscn"))
	Net.br_queue_state.connect(func(count: int, starting_in: float) -> void:
		_online_status.text = "ROYALE QUEUE %d/8 — STARTING IN %d…" \
			% [count, int(ceil(starting_in))])
	if Net.is_client():  # back from an online match
		_show_lobby("CONNECTED")
		Net.client_request_lobby()

func _connect_online() -> void:
	var parts := _addr_edit.text.strip_edges().split(":")
	var port := Net.default_port_for(parts[0])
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
		b.pressed.connect(func() -> void: _join_challenge_with_wager(ch))
		_challenge_list.add_child(b)

func _select_map(map_id: GameState.MapId) -> void:
	GameState.selected_map = map_id
	for i in _map_buttons.size():
		var selected := i == int(map_id)
		_map_buttons[i].button_pressed = selected
		var style := _map_buttons[i].get_theme_stylebox("normal") as StyleBoxFlat
		style.border_color = SOLANA if selected else Color(1, 1, 1, 0.10)
		style.set_border_width_all(2 if selected else 1)
	_map_sel_label.text = "%s SELECTED" % GameState.map_names[map_id].to_upper()

func _change_stake(dir: int) -> void:
	_stake_idx = clampi(_stake_idx + dir, 0, _stakes.size() - 1)
	GameState.stake_sol = _stakes[_stake_idx]
	GameState.enemy_stake_sol = _stakes[_stake_idx]
	_stake_label.text = "◎ %.2f" % _stakes[_stake_idx]
	_pot_label.text = "WINNER TAKES ◎ %.2f" % GameState.pot()
	_update_duel_gate()

func _start_match() -> void:
	FX.play_2d(self, "res://audio/ui_click.wav")
	get_tree().change_scene_to_file("res://scenes/match.tscn")
