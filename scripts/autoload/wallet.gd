extends Node
## Phantom wallet bridge (autoload "Wallet"), web builds only. All Solana
## work happens in JS (assets/web/solana_bridge.js, evaluated at startup);
## this node fires the calls and polls window.duelverse.results[id].
## On non-web platforms every call is a no-op and available() is false.

signal wallet_connected(pubkey: String)
signal vault_updated
signal match_created(meta: Dictionary)
signal match_joined(meta: Dictionary)
signal tx_done(ok: bool, what: String, detail: String)

const POLL_INTERVAL := 0.25
const POLL_TIMEOUT := 90.0
const LAMPORTS_PER_SOL := 1_000_000_000.0

var pubkey := ""
var vault_exists := false
var spendable_sol := 0.0
var username := ""
var wins := 0
var losses := 0

var _bridge_ready := false
var _next_id := 1

func _ready() -> void:
	if not OS.has_feature("web"):
		return
	var src := FileAccess.get_file_as_string("res://assets/web/solana_bridge.js")
	if src.is_empty():
		push_error("[wallet] solana_bridge.js missing from export")
		return
	JavaScriptBridge.eval(src, true)
	_bridge_ready = true

func available() -> bool:
	return _bridge_ready

func is_connected_wallet() -> bool:
	return not pubkey.is_empty()

func connect_wallet() -> void:
	_call_js("connect", "window.duelverse.connect('%s')")

func refresh_vault() -> void:
	_call_js("get_vault", "window.duelverse.getVault('%s')")

func create_vault(sol: float) -> void:
	_call_js("create_vault",
		"window.duelverse.createVault('%s', " + str(int(sol * LAMPORTS_PER_SOL)) + ")")

func deposit(sol: float) -> void:
	_call_js("deposit",
		"window.duelverse.deposit('%s', " + str(int(sol * LAMPORTS_PER_SOL)) + ")")

func withdraw(sol: float) -> void:
	_call_js("withdraw",
		"window.duelverse.withdraw('%s', " + str(int(sol * LAMPORTS_PER_SOL)) + ")")

func set_username(name_: String) -> void:
	_call_js("set_username",
		"window.duelverse.setUsername('%s', " + var_to_str(name_) + ")")

func create_match_from_vault(stake_sol: float) -> void:
	_call_js("create_match_from_vault",
		"window.duelverse.createMatchFromVault('%s', "
		+ str(int(stake_sol * LAMPORTS_PER_SOL)) + ")")

func join_match_from_vault(host_pubkey: String, seed: String) -> void:
	_call_js("join_match_from_vault",
		"window.duelverse.joinMatchFromVault('%s', "
		+ var_to_str(host_pubkey) + ", " + var_to_str(seed) + ")")

func cancel_vault_match(host_pubkey: String, seed: String) -> void:
	_call_js("cancel_vault_match",
		"window.duelverse.cancelVaultMatch('%s', "
		+ var_to_str(host_pubkey) + ", " + var_to_str(seed) + ")")

## Pay the entry fee into a server-opened battle-royale pool. `royale_pda`
## arrives in the match setup; the player signs one Phantom tx.
func enter_royale(royale_pda: String) -> void:
	_call_js("enter_royale",
		"window.duelverse.enterRoyale('%s', " + var_to_str(royale_pda) + ")")

func _call_js(what: String, call_template: String) -> void:
	if not _bridge_ready:
		tx_done.emit(false, what, "wallet unavailable on this platform")
		return
	var id := "req%d" % _next_id
	_next_id += 1
	JavaScriptBridge.eval(call_template % id, true)
	_poll(what, id)

func _poll(what: String, id: String) -> void:
	var waited := 0.0
	while waited < POLL_TIMEOUT:
		await get_tree().create_timer(POLL_INTERVAL).timeout
		waited += POLL_INTERVAL
		var raw: Variant = JavaScriptBridge.eval(
			"JSON.stringify(window.duelverse.results['%s'] || null)" % id, true)
		if not (raw is String) or (raw as String).is_empty():
			continue
		var res: Variant = JSON.parse_string(raw as String)
		if res == null or not (res as Dictionary).get("done", false):
			continue
		_handle_result(what, res as Dictionary)
		return
	tx_done.emit(false, what, "timed out")

func _handle_result(what: String, res: Dictionary) -> void:
	if not res.get("ok", false):
		tx_done.emit(false, what, str(res.get("error", "unknown error")))
		return
	match what:
		"connect":
			pubkey = str(res.value)
			wallet_connected.emit(pubkey)
		"get_vault":
			var v: Dictionary = res.value
			vault_exists = v.get("exists", false)
			if vault_exists:
				spendable_sol = float(v.get("spendable", 0)) / LAMPORTS_PER_SOL
				username = str(v.get("username", ""))
				wins = int(v.get("wins", 0))
				losses = int(v.get("losses", 0))
				GameState.vault_sol = spendable_sol
				if not username.is_empty():
					Settings.player_name = username
			vault_updated.emit()
		"create_match_from_vault":
			var meta: Dictionary = res.value
			GameState.onchain_match = meta
			match_created.emit(meta)
			refresh_vault()
		"join_match_from_vault":
			var join_meta: Dictionary = res.value
			match_joined.emit(join_meta)
			refresh_vault()
	tx_done.emit(true, what, str(res.get("value", "")))
