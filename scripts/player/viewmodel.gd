class_name FPViewmodel
extends Node3D
## First-person weapon viewmodel: rebuilds the current gun mesh under the
## camera and drives procedural sway, walk bob, recoil kick, ADS pose, and a
## reload dip. Pure cosmetics — hit logic stays in WeaponManager.

const HIP_POS := Vector3(0.28, -0.24, -0.55)
const ADS_POS := Vector3(0.0, -0.17, -0.42)
const RELOAD_OFFSET := Vector3(0.0, -0.16, 0.06)

var player: DuelPlayer
var _mount: Node3D
var _sway := Vector2.ZERO
var _kick_z := 0.0
var _kick_pitch := 0.0
var _bob_phase := 0.0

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
	_mount.add_child(CharacterFactory.gun(player.weapons.current_def()))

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
