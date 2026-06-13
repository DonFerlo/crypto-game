class_name Pickup
extends Area3D
## Timed arena pickup: floating item over a glowing pad. Taken on touch when
## useful, then respawns after a fixed, learnable timer (map-control staple).

enum Type { HEALTH, SHIELD, AMMO, OVERDRIVE }

const RESPAWN := {Type.HEALTH: 20.0, Type.SHIELD: 20.0, Type.AMMO: 15.0,
	Type.OVERDRIVE: 45.0}
const NAMES := {Type.HEALTH: "MEGA HEALTH", Type.SHIELD: "SHIELD CELL",
	Type.AMMO: "AMMO CACHE", Type.OVERDRIVE: "OVERDRIVE"}
const COLORS := {Type.HEALTH: Color(0.2, 0.95, 0.4), Type.SHIELD: Color(0.25, 0.55, 1.0),
	Type.AMMO: Color(1.0, 0.8, 0.2), Type.OVERDRIVE: Color(1.0, 0.2, 0.75)}

signal taken(by: DuelPlayer, type: Type)

var type := Type.HEALTH
var _item: Node3D
var _light: OmniLight3D
var _available := true
var _respawn_left := 0.0
var _spin := 0.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.0
	shape.height = 2.0
	col.shape = shape
	col.position = Vector3(0, 1.0, 0)
	add_child(col)
	body_entered.connect(_on_body)
	_build_visual()

func _build_visual() -> void:
	var color: Color = COLORS[type]
	# Pad ring
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.7
	tm.outer_radius = 0.95
	ring.mesh = tm
	ring.material_override = _glow_mat(color, 2.0)
	add_child(ring)
	ring.position = Vector3(0, 0.06, 0)
	ring.scale = Vector3(1, 0.25, 1)
	_light = OmniLight3D.new()
	_light.light_color = color
	_light.light_energy = 1.6
	_light.omni_range = 5.0
	add_child(_light)
	_light.position = Vector3(0, 1.2, 0)
	# Floating item
	_item = Node3D.new()
	add_child(_item)
	_item.position = Vector3(0, 1.1, 0)
	match type:
		Type.HEALTH:
			_item.add_child(_box(Vector3(0.62, 0.2, 0.2), _glow_mat(color, 2.5)))
			_item.add_child(_box(Vector3(0.2, 0.62, 0.2), _glow_mat(color, 2.5)))
		Type.SHIELD:
			var d := _box(Vector3(0.45, 0.45, 0.45), _glow_mat(color, 2.5))
			d.rotation.z = PI / 4
			_item.add_child(d)
		Type.AMMO:
			for o in [Vector3(-0.16, -0.1, 0), Vector3(0.16, -0.1, 0), Vector3(0, 0.18, 0)]:
				var b := _box(Vector3(0.26, 0.26, 0.26), _glow_mat(color, 2.2))
				b.position = o
				_item.add_child(b)
		Type.OVERDRIVE:
			var l := Label3D.new()
			l.text = "⚡"
			l.font_size = 220
			l.pixel_size = 0.004
			l.modulate = color
			l.outline_size = 16
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_item.add_child(l)

func _box(size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = m
	return mi

func _glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

func _process(delta: float) -> void:
	if _available:
		_spin += delta * 2.2
		_item.rotation.y = _spin
		_item.position.y = 1.1 + 0.15 * sin(_spin * 1.4)
	else:
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			_available = true
			_item.visible = true
			_light.light_energy = 1.6
			# Quick scale-pop so the respawn is noticeable
			_item.scale = Vector3.ONE * 0.2
			var tw := _item.create_tween()
			tw.tween_property(_item, "scale", Vector3.ONE, 0.25) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			# Re-trigger for anyone already standing on the pad
			for body in get_overlapping_bodies():
				_on_body(body)

func _on_body(body: Node3D) -> void:
	if not _available or not body is DuelPlayer:
		return
	var p: DuelPlayer = body
	if not p.alive or not _applies(p):
		return
	match type:
		Type.HEALTH:
			p.health = minf(p.max_health, p.health + 50.0)
			p.vitals_changed.emit()
		Type.SHIELD:
			p.shield = minf(p.max_shield, p.shield + 50.0)
			p.vitals_changed.emit()
		Type.AMMO:
			p.weapons.refill_all()
		Type.OVERDRIVE:
			p.start_overdrive(10.0)
	_available = false
	_respawn_left = RESPAWN[type]
	_item.visible = false
	_light.light_energy = 0.25
	FX.pickup_burst(get_tree().current_scene, global_position, COLORS[type])
	if not p.is_bot:
		var snd := "powerup" if type == Type.OVERDRIVE else "pickup"
		FX.play_2d(self, "res://audio/%s.wav" % snd)
	taken.emit(p, type)

func _applies(p: DuelPlayer) -> bool:
	match type:
		Type.HEALTH:
			return p.health < p.max_health - 0.5
		Type.SHIELD:
			return p.shield < p.max_shield - 0.5
		Type.AMMO:
			for i in p.weapons.mags.size():
				if p.weapons.reserves[i] < p.weapons.defs[i].reserve:
					return true
			return false
		_:
			return true
