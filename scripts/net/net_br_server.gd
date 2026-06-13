class_name NetBrServer
extends Node3D
## Dedicated-server side of one Mini Royale (spec §8): simulates human peers
## (driven by their inputs) + backfill bots in one isolated world, owns the
## zone/loot/placements, broadcasts snapshots + reliable events.

const SNAPSHOT_EVERY := 6     # 120 Hz / 6 = 20 snapshots/s
const DISCONNECT_GRACE := 30.0
const DROP_CAP := 25.0

var peer_ids: Array = []      # slot -> peer_id; bots occupy slots >= peer_ids.size()
var player_names: Array = []  # one per slot, humans first
var wallets: Array = []       # wallet pubkey per human slot ("" = no wallet)
var loot_seed := 0
var config: BrConfig
## {royale: pda, entry_fee: float, split: "80/20"} — empty = free match.
var onchain: Dictionary = {}

var map: BrMapKit
var zone: BrZone
var fighters: Array[DuelPlayer] = []
var alive_count := 0
var placements: Array[int] = []  # slots, eliminated-first; winner pushed last
var kills := {}                  # slot -> int
var phase := 0                   # 0 drop, 1 live, 2 over
var _drop_left := DROP_CAP
var _tick := 0
var _latest := {}                # slot -> newest input array
var _last_seq := {}
var _prev_buttons := {}
var _gone := {}                  # slot -> grace seconds left
var _loot := {}                  # loot_id -> LootPickup
var _next_loot_id := 0

func setup(p_peer_ids: Array, p_names: Array, p_loot_seed: int,
		p_wallets: Array = [], p_onchain: Dictionary = {}) -> void:
	peer_ids = p_peer_ids
	player_names = p_names
	wallets = p_wallets
	onchain = p_onchain
	loot_seed = p_loot_seed
	var override := OS.get_environment("DUELVERSE_BR_PLAYERS")
	var n := clampi(override.to_int(), 2, 16) if override.is_valid_int() else 8
	config = BrConfig.by_variant("full" if n > 8 else "mini")
	config.max_players = n
	if OS.get_environment("DUELVERSE_BR_FAST") == "1":
		config.zone_table = [[4.0, 6.0, 40.0, 6.0], [3.0, 5.0, 12.0, 14.0],
			[3.0, 5.0, 0.0, 30.0]]
		_drop_left = 12.0

func _ready() -> void:
	map = config.make_map()
	add_child(map)
	zone = BrZone.new()
	zone.visual = false
	add_child(zone)
	zone.set_physics_process(false)  # starts after the drop
	_spawn_loot()
	_spawn_fighters()
	zone.fighters = fighters
	Net.net_input.connect(_on_input)
	Net.peer_left.connect(_on_peer_left)
	print("[br-net] match started: %d humans, %d bots"
		% [peer_ids.size(), fighters.size() - peer_ids.size()])

func _spawn_loot() -> void:
	var table := BrLoot.roll_table(map.loot_spawn_points, loot_seed)
	for i in map.loot_spawn_points.size():
		_add_loot(table[i].kind, table[i].weapon, table[i].rarity,
			map.loot_spawn_points[i], false)

func _add_loot(kind: int, weapon: int, rarity: int, pos: Vector3,
		announce: bool) -> void:
	var l := LootPickup.new()
	l.kind = kind
	l.weapon = weapon
	l.rarity = rarity
	l.fx_enabled = false
	l.add_to_group("br_loot")
	var id := _next_loot_id
	_next_loot_id += 1
	_loot[id] = l
	l.looted.connect(func(_by: DuelPlayer) -> void:
		_loot.erase(id)
		_event(NetMsg.Evt.LOOT_TAKEN, [id]))
	add_child(l)
	l.position = pos
	if announce:
		_event(NetMsg.Evt.LOOT_DROP, [id, weapon, rarity, pos])

