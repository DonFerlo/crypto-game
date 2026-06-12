class_name MenuBackdrop
## Shared 3D menu backdrop: penguin center stage on a glow disc with a neon
## skyline. Used by the title screen and the lobby. Returns the penguin node
## so the caller can spin it in _process.

static func build(parent: Control) -> Node3D:
	var vp := SubViewportContainer.new()
	vp.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.stretch = true
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(vp)
	var sub := SubViewport.new()
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.add_child(sub)
	var root := Node3D.new()
	sub.add_child(root)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.015, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.22, 0.5)
	env.ambient_light_energy = 0.9
	env.glow_enabled = Settings.glow_enabled()
	env.glow_intensity = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.15, 0.08, 0.3)
	env.fog_density = 0.02
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var key := OmniLight3D.new()
	key.light_color = Color(0.8, 0.6, 1.0)
	key.light_energy = 3.0
	key.omni_range = 12.0
	key.position = Vector3(2, 3, 3)
	root.add_child(key)
	var rim := OmniLight3D.new()
	rim.light_color = UiKit.CYAN
	rim.light_energy = 2.0
	rim.omni_range = 10.0
	rim.position = Vector3(-3, 2, -2)
	root.add_child(rim)

	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.4
	dm.bottom_radius = 1.4
	dm.height = 0.02
	disc.mesh = dm
	disc.material_override = MapBase.glow(UiKit.ACCENT, 1.6)
	disc.position = Vector3(0, -0.01, 0.6)
	root.add_child(disc)

	var penguin := CharacterFactory.selected()
	penguin.position = Vector3(0, 0, 0.6)
	penguin.scale = Vector3.ONE * 1.15
	penguin.rotation.y = PI  # face the camera on entry
	root.add_child(penguin)
	var gun := CharacterFactory.gun(WeaponDB.all()[0])
	gun.position = Vector3(0.12, 0.86, -0.48)
	penguin.add_child(gun)

	for i in 12:
		var p := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(0.5, 1.1), randf_range(1.5, 5.0), 0.1)
		p.mesh = bm
		p.material_override = MapBase.glow(
			[UiKit.ACCENT, UiKit.CYAN, Color(1.0, 0.2, 0.75)][i % 3], 1.1)
		p.position = Vector3(randf_range(-8, 8), randf_range(0.5, 2.5), randf_range(-8, -5))
		root.add_child(p)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.4, 5.4)
	cam.fov = 50
	root.add_child(cam)
	cam.look_at(Vector3(0, 0.9, 0.6), Vector3.UP)
	cam.current = true
	return penguin
