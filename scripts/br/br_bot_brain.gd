class_name BrBotBrain
extends Node
## BR bot (spec §11): a strategy FSM over BotBrain-style combat micro.
## DROP (steer to a POI) -> LOOT (arm up) -> ROTATE (stay inside the zone,
## wander loot) -> COMBAT (nearest visible enemy) -> RECOVER (heal away).
## Pathing uses the map navmesh; combat micro mirrors BotBrain's aim model.

enum State { DROP, LOOT, ROTATE, COMBAT, RECOVER }

const COMBAT_RANGE := 45.0

var me: DuelPlayer
var zone: BrZone
var all_fighters: Array[DuelPlayer] = []
var difficulty := 0.55
var drop_target := Vector3.ZERO

var _state := State.DROP
var _path: PackedVector3Array = []
var _path_i := 0
var _repath_timer := 0.0
var _target: DuelPlayer
var _strafe_dir := 1.0
var _strafe_timer := 0.0
var _aim_error := 1.0
var _burst_left := 0
var _burst_pause := 0.0
var _react_timer := 0.0
var _had_los := false
var _last_pos := Vector3.ZERO
var _stuck_time := 0.0
var _loot_goal: LootPickup

func setup(player: DuelPlayer, p_zone: BrZone, fighters: Array[DuelPlayer],
		diff: float, p_drop_target: Vector3) -> void:
	me = player
	zone = p_zone
	all_fighters = fighters
	difficulty = diff
	drop_target = p_drop_target

func _physics_process(delta: float) -> void:
	if not me or not me.alive:
		return
	if me.move_state != DuelPlayer.MoveState.NORMAL:
		_do_drop()
		return
	if _state == State.DROP:
		_state = State.LOOT
	_update_target(delta)
	match _state:
		State.LOOT:
			_do_loot(delta)
		State.ROTATE:
			_do_rotate(delta)
		State.COMBAT:
			_do_combat(delta)
		State.RECOVER:
			_do_recover(delta)
	_update_stuck(delta)

# --- DROP -------------------------------------------------------------------

func _do_drop() -> void:
	# Steer the freefall/glide toward the chosen POI.
	var to := drop_target - me.global_position
	to.y = 0.0
	if to.length() < 4.0:
		me.intent_move = Vector2.ZERO
		return
	me.look_yaw = atan2(-to.x, -to.z)
	me.intent_move = Vector2(0, -1)

# --- Target selection -------------------------------------------------------

func _update_target(delta: float) -> void:
	var best: DuelPlayer = null
	var best_d := COMBAT_RANGE
	for f in all_fighters:
		if f == me or not is_instance_valid(f) or not f.alive:
			continue
		if f.move_state != DuelPlayer.MoveState.NORMAL:
			continue
		var d := me.global_position.distance_to(f.global_position)
		if d < best_d and _has_los(f):
			best_d = d
			best = f
	var saw_new := best and best != _target
	_target = best
	if saw_new:
		_react_timer = lerpf(0.55, 0.18, difficulty)
		_aim_error = 1.0
	_react_timer = maxf(0.0, _react_timer - delta)
	var low := me.health + me.shield < 45.0 \
		and (me.shield_potions > 0 or me.heal_kits > 0)
	if _state != State.RECOVER and low and _target == null:
		_state = State.RECOVER
	elif _target and me.weapons.has_weapon() and _react_timer <= 0.0 \
			and _state != State.RECOVER:
		_state = State.COMBAT
	elif _state == State.COMBAT and not _target:
		_state = State.ROTATE
		_path = []

func _has_los(f: DuelPlayer) -> bool:
	var space := me.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		me.eye_position(), f.chest_position(), 1 | 2, [me.get_rid()])
	var hit := space.intersect_ray(q)
	return hit and hit.collider == f

# --- LOOT -------------------------------------------------------------------

func _do_loot(delta: float) -> void:
	if me.weapons.has_weapon() and me.weapons.owned_count() >= 1:
		_state = State.ROTATE
		_path = []
		return
	if not is_instance_valid(_loot_goal):
		_loot_goal = _nearest_loot(true)
		_path = []
	if not _loot_goal:
		_state = State.ROTATE
		return
	_walk_path_to(_loot_goal.global_position, delta)

func _nearest_loot(weapons_only: bool) -> LootPickup:
	var best: LootPickup = null
	var best_d := 120.0
	for n in get_tree().get_nodes_in_group("br_loot"):
		var l := n as LootPickup
		if not is_instance_valid(l):
			continue
		if weapons_only and l.kind != BrLoot.KIND_WEAPON:
			continue
		var d := me.global_position.distance_to(l.global_position)
		if d < best_d:
			best_d = d
			best = l
	return best

# --- ROTATE -----------------------------------------------------------------

