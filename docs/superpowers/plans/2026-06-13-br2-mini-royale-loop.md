# BR-2: Mini Royale Loop (offline) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** the full offline Mini Royale loop on Neon Basin — zone, loot/2-slot
inventory with rarity, BR bots, placement/spectate, playable solo-vs-7-bots —
per spec §5/§6/§7/§11/§13 (BR-2).

**Architecture:** `BrConfig` (variant parameters) + `BrZone` (server-owned
shrink state, pure logic + optional visual) + BR inventory mode inside
`WeaponManager` (owned/rarity flags over the existing 4-weapon arrays, no
restructure) + `LootPickup` (one-shot Area3D, seeded contents) +
`BrBotBrain` (strategy FSM over BotBrain-style combat micro, navmesh paths) +
`BrMatchManager` (offline match flow + BrHud + spectate). Headless
`br_sim_test` runs 8 bots at `Engine.time_scale = 4` and asserts one winner
inside the timetable.

**Tech Stack:** Godot 4.6 GDScript, NavigationServer3D paths, scene-based
headless tests.

---

## File structure

| File | Responsibility |
|---|---|
| `scripts/br/br_config.gd` (create) | variant parameters: map, player cap, zone timetable, drop height |
| `scripts/br/br_zone.gd` (create) | zone state machine + 1 Hz damage tick + wall visual |
| `scripts/br/loot_pickup.gd` (create) | one-shot ground loot (weapon/ammo/heal/shield, rarity) |
| `scripts/br/br_loot.gd` (create) | seeded contents roll for a map's spawn points |
| `scripts/br/br_bot_brain.gd` (create) | BR bot: drop → loot → rotate → combat → recover |
| `scripts/br/br_match_manager.gd` (create) | offline match flow, placement, spectate, BrHud |
| `scripts/br/br_hud.gd` (create) | alive/kills/zone timer, death+placement, victory |
| `scripts/weapons/weapon_manager.gd` (modify) | BR inventory mode: owned/rarity, pickup/drop |
| `scripts/player/player.gd` (modify) | hide gun when unarmed |
| `scripts/ui/main_menu.gd` (modify) | MINI ROYALE entry button |
| `scenes/br_match.tscn` (create) | BrMatchManager scene |
| `tests/br_loop_test.gd/.tscn` (create) | headless: zone math, inventory mode, loot roll |
| `tests/br_sim_test.gd/.tscn` (create) | headless: 8 bots → one winner inside timetable |

Out of scope (BR-3/4): networking, snapshots, stake flow, bot backfill UI,
minimap, reconnect. Spectate v1 = cycle alive fighters with click.

---

### Task 1: BrConfig + BrZone logic (+ test)

`BrZone` is pure state: `{center, radius, next_center, next_radius}` advanced
by a phase table `[wait, shrink, end_radius, dps]`. Damage is a 1 Hz tick on
out-of-zone fighters. The visual wall is only built when `visual = true`
(sim/headless skips it).

**Files:** create `scripts/br/br_config.gd`, `scripts/br/br_zone.gd`,
`tests/br_loop_test.gd/.tscn`.

- [ ] Write `br_config.gd`:

```gdscript
class_name BrConfig
extends RefCounted
## Variant parameters (spec §1/§6). One mode, two configs.

var map_size := 200.0
var max_players := 8
var drop_height := 150.0
## Per phase: [wait s, shrink s, end radius m, damage/s]
var zone_table: Array = [
	[35.0, 40.0, 70.0, 1.0],
	[25.0, 35.0, 40.0, 3.0],
	[20.0, 30.0, 18.0, 6.0],
	[15.0, 25.0, 0.0, 12.0],
]

static func mini() -> BrConfig:
	return BrConfig.new()  # defaults ARE the mini config
```

- [ ] Write `br_zone.gd`:

```gdscript
class_name BrZone
extends Node3D
## Shrinking storm circle (spec §6). Owns center/radius interpolation and a
## 1 Hz damage tick on fighters outside; optionally renders the wall.

signal phase_changed(phase: int, shrinking: bool)

var config: BrConfig
var fighters: Array[DuelPlayer] = []
var visual := false
var rng_seed := 0

var center: Vector3
var radius: float
var next_center: Vector3
var next_radius: float
var phase := 0
var shrinking := false
var phase_time_left := 0.0
var finished := false

var _rng := RandomNumberGenerator.new()
var _damage_accum := 0.0
var _wall: MeshInstance3D

func start(p_config: BrConfig, p_seed: int) -> void:
	config = p_config
	_rng.seed = p_seed
	center = Vector3.ZERO
	radius = config.map_size * 0.71  # circumscribes the playable square
	phase = 0
	_begin_wait()
	if visual:
		_build_wall()

func _begin_wait() -> void:
	if phase >= config.zone_table.size():
		finished = true
		return
	shrinking = false
	phase_time_left = config.zone_table[phase][0]
	next_radius = config.zone_table[phase][2]
	next_center = _roll_next_center()
	phase_changed.emit(phase, false)

func _roll_next_center() -> Vector3:
	var max_off := maxf(radius - next_radius, 0.0)
	var ang := _rng.randf() * TAU
	var r := _rng.randf() * max_off * 0.8
	var c := center + Vector3(cos(ang) * r, 0, sin(ang) * r)
	var lim := config.map_size * 0.5 - next_radius * 0.3
	c.x = clampf(c.x, -lim, lim)
	c.z = clampf(c.z, -lim, lim)
	return c

func _physics_process(delta: float) -> void:
	if finished or not config:
		return
	phase_time_left -= delta
	if shrinking:
		var dur: float = config.zone_table[phase][1]
		var t := clampf(1.0 - phase_time_left / dur, 0.0, 1.0)
		radius = lerpf(_shrink_from_r, next_radius, t)
		center = _shrink_from_c.lerp(next_center, t)
		if phase_time_left <= 0.0:
			phase += 1
			_begin_wait()
	elif phase_time_left <= 0.0:
		shrinking = true
		_shrink_from_r = radius
		_shrink_from_c = center
		phase_time_left = config.zone_table[phase][1]
		phase_changed.emit(phase, true)
	_tick_damage(delta)
	if visual and _wall:
		_wall.position = Vector3(center.x, 0, center.z)
		_wall.scale = Vector3(radius, 1, radius)

var _shrink_from_r := 0.0
var _shrink_from_c := Vector3.ZERO

func dps() -> float:
	return config.zone_table[mini(phase, config.zone_table.size() - 1)][3]

func is_outside(p: Vector3) -> bool:
	return Vector2(p.x - center.x, p.z - center.z).length() > radius

func _tick_damage(delta: float) -> void:
	_damage_accum += delta
	if _damage_accum < 1.0:
		return
	_damage_accum -= 1.0
	for f in fighters:
		if f.alive and is_outside(f.global_position):
			f.take_damage(dps(), null)

func _build_wall() -> void:
	_wall = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 90.0
	mesh.radial_segments = 96
	mesh.cap_top = false
	mesh.cap_bottom = false
	_wall.mesh = mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.45, 0.3, 1.0, 0.16)
	m.emission_enabled = true
	m.emission = Color(0.5, 0.3, 1.0)
	m.emission_energy_multiplier = 1.4
	_wall.material_override = m
	_wall.position = Vector3(center.x, 45.0 * 0 + 0.0, center.z)
	_wall.position.y = 45.0
	add_child(_wall)
```

(Note: wall y centered at half its height; position assignments above set
x/z from center then y — keep the final form `Vector3(center.x, 45.0, center.z)`.)

- [ ] Write `tests/br_loop_test.gd` (zone section; later tasks append):

```gdscript
extends Node3D
## Headless BR-2 logic checks: zone, inventory mode, loot roll.

var fails := 0

func _check(label: String, ok: bool) -> void:
	print("[br-loop] %s: %s" % [label, "ok" if ok else "FAIL"])
	if not ok:
		fails += 1

func _ready() -> void:
	await _test_zone()
	if fails == 0:
		print("[br-loop] PASS")
		get_tree().quit(0)
	else:
		print("[br-loop] FAIL (%d)" % fails)
		get_tree().quit(1)

func _test_zone() -> void:
	var zone := BrZone.new()
	add_child(zone)
	zone.start(BrConfig.mini(), 42)
	_check("zone starts covering map", zone.radius >= 140.0)
	# Fast-forward phase 1 wait + shrink via direct stepping
	var total := 0.0
	while not zone.finished and total < 300.0:
		zone._physics_process(1.0 / 60.0)
		total += 1.0 / 60.0
	_check("zone finishes inside table time (%.0fs)" % total,
		zone.finished and total < 230.0)
	_check("zone collapsed to zero", zone.radius < 1.0)
	# Damage tick: fighter outside loses health at dps
	var zone2 := BrZone.new()
	add_child(zone2)
	zone2.start(BrConfig.mini(), 7)
	var f := DuelPlayer.new()
	f.is_bot = true
	f.control_mode = DuelPlayer.ControlMode.DRIVEN
	add_child(f)
	f.global_position = Vector3(500, 0, 0)  # far outside
	f.shield = 0.0
	zone2.fighters = [f]
	for i in 61 * 3:
		zone2._physics_process(1.0 / 60.0)
	_check("zone ticks damage outside (hp=%.0f)" % f.health,
		f.health <= 100.0 - 3.0)
	f.queue_free()
```

(`.tscn` boilerplate identical to other tests.)

