class_name DuelPlayer
extends CharacterBody3D
## Shared fighter body for human + bot. Input is fed through "intents" so a
## networked peer can replace the bot brain later without touching movement.

signal died(victim: DuelPlayer, killer: DuelPlayer)
signal damaged(amount: float, from: DuelPlayer)
signal vitals_changed
signal items_changed

const WALK_SPEED := 5.6
const SPRINT_SPEED := 8.2
const CROUCH_SPEED := 3.2
const ADS_SPEED_MULT := 0.62
const GROUND_ACCEL := 55.0
const GROUND_FRICTION := 42.0
const AIR_ACCEL := 20.0
const JUMP_VELOCITY := 7.2
const GRAVITY := 19.5
const COYOTE_TIME := 0.1
const SLIDE_IMPULSE := 10.5
const SLIDE_FRICTION := 7.0
const HEAD_HEIGHT := 1.32
const EYE_STAND := 1.6
const EYE_CROUCH := 1.05

# Fall damage (BR maps only — flag stays false in duels). Impact speed maps
# linearly to damage between the two thresholds; 15 m/s ≈ a 6 m drop.
const FALL_MIN_SPEED := 15.0
const FALL_MAX_SPEED := 30.0
const FALL_MAX_DAMAGE := 70.0

# Skydive/glide drop-in (BR). Glide auto-deploys near the ground; its fall
# speed sits under FALL_MIN_SPEED so glide landings never damage.
const DROP_AIR_SPEED := 12.0
const DROP_AIR_ACCEL := 30.0
const DROP_MAX_FALL := 38.0
const GLIDE_FALL_SPEED := 5.0
const GLIDE_AIR_SPEED := 10.0
const GLIDE_DEPLOY_HEIGHT := 30.0

## Who drives this body: LOCAL gathers device input (offline player and the
## client's own predicted body), DRIVEN gets intents written externally each
## tick (bot brain or server applying a remote client's input), PUPPET is a
## client-side render proxy (no physics; transform comes from snapshots).
enum ControlMode { LOCAL, DRIVEN, PUPPET }

## BR movement phases: NORMAL is all duel gameplay; DROPPING/GLIDING is the
## battle-royale skydive-in (weapons locked until landed).
enum MoveState { NORMAL, DROPPING, GLIDING }

var display_name := "PLAYER"
var is_bot := false
var control_mode := ControlMode.LOCAL
var team_color := Color(0.3, 0.6, 1.0)

var max_health := 100.0
var max_shield := 100.0
var health := 100.0
var shield := 100.0
var shield_potions := 2
var heal_kits := 1
var alive := true
var damage_mult := 1.0
var overdrive_left := 0.0

# Intents (human input or bot brain writes these each frame)
var intent_move := Vector2.ZERO  # local-space: x = strafe, y = forward
var intent_jump := false
var intent_sprint := false
var intent_crouch := false
var intent_aim := false

var look_yaw := 0.0
var look_pitch := 0.0

var fall_damage_enabled := false
var move_state := MoveState.NORMAL
var _was_airborne := false
var _peak_fall_speed := 0.0

var _coyote := 0.0
var _sliding := false
var _slide_dir := Vector3.ZERO
var _consume_timer := 0.0
var _consuming := ""  # "", "shield", "heal"
var arena: MapBase = null

var weapons: WeaponManager
var model: Node3D
var cam_pivot: Node3D
var camera: Camera3D
var gun_mount: Node3D
var viewmodel: FPViewmodel
var _base_fov := 75.0
var _collider: CollisionShape3D
var _capsule: CapsuleShape3D

func _ready() -> void:
	_build_body()
	weapons = WeaponManager.new()
	weapons.owner_player = self
	add_child(weapons)
	if not is_bot:
		_build_camera()
		viewmodel.setup(self)
	floor_snap_length = 0.4

func _build_body() -> void:
	_collider = CollisionShape3D.new()
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.42
	_capsule.height = 1.55
	_collider.shape = _capsule
	_collider.position = Vector3(0, 0.78, 0)
	add_child(_collider)
	collision_layer = 2
	collision_mask = 1 | 2

