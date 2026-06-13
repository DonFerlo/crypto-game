extends Control
## Duelverse lobby (Fortnite-style): full-bleed 3D scene with the character
## center stage, tab bar + wallet chips on top, mode card + FIND DUEL bottom
## left, party slots bottom right. Online quick-match logic lives below.

const ACCENT := UiKit.ACCENT
const CYAN := UiKit.CYAN
## Lobby primary accent — vivid violet (the screen leans violet + cyan, no green).
const PRIMARY := Color(0.62, 0.40, 1.0)
const SkinArtPreviewScript := preload("res://scripts/ui/skin_art_preview.gd")

var _penguin: Node3D
var _map_buttons: Array[Button] = []

const SKIN_NAMES := {"penguin": "PENGUIN SOL HOODIE", "frog": "FROG DARK TECH"}

## Lobby modes. "ranked" (online 1v1 escrow), "practice" (vs bot), "mini"/"full"
## (battle royale variants), "private" (own server). Selecting one reshapes the
## hero copy, party slots, map pool and the single launch CTA.
var _active_mode := "ranked"
var _mode_buttons := {}
const MODE_ORDER := ["ranked", "practice", "mini", "full", "private"]

## Quick-pick wager presets in SOL plus a typed custom amount. Default 0.1 SOL
## (~$7) so casual bets are the norm, not 1 SOL (~$70).
var _stake_presets := [0.01, 0.05, 0.1, 0.25, 0.5, 1.0]
var _stake_chips: Array[Button] = []
var _stake_value_label: Label
var _stake_usd_label: Label
var _pot_label: Label
var _custom_edit: LineEdit

# Mode-aware copy refs (left rail) repopulated by _select_mode.
var _eyebrow_label: Label
var _headline_label: Label
var _subhead_label: Label
var _copy_label: Label
var _party_count_label: Label
var _opp_name_label: Label
var _opp_sub_label: Label

# Map pool refs (right rail) rebuilt per mode by _rebuild_map_panel.
var _map_panel_head: Label
var _map_sel_label: Label
var _map_list: VBoxContainer

var _party_skin_label: Label
var _vault_status_label: Label
var _balance_chip: PanelContainer
var _balance_label: Label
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
	_set_stake(GameState.stake_sol)
	_select_mode(_active_mode)

func _refresh_wallet_chips() -> void:
	_balance_label.text = "%.2f SOL" % GameState.vault_sol
	if not Wallet.username.is_empty():
		(_name_chip.get_child(0) as Label).text = "🐧 " + Wallet.username
	_update_duel_gate()

