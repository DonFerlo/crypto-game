extends Node
## Headless lobby smoke test: connect to a local --netserver, create a
## challenge, expect it to appear in the broadcast lobby list.
## Prints [netsmoke] PASS / FAIL and exits accordingly.

func _ready() -> void:
	get_tree().create_timer(10.0).timeout.connect(func() -> void:
		print("[netsmoke] FAIL: timeout")
		get_tree().quit(1))
	Net.connection_failed.connect(func(reason: String) -> void:
		print("[netsmoke] FAIL: " + reason)
		get_tree().quit(1))
	Net.lobby_updated.connect(_on_lobby)
	Net.connect_to("127.0.0.1", Net.DEFAULT_PORT, "SMOKE")
	await Net.connected
	print("[netsmoke] connected, creating challenge")
	Net.client_create_challenge(GameState.MapId.NEON_CITY)

func _on_lobby(challenge_list: Array) -> void:
	print("[netsmoke] lobby: %s" % str(challenge_list))
	if challenge_list.size() == 1 and challenge_list[0].host_name == "SMOKE":
		print("[netsmoke] PASS")
		get_tree().quit(0)
