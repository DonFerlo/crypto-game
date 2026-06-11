class_name BotBrain
extends Node
## Drives a DuelPlayer through the same intent interface a human uses.
## FSM: HUNT (move to LOS) -> COMBAT (strafe + burst fire) -> RECOVER (heal).
## Aim has tracking error that tightens over time so duels feel fair.

enum State { HUNT, COMBAT, RECOVER }

var me: DuelPlayer
var target: DuelPlayer
var waypoints: Array[Vector3] = []
var difficulty := 0.55

var _state := State.HUNT
var _goal := Vector3.ZERO
var _goal_timer := 0.0
var _strafe_dir := 1.0
var _strafe_timer := 0.0
var _aim_error := 1.0  # radians of wobble, shrinks while tracking
var _burst_left := 0
var _burst_pause := 0.0
var _jump_timer := 0.0
var _react_timer := 0.0
var _had_los := false
var _last_pos := Vector3.ZERO
var _stuck_time := 0.0
var _avoid_sign := 1.0
var _weapon_timer := 0.0

func setup(player: DuelPlayer, enemy: DuelPlayer, points: Array[Vector3], diff: float) -> void:
	me = player
	target = enemy
	waypoints = points
	difficulty = diff

func _physics_process(delta: float) -> void:
	if not me or not me.alive or not target:
		return
	if not target.alive:
		me.intent_move = Vector2.ZERO
		return

	_update_stuck(delta)
	var los := _has_los()
	if los and not _had_los:
		_react_timer = lerpf(0.55, 0.18, difficulty)
	_had_los = los
	_react_timer = maxf(0.0, _react_timer - delta)

	_think(delta)
	_apply_edge_guard()

func _think(delta: float) -> void:
	var los := _had_los
	match _state:
		State.HUNT:
			if los and _react_timer <= 0.0:
				_state = State.COMBAT
			_do_hunt(delta)
		State.COMBAT:
			if not los:
				_aim_error = 1.0
				_state = State.HUNT
				_pick_goal_near(target.global_position)
			elif me.health + me.shield < 45.0 and (me.shield_potions > 0 or me.heal_kits > 0) \
					and randf() < 0.01:
				_state = State.RECOVER
				_pick_goal_away_from(target.global_position)
			else:
				_do_combat(delta)
		State.RECOVER:
			_do_recover(delta)
			if me.health + me.shield > 80.0 or (me.shield_potions == 0 and me.heal_kits == 0):
				_state = State.HUNT

func _apply_edge_guard() -> void:
	# Don't strafe/walk off ledges: probe the ground ahead of the intended move.
	if me.intent_move.length() < 0.1 or not me.is_on_floor():
		return
	var world_dir := me.global_transform.basis * Vector3(me.intent_move.x, 0, me.intent_move.y)
	world_dir.y = 0.0
	if world_dir.length() < 0.01:
		return
	world_dir = world_dir.normalized()
	var space := me.get_world_3d().direct_space_state
	var ahead := me.global_position + world_dir * 1.4 + Vector3.UP * 0.3
	var q := PhysicsRayQueryParameters3D.create(ahead, ahead + Vector3.DOWN * 4.0, 1)
	if space.intersect_ray(q):
		return
	# Cliff ahead: reverse the move and flip strafe preference
	me.intent_move = -me.intent_move
	me.intent_jump = false
	_strafe_dir = -_strafe_dir

func _has_los() -> bool:
	var space := me.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		me.eye_position(), target.chest_position(), 1 | 2, [me.get_rid()])
	var result := space.intersect_ray(query)
	return result and result.collider == target

func _do_hunt(delta: float) -> void:
	_goal_timer -= delta
	if _goal_timer <= 0.0 or me.global_position.distance_to(_goal) < 1.5:
		_pick_goal_near(target.global_position)
	_move_toward(_goal, true, delta)
	# Face direction of travel-ish toward target area
	_face_point(target.chest_position(), delta, 4.0)
	_maybe_jump(delta)

