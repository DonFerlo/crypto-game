class_name LootPickup
extends Area3D
## One-shot BR ground loot (spec §5). Auto-take on touch; touching a weapon
## with both slots full swaps — the old gun drops back here as fresh loot.

signal looted(by: DuelPlayer)

var kind := BrLoot.KIND_WEAPON
var weapon := 0
var rarity := 0
var fx_enabled := true
## False on net clients: loot is a visual mirror; only the server grants it.
var interactive := true

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 if interactive else 0
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.9
	shape.height = 1.6
	col.shape = shape
	col.position = Vector3(0, 0.8, 0)
	add_child(col)
	body_entered.connect(_on_body)
	if fx_enabled:
		_build_visual()

func _build_visual() -> void:
	var color := Color.WHITE
	match kind:
		BrLoot.KIND_WEAPON:
			color = BrLoot.RARITY_COLORS[rarity]
		BrLoot.KIND_AMMO:
			color = Pickup.COLORS[Pickup.Type.AMMO]
		BrLoot.KIND_HEAL:
			color = Pickup.COLORS[Pickup.Type.HEALTH]
		BrLoot.KIND_SHIELD:
			color = Pickup.COLORS[Pickup.Type.SHIELD]
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.4, 0.4, 0.4)
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.8
	mi.material_override = m
	add_child(mi)
	mi.position = Vector3(0, 0.6, 0)
	mi.rotation.y = randf() * TAU
	var tw := mi.create_tween().set_loops()
	tw.tween_property(mi, "position:y", 0.85, 1.1) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(mi, "position:y", 0.6, 1.1) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _on_body(body: Node3D) -> void:
	if not body is DuelPlayer:
		return
	var p: DuelPlayer = body
	if not p.alive or not p.weapons.br_mode:
		return
	match kind:
		BrLoot.KIND_WEAPON:
			var dropped := p.weapons.br_take_weapon(weapon, rarity)
			if dropped.size() == 2:
				# Old gun stays here as fresh loot
				weapon = dropped[0]
				rarity = dropped[1]
				_rebuild_visual()
				looted.emit(p)
				return
		BrLoot.KIND_AMMO:
			if not p.weapons.has_weapon():
				return
			p.weapons.br_add_reserve()
		BrLoot.KIND_HEAL:
			if p.heal_kits >= 3:
				return
			p.heal_kits += 1
			p.items_changed.emit()
		BrLoot.KIND_SHIELD:
			if p.shield_potions >= 3:
				return
			p.shield_potions += 1
			p.items_changed.emit()
	looted.emit(p)
	queue_free()

func _rebuild_visual() -> void:
	for c in get_children():
		if c is MeshInstance3D:
			c.queue_free()
	if fx_enabled:
		_build_visual()

## Drop helper: a loose weapon at a body / swap site.
static func make_weapon(p_weapon: int, p_rarity: int, p_fx := true) -> LootPickup:
	var l := LootPickup.new()
	l.kind = BrLoot.KIND_WEAPON
	l.weapon = p_weapon
	l.rarity = p_rarity
	l.fx_enabled = p_fx
	return l
