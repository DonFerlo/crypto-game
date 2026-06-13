extends Node3D
## Visual proof of the part-aware reload animation. For each weapon, build the
## gun model, then pose its magazine / pump / bolt at three reload-progress
## snapshots using the SAME static functions the live viewmodel uses
## (FPViewmodel.build_reload_rig + reload_offsets). Motion can't be seen in the
## gun_shot stills, so this freezes the mid-reload poses instead.
## Run windowed: godot --path . res://tests/reload_shot.tscn
##   -> /tmp/dv_reload_<id>_<pct>.png  (rest + p=0.30/0.60/0.90 per gun)

const PROGRESS := [0.0, 0.30, 0.60, 0.90]

var defs: Array[Dictionary] = []
var holder: Node3D
var _queue: Array = []          # flattened [{id, p}] shot list
var _step := 0
var _wait := 0.6

func _ready() -> void:
	defs = WeaponDB.all()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.12, 0.13)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.6, 0.65)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.6
	add_child(key)
	key.look_at_from_position(Vector3(2, 3, -2), Vector3.ZERO, Vector3.UP)
	var fill := OmniLight3D.new()
	fill.light_energy = 1.2
	fill.light_color = Color(0.6, 0.8, 0.9)
	fill.omni_range = 8.0
	add_child(fill)
	fill.position = Vector3(-1.5, 1.2, -1.5)
	var cam := Camera3D.new()
	add_child(cam)
	# Slightly to the side so the magazine well (under the gun) stays visible.
	cam.look_at_from_position(Vector3(1.05, 1.25, -1.05), Vector3(0, 0.95, -0.02), Vector3.UP)
	cam.fov = 38.0
	cam.current = true
	holder = Node3D.new()
	add_child(holder)
	holder.position = Vector3(0, 1.0, 0)
	for d in defs:
		for p: float in PROGRESS:
			_queue.append({"id": String(d.id), "p": p})

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	if _step > 0:
		var prev: Dictionary = _queue[_step - 1]
		_shoot("/tmp/dv_reload_%s_%02d.png" % [prev.id, int(prev.p * 100.0)])
	if _step >= _queue.size():
		get_tree().quit()
		return
	_pose(_queue[_step])
	_step += 1
	_wait = 0.25

## Build the gun, classify its reload rig, and snap each moving part to the
## frozen pose for this progress value.
func _pose(shot: Dictionary) -> void:
	for c in holder.get_children():
		c.queue_free()
	var gun := CharacterFactory.gun(_def(String(shot.id)))
	holder.add_child(gun)
	var rig := FPViewmodel.build_reload_rig(gun, String(shot.id))
	var off := FPViewmodel.reload_offsets(rig.style, float(shot.p))
	_apply(rig.mag, off.mag)
	_apply(rig.action, off.action)
	print("[reload] %s p=%.2f style=%d mag=%d action=%d" %
		[shot.id, shot.p, rig.style, (rig.mag as Array).size(), (rig.action as Array).size()])

func _apply(parts: Array, offset: Vector3) -> void:
	for e in parts:
		var node: Node3D = e.node
		var rest: Vector3 = e.rest
		node.position = rest + offset

func _def(id: String) -> Dictionary:
	for d in defs:
		if String(d.id) == id:
			return d
	return defs[0]

func _shoot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[shot] saved ", path)
