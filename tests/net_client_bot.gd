extends Node
## Headless e2e client: connects, hosts or joins a challenge (--netbot host|join
## in user args), lets a BotBrain pilot the match (see NetMatchClient.bot_pilot),
## then prints "[netbot] RESULT win|lose|draw" and exits 0.

var _role := "host"
var _joined := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--netbot")
	if i != -1 and i + 1 < args.size():
		_role = args[i + 1]
	get_tree().create_timer(360.0).timeout.connect(func() -> void:
		print("[netbot] FAIL: timeout")
		get_tree().quit(1))
	Net.connection_failed.connect(func(reason: String) -> void:
		print("[netbot] FAIL: " + reason)
		get_tree().quit(1))
	Net.lobby_updated.connect(_on_lobby)
	Net.match_ready.connect(_on_match_ready)
	Net.net_event.connect(_on_event)
	var port := Net.DEFAULT_PORT
	var env_port := OS.get_environment("DUELVERSE_NET_PORT")
	if env_port.is_valid_int():
		port = env_port.to_int()
	Net.connect_to("127.0.0.1", port, "BOT_" + _role.to_upper())
	await Net.connected
	print("[netbot] %s connected" % _role)
	if _role == "host":
		Net.client_create_challenge(GameState.MapId.NEON_CITY)
	else:
		_poll_lobby()

func _poll_lobby() -> void:
	get_tree().create_timer(1.0).timeout.connect(func() -> void:
		if not _joined:
			Net.client_request_lobby()
			_poll_lobby())

func _on_lobby(challenge_list: Array) -> void:
	if _role == "join" and not _joined and not challenge_list.is_empty():
		_joined = true
		Net.client_join_challenge(challenge_list[0].id)

func _on_match_ready(_map: int, slot: int, _names: Array) -> void:
	_joined = true
	print("[netbot] match starting, my slot = %d" % slot)
	var match_scene: Node = load("res://scenes/net_match.tscn").instantiate()
	add_child(match_scene)

func _on_event(kind: int, args: Array) -> void:
	if kind != NetMsg.Evt.RESULT:
		return
	var my_slot: int = Net.pending_match.slot
	var outcome := "draw"
	if args[0] == my_slot:
		outcome = "win"
	elif args[0] == 1 - my_slot:
		outcome = "lose"
	print("[netbot] RESULT %s (%d : %d)" % [outcome, args[1], args[2]])
	get_tree().quit(0)
