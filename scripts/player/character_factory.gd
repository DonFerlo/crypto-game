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
# Weapons load the hard-surface glbs authored by tools/blender/weapon_models.py
# (profile-driven silhouettes, bevels, boolean-cut details). Emissive surfaces
# are named "Accent"/"Cell" in the glb and tinted per weapon with def.tint.
# Muzzle points -Z; overall length stays within ~0.7-1.1 so the existing
# mount/muzzle offsets in player.gd / weapon_manager.gd keep working.
# The primitive build below remains only as a fallback when a glb is missing.

static func gun(def: Dictionary) -> Node3D:
	var model := _gun_model(def)
	if model:
		return model
	var root := Node3D.new()
	root.name = "Gun"
	# Modest metallic: full-metal albedo goes black without reflection probes
	var body := _mat(Color(0.17, 0.18, 0.22), 0.4, 0.45)
	var panel := _mat(Color(0.34, 0.37, 0.42), 0.5, 0.35)
	var rubber := _mat(Color(0.05, 0.05, 0.06), 0.95)
	var accent := _glow_mat(def.tint, 2.2)
	var cell := _glow_mat(def.tint, 3.2)
	match def.id:
		"shotgun":
			_gun_shotgun(root, body, panel, rubber, accent, cell)
		"smg":
			_gun_smg(root, body, panel, rubber, accent, cell)
		"sniper":
			_gun_sniper(root, body, panel, rubber, accent, cell)
		_:
			_gun_ar(root, body, panel, rubber, accent, cell)
	return root

static func _gun_model(def: Dictionary) -> Node3D:
	var path := "res://assets/models/weapons/%s.glb" % def.id
	if not ResourceLoader.exists(path):
		return null
	var root: Node3D = (load(path) as PackedScene).instantiate()
	root.name = "Gun"
	_tint_emissive(root, def.tint)
	return root

## Per-weapon recolor of the glb's emissive surfaces (energy cell, sight lens,
## accent strips): override every "Accent"/"Cell" surface with one shared
## tinted duplicate, mirroring the _tint_fabric approach used for skins.
static func _tint_emissive(root: Node3D, tint: Color) -> void:
	var dups: Dictionary = {}
	for node in root.find_children("*", "MeshInstance3D"):
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(i)
			if m == null:
				continue
			var n := m.resource_name
			if not (n.begins_with("Accent") or n.begins_with("Cell")):
				continue
			if not dups.has(n):
				var d: StandardMaterial3D = m.duplicate()
				d.albedo_color = tint
				d.emission = tint
				dups[n] = d
			mi.set_surface_override_material(i, dups[n])

static func _gun_ar(root: Node3D, body: Material, panel: Material,
		rubber: Material, accent: Material, cell: Material) -> void:
	# Receiver + lighter handguard panels with vented accent strips
	_box(root, Vector3(0.085, 0.11, 0.34), Vector3(0, 0, -0.04), body)
	_box(root, Vector3(0.075, 0.085, 0.28), Vector3(0, 0.005, -0.34), panel)
	for side: float in [-1.0, 1.0]:
		_box(root, Vector3(0.006, 0.012, 0.2), Vector3(side * 0.041, 0.02, -0.33), accent)
		_box(root, Vector3(0.006, 0.012, 0.2), Vector3(side * 0.041, -0.015, -0.33), accent)
	# Barrel + flared muzzle brake
	_cyl_z(root, 0.020, 0.18, Vector3(0, 0.01, -0.56), body)
	_cyl_z(root, 0.034, 0.07, Vector3(0, 0.01, -0.66), panel)
	_box(root, Vector3(0.012, 0.012, 0.05), Vector3(0, 0.035, -0.66), accent)
	# Top rail + holo sight with glowing lens
	_box(root, Vector3(0.05, 0.022, 0.42), Vector3(0, 0.066, -0.16), body)
	_box(root, Vector3(0.06, 0.07, 0.05), Vector3(0, 0.115, 0.02), body)
	_box(root, Vector3(0.044, 0.05, 0.008), Vector3(0, 0.118, -0.005), cell)
	# Angled magazine with charge stripe
	var mag := _box(root, Vector3(0.05, 0.17, 0.085), Vector3(0, -0.145, -0.04), panel)
	mag.rotation.x = 0.18
	var stripe := _box(root, Vector3(0.054, 0.10, 0.02), Vector3(0, -0.15, -0.045), cell)
	stripe.rotation.x = 0.18
	# Pistol grip, foregrip, stock with cheek pad
	var grip := _box(root, Vector3(0.05, 0.12, 0.06), Vector3(0, -0.10, 0.13), rubber)
	grip.rotation.x = -0.3
	_box(root, Vector3(0.042, 0.09, 0.05), Vector3(0, -0.085, -0.36), rubber)
	_box(root, Vector3(0.055, 0.085, 0.18), Vector3(0, 0.0, 0.27), body)
	_box(root, Vector3(0.058, 0.03, 0.10), Vector3(0, 0.055, 0.25), rubber)

