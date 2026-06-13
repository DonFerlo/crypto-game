class_name MenuBackdrop
## Shared 3D menu backdrop: a contained Duelverse broadcast arena behind the
## equipped character center stage. Returns the character node so the caller
## can spin it in _process.

const STAGE_GREEN := Color(0.16, 0.95, 0.62)
const STAGE_CYAN := Color(0.18, 0.82, 1.0)
const STAGE_VIOLET := Color(0.52, 0.34, 1.0)

static func build(parent: Control) -> Node3D:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.015, 0.045, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)

	var vp := SubViewportContainer.new()
	vp.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.stretch = true
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(vp)
	var sub := SubViewport.new()
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.transparent_bg = false
	sub.msaa_3d = Viewport.MSAA_4X            # kill jagged edges on the hero
	sub.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.add_child(sub)
	var root := Node3D.new()
	sub.add_child(root)

	# Cinematic vignette over the 3D layer (UI panels sit above this) — darkens
	# the corners so the eye lands on the lit hero.
	var vig := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0))
	grad.set_color(1, Color(0.01, 0.005, 0.03, 0.72))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.52)
	gt.fill_to = Vector2(1.04, 1.04)
	gt.width = 512
	gt.height = 512
	vig.texture = gt
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(vig)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.025, 0.07)  # dark violet, not teal
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.46, 0.62)
	env.ambient_light_energy = 1.1
	env.glow_enabled = Settings.glow_enabled()
	env.glow_intensity = 0.65
	env.glow_bloom = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_intensity = 1.4
	env.ssr_enabled = true
	env.ssr_fade_out = 1.4
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	# Three-point rig: neutral white key so the hoodie reads white (not tinted),
	# violet + cyan accent lights for the keyart palette. Energies kept modest so
	# detail isn't blown into bloom.
	var key := OmniLight3D.new()
	key.light_color = Color(1.0, 0.98, 0.95)
	key.light_energy = 2.8
	key.omni_range = 14.0
	key.position = Vector3(2.2, 3.0, 3.2)
	root.add_child(key)
	var fill := OmniLight3D.new()
	fill.light_color = STAGE_CYAN
	fill.light_energy = 1.4
	fill.omni_range = 11.0
	fill.position = Vector3(3.0, 1.6, 2.2)
	root.add_child(fill)
	var rim := OmniLight3D.new()
	rim.light_color = STAGE_VIOLET
	rim.light_energy = 3.0
	rim.omni_range = 10.0
	rim.position = Vector3(-3.0, 2.2, -2.0)
	root.add_child(rim)
	# Back rim/kicker directly behind the hero — carves a bright edge so the
	# character separates from the dark backdrop (the key "premium" cue).
	var back := OmniLight3D.new()
	back.light_color = Color(0.85, 0.9, 1.0)
	back.light_energy = 4.5
	back.omni_range = 6.5
	back.position = Vector3(0.6, 1.7, -1.6)
	root.add_child(back)
	var down := SpotLight3D.new()
	down.light_color = Color(0.92, 0.95, 1.0)
	down.light_energy = 2.6
	down.spot_range = 9.0
	down.spot_angle = 46.0
	down.position = Vector3(0, 5.4, 2.0)
	root.add_child(down)
	down.look_at(Vector3(0, 0.6, 0.45), Vector3.UP)

	_build_stage(root)

	# Hero podium: a raised disc the character stands on, with a glow ring.
	var podium := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 1.55
	pm.bottom_radius = 1.75
	pm.height = 0.22
	podium.mesh = pm
	podium.material_override = _mat(Color(0.05, 0.09, 0.10), 0.5, 0.25)
	podium.position = Vector3(0, 0.11, 0.55)
	root.add_child(podium)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.5
	dm.bottom_radius = 1.5
	dm.height = 0.02
	disc.mesh = dm
	disc.material_override = MapBase.glow(STAGE_VIOLET, 1.7)
	disc.position = Vector3(0, 0.23, 0.55)
	root.add_child(disc)

	var penguin := CharacterFactory.selected()
	penguin.position = Vector3(0, 0.22, 0.55)
	penguin.scale = Vector3.ONE * 1.18
	penguin.rotation.y = PI  # face the camera on entry
	root.add_child(penguin)
	# Lobby-display pose: the gun hangs in the right hand at the character's side
	# (the idle GLB's arms rest down, so the gameplay aim-hand attach floats — we
	# place + angle it here for the hero shot only). Tuned by screenshot.
	var gun := CharacterFactory.gun(WeaponDB.all()[0])
	gun.position = Vector3(0.26, 0.5, -0.05)
	gun.rotation = Vector3(deg_to_rad(-35.0), deg_to_rad(8.0), 0.0)
	penguin.add_child(gun)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.55, 4.9)
	cam.fov = 46
	root.add_child(cam)
	cam.look_at(Vector3(0, 1.15, 0.55), Vector3.UP)
	cam.current = true
	return penguin

