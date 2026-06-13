extends Node3D
## Visual check for the new one-shot FX: triggers death_burst and pickup_burst
## and screenshots each mid-animation. Run windowed:
##   godot --path . res://tests/fx_shot.tscn -> /tmp/dv_fx_*.png

var step := 0
var wait := 0.4
var label := ""

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.05, 0.08)
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.45, 0.5)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.1, 0.11, 0.13)
	floor.material_override = fm
	add_child(floor)
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.current = true
	add_child(cam)
	cam.look_at_from_position(Vector3(2.4, 1.6, 2.8), Vector3(0, 0.8, 0), Vector3.UP)

func _process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	match step:
		0:
			FX.death_burst(self, Vector3.ZERO, Color(1.0, 0.3, 0.25))
			label = "death"
			wait = 0.18  # catch it mid-burst
		1:
			_shoot(label)
			FX.pickup_burst(self, Vector3.ZERO, Color(0.25, 0.95, 0.45))
			label = "pickup"
			wait = 0.16
		2:
			_shoot(label)
			FX.shield_shatter(self, Vector3(0, 0.9, 0))
			label = "shield"
			wait = 0.12
		3:
			_shoot(label)
			get_tree().quit()
	step += 1

func _shoot(name: String) -> void:
	var path := "/tmp/dv_fx_%s.png" % name
	get_viewport().get_texture().get_image().save_png(path)
	print("[fx-shot] saved ", path)
