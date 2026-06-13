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
var my_wallet := ""

# --- server state ---
var peers := {}        # peer_id -> {name: String, challenge_id: int, in_match: bool}
var challenges := {}   # challenge_id -> {host: int, map: int}
var _next_challenge_id := 1
var match_pool := NetMatchPool.new()  # isolated physics world per duel

func is_server() -> bool:
	return role == Role.SERVER

func is_client() -> bool:
	return role == Role.CLIENT

func _ready() -> void:
	add_child(match_pool)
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

## Local machines and LAN IPs speak plain ws://; domain names get wss://
## (TLS terminated by a proxy/tunnel in front of the server, e.g. Cloudflare
## Tunnel — see docs/self-hosting.md). Raw IPs can't carry TLS certs, so any
## valid IP is treated as local/direct.
static func is_local_host(host: String) -> bool:
	return host == "localhost" or host.ends_with(".local") or host.is_valid_ip_address()

## ws:// servers listen on the game port; wss:// goes through a proxy on 443.
static func default_port_for(host: String) -> int:
	return DEFAULT_PORT if is_local_host(host) else 443

func connect_to(host: String, port: int, player_name: String) -> void:
	my_name = player_name.strip_edges().substr(0, MAX_NAME_LEN)
	if my_name.is_empty():
		my_name = "PLAYER"
	my_wallet = Wallet.pubkey if Wallet.available() else ""
	var scheme := "ws" if is_local_host(host) else "wss"
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_client("%s://%s:%d" % [scheme, host, port])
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
	rpc_id(1, "rpc_register", my_name, my_wallet)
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
	_br_queue.erase(id)
	peer_left.emit(id)
	_broadcast_lobby()

# --- lobby: client -> server ----------------------------------------------

func client_create_challenge(map_id: int, wager: Dictionary = {}) -> void:
	rpc_id(1, "rpc_create_challenge", map_id, wager)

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
func rpc_register(player_name: String, wallet_pubkey := "") -> void:
	if not is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	var clean := player_name.strip_edges().substr(0, MAX_NAME_LEN)
	peers[id] = {"name": clean if not clean.is_empty() else "PEER_%d" % id,
		"wallet": wallet_pubkey.strip_edges(),
		"challenge_id": 0, "in_match": false}
	_send_lobby_to(id)

@rpc("any_peer", "call_remote", "reliable")
func rpc_create_challenge(map_id: int, wager := {}) -> void:
	if not is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not peers.has(id) or peers[id].in_match or peers[id].challenge_id != 0:
		return
	var cid := _next_challenge_id
	_next_challenge_id += 1
	var clean_wager: Dictionary = wager if wager is Dictionary else {}
	challenges[cid] = {"host": id, "map": clampi(map_id, 0, GameState.MapId.size() - 1),
		"wager": clean_wager}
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
	if not match_pool.has_capacity():
		return  # server full — joiner stays in the lobby
	var host: int = challenges[challenge_id].host
	if host == joiner or not peers.has(host) \
			or peers[host].in_match or peers[joiner].in_match:
		return
	var map_id: int = challenges[challenge_id].map
	var wager: Dictionary = (challenges[challenge_id].wager as Dictionary).duplicate(true)
	if not wager.is_empty():
		wager["challenger"] = peers[joiner].wallet
	challenges.erase(challenge_id)
	peers[host].challenge_id = 0
	_drop_challenge_of(joiner)
	peers[host].in_match = true
	peers[joiner].in_match = true
	var names: Array = [peers[host].name, peers[joiner].name]
	rpc_id(host, "rpc_match_setup", map_id, 0, names)
	rpc_id(joiner, "rpc_match_setup", map_id, 1, names)
	_broadcast_lobby()
	var m := match_pool.start_match([host, joiner], map_id, names, wager)
	if m == null:
		return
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
			"host_name": peers[c.host].name if peers.has(c.host) else "?",
			"wager": c.get("wager", {})})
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

# --- battle royale queue (BR-3) ---------------------------------------------
# Min 1 human; bots backfill to max_players after BR_QUEUE_WAIT (or instantly
# when the queue fills). Money matches re-introduce a 2-human floor in BR-4.

signal br_match_ready(slot: int, names: Array, loot_seed: int, total: int)
signal br_queue_state(count: int, starting_in: float)

const BR_QUEUE_WAIT := 10.0

