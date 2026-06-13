class_name NetMatchServer
extends Node3D
## Dedicated-server side of one duel: simulates both fighters from client
## inputs, owns all combat results, broadcasts snapshots + reliable events.

const RESPAWN_DELAY := 2.5
const FORFEIT_GRACE := 10.0
const SNAPSHOT_EVERY := 6  # physics frames; 120 Hz / 6 = 20 snapshots/s

var peer_ids: Array = []          # [peer_slot0, peer_slot1]
var player_names: Array = []
var map_id := 0
var onchain_match: Dictionary = {}
var map: MapBase
var fighters: Array[DuelPlayer] = []

var phase := MatchManager.Phase.COUNTDOWN
var countdown := 3.0
var time_left := 300.0
var kills := [0, 0]

var _latest := [[], []]           # newest input array per slot
var _last_seq := [-1, -1]
var _prev_buttons := [0, 0]
var _tick := 0
var _forfeit_left := -1.0
var _gone_slot := -1

func setup(p_peer_ids: Array, p_map_id: int, p_names: Array, p_onchain_match := {}) -> void:
	peer_ids = p_peer_ids
	map_id = p_map_id
	player_names = p_names
	onchain_match = p_onchain_match if p_onchain_match is Dictionary else {}

func _ready() -> void:
	time_left = GameState.match_time_limit
	map = MapBase.create(map_id)
	add_child(map)
	for slot in 2:
		var f := DuelPlayer.new()
		f.name = "Fighter%d" % slot
		f.display_name = player_names[slot]
		f.is_bot = true  # no camera, no device input
		f.control_mode = DuelPlayer.ControlMode.DRIVEN
		f.arena = map
		add_child(f)
		f.weapons.fx_enabled = false
		f.respawn(map.spawn_points[slot])
		f.set_physics_process(false)  # frozen until FIGHT
		fighters.append(f)
		f.died.connect(_on_death)
		f.weapons.fired.connect(func() -> void: _event(NetMsg.Evt.FIRED, [slot]))
		f.weapons.hit_confirmed.connect(
			func(dmg: float, _killed: bool, headshot: bool) -> void:
				_event(NetMsg.Evt.HIT, [slot, dmg, headshot]))
	for p in map.pickups:
		p.taken.connect(func(by: DuelPlayer, t: Pickup.Type) -> void:
			_event(NetMsg.Evt.PICKUP, [fighters.find(by), t]))
	Net.net_input.connect(_on_input)
	Net.peer_left.connect(_on_peer_left)
	_event(NetMsg.Evt.PHASE, [phase, countdown])
	print("[match] started: %s vs %s on map %d" % [player_names[0], player_names[1], map_id])

func _on_input(peer_id: int, data: Array) -> void:
	var slot := peer_ids.find(peer_id)
	if slot == -1 or data.size() < 5:
		return
	if int(data[0]) <= _last_seq[slot]:
		return  # stale/duplicate packet
	_last_seq[slot] = int(data[0])
	_latest[slot] = data

func _physics_process(delta: float) -> void:
	match phase:
		MatchManager.Phase.COUNTDOWN:
			countdown -= delta
			if countdown <= 0.0:
				phase = MatchManager.Phase.FIGHT
				for f in fighters:
					f.set_physics_process(true)
				_event(NetMsg.Evt.PHASE, [phase, 0.0])
		MatchManager.Phase.FIGHT:
			time_left -= delta
			for slot in 2:
				_apply_input(slot)
			if time_left <= 0.0:
				_end(_leader_or_draw())
		MatchManager.Phase.OVER:
			return
	if _gone_slot != -1 and phase != MatchManager.Phase.OVER:
		_forfeit_left -= delta
		if _forfeit_left <= 0.0:
			_end(1 - _gone_slot)
	_tick += 1
	if _tick % SNAPSHOT_EVERY == 0:
		_broadcast_snapshot()

func _apply_input(slot: int) -> void:
	var d: Array = _latest[slot]
	if d.is_empty():
		return
	var f := fighters[slot]
	var btn := int(d[4])
	var prev: int = _prev_buttons[slot]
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

func _broadcast_snapshot() -> void:
	var snap := [_tick, NetMsg.pack_player(fighters[0]),
		NetMsg.pack_player(fighters[1]), time_left]
	for id: int in peer_ids:
		if id != _gone_peer():
			Net.rpc_id(id, "rpc_snapshot", snap)