## Clean, brighter arena backdrop: a lit floor, a simple panelled rear wall with
## the DUELVERSE sign + accent line, and two angled side flats. The dense glass
## grid and tight floor lattice of the old "studio" build are intentionally
## dropped so the hero character is the focus.
static func _build_stage(root: Node3D) -> void:
	var floor_mat := _mat(Color(0.05, 0.045, 0.09), 0.12, 0.7)  # glossy → reflects hero + lights
	var wall := _mat(Color(0.06, 0.05, 0.11), 0.7, 0.12)
	var side := _mat(Color(0.055, 0.045, 0.10), 0.78, 0.08)
	var trim := _mat(Color(0.13, 0.11, 0.18), 0.55, 0.3)
	var violet := _glow(STAGE_VIOLET, 1.9)
	var cyan := _glow(STAGE_CYAN, 1.6)

	_box(root, Vector3(9.4, 0.10, 6.6), Vector3(0, -0.05, 0.35), floor_mat)
	# Sparse floor accent lines framing the podium.
	_box(root, Vector3(0.04, 0.05, 5.6), Vector3(-2.55, 0.0, 0.45), violet)
	_box(root, Vector3(0.04, 0.05, 5.6), Vector3(2.55, 0.0, 0.45), violet)

	# Rear wall + frame.
	_box(root, Vector3(9.0, 3.4, 0.12), Vector3(0, 1.55, -2.4), wall)
	_box(root, Vector3(9.0, 0.14, 0.10), Vector3(0, 3.22, -2.32), trim)
	_box(root, Vector3(8.2, 0.05, 0.06), Vector3(0, 2.5, -2.3), cyan)

	# Angled side flats.
	_box(root, Vector3(3.2, 3.0, 0.12), Vector3(-4.1, 1.4, -1.0), side,
		Vector3(0, deg_to_rad(-30.0), 0))
	_box(root, Vector3(3.2, 3.0, 0.12), Vector3(4.1, 1.4, -1.0), side,
		Vector3(0, deg_to_rad(30.0), 0))
	_box(root, Vector3(0.06, 2.4, 0.06), Vector3(-2.95, 1.5, -2.32), violet)
	_box(root, Vector3(0.06, 2.4, 0.06), Vector3(2.95, 1.5, -2.32), violet)

	# Soft glowing backdrop panel behind the hero (a dim violet halo that blooms),
	# giving depth without the old oversized wordmark fighting the character.
	_box(root, Vector3(3.4, 1.9, 0.04), Vector3(0, 1.55, -2.33), _glow(STAGE_VIOLET, 0.45))

static func _box(root: Node3D, size: Vector3, pos: Vector3, material: Material,
		rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	root.add_child(mi)
	return mi

static func _mat(color: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	return mat

static func _glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var mat := _mat(color, 0.35, 0.0)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