static func _gun_shotgun(root: Node3D, body: Material, panel: Material,
		rubber: Material, accent: Material, cell: Material) -> void:
	var wood := _mat(Color(0.40, 0.24, 0.11), 0.75)
	# Boxy receiver with glowing shell-counter pips on the side
	_box(root, Vector3(0.09, 0.12, 0.28), Vector3(0, 0, 0.0), body)
	for i in 3:
		_box(root, Vector3(0.012, 0.025, 0.012), Vector3(0.047, 0.02, -0.05 + i * 0.05), cell)
	# Over barrel + under mag tube, joined by a front clamp
	_cyl_z(root, 0.027, 0.46, Vector3(0, 0.035, -0.42), body)
	_cyl_z(root, 0.024, 0.40, Vector3(0, -0.025, -0.38), panel)
	_box(root, Vector3(0.07, 0.10, 0.03), Vector3(0, 0.005, -0.60), body)
	# Wide muzzle brake + glowing bead sight
	_cyl_z(root, 0.042, 0.07, Vector3(0, 0.035, -0.68), panel)
	_box(root, Vector3(0.014, 0.014, 0.014), Vector3(0, 0.075, -0.66), cell)
	# Ribbed wooden pump
	_box(root, Vector3(0.085, 0.075, 0.15), Vector3(0, -0.025, -0.40), wood)
	for i in 3:
		_box(root, Vector3(0.088, 0.078, 0.012), Vector3(0, -0.025, -0.345 - i * 0.05), rubber)
	# Accent spine along the barrel
	_box(root, Vector3(0.014, 0.012, 0.36), Vector3(0, 0.068, -0.40), accent)
	# Wood stock with rubber butt pad + grip swell
	var stock := _box(root, Vector3(0.07, 0.10, 0.22), Vector3(0, -0.025, 0.24), wood)
	stock.rotation.x = 0.12
	_box(root, Vector3(0.074, 0.105, 0.03), Vector3(0, -0.04, 0.345), rubber)
	_box(root, Vector3(0.06, 0.11, 0.09), Vector3(0, -0.07, 0.12), wood)

static func _gun_smg(root: Node3D, body: Material, panel: Material,
		rubber: Material, accent: Material, cell: Material) -> void:
	# Stubby receiver with side accent slashes
	_box(root, Vector3(0.08, 0.12, 0.30), Vector3(0, 0, -0.02), body)
	_box(root, Vector3(0.084, 0.05, 0.16), Vector3(0, 0.01, -0.06), panel)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			_box(root, Vector3(0.006, 0.05, 0.014), Vector3(side * 0.043, 0.0, -0.12 + i * 0.06), accent)
	# Short barrel + fat suppressor can with glowing ring
	_cyl_z(root, 0.018, 0.10, Vector3(0, 0.015, -0.21), body)
	_cyl_z(root, 0.032, 0.18, Vector3(0, 0.015, -0.33), rubber)
	_cyl_z(root, 0.034, 0.016, Vector3(0, 0.015, -0.40), cell)
	# Oversized translucent energy mag — the SMG's signature
	var mag := _box(root, Vector3(0.05, 0.20, 0.075), Vector3(0, -0.165, -0.05), cell)
	mag.rotation.x = 0.10
	var mag_frame := _box(root, Vector3(0.056, 0.21, 0.02), Vector3(0, -0.165, -0.085), body)
	mag_frame.rotation.x = 0.10
	# Mini red-dot sight
	_box(root, Vector3(0.045, 0.04, 0.04), Vector3(0, 0.085, -0.04), body)
	_box(root, Vector3(0.034, 0.028, 0.006), Vector3(0, 0.09, -0.058), cell)
	# Skeleton wire stock (two rods + butt plate)
	for y: float in [0.03, -0.03]:
		_box(root, Vector3(0.014, 0.014, 0.18), Vector3(0, y, 0.21), panel)
	_box(root, Vector3(0.05, 0.09, 0.02), Vector3(0, 0.0, 0.30), rubber)
	# Grip
	var grip := _box(root, Vector3(0.046, 0.11, 0.055), Vector3(0, -0.10, 0.08), rubber)
	grip.rotation.x = -0.25