## On web, staked online duels need a connected wallet whose vault covers the
## stake; the CTA greys out until then. Practice/private and desktop are ungated.
func _update_duel_gate() -> void:
	if _duel_btn == null:
		return
	var staked := _active_mode == "ranked"
	var gated := false
	if staked and Wallet.available():
		if not Wallet.is_connected_wallet():
			gated = true
			_duel_hint.text = "CONNECT PHANTOM (TOP RIGHT) TO PLAY"
		elif Wallet.spendable_sol < GameState.stake_sol:
			gated = true
			_duel_hint.text = "DEPOSIT %.2f SOL IN THE WALLET TAB TO PLAY" \
				% (GameState.stake_sol - Wallet.spendable_sol)
	_duel_btn.disabled = gated
	_duel_hint.visible = gated
	if _vault_status_label:
		if not staked:
			_vault_status_label.text = "NO STAKE REQUIRED FOR THIS MODE."
		elif not Wallet.available():
			_vault_status_label.text = "LOCAL MODE — STAKES SIMULATED, NO WALLET NEEDED."
		elif not Wallet.is_connected_wallet():
			_vault_status_label.text = "CONNECT PHANTOM TO PLAY STAKED DUELS."
		elif gated:
			_vault_status_label.text = "VAULT SHORT %.2f SOL FOR THE CURRENT STAKE." \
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
	_wallet_panel = UiKit.panel(PRIMARY)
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
	row.add_child(UiKit.label("SOL", 14, PRIMARY))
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
	brand.add_child(UiKit.label("VERSE", 24, PRIMARY))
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
	_connect_btn.add_theme_color_override("font_color", PRIMARY)
	_connect_btn.pressed.connect(func() -> void:
		_connect_btn.text = "OPENING PHANTOM…"
		Wallet.connect_wallet())
	h.add_child(_connect_btn)
	_balance_chip = UiKit.sol_pill("%.2f SOL" % GameState.vault_sol, PRIMARY, PRIMARY)
	_balance_label = (_balance_chip.get_child(0) as HBoxContainer).get_child(1) as Label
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
		PRIMARY, PRIMARY)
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
	_eyebrow_label = UiKit.label("RANKED QUEUE", 11, UiKit.MUTED)
	eyebrow.add_child(_eyebrow_label)
	eyebrow.add_child(_hfill())
	eyebrow.add_child(UiKit.label("● LIVE", 11, PRIMARY))

	_headline_label = UiKit.label("PURE AIM.", 32, Color.WHITE)
	cv.add_child(_headline_label)
	_subhead_label = UiKit.label("PURE DUELS.", 32, PRIMARY)
	cv.add_child(_subhead_label)
	_copy_label = UiKit.label("", 12, UiKit.MUTED)
	_copy_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_copy_label.custom_minimum_size = Vector2(280, 0)
	cv.add_child(_copy_label)

	var party := UiKit.glass_panel()
	party.custom_minimum_size = Vector2(310, 0)
	box.add_child(party)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	party.add_child(pv)
	var phead := HBoxContainer.new()
	pv.add_child(phead)
	phead.add_child(UiKit.label("LINEUP", 11, UiKit.MUTED))
	phead.add_child(_hfill())
	_party_count_label = UiKit.label("2 SLOTS", 11, UiKit.MUTED)
	phead.add_child(_party_count_label)
	var me := HBoxContainer.new()
	me.add_theme_constant_override("separation", 10)
	pv.add_child(me)
	me.add_child(_avatar_square("🐧"))
	var me_names := VBoxContainer.new()
	me.add_child(me_names)
	me_names.add_child(UiKit.label(Settings.player_name, 14, Color.WHITE))
	_party_skin_label = UiKit.label(SKIN_NAMES.get(Settings.selected_skin, ""), 10, PRIMARY)
	me_names.add_child(_party_skin_label)
	me.add_child(_hfill())
	me.add_child(UiKit.label("READY", 12, PRIMARY))
	var opp := HBoxContainer.new()
	opp.add_theme_constant_override("separation", 10)
	pv.add_child(opp)
	opp.add_child(_avatar_square("❓"))
	var opp_names := VBoxContainer.new()
	opp.add_child(opp_names)
	_opp_name_label = UiKit.label("MATCHMAKING", 14, UiKit.MUTED)
	opp_names.add_child(_opp_name_label)
	_opp_sub_label = UiKit.label("FINDING OPPONENT", 10, UiKit.MUTED)
	opp_names.add_child(_opp_sub_label)
	opp.add_child(_hfill())
	opp.add_child(UiKit.label("OPEN", 12, CYAN))

## Bordered square avatar glyph for the party slots.
static func _avatar_square(glyph: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.flat_style(
		Color(0.62, 0.40, 1.0, 0.14), Color(0.62, 0.40, 1.0, 0.40), 1, 8))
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
	_map_panel_head = UiKit.label("MAP POOL", 11, UiKit.MUTED)
	head.add_child(_map_panel_head)
	head.add_child(_hfill())
	_map_sel_label = UiKit.label("", 11, PRIMARY)
	head.add_child(_map_sel_label)
	mv.add_child(UiKit.spacer(2))
	_map_list = VBoxContainer.new()
	_map_list.add_theme_constant_override("separation", 6)
	mv.add_child(_map_list)
	# Filled per mode by _rebuild_map_panel(); _select_mode (in _ready) calls it.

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

