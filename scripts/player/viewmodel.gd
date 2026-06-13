class_name FPViewmodel
extends Node3D
## First-person weapon viewmodel: rebuilds the current gun mesh under the
## camera and drives procedural sway, walk bob, recoil kick, ADS pose, and a
## part-aware reload animation. Pure cosmetics — hit logic stays in
## WeaponManager. The reload reads each gun's own glb sub-parts (magazine,
## charging handle, pump, bolt) and slides them per archetype; if a gun lacks
## those named parts (primitive fallback build) it falls back to a whole-gun
## gesture only.

const HIP_POS := Vector3(0.28, -0.24, -0.55)
const ADS_POS := Vector3(0.0, -0.17, -0.42)
const RELOAD_OFFSET := Vector3(0.0, -0.16, 0.06)

## Reload styles keyed off weapon id; "gesture" = whole-gun fallback only.
enum ReloadStyle { GESTURE, MAG_SWAP, PUMP, BOLT }

var player: DuelPlayer
var _mount: Node3D
var _gun: Node3D
var _sway := Vector2.ZERO
var _kick_z := 0.0
var _kick_pitch := 0.0
var _bob_phase := 0.0

## Reload animation state. Each entry: {node, rest: Vector3} so we lerp the
## part's local origin toward rest + a per-frame offset.
var _reload_style := ReloadStyle.GESTURE
var _mag_parts: Array[Dictionary] = []
var _action_parts: Array[Dictionary] = []

func setup(p: DuelPlayer) -> void:
	player = p
	_mount = Node3D.new()
	_mount.name = "Mount"
	add_child(_mount)
	_rebuild_gun()
	p.weapons.weapon_changed.connect(func(_i: int) -> void: _rebuild_gun())
	p.weapons.fired.connect(_on_fired)

func _rebuild_gun() -> void:
	for c in _mount.get_children():
		c.queue_free()
	_gun = CharacterFactory.gun(player.weapons.current_def())
	_mount.add_child(_gun)
	_cache_reload_parts()

## Resolve the glb sub-parts this gun's reload will drive and remember each
## part's rest origin. Falls back to a whole-gun gesture if the expected parts
## are missing (e.g. the primitive fallback gun).
func _cache_reload_parts() -> void:
	var rig := build_reload_rig(_gun, String(player.weapons.current_def().id))
	_reload_style = rig.style
	_mag_parts = rig.mag
	_action_parts = rig.action

## Build the reload rig for a gun model: classify the style and collect the
## moving sub-parts with their rest origins. Static + pure so the visual test
## harness drives the exact same parts the game does.
static func build_reload_rig(gun: Node3D, id: String) -> Dictionary:
	var mag: Array[Dictionary] = []
	var action: Array[Dictionary] = []
	var style := ReloadStyle.GESTURE
	match id:
		"shotgun":
			action = _collect(gun, ["Pump", "PumpGroove", "ActionBar"])
			if not action.is_empty():
				style = ReloadStyle.PUMP
		"sniper":
			mag = _collect(gun, ["Mag", "CellMagWin"])
			action = _collect(gun, ["Bolt", "BoltKnob"])
			if not action.is_empty():
				style = ReloadStyle.BOLT
		_:  # ar, smg
			mag = _collect(gun, ["Mag", "MagPlate", "CellMagWin"])
			action = _collect(gun, ["ChargingHandle"])
			if not mag.is_empty():
				style = ReloadStyle.MAG_SWAP
	return {"style": style, "mag": mag, "action": action}

## Gather direct mesh children whose name begins with one of the given prefixes,
## excluding the fixed magazine well / tube / frame. Records rest origins.
static func _collect(gun: Node3D, prefixes: Array) -> Array[Dictionary]:
	const FIXED := ["MagWell", "MagTube", "MagFrame"]
	var out: Array[Dictionary] = []
	if gun == null:
		return out
	for child in gun.get_children():
		var node := child as Node3D
		if node == null:
			continue
		var n := String(node.name)
		if n in FIXED:
			continue
		for pre: String in prefixes:
			if n.begins_with(pre):
				out.append({"node": node, "rest": node.position})
				break
	return out

## Player feeds raw mouse deltas here; the gun lags behind the look direction.
func add_sway(mouse_rel: Vector2) -> void:
	_sway = (_sway + mouse_rel * 0.0016).limit_length(0.05)

func _on_fired() -> void:
	_kick_z = 0.07
	_kick_pitch = 0.09

## Clear transient animation state so a respawn doesn't pop mid-bob.
func reset() -> void:
	_bob_phase = 0.0
	_sway = Vector2.ZERO
	_kick_z = 0.0
	_kick_pitch = 0.0
	_settle_parts(1.0)  # snap every reload part back to rest

## Where tracers/flash originate for the local player (camera-space gun tip).
func muzzle_global() -> Vector3:
	return _mount.global_position - _mount.global_transform.basis.z * 0.45

