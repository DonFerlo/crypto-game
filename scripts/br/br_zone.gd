class_name BrZone
extends Node3D
## Shrinking storm circle (spec §6). Owns center/radius interpolation and a
## 1 Hz damage tick on fighters outside; optionally renders the wall.

signal phase_changed(phase: int, shrinking: bool)

var config: BrConfig
var fighters: Array[DuelPlayer] = []
var visual := false

var center := Vector3.ZERO
var radius := 0.0
var next_center := Vector3.ZERO
var next_radius := 0.0
var phase := 0
var shrinking := false
var phase_time_left := 0.0
var finished := false

var _rng := RandomNumberGenerator.new()
var _damage_accum := 0.0
var _shrink_from_r := 0.0
var _shrink_from_c := Vector3.ZERO
var _wall: MeshInstance3D

func start(p_config: BrConfig, p_seed: int) -> void:
	config = p_config
	_rng.seed = p_seed
	center = Vector3.ZERO
	radius = config.map_size * 0.71  # circumscribes the playable square
	phase = 0
	finished = false
	_begin_wait()
	if visual:
		_build_wall()

func _begin_wait() -> void:
	if phase >= config.zone_table.size():
		finished = true
		return
	shrinking = false
	phase_time_left = config.zone_table[phase][0]
	next_radius = config.zone_table[phase][2]
	next_center = _roll_next_center()
	phase_changed.emit(phase, false)

func _roll_next_center() -> Vector3:
	var max_off := maxf(radius - next_radius, 0.0)
	var ang := _rng.randf() * TAU
	var r := _rng.randf() * max_off * 0.8
	var c := center + Vector3(cos(ang) * r, 0, sin(ang) * r)
	var lim := config.map_size * 0.5 - next_radius * 0.3
	c.x = clampf(c.x, -lim, lim)
	c.z = clampf(c.z, -lim, lim)
	return c

func _physics_process(delta: float) -> void:
	if finished or not config:
		return
	phase_time_left -= delta
	if shrinking:
		var dur: float = config.zone_table[phase][1]
		var t := clampf(1.0 - phase_time_left / dur, 0.0, 1.0)
		radius = lerpf(_shrink_from_r, next_radius, t)
		center = _shrink_from_c.lerp(next_center, t)
		if phase_time_left <= 0.0:
			phase += 1
			_begin_wait()
	elif phase_time_left <= 0.0:
		shrinking = true
		_shrink_from_r = radius
		_shrink_from_c = center
		phase_time_left = config.zone_table[phase][1]
		phase_changed.emit(phase, true)
	_tick_damage(delta)
	if visual and _wall:
		_wall.position = Vector3(center.x, 45.0, center.z)
		_wall.scale = Vector3(maxf(radius, 0.01), 1, maxf(radius, 0.01))

func dps() -> float:
	return config.zone_table[mini(phase, config.zone_table.size() - 1)][3]

func is_outside(p: Vector3) -> bool:
	return Vector2(p.x - center.x, p.z - center.z).length() > radius

## True if `p` will be outside once the current/announced shrink completes —
## the early-rotation signal bots (and the HUD) use.
func is_outside_next(p: Vector3) -> bool:
	if finished:
		return false
	return Vector2(p.x - next_center.x, p.z - next_center.z).length() > next_radius

func _tick_damage(delta: float) -> void:
	_damage_accum += delta
	if _damage_accum < 1.0:
		return
	_damage_accum -= 1.0
	for f in fighters:
		if is_instance_valid(f) and f.alive and is_outside(f.global_position):
			f.take_damage(dps(), null)

func _build_wall() -> void:
	_wall = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 90.0
	mesh.radial_segments = 96
	mesh.cap_top = false
	mesh.cap_bottom = false
	_wall.mesh = mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.45, 0.3, 1.0, 0.16)
	m.emission_enabled = true
	m.emission = Color(0.5, 0.3, 1.0)
	m.emission_energy_multiplier = 1.4
	_wall.material_override = m
	add_child(_wall)
	_wall.position = Vector3(center.x, 45.0, center.z)
	_wall.scale = Vector3(radius, 1, radius)
