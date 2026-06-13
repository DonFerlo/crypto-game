extends Control
## Web wallet onboarding: connect Phantom, ensure a funded player vault, then
## ensure an on-chain username before entering the lobby. Desktop skips this.

var _mascot: Node3D
var _panel: PanelContainer
var _status: Label
var _connect_btn: Button
var _deposit_row: HBoxContainer
var _amount_edit: LineEdit
var _name_row: HBoxContainer
var _name_edit: LineEdit

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not OS.has_feature("web") or not Wallet.available():
		call_deferred("_enter_lobby")
		return
	_mascot = MenuBackdrop.build(self)
	_build_ui()
	Wallet.wallet_connected.connect(func(_pk: String) -> void:
		_status.text = "CHECKING VAULT…"
		Wallet.refresh_vault())
	Wallet.vault_updated.connect(_on_vault_updated)
	Wallet.tx_done.connect(_on_wallet_tx)
	if Wallet.is_connected_wallet():
		Wallet.refresh_vault()
	else:
		_set_state("connect")

func _process(delta: float) -> void:
	if _mascot:
		_mascot.rotation.y += delta * 0.22

func _build_ui() -> void:
	_panel = UiKit.panel(UiKit.SOLANA)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(430, 0)
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	v.add_child(UiKit.label("DUELVERSE", 34, Color.WHITE))
	v.add_child(UiKit.label("DEVNET WAGER VAULT", 13, UiKit.SOLANA))
	_status = UiKit.label("", 12, UiKit.CYAN)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(390, 0)
	v.add_child(_status)
	_connect_btn = UiKit.cta_button("CONNECT PHANTOM")
	_connect_btn.custom_minimum_size = Vector2(390, 58)
	_connect_btn.pressed.connect(func() -> void:
		_status.text = "OPENING PHANTOM…"
		Wallet.connect_wallet())
	v.add_child(_connect_btn)
	_deposit_row = HBoxContainer.new()
	_deposit_row.add_theme_constant_override("separation", 8)
	v.add_child(_deposit_row)
	_amount_edit = LineEdit.new()
	_amount_edit.text = "1.0"
	_amount_edit.custom_minimum_size = Vector2(100, 40)
	_deposit_row.add_child(_amount_edit)
	_deposit_row.add_child(UiKit.label("SOL", 14, UiKit.SOLANA))
	var deposit_btn := UiKit.button("CREATE VAULT", 13)
	deposit_btn.pressed.connect(func() -> void:
		var sol := _amount_edit.text.strip_edges().to_float()
		if sol <= 0.0:
			_status.text = "ENTER A DEPOSIT ABOVE 0 SOL"
			return
		_status.text = "CONFIRM VAULT DEPOSIT IN PHANTOM…"
		Wallet.create_vault(sol))
	_deposit_row.add_child(deposit_btn)
	_name_row = HBoxContainer.new()
	_name_row.add_theme_constant_override("separation", 8)
	v.add_child(_name_row)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "USERNAME"
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(220, 40)
	_name_row.add_child(_name_edit)
	var name_btn := UiKit.button("SET NAME", 13)
	name_btn.pressed.connect(func() -> void:
		var n := _name_edit.text.strip_edges().to_upper()
		if RegEx.create_from_string("^[A-Z0-9_]{3,16}$").search(n) == null:
			_status.text = "NAME MUST BE 3-16 CHARS OF A-Z 0-9 _"
			return
		_status.text = "CONFIRM NAME IN PHANTOM…"
		Wallet.set_username(n))
	_name_row.add_child(name_btn)
	var skip := UiKit.button("PRACTICE WITHOUT WALLET", 12)
	skip.pressed.connect(_enter_lobby)
	v.add_child(skip)

func _set_state(state: String) -> void:
	_connect_btn.visible = state == "connect"
	_deposit_row.visible = state == "deposit"
	_name_row.visible = state == "name"
	match state:
		"connect":
			_status.text = "CONNECT PHANTOM TO USE DEVNET SOL WAGERS."
		"deposit":
			_status.text = "CREATE YOUR PLAYER VAULT. STAKES COME FROM THIS BALANCE."
		"name":
			_status.text = "CLAIM YOUR ON-CHAIN DISPLAY NAME."

func _on_vault_updated() -> void:
	if not Wallet.vault_exists:
		_set_state("deposit")
	elif Wallet.username.is_empty():
		_set_state("name")
	else:
		_enter_lobby()

func _on_wallet_tx(ok: bool, what: String, detail: String) -> void:
	if not ok:
		_status.text = ("FAILED: %s" % detail).to_upper().left(90)
		if what == "connect":
			_set_state("connect")
		return
	if what in ["create_vault", "deposit", "set_username"]:
		Wallet.refresh_vault()

func _enter_lobby() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