func _do_combat(delta: float) -> void:
	var dist := me.global_position.distance_to(target.global_position)
	# Strafe perpendicular to the enemy
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_dir = -_strafe_dir if randf() < 0.7 else _strafe_dir
		_strafe_timer = randf_range(0.5, 1.3)
	var fwd := 0.0
	var ideal := _ideal_range()
	if dist > ideal + 3.0:
		fwd = -1.0
	elif dist < ideal - 3.0:
		fwd = 1.0
	me.intent_move = Vector2(_strafe_dir, fwd)
	me.intent_sprint = false
	_maybe_jump(delta)

	# Aim: tracking error tightens, then fire in bursts
	_aim_error = maxf(_aim_error - delta * lerpf(0.6, 2.2, difficulty), lerpf(0.10, 0.015, difficulty))
	var aim_point := target.chest_position() + Vector3(0, randf_range(-0.1, 0.3), 0)
	aim_point += Vector3(
		randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * _aim_error * 2.0
	_face_point(aim_point, delta, lerpf(5.0, 12.0, difficulty))

	_weapon_timer -= delta
	if _weapon_timer <= 0.0:
		_weapon_timer = randf_range(2.5, 5.0)
		_pick_weapon(dist)
	_burst_pause -= delta
	if _burst_pause <= 0.0:
		if _burst_left > 0:
			if _facing_close_enough(aim_point):
				me.weapons.try_fire()
				_burst_left -= 1
		else:
			_burst_left = randi_range(3, 7)
			_burst_pause = randf_range(0.25, lerpf(0.9, 0.4, difficulty))

func _do_recover(delta: float) -> void:
	_move_toward(_goal, true, delta)
	_face_point(_goal + Vector3(0, 1.2, 0), delta, 5.0)
	if me.shield < 50.0 and me.shield_potions > 0:
		me.use_shield_potion()
	elif me.health < 60.0 and me.heal_kits > 0:
		me.use_heal_kit()

func _ideal_range() -> float:
	match me.weapons.current_def().id:
		"shotgun":
			return 5.0
		"smg":
			return 9.0
		"sniper":
			return 28.0
		_:
			return 15.0

func _pick_weapon(dist: float) -> void:
	var want := 0
	if dist < 8.0:
		want = 1 if randf() < 0.6 else 2
	elif dist < 18.0:
		want = 0
	elif dist > 26.0 and difficulty > 0.5:
		want = 3
	if want != me.weapons.current and me.weapons.mags[want] + me.weapons.reserves[want] > 0:
		me.weapons.switch_to(want)

func _facing_close_enough(point: Vector3) -> bool:
	var to := (point - me.eye_position()).normalized()
	return me.aim_direction().dot(to) > 0.96

func _face_point(point: Vector3, delta: float, speed: float) -> void:
	var to := point - me.eye_position()
	var target_yaw := atan2(-to.x, -to.z)
	var flat := Vector2(to.x, to.z).length()
	var target_pitch := atan2(to.y, flat)
	me.look_yaw = lerp_angle(me.look_yaw, target_yaw, clampf(speed * delta, 0, 1))
	me.look_pitch = lerpf(me.look_pitch, clampf(target_pitch, -1.3, 1.3), clampf(speed * delta, 0, 1))

func _update_stuck(delta: float) -> void:
	# Stuck against geometry: barely moving while trying to move somewhere.
	var horiz_moved := Vector2(me.global_position.x - _last_pos.x,
		me.global_position.z - _last_pos.z).length()
	if me.intent_move.length() > 0.3 and horiz_moved < 0.02:
		_stuck_time += delta
	else:
		_stuck_time = 0.0
	_last_pos = me.global_position
	if _stuck_time > 0.4:
		me.intent_jump = true  # try hopping over low cover
	if _stuck_time > 1.2:
		# Give up on this goal: random waypoint + flip avoidance side
		_avoid_sign = -_avoid_sign
		if not waypoints.is_empty():
			_goal = waypoints[randi() % waypoints.size()]
		_goal_timer = randf_range(2.0, 4.0)
		_stuck_time = 0.0

func _move_toward(point: Vector3, sprint: bool, _delta: float) -> void:
	var to := point - me.global_position
	to.y = 0.0
	if to.length() < 0.5:
		me.intent_move = Vector2.ZERO
		return
	var dir := to.normalized()
	dir = _steer_around_obstacles(dir)
	var local := me.global_transform.basis.inverse() * dir
	me.intent_move = Vector2(local.x, local.z).normalized()
	me.intent_sprint = sprint

func _steer_around_obstacles(dir: Vector3) -> Vector3:
	# Probe ahead at chest height; if blocked, deflect sideways.
	var space := me.get_world_3d().direct_space_state
	var from := me.chest_position()
	var probe := PhysicsRayQueryParameters3D.create(
		from, from + dir * 1.6, 1, [me.get_rid()])
	if not space.intersect_ray(probe):
		return dir
	for angle in [50.0, 90.0, 130.0]:
		for s in [_avoid_sign, -_avoid_sign]:
			var d := dir.rotated(Vector3.UP, deg_to_rad(angle * s))
			var q := PhysicsRayQueryParameters3D.create(
				from, from + d * 1.6, 1, [me.get_rid()])
			if not space.intersect_ray(q):
				return d
	return dir

func _maybe_jump(delta: float) -> void:
	_jump_timer -= delta
	if _jump_timer <= 0.0:
		_jump_timer = randf_range(1.5, 4.0)
		if randf() < lerpf(0.15, 0.45, difficulty):
			me.intent_jump = true

func _pick_goal_near(around: Vector3) -> void:
	_goal_timer = randf_range(2.0, 4.0)
	var best := around
	var best_score := -INF
	var candidates: Array[Vector3] = waypoints.duplicate()
	candidates.append(around)
	for wp: Vector3 in candidates:
		var score := -wp.distance_to(around) - wp.distance_to(me.global_position) * 0.5 \
				+ randf() * 8.0
		if score > best_score:
			best_score = score
			best = wp
	_goal = best

func _pick_goal_away_from(threat: Vector3) -> void:
	_goal_timer = randf_range(2.0, 4.0)
	var best := me.global_position
	var best_score := -INF
	for wp in waypoints:
		var score := wp.distance_to(threat) - wp.distance_to(me.global_position) * 0.4 \
				+ randf() * 5.0
		if score > best_score:
			best_score = score
			best = wp
	_goal = best