- [ ] Import, run, fix, commit `feat(br): BrConfig + BrZone shrink/damage logic`.

---

### Task 2: WeaponManager BR inventory mode

Owned/rarity flags over the existing arrays — duels keep all-owned behavior.

**Files:** modify `scripts/weapons/weapon_manager.gd`,
`scripts/player/player.gd`; extend `tests/br_loop_test.gd`.

- [ ] Add to `weapon_manager.gd` (state near the top):

```gdscript
## BR inventory (spec §5): in br_mode you own at most BR_SLOTS of the 4
## weapons; rarity scales damage. Duels leave br_mode false = all owned.
const BR_SLOTS := 2
const RARITY_DMG := [1.0, 1.1, 1.2]  # common/rare/epic
var br_mode := false
var owned := [true, true, true, true]
var rarity := [0, 0, 0, 0]
```

API (after `refill_all`):

```gdscript
func enter_br_mode() -> void:
	br_mode = true
	owned = [false, false, false, false]
	rarity = [0, 0, 0, 0]
	for i in defs.size():
		mags[i] = 0
		reserves[i] = 0
	ammo_changed.emit()

func has_weapon() -> bool:
	return not br_mode or owned[current]

func owned_count() -> int:
	var n := 0
	for o: bool in owned:
		if o:
			n += 1
	return n

## Take a weapon from loot. Returns the dropped [index, rarity] if a swap
## happened, [] otherwise.
func br_take_weapon(index: int, r: int) -> Array:
	var dropped: Array = []
	if owned[index]:
		rarity[index] = maxi(rarity[index], r)
	else:
		if owned_count() >= BR_SLOTS:
			dropped = [current, rarity[current]]
			owned[current] = false
			mags[current] = 0
			reserves[current] = 0
		owned[index] = true
		rarity[index] = r
		mags[index] = defs[index].mag
		reserves[index] = defs[index].reserve / 2
		switch_to(index, true)
	ammo_changed.emit()
	return dropped

func br_add_reserve() -> void:
	for i in defs.size():
		if owned[i]:
			reserves[i] = mini(reserves[i] + defs[i].mag * 2, defs[i].reserve)
	ammo_changed.emit()
```

- [ ] Gate the existing paths:
  - `switch_to(index, force := false)`: add `if br_mode and not owned[index]: return` (keep the existing self/range guards; `force` skips the `index == current` early-out after a swap).
  - `try_fire()`: after the move_state guard add `if br_mode and not owned[current]: return false`.
  - damage line in `_trace_shot`: multiply by `RARITY_DMG[rarity[current]]`.
  - `refill_all()`: in br_mode only refill owned weapons.

- [ ] `player.gd` `_refresh_gun()`: skip adding a gun mesh when
  `not weapons.has_weapon()` (and clear existing children as it already does).

- [ ] Extend `br_loop_test.gd` with `_test_inventory()` (called from _ready):

```gdscript
func _test_inventory() -> void:
	var p := DuelPlayer.new()
	p.is_bot = true
	p.control_mode = DuelPlayer.ControlMode.DRIVEN
	add_child(p)
	p.weapons.enter_br_mode()
	_check("br start unarmed", not p.weapons.has_weapon())
	_check("unarmed cannot fire", not p.weapons.try_fire())
	_check("take AR", p.weapons.br_take_weapon(0, 1).is_empty())
	_check("armed now", p.weapons.has_weapon() and p.weapons.current == 0)
	_check("take SMG", p.weapons.br_take_weapon(1, 0).is_empty())
	var dropped := p.weapons.br_take_weapon(3, 2)  # third weapon -> swap
	_check("third take swaps out current", dropped.size() == 2)
	_check("owned stays at 2", p.weapons.owned_count() == 2)
	_check("rarity upgrade keeps weapon",
		p.weapons.br_take_weapon(3, 2).is_empty() and p.weapons.rarity[3] == 2)
	p.queue_free()
```

- [ ] Run `br_loop_test` + `sim_test` (duel regression: br_mode defaults off),
  commit `feat(br): 2-slot BR inventory mode in WeaponManager`.

---

### Task 3: LootPickup + seeded loot roll

**Files:** create `scripts/br/loot_pickup.gd`, `scripts/br/br_loot.gd`;
extend `br_loop_test.gd`.

- [ ] `br_loot.gd` — deterministic contents per spawn point:

```gdscript
class_name BrLoot
extends RefCounted
## Seeded loot rolls (spec §5): same seed -> same table on every peer.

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
```

- [ ] `loot_pickup.gd` — one-shot Area3D; weapons auto-take when a slot is
  free, otherwise swap (drops the old gun back as loot); ammo/consumables
  walk-over (consumables respect the 3-cap):

