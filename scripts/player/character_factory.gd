class_name CharacterFactory
extends RefCounted
## Chibi mascot characters (penguin / frog) and their guns. Characters load
## the sculpted glb models authored by tools/blender/mascot_models.py; the
## primitive-mesh build remains as a fallback when a glb is missing. Both
## honor the same conventions: origin at feet, facing -Z, hip pivots named
## LegL/LegR for the walk cycle, gun attached by callers near (0.12, 0.86, -0.48).

static func by_id(id: String, hoodie_color := Color.TRANSPARENT) -> Node3D:
	if id == "frog":
		return frog() if hoodie_color.a == 0.0 else frog(hoodie_color)
	return penguin() if hoodie_color.a == 0.0 else penguin(hoodie_color)

## The player's equipped skin, and the contrasting one for the opponent.
static func selected() -> Node3D:
	return by_id(Settings.selected_skin)

static func opponent() -> Node3D:
	return by_id("frog" if Settings.selected_skin == "penguin" else "penguin")

static func _model(id: String, fabric_tint: Color) -> Node3D:
	var path := "res://assets/models/%s.glb" % id
	if not ResourceLoader.exists(path):
		return null
	var root: Node3D = (load(path) as PackedScene).instantiate()
	_tint_fabric(root, fabric_tint)
	return root

## Per-instance recolor of the hoodie: override every "Fabric" surface with
## one shared duplicate so skins can be tinted without touching the glb.
static func _tint_fabric(root: Node3D, tint: Color) -> void:
	var dup: StandardMaterial3D
	for node in root.find_children("*", "MeshInstance3D"):
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(i)
			if m == null or not m.resource_name.begins_with("Fabric"):
				continue
			if dup == null:
				dup = m.duplicate()
				dup.albedo_color = tint
			mi.set_surface_override_material(i, dup)