## Bottom action dock: mode selectors, a wager picker (preset chips + custom
## field), and one adaptive launch CTA in a glass bar; status line beneath it.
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
	h.add_theme_constant_override("separation", 12)
	dock.add_child(h)

	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 8)
	h.add_child(modes)
	modes.add_child(_mode_button("ranked", "1V1 RANKED", "FIRST TO %d" % GameState.kills_to_win))
	modes.add_child(_mode_button("practice", "PRACTICE", "VS BOT"))
	modes.add_child(_mode_button("mini", "MINI ROYALE", "8 PLAYERS"))
	modes.add_child(_mode_button("full", "BATTLE ROYALE", "16 PLAYERS"))
	modes.add_child(_mode_button("private", "PRIVATE", "OWN SERVER"))

	h.add_child(_hfill())
	h.add_child(_build_stake_block())

	var cta_box := VBoxContainer.new()
	cta_box.add_theme_constant_override("separation", 4)
	cta_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cta_box)
	_duel_btn = UiKit.cta_button("FIND DUEL")
	_duel_btn.custom_minimum_size = Vector2(220, 62)
	_duel_btn.pressed.connect(_launch_active_mode)
	cta_box.add_child(_duel_btn)
	_duel_hint = UiKit.label("", 12, Color(1.0, 0.75, 0.3))
	_duel_hint.visible = false
	cta_box.add_child(_duel_hint)

	_online_status = UiKit.label("", 13, CYAN)
	_online_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_online_status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wrap.add_child(_online_status)
	wrap.add_child(UiKit.spacer(8))

## Wager picker: big SOL value + USD hint + pot, with preset chips and a typed
## custom amount. Replaces the old −/+ stepper (which only ever did 1 SOL ≈ $70).
func _build_stake_block() -> Control:
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 2)
	sv.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	sv.add_child(top)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 0)
	top.add_child(head)
	head.add_child(UiKit.label("STAKE", 10, UiKit.MUTED))
	var val := HBoxContainer.new()
	val.add_theme_constant_override("separation", 6)
	head.add_child(val)
	val.add_child(UiKit.sol_icon(20))
	_stake_value_label = UiKit.label("", 22, Color.WHITE)
	val.add_child(_stake_value_label)
	var meta := VBoxContainer.new()
	meta.add_theme_constant_override("separation", 0)
	meta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(meta)
	_stake_usd_label = UiKit.label("", 12, PRIMARY)
	meta.add_child(_stake_usd_label)
	_pot_label = UiKit.label("", 10, UiKit.MUTED)
	meta.add_child(_pot_label)

	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	sv.add_child(chips)
	_stake_chips.clear()
	for sol: float in _stake_presets:
		var b := _stake_chip(sol)
		chips.add_child(b)
		_stake_chips.append(b)
	_custom_edit = LineEdit.new()
	_custom_edit.placeholder_text = "CUSTOM"
	_custom_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_custom_edit.custom_minimum_size = Vector2(80, 38)
	_custom_edit.tooltip_text = "Type any SOL amount"
	_custom_edit.text_submitted.connect(func(t: String) -> void: _apply_custom_stake(t))
	_custom_edit.focus_exited.connect(func() -> void: _apply_custom_stake(_custom_edit.text))
	chips.add_child(_custom_edit)
	return sv

## One quick-pick wager chip. Selecting it clears any typed custom amount.
func _stake_chip(sol: float) -> Button:
	var b := UiKit.button(_fmt_sol(sol), 13)
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(54, 38)
	b.add_theme_stylebox_override("normal",
		UiKit.flat_style(Color(0.02, 0.03, 0.09, 0.6), Color(1, 1, 1, 0.12), 1, 8))
	b.pressed.connect(func() -> void:
		_custom_edit.text = ""
		_set_stake(sol))
	return b

func _apply_custom_stake(text: String) -> void:
	var sol := text.strip_edges().to_float()
	if sol > 0.0:
		_set_stake(sol)

## Trim trailing zeros so presets read "0.01"/"0.1"/"1", not "0.010"/"1.00".
static func _fmt_sol(sol: float) -> String:
	var s := "%.3f" % sol
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	return s