func _do_rotate(delta: float) -> void:
	var goal := me.global_position
	if zone and (zone.is_outside(me.global_position)
			or zone.is_outside_next(me.global_position)):
		goal = zone.next_center if zone.next_radius > 0.5 else zone.center
	else:
		# Inside and safe: wander toward nearby loot
		if not is_instance_valid(_loot_goal):
			_loot_goal = _nearest_loot(false)
		if _loot_goal:
			goal = _loot_goal.global_position
	_walk_path_to(goal, delta)

# --- COMBAT -----------------------------------------------------------------

func _do_combat(delta: float) -> void:
	if not _target:
		_state = State.ROTATE
		return
	var dist := me.global_position.distance_to(_target.global_position)
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_dir = -_strafe_dir if randf() < 0.7 else _strafe_dir
		_strafe_timer = randf_range(0.5, 1.3)
	var fwd := 0.0
	if dist > 18.0:
		fwd = -1.0
	elif dist < 7.0:
		fwd = 1.0
	# Never strafe out of the zone mid-fight
	if zone and zone.is_outside(me.global_position):
		_state = State.ROTATE
		_path = []
		return
	me.intent_move = Vector2(_strafe_dir, fwd)
	me.intent_sprint = false
	_aim_error = maxf(_aim_error - delta * lerpf(0.6, 2.2, difficulty),
		lerpf(0.10, 0.015, difficulty))
	var aim := _target.chest_position() + Vector3(0, randf_range(-0.1, 0.3), 0)
	aim += Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5),
		randf_range(-1, 1)) * _aim_error * 2.0
	_face_point(aim, delta, lerpf(5.0, 12.0, difficulty))
	_burst_pause -= delta
	if _burst_pause <= 0.0:
		if _burst_left > 0:
			if _facing(aim):
				me.weapons.try_fire()
				_burst_left -= 1
		else:
			_burst_left = randi_range(3, 7)
			_burst_pause = randf_range(0.25, lerpf(0.9, 0.4, difficulty))

func _facing(point: Vector3) -> bool:
	var to := (point - me.eye_position()).normalized()
	return me.aim_direction().dot(to) > 0.96

# --- RECOVER ----------------------------------------------------------------

func _do_recover(delta: float) -> void:
	if me.shield < 50.0 and me.shield_potions > 0:
		me.use_shield_potion()
	elif me.health < 60.0 and me.heal_kits > 0:
		me.use_heal_kit()
	# Keep moving inside the zone while consuming
	_do_rotate(delta)
	if me.health + me.shield > 80.0 \
			or (me.shield_potions == 0 and me.heal_kits == 0):
		_state = State.ROTATE

# --- Movement ---------------------------------------------------------------

func _walk_path_to(goal: Vector3, delta: float) -> void:
	_repath_timer -= delta
	if _path.is_empty() or _path_i >= _path.size() or _repath_timer <= 0.0:
		var nav_map := me.get_world_3d().navigation_map
		_path = NavigationServer3D.map_get_path(nav_map,
			me.global_position, goal, true)
		_path_i = 0
		_repath_timer = randf_range(1.5, 2.5)
	if _path.is_empty():
		me.intent_move = Vector2.ZERO
		return
	var next := _path[_path_i]
	if Vector2(next.x - me.global_position.x, next.z - me.global_position.z) \
			.length() < 1.2:
		_path_i += 1
		if _path_i >= _path.size():
			me.intent_move = Vector2.ZERO
			return
		next = _path[_path_i]
	var to := next - me.global_position
	to.y = 0.0
	if to.length() < 0.3:
		me.intent_move = Vector2.ZERO
		return
	me.look_yaw = lerp_angle(me.look_yaw, atan2(-to.x, -to.z), clampf(8.0 * delta, 0, 1))
	me.look_pitch = lerpf(me.look_pitch, 0.0, clampf(5.0 * delta, 0, 1))
	var local := me.global_transform.basis.inverse() * to.normalized()
	me.intent_move = Vector2(local.x, local.z).normalized()
	me.intent_sprint = true

func _face_point(point: Vector3, delta: float, speed: float) -> void:
	var to := point - me.eye_position()
	var target_yaw := atan2(-to.x, -to.z)
	var flat := Vector2(to.x, to.z).length()
	var target_pitch := atan2(to.y, flat)
	me.look_yaw = lerp_angle(me.look_yaw, target_yaw, clampf(speed * delta, 0, 1))
	me.look_pitch = lerpf(me.look_pitch, clampf(target_pitch, -1.3, 1.3),
		clampf(speed * delta, 0, 1))

func _update_stuck(delta: float) -> void:
	var moved := Vector2(me.global_position.x - _last_pos.x,
		me.global_position.z - _last_pos.z).length()
	if me.intent_move.length() > 0.3 and moved < 0.02:
		_stuck_time += delta
	else:
		_stuck_time = 0.0
	_last_pos = me.global_position
	if _stuck_time > 0.4:
		me.intent_jump = true
	if _stuck_time > 1.2:
		_path = []
		_repath_timer = 0.0
		_loot_goal = null
		_stuck_time = 0.0
