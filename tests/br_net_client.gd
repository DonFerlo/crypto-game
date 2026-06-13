extends Node
## Headless BR e2e client: connect, join the royale queue, hand off to
## NetBrClient (pilot mode via --netbot-br) when the match starts.
## Run: $G --headless --path . res://tests/br_net_client.tscn -- --netbot-br

const TIMEOUT := 120.0

func _ready() -> void:
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		print("[br-client] TIMEOUT waiting for match")
		get_tree().quit(1))
	Net.connected.connect(func() -> void:
		print("[br-client] connected, joining queue")
		Net.client_join_br_queue())
	Net.connection_failed.connect(func(reason: String) -> void:
		print("[br-client] connect failed: " + reason)
		get_tree().quit(1))
	Net.br_match_ready.connect(func(slot: int, _names: Array, _seed: int, total: int) -> void:
		print("[br-client] match ready: slot %d of %d" % [slot, total])
		get_tree().change_scene_to_file.call_deferred("res://scenes/net_br_match.tscn"))
	var port := int(OS.get_environment("DUELVERSE_NET_PORT")) \
		if OS.get_environment("DUELVERSE_NET_PORT").is_valid_int() else Net.DEFAULT_PORT
	Net.connect_to("127.0.0.1", port, "E2E_%d" % (randi() % 1000))
