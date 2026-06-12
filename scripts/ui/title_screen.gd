extends Control
## Title / onboarding screen (web): connect Phantom -> ensure vault (deposit)
## -> ensure username -> lobby. On desktop (or with no wallet bridge) it
## forwards straight to the lobby, keeping today's flow.

const NAME_RE := "^[A-Z0-9_]{3,16}$"

var _penguin: Node3D
var _status: Label
var _panel: VBoxContainer

func _ready() -> void:
	if not Wallet.available():
		# Desktop / no bridge: straight to the lobby.
		get_tree().change_scene_to_file.call_deferred("res://scenes/main_menu.tscn")
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_penguin = MenuBackdrop.build(self)
	_build_frame()
	_show_connect()
	Wallet.wallet_connected.connect(func(_pk: String) -> void:
		_status.text = "WALLET CONNECTED — CHECKING VAULT…"
		Wallet.refresh_vault())
	Wallet.vault_updated.connect(_on_vault_updated)
	Wallet.tx_done.connect(_on_tx_done)

func _process(delta: float) -> void:
	if _penguin:
		_penguin.rotation.y += delta * 0.25

func _build_frame() -> void:
	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER)
	center.add_theme_constant_override("separation", 14)
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(center)
	var logo := UiKit.label("DUELVERSE", 72, Color.WHITE)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(logo)
	var tag := UiKit.label("PURE AIM. PURE MOVEMENT. PURE DUELS.", 16, UiKit.CYAN)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(tag)
	var sol := UiKit.label("◎ POWERED BY SOLANA", 14, UiKit.SOLANA)
	sol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(sol)
	center.add_child(UiKit.spacer(18))
	_status = UiKit.label("", 14, UiKit.CYAN)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_status)
	_panel = VBoxContainer.new()
	_panel.add_theme_constant_override("separation", 10)
	_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(_panel)

func _clear_panel() -> void:
	for c in _panel.get_children():
		c.queue_free()

func _show_connect() -> void:
	_clear_panel()
	var connect_btn := UiKit.cta_button("👻  CONNECT PHANTOM")
	connect_btn.custom_minimum_size = Vector2(360, 60)
	connect_btn.pressed.connect(func() -> void:
		_status.text = "OPENING PHANTOM…"
		Wallet.connect_wallet())
	_panel.add_child(connect_btn)
	var skip := UiKit.button("PLAY WITHOUT WALLET", 13)
	skip.pressed.connect(_enter_lobby)
	_panel.add_child(skip)

func _show_deposit() -> void:
	_clear_panel()
	_status.text = "FUND YOUR VAULT TO PLAY STAKED DUELS"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(row)
	var amount := LineEdit.new()
	amount.text = "0.5"
	amount.custom_minimum_size = Vector2(120, 44)
	row.add_child(amount)
	row.add_child(UiKit.label("SOL", 16, UiKit.SOLANA))
	var dep := UiKit.cta_button("DEPOSIT & CREATE VAULT")
	dep.custom_minimum_size = Vector2(360, 56)
	dep.pressed.connect(func() -> void:
		var sol := amount.text.strip_edges().to_float()
		if sol <= 0.0:
			_status.text = "ENTER A POSITIVE AMOUNT"
			return
		_status.text = "CONFIRM IN PHANTOM…"
		if Wallet.vault_exists:
			Wallet.deposit(sol)
		else:
			Wallet.create_vault(sol))
	_panel.add_child(dep)
	var skip := UiKit.button("SKIP FOR NOW", 13)
	skip.pressed.connect(_after_deposit)
	_panel.add_child(skip)

func _show_username() -> void:
	_clear_panel()
	_status.text = "PICK YOUR DUELIST NAME (3-16: A-Z 0-9 _)"
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "USERNAME"
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(360, 44)
	name_edit.text_changed.connect(func(t: String) -> void:
		var up := t.to_upper()
		if up != t:
			name_edit.text = up
			name_edit.caret_column = up.length())
	_panel.add_child(name_edit)
	var set_btn := UiKit.cta_button("CLAIM NAME")
	set_btn.custom_minimum_size = Vector2(360, 56)
	set_btn.pressed.connect(func() -> void:
		var n := name_edit.text.strip_edges().to_upper()
		var re := RegEx.create_from_string(NAME_RE)
		if re.search(n) == null:
			_status.text = "NAME MUST BE 3-16 CHARS OF A-Z 0-9 _"
			return
		_status.text = "CONFIRM IN PHANTOM…"
		Wallet.set_username(n))
	_panel.add_child(set_btn)
	var skip := UiKit.button("SKIP FOR NOW", 13)
	skip.pressed.connect(_enter_lobby)
	_panel.add_child(skip)

func _on_vault_updated() -> void:
	if not Wallet.vault_exists:
		_show_deposit()
	elif Wallet.username.is_empty():
		_show_username()
	else:
		_enter_lobby()

func _on_tx_done(ok: bool, what: String, detail: String) -> void:
	if not ok:
		if detail.contains("PHANTOM_NOT_FOUND"):
			_status.text = "PHANTOM NOT FOUND — INSTALL IT, OR PLAY WITHOUT WALLET"
		else:
			_status.text = ("%s FAILED: %s" % [what, detail]).to_upper().left(90)
		return
	match what:
		"create_vault", "deposit":
			_status.text = "DEPOSIT CONFIRMED"
			Wallet.refresh_vault()
		"set_username":
			_status.text = "NAME CLAIMED"
			Wallet.refresh_vault()

func _after_deposit() -> void:
	if Wallet.vault_exists and Wallet.username.is_empty():
		_show_username()
	else:
		_enter_lobby()

func _enter_lobby() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
