class_name WeaponManager
extends Node
## Hitscan weapon handling: fire-rate, spread, recoil, reload, falloff,
## headshots, tracers + impact FX, and ammo bookkeeping for 4 weapon slots.

signal weapon_changed(index: int)
signal ammo_changed
signal hit_confirmed(damage: float, killed: bool, headshot: bool)
signal fired
## Cosmetic reload lifecycle for the viewmodel; carries no gameplay state.
signal reload_started
signal reload_finished

var owner_player: DuelPlayer
## Net roles: headless server runs damage without FX; a client's cosmetic
## fire shows FX but real damage only ever comes from the server.
var fx_enabled := true
var damage_enabled := true
var defs: Array[Dictionary] = []
var mags: Array[int] = []
var reserves: Array[int] = []
var current := 0

## BR inventory (spec §5): in br_mode you own at most BR_SLOTS of the 4
## weapons; rarity scales damage. Duels leave br_mode false = all owned.
const BR_SLOTS := 2
const RARITY_DMG := [1.0, 1.1, 1.2]  # common/rare/epic
var br_mode := false
var owned := [true, true, true, true]
var rarity := [0, 0, 0, 0]

var _cooldown := 0.0
var _reloading := false
var _reload_left := 0.0
var _switch_lock := 0.0
var _audio: AudioStreamPlayer3D
var _reload_audio: AudioStreamPlayer3D

func _ready() -> void:
	defs = WeaponDB.all()
	for d in defs:
		mags.append(d.mag)
		reserves.append(d.reserve)
	_audio = AudioStreamPlayer3D.new()
	_audio.max_distance = 80.0
	_audio.unit_size = 14.0
	_audio.bus = &"SFX"
	add_child(_audio)
	_reload_audio = AudioStreamPlayer3D.new()
	_reload_audio.max_distance = 25.0
	_reload_audio.bus = &"SFX"
	add_child(_reload_audio)

func current_def() -> Dictionary:
	return defs[current]

func can_ads() -> bool:
	return not _reloading

func mag_ammo() -> int:
	return mags[current]

func reserve_ammo() -> int:
	return reserves[current]

func is_reloading() -> bool:
	return _reloading

func reload_progress() -> float:
	if not _reloading:
		return 0.0
	return 1.0 - _reload_left / current_def().reload_time

func switch_to(index: int, force := false) -> void:
	if (index == current and not force) or index < 0 or index >= defs.size():
		return
	if br_mode and not owned[index]:
		return
	current = index
	if _reloading:
		_reloading = false
		reload_finished.emit()
	_switch_lock = 0.35
	_cooldown = maxf(_cooldown, 0.15)
	weapon_changed.emit(index)
	ammo_changed.emit()

func start_reload() -> void:
	if _reloading or mags[current] >= defs[current].mag or reserves[current] <= 0:
		return
	_reloading = true
	_reload_left = current_def().reload_time
	reload_started.emit()
	if fx_enabled and ResourceLoader.exists("res://audio/reload.wav"):
		_reload_audio.stream = load("res://audio/reload.wav")
		_reload_audio.play()

func refill_all() -> void:
	for i in defs.size():
		if br_mode and not owned[i]:
			continue
		mags[i] = defs[i].mag
		reserves[i] = defs[i].reserve
	if _reloading:
		_reloading = false
		reload_finished.emit()
	ammo_changed.emit()

# --- BR inventory -----------------------------------------------------------

func enter_br_mode() -> void:
	br_mode = true
	owned = [false, false, false, false]
	rarity = [0, 0, 0, 0]
	for i in defs.size():
		mags[i] = 0
		reserves[i] = 0
	ammo_changed.emit()

func has_weapon() -> bool:
	return not br_mode or owned[current]

func owned_count() -> int:
	var n := 0
	for o: bool in owned:
		if o:
			n += 1
	return n

## Take a weapon from loot. Returns the dropped [index, rarity] if a swap
## happened, [] otherwise.
func br_take_weapon(index: int, r: int) -> Array:
	var dropped: Array = []
	if owned[index]:
		rarity[index] = maxi(rarity[index], r)
	else:
		if owned_count() >= BR_SLOTS:
			dropped = [current, rarity[current]]
			owned[current] = false
			mags[current] = 0
			reserves[current] = 0
		owned[index] = true
		rarity[index] = r
		mags[index] = defs[index].mag
		reserves[index] = int(defs[index].reserve) / 2
		switch_to(index, true)
	ammo_changed.emit()
	return dropped

## Ammo loot: top up reserves for every owned weapon.
func br_add_reserve() -> void:
	for i in defs.size():
		if owned[i]:
			reserves[i] = mini(reserves[i] + int(defs[i].mag) * 2, int(defs[i].reserve))
	ammo_changed.emit()