func _process(delta: float) -> void:
	visible = player.alive and not player.scoped
	if not visible:
		return
	var aiming := player.intent_aim
	var target := ADS_POS if aiming else HIP_POS
	if player.weapons.is_reloading():
		target += RELOAD_OFFSET
	var sp := player._horizontal_speed()
	if player.is_on_floor() and sp > 0.5 and not aiming:
		_bob_phase += sp * delta * 1.9
	var bob_amp := 0.0 if aiming else 0.012 * clampf(sp / DuelPlayer.SPRINT_SPEED, 0.0, 1.0)
	var bob := Vector3(cos(_bob_phase) * bob_amp, absf(sin(_bob_phase)) * bob_amp, 0.0)
	_sway = _sway.lerp(Vector2.ZERO, 8.0 * delta)
	_kick_z = move_toward(_kick_z, 0.0, 0.55 * delta)
	_kick_pitch = move_toward(_kick_pitch, 0.0, 0.8 * delta)
	position = position.lerp(target + bob + Vector3(-_sway.x, _sway.y, _kick_z), 14.0 * delta)
	rotation.x = lerpf(rotation.x, _kick_pitch + _sway.y * 0.6, 14.0 * delta)
	rotation.y = lerpf(rotation.y, _sway.x * 0.8, 14.0 * delta)
	var target_roll := 0.35 if player.weapons.is_reloading() else 0.0
	rotation.z = lerpf(rotation.z, target_roll, 8.0 * delta)
	_animate_reload(delta)

# --- reload part animation ---------------------------------------------------

## Drive the cached sub-parts toward their reload pose (or back to rest). Pure
## local-translation; basis is left untouched so part orientation is preserved.
func _animate_reload(delta: float) -> void:
	if _reload_style == ReloadStyle.GESTURE or (_mag_parts.is_empty() and _action_parts.is_empty()):
		return
	var reloading := player.weapons.is_reloading()
	var p := player.weapons.reload_progress() if reloading else 0.0
	var off := reload_offsets(_reload_style, p) if reloading else {"mag": Vector3.ZERO, "action": Vector3.ZERO}
	var f := clampf(18.0 * delta, 0.0, 1.0)
	_lerp_parts(_mag_parts, off.mag, f)
	_lerp_parts(_action_parts, off.action, f)

## Per-style magazine + action local offsets at reload progress p. Static +
## pure (depends only on p) so the visual test can pose the exact same way.
static func reload_offsets(style: ReloadStyle, p: float) -> Dictionary:
	match style:
		ReloadStyle.MAG_SWAP:
			return {"mag": _pose_mag_swap_mag(p), "action": _pose_mag_swap_action(p)}
		ReloadStyle.PUMP:
			return {"mag": Vector3.ZERO, "action": _pose_pump(p)}
		ReloadStyle.BOLT:
			return {"mag": _pose_bolt_mag(p), "action": _pose_bolt_action(p)}
	return {"mag": Vector3.ZERO, "action": Vector3.ZERO}

func _lerp_parts(parts: Array[Dictionary], offset: Vector3, f: float) -> void:
	for e in parts:
		var node: Node3D = e.node
		var rest: Vector3 = e.rest
		node.position = node.position.lerp(rest + offset, f)

func _settle_parts(f: float) -> void:
	_lerp_parts(_mag_parts, Vector3.ZERO, f)
	_lerp_parts(_action_parts, Vector3.ZERO, f)

## Progress within [a,b] eased with smoothstep, 0 before a and 1 after b.
static func _seg(p: float, a: float, b: float) -> float:
	return smoothstep(a, b, p)

## Magazine: drop down-and-back out of the well, hold, then slide back in with
## a tiny overshoot. -Y is down, +Z is toward the shooter (muzzle faces -Z).
static func _pose_mag_swap_mag(p: float) -> Vector3:
	var drop := _seg(p, 0.12, 0.38)          # 0 -> out
	var insert := _seg(p, 0.52, 0.74)        # out -> in
	var y := lerpf(0.0, -0.20, drop)
	var z := lerpf(0.0, 0.04, drop)
	y = lerpf(y, 0.0, insert)
	z = lerpf(z, 0.0, insert)
	# small overshoot as the fresh mag seats
	y += sin(clampf((p - 0.70) / 0.08, 0.0, 1.0) * PI) * 0.015
	return Vector3(0.0, y, z)

## Charging handle: rack back near the end, then spring forward.
static func _pose_mag_swap_action(p: float) -> Vector3:
	var back := _seg(p, 0.74, 0.84)
	var fwd := _seg(p, 0.84, 0.93)
	var z := lerpf(0.0, 0.06, back)
	z = lerpf(z, 0.0, fwd)
	return Vector3(0.0, 0.0, z)

## Pump: rack the fore-end back along the barrel, then slam forward.
static func _pose_pump(p: float) -> Vector3:
	var back := _seg(p, 0.42, 0.60)
	var fwd := _seg(p, 0.60, 0.80)
	var z := lerpf(0.0, 0.075, back)
	z = lerpf(z, 0.0, fwd)
	return Vector3(0.0, 0.0, z)

## Bolt magazine (detachable box): out then back in, mid-cycle.
static func _pose_bolt_mag(p: float) -> Vector3:
	var drop := _seg(p, 0.24, 0.44)
	var insert := _seg(p, 0.52, 0.72)
	var y := lerpf(0.0, -0.17, drop)
	y = lerpf(y, 0.0, insert)
	return Vector3(0.0, y, 0.0)

## Bolt handle: lift + pull back to open, then push forward + down to lock.
static func _pose_bolt_action(p: float) -> Vector3:
	var open := _seg(p, 0.06, 0.22)
	var close := _seg(p, 0.74, 0.92)
	var y := lerpf(0.0, 0.022, open)
	var z := lerpf(0.0, 0.055, open)
	y = lerpf(y, 0.0, close)
	z = lerpf(z, 0.0, close)
	return Vector3(0.0, y, z)
