extends Node
## Network spine (autoload "Net"): role selection, WebSocket transport, and
## the lobby (open challenges). Match simulation lives in NetMatchServer /
## NetMatchClient; this node only brokers who plays whom on which map.
##
## Server boot: godot --headless --path . -- --netserver [port]

signal connected
signal connection_failed(reason: String)
signal disconnected
signal lobby_updated(challenge_list: Array)
signal match_ready(map_id: int, slot: int, names: Array)        # on clients
signal server_match_ready(peer_ids: Array, map_id: int)         # on server
signal peer_left(peer_id: int)                                  # on server
signal net_input(peer_id: int, data: Array)                     # on server
signal net_snapshot(data: Array)                                # on client
signal net_event(kind: int, args: Array)                        # on client

enum Role { OFFLINE, SERVER, CLIENT }

const DEFAULT_PORT := 9050
const MAX_NAME_LEN := 16

var role := Role.OFFLINE
var my_name := "PLAYER"

# --- server state ---
var peers := {}        # peer_id -> {name: String, challenge_id: int, in_match: bool}
var challenges := {}   # challenge_id -> {host: int, map: int}
var _next_challenge_id := 1
var _active_match: Node = null  # Phase 1: one match at a time per server

func is_server() -> bool:
	return role == Role.SERVER

func is_client() -> bool:
	return role == Role.CLIENT

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var idx := args.find("--netserver")
	if idx != -1:
		var port := DEFAULT_PORT
		if idx + 1 < args.size() and args[idx + 1].is_valid_int():
			port = args[idx + 1].to_int()
		start_server(port)

# --- lifecycle ------------------------------------------------------------

func start_server(port: int) -> void:
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_server(port)
	if err != OK:
		push_error("[net] cannot listen on %d (err %d)" % [port, err])
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	role = Role.SERVER
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("[net] server listening on port %d" % port)

func connect_to(host: String, port: int, player_name: String) -> void:
	my_name = player_name.strip_edges().substr(0, MAX_NAME_LEN)
	if my_name.is_empty():
		my_name = "PLAYER"
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_client("ws://%s:%d" % [host, port])
	if err != OK:
		connection_failed.emit("bad address")
		return
	multiplayer.multiplayer_peer = peer
	role = Role.CLIENT
	multiplayer.connected_to_server.connect(_on_connected, CONNECT_ONE_SHOT)
	multiplayer.connection_failed.connect(_on_connect_failed, CONNECT_ONE_SHOT)
	multiplayer.server_disconnected.connect(_on_server_gone)

func leave() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	role = Role.OFFLINE

func _on_connected() -> void:
	rpc_id(1, "rpc_register", my_name)
	connected.emit()

func _on_connect_failed() -> void:
	leave()
	connection_failed.emit("could not reach server")

func _on_server_gone() -> void:
	leave()
	disconnected.emit()

func _on_peer_connected(id: int) -> void:
	print("[net] peer %d connected" % id)

func _on_peer_disconnected(id: int) -> void:
	print("[net] peer %d disconnected" % id)
	if peers.has(id):
		_drop_challenge_of(id)
		peers.erase(id)
	peer_left.emit(id)
	_broadcast_lobby()

# --- lobby: client -> server ----------------------------------------------

func client_create_challenge(map_id: int) -> void:
	rpc_id(1, "rpc_create_challenge", map_id)

func client_join_challenge(challenge_id: int) -> void:
	rpc_id(1, "rpc_join_challenge", challenge_id)

func client_cancel_challenge() -> void:
	rpc_id(1, "rpc_cancel_challenge")

func client_request_lobby() -> void:
	rpc_id(1, "rpc_request_lobby")

@rpc("any_peer", "call_remote", "reliable")
func rpc_request_lobby() -> void:
	if is_server():
		_send_lobby_to(multiplayer.get_remote_sender_id())

@rpc("any_peer", "call_remote", "reliable")
func rpc_register(player_name: String) -> void:
	if not is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	var clean := player_name.strip_edges().substr(0, MAX_NAME_LEN)
	peers[id] = {"name": clean if not clean.is_empty() else "PEER_%d" % id,
		"challenge_id": 0, "in_match": false}
	_send_lobby_to(id)

