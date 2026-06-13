class_name NetBrClient
extends Node3D
## Client side of an online Mini Royale. Own body: LOCAL, predicted, softly
## corrected. Everyone else: PUPPETs interpolated ~100 ms behind. Zone state
## rides in snapshots; loot is rebuilt from the shared seed + reliable events.
## Exposes BrMatchManager's surface so BrHud works unchanged.

const CORRECT_AT := 0.75
const SNAP_AT := 3.0
const INTERP_DELAY := 0.1

var map: BrMapKit
var zone: BrZone
var fighters: Array[DuelPlayer] = []
var human: DuelPlayer
var hud: BrHud
var kills := {}             # DuelPlayer -> int (own kills via ELIMINATED)
var alive_count := 0
var phase := 0              # 0 drop, 1 live, 2 over (mirrors server)
var my_slot := 0
var total := 8

var _seq := 0
var _snaps := {}            # slot -> Array of {t, pos, yaw, pitch}
var _loot := {}             # loot_id -> LootPickup (visual mirror only)
var _spectate_i := 0
var _my_placement := -1

# Test harness: --netbot-br pilots this client with simple inputs.
var bot_pilot := false

func _ready() -> void:
	bot_pilot = OS.get_cmdline_user_args().has("--netbot-br")
	var pb: Dictionary = Net.pending_br
	my_slot = pb.slot
	total = pb.total
	var config := BrConfig.by_variant("full" if total > 8 else "mini")
	map = config.make_map()
	add_child(map)
	zone = BrZone.new()
	zone.visual = true
	zone.config = config
	zone.radius = 999.0
	add_child(zone)
	zone.set_physics_process(false)  # pure mirror of snapshot state
	zone.call_deferred("_build_wall")
	_spawn_loot(pb.seed)
	_spawn_fighters(pb.names)
	hud = BrHud.new()
	hud.setup(self)
	add_child(hud)
	# Staked match: the server opened an on-chain pool. Sign enter_royale now,
	# during the drop — the server verifies entries at landing (~25s window).
	# No wallet (desktop/bot) just skips it; the server refunds if <2 pay.
	var onchain: Dictionary = pb.get("onchain", {})
	if not onchain.is_empty():
		hud.show_stake_banner(float(onchain.get("entry_fee", 0.0)))
		if not bot_pilot and Wallet.available() and Wallet.is_connected_wallet():
			Wallet.tx_done.connect(_on_stake_tx)
			Wallet.enter_royale(str(onchain.get("royale", "")))
	Net.net_snapshot.connect(_on_snapshot)
	Net.net_event.connect(_on_event)
	Net.disconnected.connect(_on_server_gone)
	if not OS.has_feature("web") and not bot_pilot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_stake_tx(ok: bool, what: String, detail: String) -> void:
	if what != "enter_royale":
		return
	Wallet.tx_done.disconnect(_on_stake_tx)
	if hud:
		hud.show_stake_result(ok, detail)

func _exit_tree() -> void:
	Net.net_snapshot.disconnect(_on_snapshot)
	Net.net_event.disconnect(_on_event)
	Net.disconnected.disconnect(_on_server_gone)

func _spawn_loot(loot_seed: int) -> void:
	var table := BrLoot.roll_table(map.loot_spawn_points, loot_seed)
	for i in map.loot_spawn_points.size():
		var l := LootPickup.new()
		l.kind = table[i].kind
		l.weapon = table[i].weapon
		l.rarity = table[i].rarity
		l.interactive = false  # visual only: the server decides every pickup
		_loot[i] = l
		add_child(l)
		l.position = map.loot_spawn_points[i]

func _spawn_fighters(names: Array) -> void:
	for slot in total:
		var f := DuelPlayer.new()
		var is_me := slot == my_slot
		f.name = "Fighter%d" % slot
		f.is_bot = not is_me
		f.control_mode = DuelPlayer.ControlMode.LOCAL if is_me \
			else DuelPlayer.ControlMode.PUPPET
		f.display_name = names[slot] if slot < names.size() \
			else BrMatchManager.BOT_NAMES[(slot - names.size()) \
			% BrMatchManager.BOT_NAMES.size()]
		f.arena = map
		f.fall_damage_enabled = true
		f.shield = 0.0
		f.shield_potions = 0
		f.heal_kits = 0
		add_child(f)
		f.set_character_model(
			CharacterFactory.selected() if is_me else CharacterFactory.opponent())
		f.weapons.enter_br_mode()
		f.weapons.damage_enabled = false  # cosmetic; server is truth
		kills[f] = 0
		var ang := TAU * slot / total
		var ring := (400.0 if total > 8 else 200.0) * 0.15
		f.start_drop(Vector3(cos(ang) * ring, 150.0, sin(ang) * ring))
		if is_me:
			human = f
		else:
			f.set_physics_process(true)  # PUPPET path only animates
		fighters.append(f)
	alive_count = fighters.size()
	if bot_pilot:
		human.control_mode = DuelPlayer.ControlMode.DRIVEN