func _spawn_fighters() -> void:
	var n: int = config.max_players
	var drop_targets := [Vector3.ZERO, Vector3(-60, 0, -55), Vector3(55, 0, -60),
		Vector3(0, 0, 60), Vector3(-30, 0, 30), Vector3(30, 0, -20),
		Vector3(-50, 0, 10), Vector3(20, 0, 45)] if config.max_players <= 8 \
		else [Vector3.ZERO, Vector3(-55, 0, -130), Vector3(130, 0, -120),
		Vector3(-130, 0, -20), Vector3(110, 0, 90), Vector3(-30, 0, 140),
		Vector3(60, 0, 0), Vector3(-60, 0, 60)]
	for slot in n:
		var f := DuelPlayer.new()
		f.name = "Fighter%d" % slot
		f.is_bot = true  # server-side: no camera/device input for anyone
		f.control_mode = DuelPlayer.ControlMode.DRIVEN
		f.display_name = player_names[slot] if slot < player_names.size() \
			else BrMatchManager.BOT_NAMES[(slot - peer_ids.size()) \
			% BrMatchManager.BOT_NAMES.size()]
		f.arena = map
		f.fall_damage_enabled = true
		f.shield = 0.0
		f.shield_potions = 0
		f.heal_kits = 0
		add_child(f)
		f.weapons.enter_br_mode()
		f.weapons.fx_enabled = false
		kills[slot] = 0
		f.died.connect(_on_death)
		f.weapons.fired.connect(func() -> void: _event(NetMsg.Evt.FIRED, [slot]))
		f.weapons.hit_confirmed.connect(
			func(dmg: float, _killed: bool, headshot: bool) -> void:
				_event(NetMsg.Evt.HIT, [slot, dmg, headshot]))
		var ang := TAU * slot / n
		var ring := config.map_size * 0.15
		f.start_drop(Vector3(cos(ang) * ring, config.drop_height, sin(ang) * ring))
		if slot >= peer_ids.size():
			var brain := BrBotBrain.new()
			brain.setup(f, zone, fighters, GameState.bot_difficulty,
				drop_targets[slot % drop_targets.size()])
			f.add_child(brain)
		fighters.append(f)
	for f in fighters:
		for c in f.get_children():
			if c is BrBotBrain:
				(c as BrBotBrain).all_fighters = fighters
	alive_count = fighters.size()

# --- input -------------------------------------------------------------------

func _on_input(peer_id: int, data: Array) -> void:
	var slot := peer_ids.find(peer_id)
	if slot == -1 or data.size() < 5:
		return
	if int(data[0]) <= int(_last_seq.get(slot, -1)):
		return
	_last_seq[slot] = int(data[0])
	_latest[slot] = data

func _apply_input(slot: int) -> void:
	var d: Array = _latest.get(slot, [])
	if d.is_empty():
		return
	var f := fighters[slot]
	if not f.alive:
		return
	var btn := int(d[4])
	var prev: int = _prev_buttons.get(slot, 0)
	_prev_buttons[slot] = btn
	f.intent_move = d[1]
	f.look_yaw = d[2]
	f.look_pitch = clampf(d[3], -1.35, 1.35)
	f.intent_sprint = btn & NetMsg.BTN_SPRINT != 0
	f.intent_crouch = btn & NetMsg.BTN_CROUCH != 0
	f.intent_aim = btn & NetMsg.BTN_AIM != 0 and f.weapons.can_ads()
	if btn & NetMsg.BTN_JUMP != 0 and prev & NetMsg.BTN_JUMP == 0:
		f.intent_jump = true
	if btn & NetMsg.BTN_RELOAD != 0 and prev & NetMsg.BTN_RELOAD == 0:
		f.weapons.start_reload()
	if btn & NetMsg.BTN_SHIELD != 0 and prev & NetMsg.BTN_SHIELD == 0:
		f.use_shield_potion()
	if btn & NetMsg.BTN_HEAL != 0 and prev & NetMsg.BTN_HEAL == 0:
		f.use_heal_kit()
	var want_slot := (btn >> NetMsg.SLOT_SHIFT) - 1
	if want_slot >= 0 and (prev >> NetMsg.SLOT_SHIFT) - 1 != want_slot:
		f.weapons.switch_to(want_slot)
	if btn & NetMsg.BTN_FIRE != 0:
		f.weapons.try_fire()