static func _gun_sniper(root: Node3D, body: Material, panel: Material,
		rubber: Material, accent: Material, cell: Material) -> void:
	# Long slab body with accent racing stripe
	_box(root, Vector3(0.07, 0.10, 0.46), Vector3(0, 0, -0.12), body)
	_box(root, Vector3(0.074, 0.018, 0.40), Vector3(0, 0.02, -0.12), accent)
	# Fluted barrel: tube + thin accent flutes + boxy muzzle brake
	_cyl_z(root, 0.020, 0.40, Vector3(0, 0.015, -0.55), body)
	for side: float in [-1.0, 1.0]:
		_box(root, Vector3(0.006, 0.006, 0.32), Vector3(side * 0.020, 0.015, -0.53), panel)
	_box(root, Vector3(0.055, 0.05, 0.09), Vector3(0, 0.015, -0.77), panel)
	_box(root, Vector3(0.07, 0.012, 0.06), Vector3(0, 0.015, -0.77), accent)
	# Big scope: tube + flared ends, glowing objective lens, two mounts
	_cyl_z(root, 0.032, 0.24, Vector3(0, 0.125, -0.05), body)
	_cyl_z(root, 0.042, 0.045, Vector3(0, 0.125, -0.18), body)
	_cyl_z(root, 0.038, 0.04, Vector3(0, 0.125, 0.08), body)
	_cyl_z(root, 0.030, 0.012, Vector3(0, 0.125, -0.197), cell)
	_box(root, Vector3(0.024, 0.05, 0.03), Vector3(0, 0.075, -0.12), panel)
	_box(root, Vector3(0.024, 0.05, 0.03), Vector3(0, 0.075, 0.02), panel)
	# Bolt handle (right side), magazine, grip
	var bolt := _cyl(root, 0.010, 0.07, Vector3(0.055, 0.01, 0.06), panel)
	bolt.rotation.z = PI / 2
	_sphere(root, 0.016, Vector3(0.09, 0.01, 0.06), panel)
	_box(root, Vector3(0.05, 0.10, 0.10), Vector3(0, -0.12, -0.10), panel)
	_box(root, Vector3(0.054, 0.05, 0.02), Vector3(0, -0.11, -0.105), cell)
	var grip := _box(root, Vector3(0.05, 0.12, 0.06), Vector3(0, -0.10, 0.14), rubber)
	grip.rotation.x = -0.35
	# Thumbhole stock with cheek riser + butt pad
	var stock := _box(root, Vector3(0.06, 0.09, 0.20), Vector3(0, -0.01, 0.30), body)
	stock.rotation.x = 0.10
	_box(root, Vector3(0.062, 0.035, 0.12), Vector3(0, 0.055, 0.28), rubber)
	_box(root, Vector3(0.064, 0.095, 0.025), Vector3(0, -0.03, 0.40), rubber)
	# Folded bipod legs hugging the barrel
	for side: float in [-1.0, 1.0]:
		var leg := _box(root, Vector3(0.012, 0.012, 0.10), Vector3(side * 0.016, -0.005, -0.56), panel)
		leg.rotation.x = 0.35

static func _cyl_z(parent: Node3D, radius: float, length: float, pos: Vector3,
		mat: Material) -> MeshInstance3D:
	var mi := _cyl(parent, radius, length, pos, mat)
	mi.rotation.x = PI / 2
	return mi
