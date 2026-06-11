class_name MapBase
extends Node3D
## Shared helpers for procedurally built arenas. Subclasses build geometry in
## _ready() and fill spawn_points / waypoints.

var spawn_points: Array[Transform3D] = []
var waypoints: Array[Vector3] = []

static func mat(color: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m

static func glow(color: Color, energy := 2.5) -> StandardMaterial3D:
	var m := mat(color, 0.4)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

func solid_box(size: Vector3, pos: Vector3, material: Material, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.position = pos
	body.rotation.y = yaw
	return body

func deco_box(size: Vector3, pos: Vector3, material: Material, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	add_child(mi)
	mi.position = pos
	mi.rotation.y = yaw
	return mi

func neon_sign(text: String, pos: Vector3, color: Color, size := 220, yaw := 0.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.01
	label.modulate = color
	label.outline_size = 18
	label.outline_modulate = Color(color, 0.35)
	label.double_sided = false
	add_child(label)
	label.position = pos
	label.rotation.y = yaw
	return label

func add_spawn(pos: Vector3, face_toward: Vector3) -> void:
	var t := Transform3D.IDENTITY
	t.origin = pos
	var dir := face_toward - pos
	t.basis = Basis(Vector3.UP, atan2(-dir.x, -dir.z))
	spawn_points.append(t)

func setup_environment(env: Environment, sun_color := Color(0.8, 0.85, 1.0),
		sun_energy := 0.6, sun_angle := Vector3(-0.9, -0.6, -0.4)) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.15
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	if sun_energy > 0.0:
		var sun := DirectionalLight3D.new()
		sun.light_color = sun_color
		sun.light_energy = sun_energy
		sun.shadow_enabled = true
		add_child(sun)
		sun.look_at_from_position(Vector3.ZERO - sun_angle * 30.0, Vector3.ZERO, Vector3.UP)