func _on_death(victim: DuelPlayer, killer: DuelPlayer) -> void:
	if phase != MatchManager.Phase.FIGHT:
		return
	var v_slot := fighters.find(victim)
	var k_slot := fighters.find(killer)  # -1 for void/fall deaths
	if k_slot != -1 and k_slot != v_slot:
		kills[k_slot] += 1
	elif k_slot == -1:
		kills[1 - v_slot] += 1  # falling into the void scores the opponent
	_event(NetMsg.Evt.DEATH, [v_slot, k_slot])
	_event(NetMsg.Evt.SCORE, [kills[0], kills[1]])
	for slot in 2:
		if kills[slot] >= GameState.kills_to_win:
			_end(slot)
			return
	get_tree().create_timer(RESPAWN_DELAY).timeout.connect(func() -> void:
		if phase == MatchManager.Phase.FIGHT and is_instance_valid(victim):
			victim.respawn(_pick_spawn(victim)))

func _pick_spawn(for_player: DuelPlayer) -> Transform3D:
	var enemy := fighters[1 - fighters.find(for_player)]
	var best := map.spawn_points[0]
	var best_d := -1.0
	for sp in map.spawn_points:
		var dist := sp.origin.distance_to(enemy.global_position)
		if dist > best_d:
			best_d = dist
			best = sp
	return best

func _leader_or_draw() -> int:
	if kills[0] == kills[1]:
		return -1
	return 0 if kills[0] > kills[1] else 1

func _on_peer_left(peer_id: int) -> void:
	var slot := peer_ids.find(peer_id)
	if slot == -1 or phase == MatchManager.Phase.OVER:
		return
	if _gone_slot != -1:
		_end(-1)  # both gone: nobody wins
		return
	_gone_slot = slot
	_forfeit_left = FORFEIT_GRACE
	_event(NetMsg.Evt.OPPONENT_LEFT, [FORFEIT_GRACE])

func _gone_peer() -> int:
	return peer_ids[_gone_slot] if _gone_slot != -1 else 0

func _end(winner_slot: int) -> void:
	phase = MatchManager.Phase.OVER
	for f in fighters:
		f.set_physics_process(false)
	_event(NetMsg.Evt.RESULT, [winner_slot, kills[0], kills[1]])
	print("[match] over: winner slot %d (%d : %d)" % [winner_slot, kills[0], kills[1]])
	_settle_onchain(winner_slot)
	Net.server_match_over(peer_ids)
	get_tree().create_timer(1.0).timeout.connect(queue_free)

func _settle_onchain(winner_slot: int) -> void:
	if winner_slot < 0 or onchain_match.is_empty():
		return
	var winner_key := str(onchain_match.get("host", "")) if winner_slot == 0 \
		else str(onchain_match.get("challenger", ""))
	var loser_key := str(onchain_match.get("challenger", "")) if winner_slot == 0 \
		else str(onchain_match.get("host", ""))
	var match_account := str(onchain_match.get("matchAccount", ""))
	if winner_key.is_empty() or loser_key.is_empty() or match_account.is_empty():
		push_warning("[solana] missing escrow metadata; settlement skipped")
		return
	var solana_dir := ProjectSettings.globalize_path("res://solana")
	var cmd := "cd " + solana_dir \
		+ " && export PATH=\"$HOME/.local/share/solana/install/active_release/bin:$PATH\"" \
		+ " && export ANCHOR_PROVIDER_URL=\"${DUELVERSE_RPC_URL:-https://api.devnet.solana.com}\"" \
		+ " && export ANCHOR_WALLET=\"${ANCHOR_WALLET:-$HOME/.config/solana/id.json}\"" \
		+ " && npx ts-node scripts/settle_match.ts " \
		+ match_account + " " + winner_key + " " + loser_key
	var output: Array = []
	var code := OS.execute("/bin/zsh", ["-lc", cmd], output, true)
	if code == 0:
		print("[solana] settlement submitted: " + "\n".join(output))
	else:
		push_warning("[solana] settlement failed (%d): %s" % [code, "\n".join(output)])

func _event(kind: int, args: Array) -> void:
	for id: int in peer_ids:
		if id != _gone_peer():
			Net.rpc_id(id, "rpc_event", kind, args)
