extends Node3D
## One-off visual check: render each weapon model on a turntable pedestal.
## Run windowed: godot --path . res://tests/gun_shot.tscn -> /tmp/dv_gun_*.png

var step := 0
var wait := 1.0
var defs: Array[Dictionary] = []
var holder: Node3D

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
	cam.look_at_from_position(Vector3(0.95, 1.35, -1.15), Vector3(0, 0.98, -0.05), Vector3.UP)
	cam.fov = 40.0
	cam.current = true
	holder = Node3D.new()
	add_child(holder)
	holder.position = Vector3(0, 1.0, 0)

func _process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	if step > 0 and step <= defs.size():
		var prev: Dictionary = defs[step - 1]
		_shoot("/tmp/dv_gun_%s.png" % prev.id)
	if step == defs.size():
		# Freeze-frame the combat FX right after spawning them
		for c in holder.get_children():
			c.queue_free()
		var d: Dictionary = defs[0]
		FX.muzzle_flash(self, Vector3(-0.5, 1.0, -0.3), d.tracer_color)
		FX.tracer(self, Vector3(-0.5, 1.0, -0.3), Vector3(8.0, 1.0, -3.0), d.tracer_color)
		FX.impact_spark(self, Vector3(0.6, 0.9, -0.6), Vector3(0, 0.3, 1).normalized())
		FX.shell_casing(self, Vector3(-0.6, 1.0, -0.1), Vector3(0, 0, -1))
		step += 1
		wait = 0.05
		return
	if step > defs.size():
		_shoot("/tmp/dv_gun_fx.png")
		get_tree().quit()
		return
	for c in holder.get_children():
		c.queue_free()
	holder.add_child(CharacterFactory.gun(defs[step]))
	step += 1
	wait = 0.8

func _shoot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[shot] saved ", path)