static func _mat(color: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	# Soft rim so characters pop from the background like stylized game mascots
	m.rim_enabled = true
	m.rim = 0.12
	m.rim_tint = 0.4
	return m

static func _cloth(color: Color) -> StandardMaterial3D:
	# Hoodie fabric: real knit normal map, triplanar so it wraps the spheres
	var m := _mat(color, 0.92)
	var base := "res://assets/textures/fabric030"
	if ResourceLoader.exists(base + "_normalgl.jpg"):
		# Normal map only: keeps the hoodie's color clean with a fine knit weave
		m.normal_enabled = true
		m.normal_texture = load(base + "_normalgl.jpg")
		m.normal_scale = 0.8
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 5.0
	return m

static func _glow_mat(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := _mat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

static func _sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material,
		scale := Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	return _add(parent, mesh, pos, mat, scale)

static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, pos, mat)

static func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3,
		mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	return _add(parent, mesh, pos, mat)

static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material,
		scale := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale
	parent.add_child(mi)
	return mi

static func _leg(root: Node3D, x: float, leg_mat: Material, shoe_mat: Material,
		thick := 0.09) -> void:
	# Hip-pivoted leg so the walk cycle swings naturally from the hip.
	var pivot := Node3D.new()
	pivot.name = "LegL" if x < 0 else "LegR"
	pivot.position = Vector3(x, 0.30, 0)
	root.add_child(pivot)
	var leg := _cyl(pivot, thick, 0.28, Vector3(0, -0.16, 0), leg_mat)
	leg.name = "Limb"
	_box(pivot, Vector3(0.18, 0.10, 0.30), Vector3(0, -0.25, -0.05), shoe_mat)

# --- Characters -----------------------------------------------------------

static func penguin(hoodie_color := Color(0.92, 0.9, 0.88)) -> Node3D:
	var model := _model("penguin", hoodie_color)
	if model:
		model.name = "Penguin"
		return model
	var root := Node3D.new()
	root.name = "Penguin"
	var dark := _mat(Color(0.08, 0.09, 0.14), 0.6)
	var white := _mat(Color(0.95, 0.95, 0.94), 0.75)
	var hoodie := _cloth(hoodie_color)
	var orange := _mat(Color(0.95, 0.55, 0.12), 0.5)
	var black := _mat(Color(0.03, 0.03, 0.04), 0.25)

	# Hoodie body (chibi torso)
	_sphere(root, 0.42, Vector3(0, 0.62, 0), hoodie, Vector3(1.0, 1.05, 0.9))
	# Kangaroo pocket + drawstrings
	_box(root, Vector3(0.34, 0.18, 0.1), Vector3(0, 0.42, -0.345), hoodie)
	_cyl(root, 0.012, 0.16, Vector3(-0.08, 0.86, -0.37), white)
	_cyl(root, 0.012, 0.16, Vector3(0.08, 0.86, -0.37), white)
	# Belly patch
	_sphere(root, 0.30, Vector3(0, 0.58, -0.20), white, Vector3(0.85, 0.9, 0.45))
	# "SOL" print on the chest
	var sol := Label3D.new()
	sol.text = "SOL"
	sol.font_size = 96
	sol.pixel_size = 0.002
	sol.modulate = Color(0.12, 0.12, 0.18)
	sol.position = Vector3(0, 0.66, -0.42)
	sol.double_sided = false
	sol.rotation.y = PI
	root.add_child(sol)
	# Head: dark penguin head inside the hood
	_sphere(root, 0.34, Vector3(0, 1.18, 0), dark)
	_sphere(root, 0.36, Vector3(0, 1.16, 0.10), hoodie, Vector3(1.0, 0.95, 0.85))
	var hood_rim := TorusMesh.new()
	hood_rim.inner_radius = 0.26
	hood_rim.outer_radius = 0.34
	var rim := _add(root, hood_rim, Vector3(0, 1.2, -0.18), hoodie)
	rim.rotation.x = PI / 2 - 0.25
	# Face patch
	_sphere(root, 0.24, Vector3(0, 1.18, -0.16), white, Vector3(0.95, 0.8, 0.6))
	# Beak
	var beak := CylinderMesh.new()
	beak.top_radius = 0.0
	beak.bottom_radius = 0.07
	beak.height = 0.18
	var b := _add(root, beak, Vector3(0, 1.13, -0.45), orange)
	b.rotation.x = -PI / 2
	# Sunglasses
	_box(root, Vector3(0.34, 0.09, 0.06), Vector3(0, 1.24, -0.31), black)
	_box(root, Vector3(0.13, 0.11, 0.07), Vector3(-0.09, 1.24, -0.32), black)
	_box(root, Vector3(0.13, 0.11, 0.07), Vector3(0.09, 1.24, -0.32), black)
	# Arms (hoodie sleeves) reaching forward to hold the gun
	var la := _cyl(root, 0.085, 0.5, Vector3(-0.30, 0.78, -0.28), hoodie)
	la.rotation.x = -PI / 2.2
	la.rotation.z = 0.25
	var ra := _cyl(root, 0.085, 0.5, Vector3(0.30, 0.78, -0.28), hoodie)
	ra.rotation.x = -PI / 2.2
	ra.rotation.z = -0.25
	# Flipper hands on the grip
	_sphere(root, 0.07, Vector3(-0.18, 0.93, -0.52), dark)
	_sphere(root, 0.07, Vector3(0.10, 0.90, -0.60), dark)
	# Legs + sneakers (hip-pivoted for walk cycle)
	_leg(root, -0.15, dark, white)
	_leg(root, 0.15, dark, white)
	# Tail flap
	_sphere(root, 0.12, Vector3(0, 0.45, 0.38), dark, Vector3(1.0, 0.6, 0.8))
	return root

static func frog(hoodie_color := Color(0.10, 0.12, 0.10)) -> Node3D:
	var model := _model("frog", hoodie_color)
	if model:
		model.name = "Frog"
		return model
	var root := Node3D.new()
	root.name = "Frog"
	var green := _mat(Color(0.32, 0.62, 0.22), 0.7)
	var green_dark := _mat(Color(0.22, 0.45, 0.16), 0.75)
	var hoodie := _cloth(hoodie_color)
	var white := _mat(Color(0.95, 0.95, 0.92), 0.6)
	var black := _mat(Color(0.04, 0.04, 0.05), 0.3)
	var red := _mat(Color(0.75, 0.3, 0.32), 0.7)
	var gold := _mat(Color(0.95, 0.78, 0.25), 0.25, 0.9)

	# Hoodie body
	_sphere(root, 0.42, Vector3(0, 0.62, 0), hoodie, Vector3(1.0, 1.05, 0.9))
	# Kangaroo pocket + gold chain
	_box(root, Vector3(0.34, 0.18, 0.1), Vector3(0, 0.42, -0.34), hoodie)
	var chain := TorusMesh.new()
	chain.inner_radius = 0.20
	chain.outer_radius = 0.235
	var ch := _add(root, chain, Vector3(0, 0.88, -0.13), gold)
	ch.rotation.x = PI / 2 - 0.5
	var sol := Label3D.new()
	sol.text = "SOL"
	sol.font_size = 96
	sol.pixel_size = 0.002
	sol.modulate = Color(0.35, 0.85, 0.55)
	sol.position = Vector3(0, 0.66, -0.40)
	sol.double_sided = false
	sol.rotation.y = PI
	root.add_child(sol)
	# Frog head with hood draped behind it
	_sphere(root, 0.34, Vector3(0, 1.16, 0), green, Vector3(1.05, 0.9, 1.0))
	_sphere(root, 0.36, Vector3(0, 1.12, 0.14), hoodie, Vector3(1.0, 0.9, 0.8))
	# Heavy eyelids for the classic deadpan look
	_sphere(root, 0.095, Vector3(-0.15, 1.47, -0.12), green_dark, Vector3(1.0, 0.55, 1.0))
	_sphere(root, 0.095, Vector3(0.15, 1.47, -0.12), green_dark, Vector3(1.0, 0.55, 1.0))
	# Eye bulges on top
	_sphere(root, 0.13, Vector3(-0.15, 1.42, -0.08), green_dark)
	_sphere(root, 0.13, Vector3(0.15, 1.42, -0.08), green_dark)
	_sphere(root, 0.09, Vector3(-0.15, 1.43, -0.14), white)
	_sphere(root, 0.09, Vector3(0.15, 1.43, -0.14), white)
	_sphere(root, 0.045, Vector3(-0.15, 1.43, -0.21), black)
	_sphere(root, 0.045, Vector3(0.15, 1.43, -0.21), black)
	# Wide mouth line
	_box(root, Vector3(0.42, 0.025, 0.06), Vector3(0, 1.04, -0.30), red)
	# Arms
	var la := _cyl(root, 0.085, 0.5, Vector3(-0.30, 0.78, -0.28), hoodie)
	la.rotation.x = -PI / 2.2
	la.rotation.z = 0.25
	var ra := _cyl(root, 0.085, 0.5, Vector3(0.30, 0.78, -0.28), hoodie)
	ra.rotation.x = -PI / 2.2
	ra.rotation.z = -0.25
	# Legs (cargo pants) + sneakers (hip-pivoted for walk cycle)
	_leg(root, -0.15, green_dark, black, 0.10)
	_leg(root, 0.15, green_dark, black, 0.10)
	return root

# --- Guns -----------------------------------------------------------------

static func gun(def: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Gun"
	var body := _mat(Color(0.07, 0.07, 0.09), 0.4, 0.6)
	var accent := _glow_mat(def.tint, 1.6)
	match def.id:
		"shotgun":
			_box(root, Vector3(0.09, 0.12, 0.62), Vector3(0, 0, -0.12), body)
			_cyl_z(root, 0.035, 0.45, Vector3(0, 0.03, -0.55), body)
			_cyl_z(root, 0.04, 0.30, Vector3(0, -0.06, -0.45), _mat(Color(0.45, 0.28, 0.12), 0.8))
			_box(root, Vector3(0.07, 0.14, 0.16), Vector3(0, -0.10, 0.18), body)
			_box(root, Vector3(0.02, 0.02, 0.5), Vector3(0, 0.08, -0.3), accent)
		"smg":
			_box(root, Vector3(0.08, 0.13, 0.42), Vector3(0, 0, -0.05), body)
			_cyl_z(root, 0.025, 0.28, Vector3(0, 0.02, -0.38), body)
			_box(root, Vector3(0.06, 0.18, 0.07), Vector3(0, -0.13, 0.05), body)
			_box(root, Vector3(0.05, 0.16, 0.06), Vector3(0, -0.12, -0.12), accent)
		"sniper":
			_box(root, Vector3(0.07, 0.11, 0.7), Vector3(0, 0, -0.18), body)
			_cyl_z(root, 0.025, 0.55, Vector3(0, 0.02, -0.72), body)
			_cyl_z(root, 0.05, 0.22, Vector3(0, 0.10, -0.05), _mat(Color(0.05, 0.05, 0.06), 0.2, 0.8))
			_box(root, Vector3(0.06, 0.16, 0.2), Vector3(0, -0.11, 0.22), body)
			_box(root, Vector3(0.02, 0.02, 0.6), Vector3(0, 0.05, -0.35), accent)
		_:  # assault rifle
			_box(root, Vector3(0.08, 0.13, 0.55), Vector3(0, 0, -0.10), body)
			_cyl_z(root, 0.03, 0.35, Vector3(0, 0.02, -0.52), body)
			_box(root, Vector3(0.06, 0.20, 0.08), Vector3(0, -0.14, 0.0), body)
			_box(root, Vector3(0.06, 0.06, 0.18), Vector3(0, 0.085, -0.08), body)
			_box(root, Vector3(0.085, 0.03, 0.3), Vector3(0, 0.0, -0.28), accent)
	return root

static func _cyl_z(parent: Node3D, radius: float, length: float, pos: Vector3,
		mat: Material) -> MeshInstance3D:
	var mi := _cyl(parent, radius, length, pos, mat)
	mi.rotation.x = PI / 2
	return mi