func _physics_process(_delta: float) -> void:
	if phase == 2 or not human.alive:
		return
	_seq += 1
	var mv := Vector2.ZERO
	var buttons := 0
	if bot_pilot:
		# Pilot: drift forward and hold fire; the zone decides the rest.
		human.look_yaw += 0.002
		mv = Vector2(0, -1)
		buttons = NetMsg.BTN_FIRE
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mv = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		buttons = NetMsg.buttons_from_input(human.weapons)
	Net.rpc_id(1, "rpc_input",
		NetMsg.pack_input(_seq, mv, human.look_yaw, human.look_pitch, buttons))

func _process(_delta: float) -> void:
	for slot in fighters.size():
		if slot != my_slot:
			_interpolate_puppet(slot)

# --- snapshots ----------------------------------------------------------------

func _on_snapshot(data: Array) -> void:
	if data.size() < 3 or not (data[1] is Array) or (data[1] as Array).size() < 9:
		return  # not a BR snapshot (duel format) — ignore
	var z: Array = data[1]
	zone.center = Vector3(z[0], 0, z[1])
	zone.radius = z[2]
	zone.next_center = Vector3(z[3], 0, z[4])
	zone.next_radius = z[5]
	zone.phase = z[6]
	zone.shrinking = z[7]
	zone.phase_time_left = z[8]
	# (banner comes via the reliable BR_PHASE event, not snapshot deltas)
	if zone.visual and zone._wall:
		zone._wall.position = Vector3(zone.center.x, 45.0, zone.center.z)
		zone._wall.scale = Vector3(maxf(zone.radius, 0.01), 1, maxf(zone.radius, 0.01))
	if phase == 0 and zone.radius < 900.0:
		phase = 1
	var players: Array = data[2]
	for slot in mini(players.size(), fighters.size()):
		if slot == my_slot:
			_apply_own(players[slot])
		else:
			_apply_puppet(slot, players[slot])

func _apply_own(d: Array) -> void:
	var server_pos: Vector3 = d[0]
	var server_alive: bool = int(d[4]) & NetMsg.F_DEAD == 0
	if not server_alive and human.alive:
		human.die(null)
	if human.alive:
		# While the server still has us airborne, trust it fully (drop phase)
		var err := human.global_position.distance_to(server_pos)
		if err > SNAP_AT:
			human.global_position = server_pos
			human.velocity = d[1]
		elif err > CORRECT_AT:
			human.global_position = human.global_position.lerp(server_pos, 0.15)
	human.health = d[5]
	human.shield = d[6]
	if human.weapons.current != d[7]:
		human.weapons.owned[d[7]] = true  # server says we hold it
		human.weapons.switch_to(d[7], true)
	human.weapons.owned[d[7]] = true
	human.weapons.mags[d[7]] = d[8]
	human.weapons.reserves[d[7]] = d[9]
	human.shield_potions = d[10]
	human.heal_kits = d[11]
	human.vitals_changed.emit()
	human.items_changed.emit()
	human.weapons.ammo_changed.emit()

func _apply_puppet(slot: int, d: Array) -> void:
	var f := fighters[slot]
	if not _snaps.has(slot):
		_snaps[slot] = []
	var arr: Array = _snaps[slot]
	arr.append({"t": Time.get_ticks_msec() / 1000.0,
		"pos": d[0], "yaw": d[2], "pitch": d[3]})
	if arr.size() > 20:
		arr.pop_front()
	var server_alive: bool = int(d[4]) & NetMsg.F_DEAD == 0
	if not server_alive and f.alive:
		f.die(null)
	var flags: int = d[4]
	f.intent_crouch = flags & NetMsg.F_CROUCH != 0
	f.intent_aim = flags & NetMsg.F_AIM != 0
	f.health = d[5]
	f.shield = d[6]
	if f.alive and f.move_state != DuelPlayer.MoveState.NORMAL \
			and f.global_position.distance_to(d[0]) < 2.0 \
			and f.is_on_floor():
		f.move_state = DuelPlayer.MoveState.NORMAL