func _set_stake(sol: float) -> void:
	sol = clampf(sol, 0.001, 100.0)
	GameState.stake_sol = sol
	GameState.enemy_stake_sol = sol
	_stake_value_label.text = "%s SOL" % _fmt_sol(sol)
	_stake_usd_label.text = GameState.usd(sol)
	_pot_label.text = "POT %s SOL" % _fmt_sol(GameState.pot())
	for i in _stake_chips.size():
		var on := is_equal_approx(_stake_presets[i], sol)
		_stake_chips[i].button_pressed = on
		var st := _stake_chips[i].get_theme_stylebox("normal") as StyleBoxFlat
		st.border_color = PRIMARY if on else Color(1, 1, 1, 0.12)
		st.set_border_width_all(2 if on else 1)
	_update_duel_gate()

## A dock mode selector: bold title + muted sublabel; clicking selects the mode.
func _mode_button(mode: String, title: String, sub: String) -> Button:
	var b := UiKit.button("%s\n%s" % [title, sub], 12)
	b.custom_minimum_size = Vector2(0, 52)
	b.pressed.connect(_select_mode.bind(mode))
	_mode_buttons[mode] = b
	return b

## Switch the active lobby mode: restyle the selectors, reshape the hero copy,
## the party slots, the map pool, and the launch CTA.
func _select_mode(mode: String) -> void:
	_active_mode = mode
	for m: String in _mode_buttons.keys():
		var b := _mode_buttons[m] as Button
		var on := m == mode
		if on:
			var s := UiKit.flat_style(Color(0.16, 0.10, 0.34, 0.95), PRIMARY, 2, 10)
			b.add_theme_stylebox_override("normal", s)
			b.add_theme_stylebox_override("hover", s)
		else:
			b.add_theme_stylebox_override("normal",
				UiKit.flat_style(UiKit.BG, UiKit.ACCENT, 1, 10))
			b.add_theme_stylebox_override("hover",
				UiKit.flat_style(Color(0.15, 0.1, 0.3, 0.95), CYAN, 1, 10))
	_apply_mode_copy(mode)
	_rebuild_map_panel()
	_duel_btn.text = {
		"ranked": "FIND DUEL", "practice": "START", "mini": "DROP IN",
		"full": "DROP IN", "private": "OPEN PANEL",
	}.get(mode, "PLAY")
	_update_duel_gate()

const MODE_COPY := {
	"ranked": {"eyebrow": "RANKED QUEUE", "h1": "PURE AIM.", "h2": "PURE DUELS.",
		"copy": "Stake SOL, lock a map, and enter a first-to-%d arena duel built around movement, tracking, and clean gunfights.",
		"slots": "2 SLOTS", "opp": "MATCHMAKING", "opp_sub": "FINDING OPPONENT"},
	"practice": {"eyebrow": "PRACTICE", "h1": "WARM UP.", "h2": "VS BOT.",
		"copy": "Drill movement and aim against a bot on any map. No stake, no queue — jump straight in.",
		"slots": "1V1", "opp": "PRACTICE BOT", "opp_sub": "READY"},
	"mini": {"eyebrow": "MINI ROYALE", "h1": "DROP IN.", "h2": "LAST ONE STANDS.",
		"copy": "8 players parachute onto Tropic Atoll. Loot, fight, and outlast the shrinking storm to take the pot.",
		"slots": "8 PLAYERS", "opp": "LOBBY", "opp_sub": "7 RIVALS + BOTS"},
	"full": {"eyebrow": "BATTLE ROYALE", "h1": "DROP. LOOT.", "h2": "SURVIVE.",
		"copy": "16 players across the Duelverse Archipelago — seven districts, bridges and ziplines, one winner.",
		"slots": "16 PLAYERS", "opp": "LOBBY", "opp_sub": "15 RIVALS + BOTS"},
	"private": {"eyebrow": "PRIVATE", "h1": "YOUR SERVER.", "h2": "YOUR RULES.",
		"copy": "Host or join a private match by address. Open the panel below to connect and create a challenge.",
		"slots": "2 SLOTS", "opp": "PRIVATE", "opp_sub": "INVITE ONLY"},
}