func _process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_switch_lock = maxf(0.0, _switch_lock - delta)
	if _reloading:
		_reload_left -= delta
		if _reload_left <= 0.0:
			var d := current_def()
			var need: int = d.mag - mags[current]
			var take: int = mini(need, reserves[current])
			mags[current] += take
			reserves[current] -= take
			_reloading = false
			reload_finished.emit()
			ammo_changed.emit()

func try_fire() -> bool:
	if _cooldown > 0.0 or _switch_lock > 0.0 or _reloading or not owner_player.alive:
		return false
	if owner_player.move_state != DuelPlayer.MoveState.NORMAL:
		return false  # weapons locked during BR skydive/glide
	if br_mode and not owned[current]:
		return false  # unarmed
	if mags[current] <= 0:
		start_reload()
		return false
	var d := current_def()
	_cooldown = 60.0 / d.rpm
	mags[current] -= 1
	ammo_changed.emit()

	var origin := owner_player.aim_origin()
	var dir := owner_player.aim_direction()
	var spread := _current_spread_rad(d)

	for p in d.pellets:
		var shot_dir := _apply_spread(dir, spread)
		_trace_shot(origin, shot_dir, d)

	if fx_enabled:
		var muzzle := _muzzle_position(origin, dir)
		FX.muzzle_flash(owner_player.get_tree().current_scene, muzzle, d.tracer_color)
		FX.shell_casing(owner_player.get_tree().current_scene, muzzle + dir * -0.35, dir)

	owner_player.apply_recoil(
		deg_to_rad(d.recoil.y) * randf_range(0.8, 1.2) * 0.25,
		deg_to_rad(d.recoil.x) * randf_range(-1.0, 1.0) * 0.25)

	if fx_enabled and ResourceLoader.exists(d.sound):
		_audio.stream = load(d.sound)
		_audio.pitch_scale = randf_range(0.94, 1.06)
		_audio.play()
	fired.emit()
	if mags[current] <= 0:
		start_reload()
	return true

func _current_spread_rad(d: Dictionary) -> float:
	var deg: float = d.ads_spread_deg if owner_player.intent_aim else d.spread_deg
	var move_frac: float = clampf(owner_player.velocity.length() / 8.0, 0.0, 1.0)
	deg += d.move_spread_deg * move_frac * (0.35 if owner_player.intent_aim else 1.0)
	if not owner_player.is_on_floor():
		deg += d.move_spread_deg * 0.8
	return deg_to_rad(deg)

func _apply_spread(dir: Vector3, spread: float) -> Vector3:
	if spread <= 0.0001:
		return dir
	var basis := Basis.looking_at(dir, Vector3.UP)
	var ang := randf() * TAU
	var r := sqrt(randf()) * spread
	var offset := Vector3(cos(ang) * r, sin(ang) * r, 0.0)
	return (basis * (Vector3(0, 0, -1) + offset)).normalized()

func _trace_shot(origin: Vector3, dir: Vector3, d: Dictionary) -> void:
	var space := owner_player.get_world_3d().direct_space_state
	var to := origin + dir * 300.0
	var query := PhysicsRayQueryParameters3D.create(origin, to, 1 | 2, [owner_player.get_rid()])
	var result := space.intersect_ray(query)

	var end_point := to
	if result:
		end_point = result.position
		var collider: Object = result.collider
		if collider is DuelPlayer:
			if damage_enabled:
				var victim: DuelPlayer = collider
				var dist := origin.distance_to(end_point)
				var dmg: float = d.damage * WeaponDB.falloff(d, dist) \
					* owner_player.damage_mult * RARITY_DMG[rarity[current]]
				var headshot: bool = end_point.y > victim.global_position.y + DuelPlayer.HEAD_HEIGHT
				if headshot:
					dmg *= d.headshot_mult
				var was_alive := victim.alive
				victim.take_damage(dmg, owner_player, headshot)
				var killed := was_alive and not victim.alive
				hit_confirmed.emit(dmg, killed, headshot)
				if fx_enabled:
					FX.blood_puff(owner_player.get_tree().current_scene, end_point, headshot)
					FX.damage_number(owner_player.get_tree().current_scene, end_point, dmg, headshot)
					if ResourceLoader.exists("res://audio/hit.wav"):
						FX.play_2d(owner_player, "res://audio/hit.wav")
		elif fx_enabled:
			FX.impact_spark(owner_player.get_tree().current_scene, end_point, result.normal)

	if fx_enabled:
		var muzzle := _muzzle_position(origin, dir)
		FX.tracer(owner_player.get_tree().current_scene, muzzle, end_point, d.tracer_color)

func _muzzle_position(origin: Vector3, dir: Vector3) -> Vector3:
	# Local FP player: tracers/flash from the on-screen viewmodel gun.
	if owner_player.viewmodel and owner_player.viewmodel.visible:
		return owner_player.viewmodel.muzzle_global()
	# Bots / remote players: approximate muzzle in front of the chest.
	var chest := owner_player.chest_position()
	return chest + dir * 0.9 + Vector3(0, 0.15, 0)