```gdscript
class_name LootPickup
extends Area3D
## One-shot BR ground loot (spec §5). Auto-take on touch; weapon touch swaps
## when both slots are full (old weapon drops back here).

signal looted(by: DuelPlayer)

var kind := BrLoot.KIND_WEAPON
var weapon := 0
var rarity := 0
var fx_enabled := true

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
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
	var color: Color = BrLoot.RARITY_COLORS[rarity] if kind == BrLoot.KIND_WEAPON \
		else Pickup.COLORS.get(
			{BrLoot.KIND_AMMO: Pickup.Type.AMMO, BrLoot.KIND_HEAL: Pickup.Type.HEALTH,
			BrLoot.KIND_SHIELD: Pickup.Type.SHIELD}.get(kind, Pickup.Type.AMMO),
			Color.WHITE)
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
				_rebuild()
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

func _rebuild() -> void:
	for c in get_children():
		if c is MeshInstance3D:
			c.queue_free()
	if fx_enabled:
		_build_visual()
```

- [ ] Extend test: roll determinism (same seed twice → identical tables),
  loot touch grants weapon, swap leaves old weapon behind, consumable cap.
- [ ] Import + run + commit `feat(br): LootPickup + seeded loot tables`.

---

### Task 4: BrBotBrain

Self-contained FSM (DROP→LOOT→ROTATE→COMBAT→RECOVER) using
`NavigationServer3D.map_get_path` for movement and BotBrain-style combat
micro vs the nearest visible enemy. Difficulty from `GameState.bot_difficulty`.
Key behaviors: steer to a POI during DROP; in LOOT seek nearest `LootPickup`
until armed (then opportunistically); ROTATE toward `zone.next_center` when
outside or when shrink imminent; COMBAT vs nearest alive enemy with LOS
within 45 m; RECOVER when hp+shield < 45 and consumables held; glide handled
by `start_drop` physics (bot just steers `intent_move`).

**Files:** create `scripts/br/br_bot_brain.gd` (~200 lines, written at
execution time following BotBrain's combat micro: `_face_point`,
`_facing_close_enough`, aim error, bursts, edge guard reuse is fine to copy).

- [ ] Implement; smoke-check inside `br_sim_test` (Task 5) rather than a
  dedicated unit test — bot quality is judged by the sim + playtest.
- [ ] Commit `feat(br): BrBotBrain — drop/loot/rotate/combat FSM`.

---

### Task 5: BrMatchManager + br_sim_test (8 bots)

**Files:** create `scripts/br/br_match_manager.gd`, `scenes/br_match.tscn`,
`tests/br_sim_test.gd/.tscn`.

Match flow (offline): build NeonBasin → roll loot (random seed) and place
`LootPickup`s → spawn N fighters (`enter_br_mode()`, human slot 0 unless
`headless_bots_only`) → `start_drop` in a ring over center → zone starts
when all land (or 25 s cap) → eliminations recorded (no respawn; death loot
spawned at body) → last alive wins → placement screen. Spectate: on human
death, camera cycles alive bots on click.

`br_sim_test`: `headless_bots_only = true`, `Engine.time_scale = 4.0`,
asserts: exactly one winner, match ends within table time + 60 s margin,
prints slowest physics frame (perf canary).

- [ ] Implement manager + sim test; run sim until PASS (twice for flake
  confidence); commit `feat(br): offline BR match flow + 8-bot sim test`.

---

### Task 6: BrHud + spectate + menu entry + playtest

- [ ] `br_hud.gd` (UiKit style): top-right alive counter + kills, zone phase
  timer + "ZONE SHRINKING" banner, bottom inventory strip (2 slots + rarity
  tint + consumable counts), death screen (placement #N of 8, kills,
  SPECTATE / LEAVE), victory screen (#1 + kills + REPLAY / LEAVE).
- [ ] Spectate camera: orbit-follow an alive fighter; click cycles.
- [ ] `main_menu.gd`: MINI ROYALE button → `res://scenes/br_match.tscn`.
- [ ] Playtest solo vs 7 bots (windowed); fix glaring feel issues only.
- [ ] Full regression: `br_loop_test`, `br_sim_test`, `br_physics_test`,
  `br_map_test`, `sim_test`, `settings_test`; screenshot harness for the HUD
  (`/tmp/dv_br_hud.png` via F12? — simplest: extend br_shot with one in-match
  frame later; manual look is acceptable for BR-2).
- [ ] Commit `feat(br): Mini Royale playable — HUD, spectate, menu entry`.

---

## Done criteria (spec §13 BR-2)

- [ ] Solo human vs 7 bots Mini Royale start-to-finish in `br_match.tscn`
- [ ] `br_sim_test` (8 bots) passes repeatedly headless
- [ ] Duel mode untouched (`br_mode` defaults false; all duel tests pass)