func _apply_mode_copy(mode: String) -> void:
	var c: Dictionary = MODE_COPY[mode]
	_eyebrow_label.text = c.eyebrow
	_headline_label.text = c.h1
	_subhead_label.text = c.h2
	_copy_label.text = (c.copy as String) % GameState.kills_to_win \
		if (c.copy as String).contains("%d") else c.copy
	_party_count_label.text = c.slots
	_opp_name_label.text = c.opp
	_opp_sub_label.text = c.opp_sub

## Repopulate the map pool for the active mode: the 5 duel maps (selectable
## thumbnails) for duel/practice/private, or a single BR map hero card.
func _rebuild_map_panel() -> void:
	for ch in _map_list.get_children():
		ch.queue_free()
	_map_buttons.clear()
	if _active_mode == "mini" or _active_mode == "full":
		_map_panel_head.text = "BATTLE ROYALE MAP"
		_map_sel_label.text = "%d PLAYERS" % (8 if _active_mode == "mini" else 16)
		_map_list.add_child(_br_map_card(_active_mode))
	else:
		_map_panel_head.text = "MAP POOL"
		for map_id: GameState.MapId in GameState.map_names.keys():
			var b := _duel_map_row(map_id)
			_map_list.add_child(b)
			_map_buttons.append(b)
		_select_map(GameState.selected_map)

## Selectable duel-map row with a thumbnail icon + name/tagline.
func _duel_map_row(map_id: GameState.MapId) -> Button:
	var b := UiKit.button("  %s\n  %s" % [GameState.map_names[map_id],
		GameState.map_taglines[map_id]], 12)
	var tex: Texture2D = load(GameState.map_thumbs[map_id]) \
		if ResourceLoader.exists(GameState.map_thumbs[map_id]) else null
	if tex:
		b.icon = tex
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 60)
	b.add_theme_stylebox_override("normal", UiKit.flat_style(
		Color(0.02, 0.03, 0.09, 0.5), Color(1, 1, 1, 0.10), 1, 8))
	b.toggle_mode = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(300, 52)
	b.pressed.connect(_select_map.bind(map_id))
	return b

## Big BR map banner card (concept art thumbnail + name + tagline).
func _br_map_card(variant: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var path: String = GameState.br_map_thumbs[variant]
	if ResourceLoader.exists(path):
		var tr := TextureRect.new()
		tr.texture = load(path)
		tr.custom_minimum_size = Vector2(300, 150)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.clip_contents = true
		v.add_child(tr)
	v.add_child(UiKit.label(GameState.br_map_names[variant], 16, Color.WHITE))
	var tag := UiKit.label(GameState.br_map_taglines[variant], 11, UiKit.MUTED)
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag.custom_minimum_size = Vector2(300, 0)
	v.add_child(tag)
	return v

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
	_online_status.text = "LOCKING %.2f SOL STAKE IN PHANTOM…" % GameState.stake_sol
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
	_online_status.text = "MATCHING %.2f SOL STAKE IN PHANTOM…" % GameState.stake_sol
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
		style.border_color = PRIMARY if selected else Color(1, 1, 1, 0.10)
		style.set_border_width_all(2 if selected else 1)
	_map_sel_label.text = "%s SELECTED" % GameState.map_names[map_id].to_upper()

## The single dock CTA dispatches by active mode.
func _launch_active_mode() -> void:
	match _active_mode:
		"ranked":
			_find_online_duel()
		"practice":
			_start_match()
		"mini":
			FX.play_2d(self, "res://audio/ui_click.wav")
			GameState.br_variant = "mini"
			get_tree().change_scene_to_file("res://scenes/br_match.tscn")
		"full":
			FX.play_2d(self, "res://audio/ui_click.wav")
			GameState.br_variant = "full"
			get_tree().change_scene_to_file("res://scenes/br_match.tscn")
		"private":
			FX.play_2d(self, "res://audio/ui_click.wav")
			_advanced_panel.visible = not _advanced_panel.visible

func _start_match() -> void:
	FX.play_2d(self, "res://audio/ui_click.wav")
	get_tree().change_scene_to_file("res://scenes/match.tscn")
