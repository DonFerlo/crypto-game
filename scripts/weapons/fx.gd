class_name FX
extends RefCounted
## Cheap one-shot visual/audio effects spawned into the scene tree.

static func _emissive(color: Color, energy := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

static func tracer(root: Node, from: Vector3, to: Vector3, color: Color) -> void:
	var dist := from.distance_to(to)
	if dist < 0.5:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.025, 0.025, dist)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _emissive(color, 5.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at(to, Vector3.UP if absf(from.direction_to(to).y) < 0.99 else Vector3.RIGHT)
	var tw := mi.create_tween()
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.08)
	tw.tween_callback(mi.queue_free)

static func muzzle_flash(root: Node, at: Vector3, color: Color) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 4.0
	light.omni_range = 4.0
	root.add_child(light)
	light.global_position = at
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	mi.mesh = sm
	mi.material_override = _emissive(Color(1.0, 0.9, 0.5), 8.0)
	root.add_child(mi)
	mi.global_position = at
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.06)
	tw.tween_callback(light.queue_free)
	tw.tween_callback(mi.queue_free)

static func impact_spark(root: Node, at: Vector3, normal: Vector3) -> void:
	var parts := CPUParticles3D.new()
	parts.one_shot = true
	parts.amount = 10
	parts.lifetime = 0.3
	parts.explosiveness = 1.0
	parts.direction = normal
	parts.spread = 35.0
	parts.initial_velocity_min = 2.0
	parts.initial_velocity_max = 5.0
	parts.gravity = Vector3(0, -9, 0)
	parts.mesh = _spark_mesh(Color(1.0, 0.8, 0.4))
	root.add_child(parts)
	parts.global_position = at + normal * 0.02
	parts.emitting = true
	root.get_tree().create_timer(0.6).timeout.connect(parts.queue_free)

static func blood_puff(root: Node, at: Vector3, headshot: bool) -> void:
	var parts := CPUParticles3D.new()
	parts.one_shot = true
	parts.amount = 14 if headshot else 8
	parts.lifetime = 0.35
	parts.explosiveness = 1.0
	parts.spread = 180.0
	parts.initial_velocity_min = 1.5
	parts.initial_velocity_max = 3.5
	parts.gravity = Vector3(0, -6, 0)
	parts.mesh = _spark_mesh(Color(1.0, 0.25, 0.2))
	root.add_child(parts)
	parts.global_position = at
	parts.emitting = true
	root.get_tree().create_timer(0.7).timeout.connect(parts.queue_free)

static func _spark_mesh(color: Color) -> Mesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.04, 0.04, 0.04)
	mesh.material = _emissive(color, 4.0)
	return mesh

static func damage_number(root: Node, at: Vector3, dmg: float, headshot: bool) -> void:
	var label := Label3D.new()
	label.text = str(int(round(dmg)))
	label.font_size = 64 if headshot else 48
	label.modulate = Color(1.0, 0.85, 0.2) if headshot else Color.WHITE
	label.outline_size = 10
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.004
	root.add_child(label)
	label.global_position = at + Vector3(randf_range(-0.2, 0.2), 0.25, randf_range(-0.2, 0.2))
	var tw := label.create_tween()
	tw.set_parallel(true)
	tw.tween_property(label, "global_position:y", label.global_position.y + 0.9, 0.6)
	tw.tween_property(label, "modulate:a", 0.0, 0.6).set_delay(0.15)
	tw.chain().tween_callback(label.queue_free)

static func play_2d(node: Node, path: String, volume_db := 0.0) -> void:
	if not ResourceLoader.exists(path):
		return
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = volume_db
	p.bus = &"SFX"
	node.get_tree().current_scene.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