var _br_queue: Array = []      # peer ids in join order
var _br_wait_left := -1.0

func client_join_br_queue() -> void:
	rpc_id(1, "rpc_join_br_queue")

func client_leave_br_queue() -> void:
	rpc_id(1, "rpc_leave_br_queue")

@rpc("any_peer", "call_remote", "reliable")
func rpc_join_br_queue() -> void:
	if not is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not peers.has(id) or peers[id].in_match or _br_queue.has(id):
		return
	_drop_challenge_of(id)
	_br_queue.append(id)
	var cap := _br_max_players()
	if _br_queue.size() >= cap:
		_start_br()
	elif _br_wait_left < 0.0:
		_br_wait_left = _br_wait_seconds()
	_broadcast_br_queue()

@rpc("any_peer", "call_remote", "reliable")
func rpc_leave_br_queue() -> void:
	if is_server():
		_br_queue.erase(multiplayer.get_remote_sender_id())
		if _br_queue.is_empty():
			_br_wait_left = -1.0
		_broadcast_br_queue()

func _br_max_players() -> int:
	var override := OS.get_environment("DUELVERSE_BR_PLAYERS")
	return clampi(override.to_int(), 2, 16) if override.is_valid_int() else 8

func _br_wait_seconds() -> float:
	var override := OS.get_environment("DUELVERSE_BR_WAIT")
	return maxf(override.to_float(), 1.0) if override.is_valid_float() else BR_QUEUE_WAIT

func _process(delta: float) -> void:
	if not is_server() or _br_wait_left < 0.0:
		return
	_br_wait_left -= delta
	if _br_wait_left <= 0.0:
		if _br_queue.is_empty():
			_br_wait_left = -1.0
		else:
			_start_br()

func _start_br() -> void:
	_br_wait_left = -1.0
	if not match_pool.has_capacity(NetMatchPool.WEIGHT_BR):
		_br_wait_left = _br_wait_seconds()  # retry when a match frees up
		return
	var humans: Array = _br_queue.duplicate()
	_br_queue.clear()
	var names: Array = []
	var wallets: Array = []
	for id: int in humans:
		peers[id].in_match = true
		names.append(peers[id].name)
		wallets.append(peers[id].get("wallet", ""))
	var loot_seed := randi()
	var total := _br_max_players()
	var onchain := _create_royale_pool(total, humans.size())
	for slot in humans.size():
		rpc_id(humans[slot], "rpc_br_setup", slot, names, loot_seed, total, onchain)
	match_pool.start_br_match(humans, names, loot_seed, wallets, onchain)
	_broadcast_lobby()

## DUELVERSE_BR_STAKE=<SOL> arms real wagers: the server opens the on-chain
## pool up front; clients sign enter_royale during the drop; NetBrServer
## verifies/locks at drop end. Needs >=2 humans (the program enforces it too).
func _create_royale_pool(total: int, human_count: int) -> Dictionary:
	var stake := OS.get_environment("DUELVERSE_BR_STAKE")
	if not stake.is_valid_float() or stake.to_float() <= 0.0 or human_count < 2:
		return {}
	var split := "80/20" if total <= 8 else "70/20/10"
	var res := NetBrServer.run_royale_ops(["create", randi() % 1000000,
		stake, total, split])
	if res.code != 0:
		push_warning("[solana] create_royale failed; match starts unstaked")
		return {}
	for line: String in str(res.out).split("\n"):
		if line.begins_with("royale: "):
			return {"royale": line.trim_prefix("royale: ").strip_edges(),
				"entry_fee": stake.to_float(), "split": split}
	return {}

func _broadcast_br_queue() -> void:
	for id: int in _br_queue:
		rpc_id(id, "rpc_br_queue_state", _br_queue.size(), maxf(_br_wait_left, 0.0))

@rpc("authority", "call_remote", "reliable")
func rpc_br_queue_state(count: int, starting_in: float) -> void:
	br_queue_state.emit(count, starting_in)

var pending_br := {}  # {slot, names, seed, total, onchain} — read by NetBrClient._ready

@rpc("authority", "call_remote", "reliable")
func rpc_br_setup(slot: int, names: Array, loot_seed: int, total: int,
		onchain: Dictionary = {}) -> void:
	pending_br = {"slot": slot, "names": names, "seed": loot_seed,
		"total": total, "onchain": onchain}
	br_match_ready.emit(slot, names, loot_seed, total)
