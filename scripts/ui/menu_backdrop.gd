class_name MenuBackdrop
## Shared 3D menu backdrop: the lobby keyart full-bleed behind the equipped
## character center stage on a glow disc. Returns the character node so the
## caller can spin it in _process.

const STAGE_GREEN := Color(0.16, 0.95, 0.62)

static func build(parent: Control) -> Node3D:
	var art := TextureRect.new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.texture = load("res://assets/ui/lobby_keyart.png")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)
	var vignette := ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.color = Color(0.0, 0.02, 0.03, 0.38)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(vignette)

	var vp := SubViewportContainer.new()
	vp.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.stretch = true
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(vp)
	var sub := SubViewport.new()
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.transparent_bg = true
	vp.add_child(sub)
	var root := Node3D.new()
	sub.add_child(root)

	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.42, 0.40)
	env.ambient_light_energy = 0.9
	env.glow_enabled = Settings.glow_enabled()
	env.glow_intensity = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var key := OmniLight3D.new()
	key.light_color = Color(1.0, 0.97, 0.9)
	key.light_energy = 3.2
	key.omni_range = 12.0
	key.position = Vector3(2, 3, 3)
	root.add_child(key)
	var rim := OmniLight3D.new()
	rim.light_color = STAGE_GREEN
	rim.light_energy = 2.2
	rim.omni_range = 10.0
	rim.position = Vector3(-3, 2, -2)
	root.add_child(rim)

	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.4
	dm.bottom_radius = 1.4
	dm.height = 0.02
	disc.mesh = dm
	disc.material_override = MapBase.glow(STAGE_GREEN, 1.4)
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

	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.5, 5.0)
	cam.fov = 50
	root.add_child(cam)
	cam.look_at(Vector3(0, 1.05, 0.6), Vector3.UP)
	cam.current = true
	return penguin