# --- match loop ---------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if phase == 2:
		return
	if phase == 0:
		_drop_left -= delta
		var all_landed := true
		for f in fighters:
			if f.alive and f.move_state != DuelPlayer.MoveState.NORMAL:
				all_landed = false
				break
		# Staked matches always run the full drop window so players have time
		# to sign enter_royale; free matches start as soon as everyone lands.
		var ready := _drop_left <= 0.0 or (all_landed and onchain.is_empty())
		if ready:
			phase = 1
			_verify_and_lock_stakes()
			zone.set_physics_process(true)
			zone.start(config, loot_seed ^ 0x5EED)
			zone.fighters = fighters
			zone.phase_changed.connect(func(p: int, s: bool) -> void:
				_event(NetMsg.Evt.BR_PHASE, [p, s]))
			_event(NetMsg.Evt.BR_PHASE, [0, false])
	for slot in peer_ids.size():
		_apply_input(slot)
	# Disconnect grace: idle body, then eliminated in place
	for slot in _gone.keys():
		_gone[slot] = float(_gone[slot]) - delta
		if _gone[slot] <= 0.0:
			_gone.erase(slot)
			if fighters[slot].alive:
				fighters[slot].die(null)
	_tick += 1
	if _tick % SNAPSHOT_EVERY == 0:
		_broadcast_snapshot()

func _broadcast_snapshot() -> void:
	var z: Array = [zone.center.x, zone.center.z, zone.radius,
		zone.next_center.x, zone.next_center.z, zone.next_radius,
		zone.phase, zone.shrinking, zone.phase_time_left] if phase >= 1 \
		else [0.0, 0.0, 999.0, 0.0, 0.0, 999.0, 0, false, _drop_left]
	var players: Array = []
	for f in fighters:
		players.append(NetMsg.pack_player(f))
	var snap := [_tick, z, players]
	for id: int in peer_ids:
		if not _is_gone_peer(id):
			Net.rpc_id(id, "rpc_snapshot", snap)

func _is_gone_peer(peer_id: int) -> bool:
	return _gone.has(peer_ids.find(peer_id))

func _on_death(victim: DuelPlayer, killer: DuelPlayer) -> void:
	if phase == 2:
		return
	var v_slot := fighters.find(victim)
	var k_slot := fighters.find(killer)
	placements.push_front(v_slot)
	alive_count -= 1
	if k_slot != -1 and k_slot != v_slot:
		kills[k_slot] = int(kills.get(k_slot, 0)) + 1
	victim.set_physics_process(false)
	for i in victim.weapons.defs.size():
		if victim.weapons.owned[i]:
			_add_loot(BrLoot.KIND_WEAPON, i, victim.weapons.rarity[i],
				victim.global_position + Vector3(randf_range(-0.8, 0.8), 0,
				randf_range(-0.8, 0.8)), true)
	_event(NetMsg.Evt.ELIMINATED, [v_slot, k_slot, alive_count + 1, alive_count])
	if alive_count <= 1:
		_end_match()

func _end_match() -> void:
	phase = 2
	var winner_slot := -1
	for slot in fighters.size():
		if fighters[slot].alive:
			winner_slot = slot
			break
	if winner_slot != -1:
		placements.push_front(winner_slot)
	for f in fighters:
		f.set_physics_process(false)
	zone.set_physics_process(false)
	_event(NetMsg.Evt.BR_RESULT, [winner_slot, placements])
	print("[br-net] over: winner slot %d (%s)" % [winner_slot,
		fighters[winner_slot].display_name if winner_slot != -1 else "none"])
	_settle_onchain()
	Net.server_match_over(peer_ids)
	get_tree().create_timer(1.0).timeout.connect(queue_free)