@rpc("any_peer", "call_remote", "reliable")
func rpc_create_challenge(map_id: int) -> void:
	if not is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not peers.has(id) or peers[id].in_match or peers[id].challenge_id != 0:
		return
	var cid := _next_challenge_id
	_next_challenge_id += 1
	challenges[cid] = {"host": id, "map": clampi(map_id, 0, GameState.MapId.size() - 1)}
	peers[id].challenge_id = cid
	_broadcast_lobby()

@rpc("any_peer", "call_remote", "reliable")
func rpc_cancel_challenge() -> void:
	if not is_server():
		return
	_drop_challenge_of(multiplayer.get_remote_sender_id())
	_broadcast_lobby()

@rpc("any_peer", "call_remote", "reliable")
func rpc_join_challenge(challenge_id: int) -> void:
	if not is_server():
		return
	var joiner := multiplayer.get_remote_sender_id()
	if not challenges.has(challenge_id) or not peers.has(joiner):
		return
	if _active_match != null and is_instance_valid(_active_match):
		return  # one match at a time in Phase 1 (shared physics world)
	var host: int = challenges[challenge_id].host
	if host == joiner or not peers.has(host) \
			or peers[host].in_match or peers[joiner].in_match:
		return
	var map_id: int = challenges[challenge_id].map
	challenges.erase(challenge_id)
	peers[host].challenge_id = 0
	_drop_challenge_of(joiner)
	peers[host].in_match = true
	peers[joiner].in_match = true
	var names: Array = [peers[host].name, peers[joiner].name]
	rpc_id(host, "rpc_match_setup", map_id, 0, names)
	rpc_id(joiner, "rpc_match_setup", map_id, 1, names)
	_broadcast_lobby()
	var m := NetMatchServer.new()
	m.setup([host, joiner], map_id, names)
	_active_match = m
	add_child(m)
	server_match_ready.emit([host, joiner], map_id)

func server_match_over(peer_ids: Array) -> void:
	## Called by NetMatchServer when a match ends; peers go back to lobby.
	for id: int in peer_ids:
		if peers.has(id):
			peers[id].in_match = false
	_broadcast_lobby()

func _drop_challenge_of(id: int) -> void:
	if peers.has(id) and peers[id].challenge_id != 0:
		challenges.erase(peers[id].challenge_id)
		peers[id].challenge_id = 0

# --- lobby: server -> clients ----------------------------------------------

func _lobby_list() -> Array:
	var list: Array = []
	for cid: int in challenges:
		var c: Dictionary = challenges[cid]
		list.append({"id": cid, "map": c.map, "host_id": c.host,
			"host_name": peers[c.host].name if peers.has(c.host) else "?"})
	return list

func _broadcast_lobby() -> void:
	var list := _lobby_list()
	for id: int in peers:
		if not peers[id].in_match:
			rpc_id(id, "rpc_lobby_state", list)

func _send_lobby_to(id: int) -> void:
	rpc_id(id, "rpc_lobby_state", _lobby_list())

@rpc("authority", "call_remote", "reliable")
func rpc_lobby_state(challenge_list: Array) -> void:
	lobby_updated.emit(challenge_list)

var pending_match := {}  # {map, slot, names} — read by NetMatchClient._ready

@rpc("authority", "call_remote", "reliable")
func rpc_match_setup(map_id: int, slot: int, names: Array) -> void:
	pending_match = {"map": map_id, "slot": slot, "names": names}
	match_ready.emit(map_id, slot, names)

# --- in-match plumbing (controllers live only on one side, so the RPC
# endpoints live here on the always-present autoload and fan out as signals) --

@rpc("any_peer", "call_remote", "unreliable_ordered")
func rpc_input(data: Array) -> void:
	if is_server():
		net_input.emit(multiplayer.get_remote_sender_id(), data)

@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_snapshot(data: Array) -> void:
	net_snapshot.emit(data)

@rpc("authority", "call_remote", "reliable")
func rpc_event(kind: int, args: Array) -> void:
	net_event.emit(kind, args)
