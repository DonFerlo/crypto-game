class_name NetMsg
extends RefCounted
## Wire formats. Phase 1 uses plain Variant arrays over Godot RPC; manual
## byte packing only becomes worth it once bandwidth actually hurts.

enum Evt { FIRED, HIT, DEATH, SCORE, PHASE, RESULT, PICKUP, OPPONENT_LEFT,
	# Battle royale (BR-3):
	BR_PHASE,     # [zone_phase, shrinking]
	ELIMINATED,   # [victim_slot, killer_slot, placement, alive_count]
	LOOT_TAKEN,   # [loot_id]
	LOOT_DROP,    # [loot_id, weapon, rarity, pos]
	BR_RESULT,    # [winner_slot, placements: Array of slots, eliminated-first]
}

# Input button bitfield
const BTN_JUMP := 1
const BTN_SPRINT := 2
const BTN_CROUCH := 4
const BTN_AIM := 8
const BTN_FIRE := 16
const BTN_RELOAD := 32
const BTN_SHIELD := 64
const BTN_HEAL := 128
const SLOT_SHIFT := 8  # bits 8+: requested weapon slot + 1 (0 = no request)

# Snapshot player flags
const F_CROUCH := 1
const F_AIM := 2
const F_SPRINT := 4
const F_DEAD := 8

static func buttons_from_input(weapons: WeaponManager) -> int:
	## Gathered on the client's own machine each physics tick.
	var b := 0
	if Input.is_action_pressed("jump"):
		b |= BTN_JUMP
	if Input.is_action_pressed("sprint"):
		b |= BTN_SPRINT
	if Input.is_action_pressed("crouch"):
		b |= BTN_CROUCH
	if Input.is_action_pressed("aim") and weapons.can_ads():
		b |= BTN_AIM
	if Input.is_action_pressed("fire"):
		b |= BTN_FIRE
	if Input.is_action_pressed("reload"):
		b |= BTN_RELOAD
	if Input.is_action_pressed("use_shield"):
		b |= BTN_SHIELD
	if Input.is_action_pressed("use_heal"):
		b |= BTN_HEAL
	for i in 4:
		if Input.is_action_pressed("slot_%d" % (i + 1)):
			b |= (i + 1) << SLOT_SHIFT
			break
	return b

static func pack_input(seq: int, mv: Vector2, yaw: float, pitch: float, buttons: int) -> Array:
	return [seq, mv, yaw, pitch, buttons]

static func pack_player(p: DuelPlayer) -> Array:
	var flags := 0
	if p.intent_crouch:
		flags |= F_CROUCH
	if p.intent_aim:
		flags |= F_AIM
	if p.intent_sprint:
		flags |= F_SPRINT
	if not p.alive:
		flags |= F_DEAD
	return [p.global_position, p.velocity, p.look_yaw, p.look_pitch, flags,
		p.health, p.shield, p.weapons.current, p.weapons.mag_ammo(),
		p.weapons.reserve_ammo(), p.shield_potions, p.heal_kits]

static func apply_player(p: DuelPlayer, d: Array) -> void:
	## Used for puppets and for server corrections of the predicted body.
	p.global_position = d[0]
	p.velocity = d[1]
	apply_player_state(p, d)

static func apply_player_state(p: DuelPlayer, d: Array) -> void:
	## Authoritative non-positional state (always applied, even when the
	## client keeps its own predicted transform).
	var flags: int = d[4]
	p.intent_crouch = flags & F_CROUCH != 0
	p.intent_aim = flags & F_AIM != 0
	p.intent_sprint = flags & F_SPRINT != 0
	p.alive = flags & F_DEAD == 0
	p.health = d[5]
	p.shield = d[6]
	if p.weapons.current != d[7]:
		p.weapons.switch_to(d[7])
	p.weapons.mags[p.weapons.current] = d[8]
	p.weapons.reserves[p.weapons.current] = d[9]
	p.shield_potions = d[10]
	p.heal_kits = d[11]