func _interpolate_puppet(slot: int) -> void:
	var f := fighters[slot]
	if not _snaps.has(slot) or not f.alive:
		return
	var arr: Array = _snaps[slot]
	if arr.is_empty():
		return
	var render_t := Time.get_ticks_msec() / 1000.0 - INTERP_DELAY
	var prev: Dictionary = arr[0]
	var next: Dictionary = arr[-1]
	for i in range(arr.size() - 1):
		if arr[i].t <= render_t and arr[i + 1].t >= render_t:
			prev = arr[i]
			next = arr[i + 1]
			break
	var span: float = maxf(0.001, next.t - prev.t)
	var fr: float = clampf((render_t - prev.t) / span, 0.0, 1.0)
	f.global_position = prev.pos.lerp(next.pos, fr)
	f.look_yaw = lerp_angle(prev.yaw, next.yaw, fr)
	f.look_pitch = lerpf(prev.pitch, next.pitch, fr)

# --- events --------------------------------------------------------------------

func _on_event(kind: int, args: Array) -> void:
	match kind:
		NetMsg.Evt.FIRED:
			var slot: int = args[0]
			if slot != my_slot and slot < fighters.size() and fighters[slot].alive:
				fighters[slot].weapons.owned[fighters[slot].weapons.current] = true
				fighters[slot].weapons.mags[fighters[slot].weapons.current] = 99
				fighters[slot].weapons.try_fire()  # cosmetic tracer/sound
		NetMsg.Evt.HIT:
			if args[0] == my_slot:
				human.weapons.hit_confirmed.emit(args[1], false, args[2])
		NetMsg.Evt.BR_PHASE:
			if hud:
				hud.on_zone_phase(args[0], args[1])
		NetMsg.Evt.ELIMINATED:
			_on_eliminated(args[0], args[1], args[2], args[3])
		NetMsg.Evt.LOOT_TAKEN:
			var l: Variant = _loot.get(args[0])
			if is_instance_valid(l):
				(l as LootPickup).queue_free()
			_loot.erase(args[0])
		NetMsg.Evt.LOOT_DROP:
			var l := LootPickup.make_weapon(args[1], args[2])
			l.interactive = false
			_loot[args[0]] = l
			add_child(l)
			l.position = args[3]
		NetMsg.Evt.BR_RESULT:
			_on_result(args[0])

func _on_eliminated(v_slot: int, k_slot: int, placement: int, alive: int) -> void:
	alive_count = alive
	var victim := fighters[v_slot] if v_slot < fighters.size() else null
	var killer := fighters[k_slot] if k_slot >= 0 and k_slot < fighters.size() else null
	if killer:
		kills[killer] = int(kills.get(killer, 0)) + 1
	if hud and victim:
		hud.on_elimination(victim, killer, alive)
	if v_slot == my_slot:
		_my_placement = placement
		if hud and not bot_pilot:
			hud.show_death_screen(placement, int(kills.get(human, 0)))

func _on_result(winner_slot: int) -> void:
	phase = 2
	print("[br-client] result: winner slot %d (me=%d, placement=%d)"
		% [winner_slot, my_slot, 1 if winner_slot == my_slot else _my_placement])
	if bot_pilot:
		get_tree().quit(0)
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if winner_slot == my_slot and hud:
		hud.show_victory(int(kills.get(human, 0)))

func _on_server_gone() -> void:
	if bot_pilot:
		get_tree().quit(1)
		return
	return_to_menu()

# --- BrHud surface ---------------------------------------------------------------

func spectate_next() -> void:
	var alive: Array[DuelPlayer] = []
	for f in fighters:
		if f.alive and f != human:
			alive.append(f)
	if alive.is_empty() or not human or not human.camera:
		return
	_spectate_i = (_spectate_i + 1) % alive.size()
	var target := alive[_spectate_i]
	human.cam_pivot.reparent(target)
	human.cam_pivot.position = Vector3(0, 2.2, 0)
	if hud:
		hud.set_spectate_name(target.display_name)

func return_to_menu() -> void:
	Net.leave()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