func _on_peer_left(peer_id: int) -> void:
	var slot := peer_ids.find(peer_id)
	if slot == -1 or phase == 2:
		return
	if fighters[slot].alive:
		_gone[slot] = DISCONNECT_GRACE
		fighters[slot].intent_move = Vector2.ZERO
		_latest.erase(slot)

func _event(kind: int, args: Array) -> void:
	for id: int in peer_ids:
		if not _is_gone_peer(id):
			Net.rpc_id(id, "rpc_event", kind, args)

# --- on-chain stake flow (BR-4) ----------------------------------------------
# Pool created by net.gd before setup; this side verifies entries at the end
# of the drop, locks (or cancels) the pool, and settles with placements.

## Blocking helper around solana/scripts/royale_ops.ts (same pattern as the
## duel's settle_match). Acceptable hitch: runs at drop-end and match-end only.
static func run_royale_ops(args: Array) -> Dictionary:
	var solana_dir := ProjectSettings.globalize_path("res://solana")
	var cmd := "cd " + solana_dir \
		+ " && export PATH=\"$HOME/.local/share/solana/install/active_release/bin:$PATH\"" \
		+ " && export ANCHOR_PROVIDER_URL=\"${DUELVERSE_RPC_URL:-https://api.devnet.solana.com}\"" \
		+ " && export ANCHOR_WALLET=\"${ANCHOR_WALLET:-$HOME/.config/solana/id.json}\"" \
		+ " && npx ts-node scripts/royale_ops.ts " + " ".join(args.map(func(a: Variant) -> String: return str(a)))
	var output: Array = []
	var code := OS.execute("/bin/zsh", ["-lc", cmd], output, true)
	return {"code": code, "out": "\n".join(output)}

## Eliminate peers whose entry fee never confirmed; lock the pool, or cancel
## it (full refunds) when fewer than 2 paid humans remain.
func _verify_and_lock_stakes() -> void:
	if onchain.is_empty():
		return
	var res := run_royale_ops(["status", onchain.royale])
	if res.code != 0:
		push_warning("[solana] royale status failed; cancelling stakes")
		run_royale_ops(["cancel", onchain.royale])
		onchain = {}
		return
	var entered: Array = []
	for line: String in str(res.out).split("\n"):
		if line.begins_with("players: "):
			entered = line.trim_prefix("players: ").split(" ").slice(1)
	var unpaid: Array[int] = []
	var paid := 0
	for slot in peer_ids.size():
		var w := str(wallets[slot]) if slot < wallets.size() else ""
		if w != "" and entered.has(w):
			paid += 1
		else:
			unpaid.append(slot)
	if paid < 2:
		# Pool never formed: refund and let EVERYONE keep playing for free.
		print("[solana] <2 paid entries; refunding, match continues unstaked")
		run_royale_ops(["cancel", onchain.royale])
		onchain = {}
		return
	if run_royale_ops(["lock", onchain.royale]).code != 0:
		push_warning("[solana] lock failed; match continues unstaked (timeout refund applies)")
		onchain = {}
		return
	# Stakes are live: whoever didn't pay doesn't play.
	for slot in unpaid:
		if fighters[slot].alive:
			print("[solana] slot %d entry not confirmed — eliminated" % slot)
			fighters[slot].die(null)

## Best-human-first wallets paid per the pool's split.
func _settle_onchain() -> void:
	if onchain.is_empty():
		return
	# placements[0] is the winner (pushed last); front-to-back = best-first
	var best_first: Array = []
	for slot in placements:
		if slot < peer_ids.size() and slot < wallets.size() \
				and str(wallets[slot]) != "":
			best_first.append(str(wallets[slot]))
	var places := 2 if config.max_players <= 8 else 3
	best_first = best_first.slice(0, places)
	if best_first.is_empty():
		run_royale_ops(["cancel", onchain.royale])
		return
	var res := run_royale_ops(["settle", onchain.royale] + best_first)
	if res.code == 0:
		print("[solana] royale settled: " + str(res.out))
	else:
		push_warning("[solana] royale settle failed (%s); timeout refund applies"
			% str(res.out))
