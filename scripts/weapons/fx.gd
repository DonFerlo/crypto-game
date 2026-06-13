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

## Tracer: a bright bolt that travels muzzle -> impact, over a faint beam
## that marks the full path for one frame. Reads as a projectile even though
## damage is hitscan.
static func tracer(root: Node, from: Vector3, to: Vector3, color: Color) -> void:
	var dist := from.distance_to(to)
	if dist < 0.5:
		return
	var aim_up := Vector3.UP if absf(from.direction_to(to).y) < 0.99 else Vector3.RIGHT
	# Faint full-length beam, gone almost instantly
	var beam := MeshInstance3D.new()
	var beam_mesh := BoxMesh.new()
	beam_mesh.size = Vector3(0.012, 0.012, dist)
	beam.mesh = beam_mesh
	beam.material_override = _emissive(Color(color, 0.35), 2.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	beam.global_position = (from + to) * 0.5
	beam.look_at(to, aim_up)
	var btw := beam.create_tween()
	btw.tween_property(beam.material_override, "albedo_color:a", 0.0, 0.05)
	btw.tween_callback(beam.queue_free)
	# Traveling bolt: hot white core inside a colored glow shell
	var bolt := MeshInstance3D.new()
	var core := BoxMesh.new()
	var bolt_len := minf(2.2, dist * 0.6)
	core.size = Vector3(0.02, 0.02, bolt_len)
	bolt.mesh = core
	bolt.material_override = _emissive(Color(1.0, 1.0, 0.95), 8.0)
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shell := MeshInstance3D.new()
	var shell_mesh := BoxMesh.new()
	shell_mesh.size = Vector3(0.06, 0.06, bolt_len * 1.05)
	shell.mesh = shell_mesh
	shell.material_override = _emissive(Color(color, 0.45), 5.0)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.add_child(shell)
	root.add_child(bolt)
	bolt.global_position = from
	bolt.look_at(to, aim_up)
	var flight := dist / 160.0  # fast enough to feel instant, slow enough to see
	var tw := bolt.create_tween()
	tw.tween_property(bolt, "global_position", to, flight)
	tw.tween_callback(bolt.queue_free)

## Muzzle flash: omni light + hot core + 4-point emissive star that pops and
## collapses in ~3 frames.
static func muzzle_flash(root: Node, at: Vector3, color: Color) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 5.0
	light.omni_range = 5.0
	root.add_child(light)
	light.global_position = at
	var pivot := Node3D.new()
	root.add_child(pivot)
	pivot.global_position = at
	pivot.rotation.z = randf() * TAU
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	core.mesh = sm
	core.material_override = _emissive(Color(1.0, 0.95, 0.7), 9.0)
	pivot.add_child(core)
	var petal_mat := _emissive(Color(color.lerp(Color(1.0, 0.9, 0.5), 0.5), 0.9), 6.0)
	for i in 4:
		var petal := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.035, 0.30, 0.035)
		petal.mesh = pm
		petal.material_override = petal_mat
		petal.position = Vector3(0, 0.15, 0).rotated(Vector3.BACK, i * TAU / 4.0)
		petal.rotation.z = i * TAU / 4.0
		pivot.add_child(petal)
	var tw := light.create_tween()
	tw.set_parallel(true)
	tw.tween_property(light, "light_energy", 0.0, 0.06)
	tw.tween_property(pivot, "scale", Vector3.ONE * 0.05, 0.07) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(light.queue_free)
	tw.chain().tween_callback(pivot.queue_free)

## Ejected shell casing: arcs out to the shooter's right and fades.
static func shell_casing(root: Node, at: Vector3, aim_dir: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.02, 0.02, 0.05)
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.65, 0.25)
	m.metallic = 0.9
	m.roughness = 0.3
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = at
	var right := aim_dir.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	var toss := right * randf_range(0.4, 0.7) + Vector3(0, randf_range(0.25, 0.4), 0)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_position", at + toss, 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(mi, "global_position:y", at.y + toss.y - 0.5, 0.3) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(mi, "rotation", Vector3(randf() * 6.0, randf() * 6.0, 0), 0.45)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.2).set_delay(0.3)
	tw.chain().tween_callback(mi.queue_free)

## Impact: sparks burst from the surface + a glowing scorch ring that fades.
static func impact_spark(root: Node, at: Vector3, normal: Vector3) -> void:
	var parts := CPUParticles3D.new()
	parts.one_shot = true
	parts.amount = 12
	parts.lifetime = 0.35
	parts.explosiveness = 1.0
	parts.direction = normal
	parts.spread = 40.0
	parts.initial_velocity_min = 2.5
	parts.initial_velocity_max = 6.0
	parts.gravity = Vector3(0, -9, 0)
	parts.scale_amount_min = 0.5
	parts.scale_amount_max = 1.0
	parts.mesh = _spark_mesh(Color(1.0, 0.8, 0.4))
	root.add_child(parts)
	parts.global_position = at + normal * 0.02
	parts.emitting = true
	root.get_tree().create_timer(0.6).timeout.connect(parts.queue_free)
	# Scorch glow ring flush with the surface
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.03
	tm.outer_radius = 0.06
	ring.mesh = tm
	ring.material_override = _emissive(Color(1.0, 0.7, 0.3, 0.8), 4.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	ring.global_position = at + normal * 0.03
	var ring_up := Vector3.UP if absf(normal.y) < 0.99 else Vector3.RIGHT
	ring.basis = Basis.looking_at(normal, ring_up) * Basis(Vector3.RIGHT, PI / 2)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 2.5, 0.25)
	tw.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.25)
	tw.chain().tween_callback(ring.queue_free)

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