func _build_camera() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.name = "CamPivot"
	cam_pivot.position = Vector3(0, EYE_STAND, 0)
	add_child(cam_pivot)
	camera = Camera3D.new()
	camera.fov = _base_fov
	camera.near = 0.05
	camera.cull_mask &= ~(1 << 1)  # don't render layer 2: the player's own body
	cam_pivot.add_child(camera)
	camera.current = true
	viewmodel = FPViewmodel.new()
	viewmodel.name = "Viewmodel"
	camera.add_child(viewmodel)

## True while the sniper scope overlay is up (driven by camera feel).
var scoped := false

var _land_dip := 0.0
var _head_bob_phase := 0.0

## Returns true only for the local human player — the one body that should be
## invisible to its own FP camera (layer 2) while remaining visible to opponents.
func _hide_from_own_camera() -> bool:
	return control_mode == ControlMode.LOCAL and not is_bot

## Recursively moves all VisualInstance3D nodes in the subtree to the given
## render layer bitmask. Used to push/pull the local body between layer 1 and 2.
## Also moves Label3D nodes (e.g. the chest "SOL" text) — intentional for the
## local body so the own-camera cull mask hides them too.
func _set_layer_recursive(n: Node, layer_mask: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = layer_mask
	for c in n.get_children():
		_set_layer_recursive(c, layer_mask)

func set_character_model(m: Node3D) -> void:
	if model:
		model.queue_free()
	model = m
	add_child(model)
	if _hide_from_own_camera():
		_set_layer_recursive(model, 2)
	_head = model.get_node_or_null("Head")
	_leg_l = model.get_node_or_null("LegL")
	_leg_r = model.get_node_or_null("LegR")
	gun_mount = Node3D.new()
	gun_mount.name = "GunMount"
	gun_mount.position = Vector3(0.12, 0.86, -0.48)
	model.add_child(gun_mount)
	_refresh_gun()
	weapons.weapon_changed.connect(func(_i: int) -> void: _refresh_gun())
	weapons.fired.connect(_gun_kick)
	if not _move_audio:
		_move_audio = AudioStreamPlayer3D.new()
		_move_audio.max_distance = 18.0
		_move_audio.unit_size = 4.0
		_move_audio.bus = &"SFX"
		add_child(_move_audio)

func _refresh_gun() -> void:
	for c in gun_mount.get_children():
		c.queue_free()
	if not weapons.has_weapon():
		return  # unarmed in BR until first loot
	var g := CharacterFactory.gun(weapons.current_def())
	gun_mount.add_child(g)
	if _hide_from_own_camera():
		_set_layer_recursive(g, 2)

func _gun_kick() -> void:
	# Third-person body kick is puppet/remote-only. The local FP player has a
	# camera (so `camera` is truthy here) and its body is hidden on layer 2 —
	# its visible recoil comes from the viewmodel, so skip this. Bots and
	# PUPPET opponents have no camera and DO animate, since other clients see
	# them. Do not invert this guard: `not camera` would freeze remote kicks.
	if not gun_mount or camera:
		return
	gun_mount.position.z = -0.40
	gun_mount.rotation.x = 0.10  # muzzle flips up, settles back down
	var tw := gun_mount.create_tween()
	tw.set_parallel(true)
	tw.tween_property(gun_mount, "position:z", -0.48, 0.09)
	tw.tween_property(gun_mount, "rotation:x", 0.0, 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func eye_position() -> Vector3:
	return global_position + Vector3(0, 1.42, 0)

func head_position() -> Vector3:
	return global_position + Vector3(0, HEAD_HEIGHT, 0)

func chest_position() -> Vector3:
	return global_position + Vector3(0, 0.95, 0)

func _unhandled_input(event: InputEvent) -> void:
	if is_bot or not alive or control_mode != ControlMode.LOCAL:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := Settings.sensitivity * (Settings.ads_mult if intent_aim else 1.0)
		look_yaw -= event.relative.x * sens
		look_pitch = clampf(look_pitch - event.relative.y * sens, -1.35, 1.35)
		if viewmodel:
			viewmodel.add_sway(event.relative)

func _gather_human_intents() -> void:
	intent_move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	intent_sprint = Input.is_action_pressed("sprint")
	intent_crouch = Input.is_action_pressed("crouch")
	intent_aim = Input.is_action_pressed("aim") and weapons.can_ads()
	if Input.is_action_just_pressed("jump"):
		intent_jump = true
	if Input.is_action_just_pressed("reload"):
		weapons.start_reload()
	for i in 4:
		if Input.is_action_just_pressed("slot_%d" % (i + 1)):
			weapons.switch_to(i)
	if Input.is_action_pressed("fire"):
		weapons.try_fire()
	if Input.is_action_just_pressed("use_shield"):
		use_shield_potion()
	if Input.is_action_just_pressed("use_heal"):
		use_heal_kit()

func _physics_process(delta: float) -> void:
	if not alive:
		return
	if control_mode == ControlMode.PUPPET:
		rotation.y = look_yaw
		_set_crouch(intent_crouch or _sliding)
		_animate(delta)
		return
	if not is_bot and control_mode == ControlMode.LOCAL \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_gather_human_intents()

	rotation.y = look_yaw
	if cam_pivot:
		cam_pivot.rotation.x = look_pitch

	if overdrive_left > 0.0:
		overdrive_left -= delta
		if overdrive_left <= 0.0:
			damage_mult = 1.0
			_set_overdrive_aura(false)
	_update_consume(delta)
	_apply_movement(delta)
	_animate(delta)
	if camera:
		_update_heartbeat()
	if not is_bot:
		_update_camera_feel(delta)
	intent_jump = false

	var kill_y := arena.kill_y if arena else -25.0
	if global_position.y < kill_y:
		die(null)

func _apply_movement(delta: float) -> void:
	if move_state != MoveState.NORMAL:
		_apply_drop_movement(delta)
		return
	var on_floor := is_on_floor()
	_coyote = COYOTE_TIME if on_floor else maxf(0.0, _coyote - delta)
	if not on_floor:
		_peak_fall_speed = maxf(_peak_fall_speed, -velocity.y)

	if not on_floor:
		velocity.y -= GRAVITY * delta

	# Slide: sprint + crouch while grounded and moving
	if intent_crouch and intent_sprint and on_floor and not _sliding \
			and intent_move.length() > 0.3 and _horizontal_speed() > WALK_SPEED * 0.9:
		_sliding = true
		_slide_dir = _wish_dir()
		var v := _slide_dir * SLIDE_IMPULSE
		velocity.x = v.x
		velocity.z = v.z
	if _sliding:
		if not intent_crouch or _horizontal_speed() < 2.0 or not on_floor:
			_sliding = false
		else:
			velocity.x = move_toward(velocity.x, 0.0, SLIDE_FRICTION * delta)
			velocity.z = move_toward(velocity.z, 0.0, SLIDE_FRICTION * delta)

	_set_crouch(intent_crouch or _sliding)

	if not _sliding:
		var speed := WALK_SPEED
		if intent_crouch:
			speed = CROUCH_SPEED
		elif intent_sprint and intent_move.y < -0.1 and not intent_aim:
			speed = SPRINT_SPEED
		if intent_aim:
			speed *= ADS_SPEED_MULT
		if _consuming != "":
			speed *= 0.5

		var wish := _wish_dir()
		var target := wish * speed
		var accel := GROUND_ACCEL if on_floor else AIR_ACCEL
		if wish == Vector3.ZERO and on_floor:
			accel = GROUND_FRICTION
		velocity.x = move_toward(velocity.x, target.x, accel * delta)
		velocity.z = move_toward(velocity.z, target.z, accel * delta)

	if intent_jump and _coyote > 0.0:
		velocity.y = JUMP_VELOCITY
		_coyote = 0.0
		_sliding = false
		_play_move_sound("jump", 0.6)

	var _pre_slide_fall := velocity.y
	move_and_slide()

	if is_on_floor():
		if _was_airborne:
			_on_landed()
			# Camera landing dip — scale by pre-landing fall speed
			_land_dip = clampf(-_pre_slide_fall * 0.012, 0.0, 0.22)
			_land_squash = clampf(-_pre_slide_fall * 0.02, 0.0, 0.25)
			if -_pre_slide_fall > 2.0:
				_play_move_sound("land", clampf(-_pre_slide_fall * 0.06, 0.4, 1.0))
		_was_airborne = false
		_peak_fall_speed = 0.0
	else:
		_was_airborne = true

func _apply_drop_movement(delta: float) -> void:
	var gliding := move_state == MoveState.GLIDING
	if not gliding and (intent_jump or _height_above_ground() <= GLIDE_DEPLOY_HEIGHT):
		move_state = MoveState.GLIDING
		gliding = true
		velocity.y = maxf(velocity.y, -GLIDE_FALL_SPEED)  # chute jerk: instant brake
	intent_jump = false
	var max_fall := GLIDE_FALL_SPEED if gliding else DROP_MAX_FALL
	var air_speed := GLIDE_AIR_SPEED if gliding else DROP_AIR_SPEED
	velocity.y = move_toward(velocity.y, -max_fall, GRAVITY * delta)
	var target := _wish_dir() * air_speed
	velocity.x = move_toward(velocity.x, target.x, DROP_AIR_ACCEL * delta)
	velocity.z = move_toward(velocity.z, target.z, DROP_AIR_ACCEL * delta)
	move_and_slide()
	if is_on_floor():
		move_state = MoveState.NORMAL
		_was_airborne = false
		_peak_fall_speed = 0.0

func _height_above_ground() -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position,
		global_position + Vector3.DOWN * 300.0, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 999.0
	return global_position.y - (hit["position"] as Vector3).y

## BR drop-in: place the body high above the map in freefall.
func start_drop(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	move_state = MoveState.DROPPING
	_was_airborne = true
	_peak_fall_speed = 0.0

func _on_landed() -> void:
	if not fall_damage_enabled or _peak_fall_speed < FALL_MIN_SPEED:
		return
	var t := clampf((_peak_fall_speed - FALL_MIN_SPEED)
		/ (FALL_MAX_SPEED - FALL_MIN_SPEED), 0.0, 1.0)
	var dmg := t * FALL_MAX_DAMAGE
	if intent_crouch:
		dmg *= 0.5  # braced/slide landing
	if dmg > 0.0:
		take_damage(dmg, null)

func _wish_dir() -> Vector3:
	var f := -global_transform.basis.z
	var r := global_transform.basis.x
	f.y = 0.0
	r.y = 0.0
	if intent_move == Vector2.ZERO:
		return Vector3.ZERO
	return (r.normalized() * intent_move.x + f.normalized() * -intent_move.y).normalized()

func _horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()

func _set_crouch(crouched: bool) -> void:
	# Collider only. The visible crouch squash is folded into _animate's
	# scale.y channel so there's a single writer (avoids the two fighting).
	var target_h := 1.0 if crouched else 1.55
	_capsule.height = lerpf(_capsule.height, target_h, 0.25)
	_collider.position.y = _capsule.height * 0.5

var _walk_phase := 0.0
var _leg_l: Node3D
var _leg_r: Node3D
var _head: Node3D
var _move_audio: AudioStreamPlayer3D
var _step_phase := 0.0      # advances with the walk cycle; fires steps at PI
var _step_toggle := false   # alternates step_a / step_b per stride
var _land_squash := 0.0     # body y-squash from a landing, decays to 0
var _flinch := 0.0          # hit-flinch squash pulse, decays to 0
var _breathe := 0.0         # idle breathing phase

# Plays a movement one-shot through the pooled spatial player. Local FP player
# stays silent (its own footsteps would be camera-attached noise); bots and
# puppet opponents are audible so you can hear them coming.
func _play_move_sound(name: String, vol_scale := 1.0, fallback := "") -> void:
	if camera or not _move_audio:
		return  # local FP player stays silent; SFX bus volume gates the rest
	var path := "res://audio/%s.wav" % name
	if not ResourceLoader.exists(path):
		if fallback.is_empty() or not ResourceLoader.exists("res://audio/%s.wav" % fallback):
			return
		path = "res://audio/%s.wav" % fallback
	_move_audio.stream = load(path)
	_move_audio.volume_db = linear_to_db(vol_scale)
	_move_audio.play()

func _animate(delta: float) -> void:
	if not model:
		return
	if not _leg_l:
		_leg_l = model.get_node_or_null("LegL")
		_leg_r = model.get_node_or_null("LegR")
		_head = model.get_node_or_null("Head")
	var sp := _horizontal_speed()
	var move_frac := clampf(sp / SPRINT_SPEED, 0.0, 1.0)
	var grounded := is_on_floor()
	var gliding := move_state == MoveState.GLIDING
	_walk_phase += sp * delta * 2.6
	# Leg swing from the hips. Grounded: alternating stride. Gliding: both legs
	# trail back. Other air: tucked.
	var swing := sin(_walk_phase) * 0.85 * move_frac
	var leg_l_target := swing
	var leg_r_target := -swing
	if gliding:
		leg_l_target = -0.7
		leg_r_target = -0.7
	elif not grounded:
		leg_l_target = 0.45
		leg_r_target = 0.45
	if _leg_l and _leg_r:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, leg_l_target, 18.0 * delta)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, leg_r_target, 18.0 * delta)
	# Head tracks look_pitch so opponents' vertical aim reads (pitch is synced
	# to puppets). Damped so it isn't rigidly glued to the camera.
	if _head:
		_head.rotation.x = lerpf(_head.rotation.x, look_pitch * 0.55, 12.0 * delta)
	# Footsteps on the down-beats of the stride, only while grounded & moving
	if grounded and move_frac > 0.15:
		_step_phase += sp * delta * 2.6
		if _step_phase >= PI:
			_step_phase -= PI
			_step_toggle = not _step_toggle
			var ab := "a" if _step_toggle else "b"
			var surf: String = arena.footstep_surface if arena else ""
			var name := "step_%s_%s" % [surf, ab] if not surf.is_empty() else "step_" + ab
			_play_move_sound(name, 0.4 + 0.4 * move_frac, "step_" + ab)
	else:
		_step_phase = PI - 0.05  # primed so the next step fires promptly
	# Idle breathing when near-still and grounded (also livens lobby poses)
	_breathe += delta * 2.2
	var idle := clampf(1.0 - move_frac * 4.0, 0.0, 1.0) if grounded else 0.0
	# Squash channels: walk bob (up), landing + flinch (down), breathing
	_land_squash = move_toward(_land_squash, 0.0, 1.6 * delta)
	_flinch = move_toward(_flinch, 0.0, 3.0 * delta)
	var bob := absf(sin(_walk_phase)) * move_frac
	model.position.y = bob * 0.06 - _land_squash * 0.15
	# Single scale.y writer: crouch base, then landing/flinch squash + breathing
	var base_y := 0.72 if (intent_crouch or _sliding) else 1.0
	var squash := base_y * (1.0 - _land_squash * 0.5 - _flinch * 0.3) \
		+ sin(_breathe) * 0.012 * idle
	model.scale.y = lerpf(model.scale.y, squash, 18.0 * delta)
	# Body lean: strafe roll, forward pitch (extra forward tilt while gliding)
	var pitch_target := intent_move.y * 0.05 + (0.35 if gliding else 0.0)
	model.rotation.z = lerpf(model.rotation.z, -intent_move.x * 0.08, 10.0 * delta)
	model.rotation.x = lerpf(model.rotation.x, pitch_target, 10.0 * delta)

func _update_camera_feel(delta: float) -> void:
	var d := weapons.current_def()
	scoped = intent_aim and bool(d.get("scope", false)) \
		and camera.fov < float(d.ads_fov) + 8.0
	var target_fov := _base_fov
	if intent_aim:
		target_fov = float(d.ads_fov)
	elif _horizontal_speed() > WALK_SPEED + 0.5:
		target_fov = _base_fov + 7.0
	if _sliding:
		target_fov += 4.0
	camera.fov = lerpf(camera.fov, target_fov, 12.0 * delta)
	# Eye height follows crouch/slide
	var eye_y := EYE_CROUCH if (intent_crouch or _sliding) else EYE_STAND
	cam_pivot.position.y = lerpf(cam_pivot.position.y, eye_y, 10.0 * delta)
	# Head bob (suppressed while ADS)
	var sp := _horizontal_speed()
	if is_on_floor() and sp > 0.5 and not intent_aim:
		_head_bob_phase += sp * delta * 1.9
	var bob_amp := 0.0 if intent_aim else 0.035 * clampf(sp / SPRINT_SPEED, 0.0, 1.0)
	var bob_y := sin(_head_bob_phase * 2.0) * bob_amp
	var bob_x := cos(_head_bob_phase) * bob_amp * 0.6
	# Landing dip springs back
	_land_dip = move_toward(_land_dip, 0.0, 1.4 * delta)
	camera.position = Vector3(bob_x, bob_y - _land_dip, 0.0)
	# Roll: strafe lean, stronger while sliding
	var target_roll := -intent_move.x * 0.025
	if _sliding:
		target_roll = 0.07
	camera.rotation.z = lerpf(camera.rotation.z, target_roll, 8.0 * delta)

func apply_recoil(pitch_kick: float, yaw_kick: float) -> void:
	look_pitch = clampf(look_pitch + pitch_kick, -1.35, 1.35)
	look_yaw += yaw_kick

func aim_origin() -> Vector3:
	if camera:
		return camera.global_position
	return eye_position()

func aim_direction() -> Vector3:
	if camera:
		return -camera.global_transform.basis.z
	var dir := -global_transform.basis.z
	dir = dir.rotated(global_transform.basis.x.normalized(), look_pitch)
	return dir.normalized()

# --- Health / items -------------------------------------------------------

func take_damage(amount: float, from: DuelPlayer, headshot := false) -> void:
	if not alive:
		return
	var remaining := amount
	var had_shield := shield > 0.0
	if shield > 0.0:
		var absorbed: float = minf(shield, remaining)
		shield -= absorbed
		remaining -= absorbed
	health -= remaining
	_consuming = ""
	_consume_timer = 0.0
	_flinch = 0.5  # body squash pulse so hits read on opponents
	# Shield just popped: shatter burst + sound at chest height
	if had_shield and shield <= 0.0 and is_inside_tree() \
			and (not weapons or weapons.fx_enabled):
		FX.shield_shatter(get_tree().current_scene, chest_position())
		FX.play_2d(self, "res://audio/shield_break.wav")
	vitals_changed.emit()
	damaged.emit(amount, from)
	if health <= 0.0:
		health = 0.0
		die(from)

func die(killer: DuelPlayer) -> void:
	if not alive:
		return
	alive = false
	velocity = Vector3.ZERO
	if model:
		var tw := model.create_tween()
		tw.set_parallel(true)
		tw.tween_property(model, "rotation:x", -PI / 2, 0.3) \
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(model, "position:y", 0.25, 0.3)
	if is_inside_tree() and (not weapons or weapons.fx_enabled):
		FX.death_burst(get_tree().current_scene, global_position, team_color)
	_set_overdrive_aura(false)
	if _heartbeat_audio:
		_heartbeat_audio.queue_free()
		_heartbeat_audio = null
	died.emit(self, killer)

func respawn(at: Transform3D) -> void:
	global_transform = at
	look_yaw = at.basis.get_euler().y
	look_pitch = 0.0
	health = max_health
	shield = max_shield
	alive = true
	damage_mult = 1.0
	overdrive_left = 0.0
	velocity = Vector3.ZERO
	if model:
		model.rotation = Vector3.ZERO
		model.position = Vector3.ZERO
	weapons.refill_all()
	if viewmodel:
		viewmodel.reset()
	vitals_changed.emit()

const OVERDRIVE_COLOR := Color(1.0, 0.2, 0.75)
var _overdrive_aura: Node3D
var _heartbeat_audio: AudioStreamPlayer

## Local player only: loop a heartbeat while health is low, stop when healed
## or dead. Complements the HUD damage vignette with an audible survival cue.
func _update_heartbeat() -> void:
	var low := alive and health > 0.0 and health < max_health * 0.3
	if low:
		if not _heartbeat_audio:
			if not ResourceLoader.exists("res://audio/heartbeat.wav"):
				return
			_heartbeat_audio = AudioStreamPlayer.new()
			var s = load("res://audio/heartbeat.wav")
			if s is AudioStreamWAV:
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_end = s.data.size() / 2
			_heartbeat_audio.stream = s
			_heartbeat_audio.bus = &"SFX"
			add_child(_heartbeat_audio)
			_heartbeat_audio.play()
	elif _heartbeat_audio:
		_heartbeat_audio.queue_free()
		_heartbeat_audio = null

func start_overdrive(duration: float) -> void:
	damage_mult = 1.5
	overdrive_left = duration
	_set_overdrive_aura(true)

## Persistent rising-spark column + pulsing light while overdrive is up, so
## the buff reads on opponents. Freed when overdrive expires / on respawn.
func _set_overdrive_aura(on: bool) -> void:
	if on:
		if _overdrive_aura or (weapons and not weapons.fx_enabled):
			return
		_overdrive_aura = Node3D.new()
		add_child(_overdrive_aura)
		var parts := GPUParticles3D.new()
		parts.amount = 26
		parts.lifetime = 1.1
		parts.preprocess = 0.5
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(0.45, 0.1, 0.45)
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 12.0
		pm.initial_velocity_min = 1.2
		pm.initial_velocity_max = 2.4
		pm.gravity = Vector3(0, 0.6, 0)
		pm.scale_min = 0.4
		pm.scale_max = 1.0
		parts.process_material = pm
		var spark := BoxMesh.new()
		spark.size = Vector3(0.05, 0.05, 0.05)
		var sm := StandardMaterial3D.new()
		sm.albedo_color = OVERDRIVE_COLOR
		sm.emission_enabled = true
		sm.emission = OVERDRIVE_COLOR
		sm.emission_energy_multiplier = 4.0
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark.material = sm
		parts.draw_pass_1 = spark
		_overdrive_aura.add_child(parts)
		parts.position = Vector3(0, 0.1, 0)
		var light := OmniLight3D.new()
		light.light_color = OVERDRIVE_COLOR
		light.light_energy = 1.6
		light.omni_range = 4.0
		_overdrive_aura.add_child(light)
		light.position = Vector3(0, 1.0, 0)
		var tw := light.create_tween().set_loops()
		tw.tween_property(light, "light_energy", 0.7, 0.5) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(light, "light_energy", 1.6, 0.5) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	elif _overdrive_aura:
		_overdrive_aura.queue_free()
		_overdrive_aura = null

func use_shield_potion() -> void:
	if shield_potions <= 0 or shield >= max_shield - 0.5 or _consuming != "":
		return
	shield_potions -= 1
	_consuming = "shield"
	_consume_timer = 1.6
	items_changed.emit()

func use_heal_kit() -> void:
	if heal_kits <= 0 or health >= max_health - 0.5 or _consuming != "":
		return
	heal_kits -= 1
	_consuming = "heal"
	_consume_timer = 2.2
	items_changed.emit()

func _update_consume(delta: float) -> void:
	if _consuming == "":
		return
	_consume_timer -= delta
	if _consuming == "shield":
		shield = minf(max_shield, shield + 50.0 * delta / 1.6)
	else:
		health = minf(max_health, health + 75.0 * delta / 2.2)
	vitals_changed.emit()
	if _consume_timer <= 0.0:
		_consuming = ""
