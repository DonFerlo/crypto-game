extends Control
## Title / onboarding screen (web): connect Phantom -> ensure vault (deposit)
## -> ensure username -> lobby. On desktop (or with no wallet bridge) it
## forwards straight to the lobby, keeping today's flow.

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
		_status.text = "WALLET CONNECTED — LOADING VAULT…"
		Wallet.refresh_vault())
	Wallet.vault_updated.connect(func() -> void: _enter_lobby())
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

func _on_tx_done(ok: bool, _what: String, detail: String) -> void:
	if ok:
		return
	if detail.contains("PHANTOM_NOT_FOUND"):
		_status.text = "PHANTOM NOT FOUND — INSTALL IT, OR PLAY WITHOUT WALLET"
	else:
		_status.text = ("CONNECT FAILED: %s" % detail).to_upper().left(90)

func _enter_lobby() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