## Death burst: an upward shower of team-colored sparks + a quick light flash
## and an expanding ground ring. Kill confirmation that reads from range.
static func death_burst(root: Node, at: Vector3, color: Color) -> void:
	var parts := CPUParticles3D.new()
	parts.one_shot = true
	parts.amount = 22
	parts.lifetime = 0.6
	parts.explosiveness = 0.95
	parts.direction = Vector3.UP
	parts.spread = 70.0
	parts.initial_velocity_min = 3.0
	parts.initial_velocity_max = 7.0
	parts.gravity = Vector3(0, -10, 0)
	parts.scale_amount_min = 0.7
	parts.scale_amount_max = 1.4
	parts.mesh = _spark_mesh(color)
	root.add_child(parts)
	parts.global_position = at + Vector3(0, 0.9, 0)
	parts.emitting = true
	root.get_tree().create_timer(1.0).timeout.connect(parts.queue_free)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 4.0
	light.omni_range = 6.0
	root.add_child(light)
	light.global_position = at + Vector3(0, 1.0, 0)
	var ltw := light.create_tween()
	ltw.tween_property(light, "light_energy", 0.0, 0.4)
	ltw.tween_callback(light.queue_free)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.2
	tm.outer_radius = 0.35
	ring.mesh = tm
	ring.material_override = _emissive(Color(color, 0.9), 4.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.rotation.x = PI / 2
	root.add_child(ring)
	ring.global_position = at + Vector3(0, 0.1, 0)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 4.0, 0.4)
	tw.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(ring.queue_free)

## Pickup collect: a tight upward sparkle puff + a rising ring in the item's
## color. Cheap, ~0.4s.
static func pickup_burst(root: Node, at: Vector3, color: Color) -> void:
	var parts := CPUParticles3D.new()
	parts.one_shot = true
	parts.amount = 14
	parts.lifetime = 0.5
	parts.explosiveness = 1.0
	parts.direction = Vector3.UP
	parts.spread = 35.0
	parts.initial_velocity_min = 2.0
	parts.initial_velocity_max = 4.0
	parts.gravity = Vector3(0, -3, 0)
	parts.mesh = _spark_mesh(color)
	root.add_child(parts)
	parts.global_position = at + Vector3(0, 0.6, 0)
	parts.emitting = true
	root.get_tree().create_timer(0.7).timeout.connect(parts.queue_free)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.25
	tm.outer_radius = 0.38
	ring.mesh = tm
	ring.material_override = _emissive(Color(color, 0.85), 3.5)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.rotation.x = PI / 2
	root.add_child(ring)
	ring.global_position = at + Vector3(0, 0.3, 0)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "global_position:y", at.y + 1.3, 0.45)
	tw.tween_property(ring, "scale", Vector3.ONE * 1.8, 0.45)
	tw.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(ring.queue_free)

## Shield break: a ring of flat shards bursting outward at chest height when a
## player's shield is depleted. Reads as "their shield just popped".
static func shield_shatter(root: Node, at: Vector3, color := Color(0.3, 0.6, 1.0)) -> void:
	var parts := CPUParticles3D.new()
	parts.one_shot = true
	parts.amount = 16
	parts.lifetime = 0.5
	parts.explosiveness = 1.0
	parts.spread = 180.0
	parts.initial_velocity_min = 2.5
	parts.initial_velocity_max = 5.0
	parts.gravity = Vector3(0, -4, 0)
	parts.angular_velocity_min = -360.0
	parts.angular_velocity_max = 360.0
	var shard := BoxMesh.new()
	shard.size = Vector3(0.12, 0.12, 0.02)
	shard.material = _emissive(Color(color, 0.85), 3.5)
	parts.mesh = shard
	root.add_child(parts)
	parts.global_position = at
	parts.emitting = true
	root.get_tree().create_timer(0.7).timeout.connect(parts.queue_free)
	# Brief expanding shell to sell the "bubble pop"
	var shell := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	shell.mesh = sm
	shell.material_override = _emissive(Color(color, 0.4), 2.5)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shell)
	shell.global_position = at
	var tw := shell.create_tween()
	tw.set_parallel(true)
	tw.tween_property(shell, "scale", Vector3.ONE * 2.2, 0.25)
	tw.tween_property(shell.material_override, "albedo_color:a", 0.0, 0.25)
	tw.chain().tween_callback(shell.queue_free)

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
