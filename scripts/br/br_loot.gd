class_name BrLoot
extends RefCounted
## Seeded loot rolls (spec §5): same seed -> same table on every peer, so
## BR-3 only ever ships one int over the wire.

const KIND_WEAPON := 0
const KIND_AMMO := 1
const KIND_HEAL := 2
const KIND_SHIELD := 3
const RARITY_COLORS := [Color(0.85, 0.88, 0.9), Color(0.2, 0.8, 1.0),
	Color(0.6, 0.3, 1.0)]

## Returns one {kind, weapon, rarity} per spawn point.
static func roll_table(spawn_points: Array[Vector3], seed_val: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var table: Array = []
	for _p in spawn_points:
		var roll := rng.randf()
		if roll < 0.45:
			var r := rng.randf()
			table.append({"kind": KIND_WEAPON, "weapon": rng.randi_range(0, 3),
				"rarity": 2 if r > 0.92 else (1 if r > 0.6 else 0)})
		elif roll < 0.65:
			table.append({"kind": KIND_AMMO, "weapon": -1, "rarity": 0})
		elif roll < 0.85:
			table.append({"kind": KIND_HEAL, "weapon": -1, "rarity": 0})
		else:
			table.append({"kind": KIND_SHIELD, "weapon": -1, "rarity": 0})
	return table
