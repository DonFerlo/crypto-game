# BR-1: Neon Basin + BrMapKit Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** the Mini Royale map (Neon Basin, ~200 m, 4 districts) built on a reusable
`BrMapKit`, plus the player physics BR needs (fall damage, skydive/glide drop-in)
and the harnesses to verify it — per
`docs/superpowers/specs/2026-06-13-battle-royale-mode-design.md` §2b/§3/§4/§13.

**Architecture:** `BrMapKit extends MapBase` adds BR-shared construction
(terrain, lethal water boundary, loot-spawn authoring, navmesh baking) and
parameterized district builders; `NeonBasin extends BrMapKit` composes four
districts. `DuelPlayer` gains a `MoveState` (NORMAL/DROPPING/GLIDING) and
opt-in fall damage — both behind flags so duels are untouched.

**Tech Stack:** Godot 4.6 GDScript (typed, tabs, `##` docs), procedural
code-built maps, `NavigationRegion3D` runtime bake, scene-based headless tests.

**Read first:** `CLAUDE.md` iron rules (especially: `$G --headless --import`
after every new `class_name` script, tests run as SCENES never `-s`),
`docs/superpowers/specs/2026-06-12-premium-3d-art-direction.md`, and
`scripts/maps/map_base.gd` (the existing construction kit you must reuse:
`solid_box`, `pbr_mat`, `window_mat`, `cover_low/mid/full`, `l_wall`,
`scatter_cover`, `stairway`, `container_prop`, `crate_prop`, `barrel_prop`,
`wall_light`, `neon_sign`, `hazard_stripe`, `antenna_prop`, `pipe_run`,
`column_prop`, `setup_environment`).

`$G` below means `/Applications/Godot.app/Contents/MacOS/Godot`.

---

## File structure

| File | Responsibility |
|---|---|
| `scripts/player/player.gd` (modify) | fall damage (flag-gated), drop/glide move states |
| `scripts/maps/br/br_map_kit.gd` (create) | BR map base: ground/water/boundary, loot-spawn authoring, navmesh bake, district builders |
| `scripts/maps/br/neon_basin.gd` (create) | Neon Basin: environment + composes 4 districts + loot spawns + navmesh |
| `tests/br_physics_test.gd/.tscn` (create) | headless: fall damage table + drop→glide→land state machine |
| `tests/br_map_test.gd/.tscn` (create) | headless: Neon Basin invariants (loot count, navmesh, grounded points) |
| `tests/br_shot.gd/.tscn` (create) | windowed: per-district fly-through PNGs + draw-call stats |
| `tests/br_roam.gd/.tscn` (create) | windowed/manual: skydive into Neon Basin and run around |

Spec items deferred (do NOT build now): zone, loot *contents*/rarity, 2-slot
inventory, bots, networking — those are BR-2/BR-3. Loot spawns here are
positions only. The boundary-water "grace warning" is BR-2 polish; in BR-1
water is simply lethal.

---

### Task 1: Fall damage (flag-gated) in DuelPlayer

Spec §4: above ~6 m falls damage scales with impact speed, capped at 70 so a
full-health player never dies to terrain; crouch held on landing halves it.
Gated by `fall_damage_enabled` (default `false`) so duels never change.

**Files:**
- Modify: `scripts/player/player.gd`
- Create: `tests/br_physics_test.gd`, `tests/br_physics_test.tscn`

- [ ] **Step 1: Write the failing test scene**

Create `tests/br_physics_test.gd`:

```gdscript
extends Node3D
## Headless BR physics check: fall-damage table + drop/glide state machine.
## Run as a SCENE: $G --headless --path . res://tests/br_physics_test.tscn

var fails := 0

func _ready() -> void:
	_build_ground()
	await _test_fall_damage()
	await _test_drop_glide()
	if fails == 0:
		print("[br-phys] PASS")
		get_tree().quit(0)
	else:
		print("[br-phys] FAIL (%d)" % fails)
		get_tree().quit(1)

func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(400, 1, 400)
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.position = Vector3(0, -0.5, 0)

func _make_player() -> DuelPlayer:
	var p := DuelPlayer.new()
	p.is_bot = true
	p.control_mode = DuelPlayer.ControlMode.DRIVEN
	add_child(p)
	return p

func _check(label: String, ok: bool) -> void:
	print("[br-phys] %s: %s" % [label, "ok" if ok else "FAIL"])
	if not ok:
		fails += 1

## Drop a player from `h` meters, wait for landing, return damage taken.
func _drop_from(p: DuelPlayer, h: float, crouch := false) -> float:
	p.health = p.max_health
	p.shield = 0.0
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(randf_range(-50, 50), h, randf_range(-50, 50))
	p.intent_crouch = crouch
	for i in 600:
		await get_tree().physics_frame
		if p.is_on_floor() and absf(p.velocity.y) < 0.1:
			break
	# settle a frame so landing logic ran
	await get_tree().physics_frame
	return p.max_health - p.health

func _test_fall_damage() -> void:
	var p := _make_player()
	p.fall_damage_enabled = true
	var d3 := await _drop_from(p, 3.0)
	_check("3m fall no damage (got %.1f)" % d3, d3 == 0.0)
	var d10 := await _drop_from(p, 10.0)
	_check("10m fall damages (got %.1f)" % d10, d10 > 5.0 and d10 < 70.0)
	var d40 := await _drop_from(p, 40.0)
	_check("40m fall capped at 70 (got %.1f)" % d40, absf(d40 - 70.0) < 0.01)
	_check("max fall never lethal", p.alive)
	var dc := await _drop_from(p, 10.0, true)
	_check("crouch-land halves (%.1f vs %.1f)" % [dc, d10],
		dc < d10 * 0.6 and dc > 0.0)
	# Gate: same fall with the flag off does nothing
	p.fall_damage_enabled = false
	var doff := await _drop_from(p, 40.0)
	_check("flag off -> no damage (got %.1f)" % doff, doff == 0.0)
	p.queue_free()

func _test_drop_glide() -> void:
	# Filled in by Task 2; placeholder pass keeps Task 1 runnable.
	pass
```

Create `tests/br_physics_test.tscn`:

```
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://tests/br_physics_test.gd" id="1"]

[node name="BrPhysicsTest" type="Node3D"]
script = ExtResource("1")
```

- [ ] **Step 2: Import, then run to verify it fails**

```sh
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --headless --import
$G --headless --path . res://tests/br_physics_test.tscn
```

Expected: script error — `fall_damage_enabled` not found on DuelPlayer (the
test fails to run / prints FAIL). Do NOT pipe through `sort` or filters.

- [ ] **Step 3: Implement fall damage in player.gd**

In `scripts/player/player.gd`, add after the `HEAD_HEIGHT` const:

```gdscript
# Fall damage (BR maps only — flag stays false in duels). Impact speed maps
# linearly to damage between the two thresholds; 15 m/s ≈ a 6 m drop.
const FALL_MIN_SPEED := 15.0
const FALL_MAX_SPEED := 30.0
const FALL_MAX_DAMAGE := 70.0
```

Add with the other `var` state (near `_coyote`):

```gdscript
var fall_damage_enabled := false
var _was_airborne := false
var _peak_fall_speed := 0.0
```

In `_apply_movement`, at the very top (before the existing `on_floor` line is
fine — use the existing `on_floor` var right after it's computed):

```gdscript
	if not on_floor:
		_peak_fall_speed = maxf(_peak_fall_speed, -velocity.y)
```

At the very bottom of `_apply_movement`, after `move_and_slide()`:

```gdscript
	if is_on_floor():
		if _was_airborne:
			_on_landed()
		_was_airborne = false
		_peak_fall_speed = 0.0
	else:
		_was_airborne = true
```

Add the handler (near `take_damage`):

```gdscript
func _on_landed() -> void:
	if not fall_damage_enabled or _peak_fall_speed < FALL_MIN_SPEED:
		return
	var t := clampf((_peak_fall_speed - FALL_MIN_SPEED)
		/ (FALL_MAX_SPEED - FALL_MIN_SPEED), 0.0, 1.0)
	var dmg := t * FALL_MAX_DAMAGE
	if intent_crouch:
		dmg *= 0.5  # braced/slide landing
	if dmg > 0.0:
		take_damage(dmg, null)
```

Note: `take_damage` drains shield first — acceptable for v1 (spec doesn't
require bypass). The test zeroes shield so the numbers assert on health.

- [ ] **Step 4: Run test to verify it passes**

```sh
$G --headless --path . res://tests/br_physics_test.tscn
```

Expected: every `[br-phys]` line `ok`, final `[br-phys] PASS`, exit 0.

- [ ] **Step 5: Duel regression — sim test still passes**

```sh
$G --headless --path . res://tests/sim_test.tscn
```

Expected: `[sim] PASS`. The sim is FLAKY (~half of runs the bot never gets
line of sight — signature `los=false` throughout / `damage=-1`); rerun 1–2×
before suspecting the change.

- [ ] **Step 6: Commit**

```sh
git add scripts/player/player.gd tests/br_physics_test.gd tests/br_physics_test.tscn tests/*.uid
git commit -m "feat(br): flag-gated fall damage on DuelPlayer + headless physics test"
```

---

### Task 2: Skydive + glide movement states

Spec §3: spawn airborne ~150 m; freefall steerable at ~12 m/s horizontal;
glide auto-deploys 30 m above ground (or early on jump press) clamping descent
to ~5 m/s, horizontal ~10 m/s; weapons locked until landed; landing from glide
deals no fall damage (5 m/s is under the 15 m/s threshold — no special case).

**Files:**
- Modify: `scripts/player/player.gd`
- Modify: `tests/br_physics_test.gd` (replace the `_test_drop_glide` stub)

- [ ] **Step 1: Write the failing test**

Replace `_test_drop_glide` in `tests/br_physics_test.gd`:

```gdscript
func _test_drop_glide() -> void:
	var p := _make_player()
	p.fall_damage_enabled = true
	p.health = p.max_health
	p.shield = 0.0
	p.start_drop(Vector3(0, 150, 0))
	_check("start_drop -> DROPPING", p.move_state == DuelPlayer.MoveState.DROPPING)
	var saw_glide := false
	var glide_fall_ok := true
	var deploy_height := -1.0
	for i in 60 * 60:
		await get_tree().physics_frame
		if p.move_state == DuelPlayer.MoveState.GLIDING:
			if not saw_glide:
				deploy_height = p.global_position.y
			saw_glide = true
			if -p.velocity.y > DuelPlayer.GLIDE_FALL_SPEED + 1.0:
				glide_fall_ok = false
		if p.move_state == DuelPlayer.MoveState.NORMAL and p.is_on_floor():
			break
	_check("glide deployed", saw_glide)
	_check("deployed near 30m (at %.1f)" % deploy_height,
		deploy_height > 20.0 and deploy_height < 40.0)
	_check("glide descent clamped", glide_fall_ok)
	_check("landed back to NORMAL", p.move_state == DuelPlayer.MoveState.NORMAL)
	_check("no damage from glide landing", p.health == p.max_health)
	# Steering: drop again, hold forward, expect horizontal travel
	p.look_yaw = 0.0
	p.start_drop(Vector3(0, 120, 0))
	p.intent_move = Vector2(0, -1)  # forward
	var start_z := p.global_position.z
	for i in 90:
		await get_tree().physics_frame
	_check("freefall steerable", absf(p.global_position.z - start_z) > 5.0)
	p.intent_move = Vector2.ZERO
	# Weapons locked while airborne
	_check("weapons locked in drop", not p.weapons.try_fire())
	p.queue_free()
```

Note: if `WeaponManager.try_fire()` returns `void` in
`scripts/weapons/weapon_manager.gd`, change the weapons-locked check to fire
and assert no `fired` signal instead:

```gdscript
	var fired_count := [0]
	p.weapons.fired.connect(func() -> void: fired_count[0] += 1)
	p.weapons.try_fire()
	_check("weapons locked in drop", fired_count[0] == 0)
```

- [ ] **Step 2: Run test to verify it fails**

```sh
$G --headless --path . res://tests/br_physics_test.tscn
```

Expected: error — `start_drop` / `MoveState` not found.

- [ ] **Step 3: Implement drop/glide in player.gd**

Add constants (next to the fall-damage consts):

```gdscript
# Skydive/glide drop-in (BR). Glide auto-deploys near the ground; its fall
# speed sits under FALL_MIN_SPEED so glide landings never damage.
const DROP_AIR_SPEED := 12.0
const DROP_MAX_FALL := 38.0
const GLIDE_FALL_SPEED := 5.0
const GLIDE_AIR_SPEED := 10.0
const GLIDE_DEPLOY_HEIGHT := 30.0
```

Add next to `ControlMode`:

```gdscript
enum MoveState { NORMAL, DROPPING, GLIDING }
```

Add state var (near `fall_damage_enabled`):

```gdscript
var move_state := MoveState.NORMAL
```

Add the public entry point (near `respawn`):

```gdscript
## BR drop-in: place the body high above the map in freefall.
func start_drop(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	move_state = MoveState.DROPPING
	_was_airborne = true
	_peak_fall_speed = 0.0
```

In `_apply_movement`, insert at the very top (before the `on_floor` line):

```gdscript
	if move_state != MoveState.NORMAL:
		_apply_drop_movement(delta)
		return
```

Add the drop physics:

```gdscript
func _apply_drop_movement(delta: float) -> void:
	var gliding := move_state == MoveState.GLIDING
	if not gliding and (intent_jump or _height_above_ground() <= GLIDE_DEPLOY_HEIGHT):
		move_state = MoveState.GLIDING
		gliding = true
	intent_jump = false
	var max_fall := GLIDE_FALL_SPEED if gliding else DROP_MAX_FALL
	var air_speed := GLIDE_AIR_SPEED if gliding else DROP_AIR_SPEED
	# Vertical: fall toward the cap (glide brakes hard, freefall accelerates)
	var rate := GRAVITY * (3.0 if gliding and velocity.y < -max_fall else 1.0)
	velocity.y = move_toward(velocity.y, -max_fall, rate * delta)
	var target := _wish_dir() * air_speed
	velocity.x = move_toward(velocity.x, target.x, AIR_ACCEL * delta)
	velocity.z = move_toward(velocity.z, target.z, AIR_ACCEL * delta)
	move_and_slide()
	if is_on_floor():
		move_state = MoveState.NORMAL
		_was_airborne = false
		_peak_fall_speed = 0.0

func _height_above_ground() -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position,
		global_position + Vector3.DOWN * 300.0, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 999.0
	return global_position.y - (hit["position"] as Vector3).y
```

Lock weapons while airborne — in `scripts/weapons/weapon_manager.gd`, at the
top of `try_fire()` add:

```gdscript
	if owner_player and owner_player.move_state != DuelPlayer.MoveState.NORMAL:
		return  # match try_fire's existing return type; `return false` if it returns bool
```

(Open `weapon_manager.gd` first; mirror its actual early-return style — other
guards like reload checks will show the pattern.)

- [ ] **Step 4: Run tests to verify they pass**

```sh
$G --headless --path . res://tests/br_physics_test.tscn
```

Expected: all checks `ok`, `[br-phys] PASS`, exit 0.

- [ ] **Step 5: Duel regression**

```sh
$G --headless --path . res://tests/sim_test.tscn
```

Expected: `[sim] PASS` (rerun once if the known LOS flake hits).

- [ ] **Step 6: Commit**

```sh
git add scripts/player/player.gd scripts/weapons/weapon_manager.gd tests/br_physics_test.gd
git commit -m "feat(br): skydive + glide drop-in states on DuelPlayer"
```

---

### Task 3: BrMapKit base class

The shared BR construction layer: flat-base terrain with a lethal water
boundary, loot-spawn authoring, navmesh baking, and a spawn-disc origin.
District builders land here in Tasks 4–6 so the island (BR-5) reuses them.

**Files:**
- Create: `scripts/maps/br/br_map_kit.gd`
- Create: `tests/br_map_test.gd`, `tests/br_map_test.tscn`

- [ ] **Step 1: Write the failing test**

Create `tests/br_map_test.gd`:

```gdscript
extends Node3D
## Headless BR map invariants. Task 3 exercises a stub kit map; Task 6 points
## `_make_map()` at the real NeonBasin.
## Run: $G --headless --path . res://tests/br_map_test.tscn

var fails := 0

class StubBrMap:
	extends BrMapKit
	func _ready() -> void:
		map_size = 60.0
		build_ground(mat(Color(0.3, 0.3, 0.32)))
		build_water_boundary()
		solid_box(Vector3(6, 3, 6), Vector3(10, 1.5, 0), mat(Color(0.5, 0.4, 0.3)))
		add_loot_spawn(Vector3(0, 0.5, 0))
		add_loot_spawn(Vector3(10, 3.5, 0))  # on the box roof
		add_spawn(Vector3(0, 0.2, 5), Vector3.ZERO)
		bake_navmesh()

func _make_map() -> BrMapKit:
	return StubBrMap.new()

func _ready() -> void:
	var map := _make_map()
	add_child(map)
	# Navmesh + physics need a few frames to sync with their servers
	for i in 20:
		await get_tree().physics_frame
	_check("loot spawns recorded", map.loot_spawn_points.size() >= 2)
	_check("navmesh has polygons",
		map.nav_region.navigation_mesh.get_polygon_count() > 0)
	_check("water kill plane set", map.kill_y > -10.0 and map.kill_y < 0.0)
	_check("spawn points exist", map.spawn_points.size() >= 1)
	var grounded := 0
	for p: Vector3 in map.loot_spawn_points:
		if _ground_under(map, p):
			grounded += 1
	_check("all loot spawns above ground (%d/%d)"
		% [grounded, map.loot_spawn_points.size()],
		grounded == map.loot_spawn_points.size())
	if fails == 0:
		print("[br-map] PASS")
		get_tree().quit(0)
	else:
		print("[br-map] FAIL (%d)" % fails)
		get_tree().quit(1)

func _check(label: String, ok: bool) -> void:
	print("[br-map] %s: %s" % [label, "ok" if ok else "FAIL"])
	if not ok:
		fails += 1

func _ground_under(map: Node3D, p: Vector3) -> bool:
	var space := map.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5,
		p + Vector3.DOWN * 4.0, 1)
	return not space.intersect_ray(q).is_empty()
```

Create `tests/br_map_test.tscn`:

```
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://tests/br_map_test.gd" id="1"]

[node name="BrMapTest" type="Node3D"]
script = ExtResource("1")
```

- [ ] **Step 2: Import + run to verify it fails**

```sh
$G --headless --import
$G --headless --path . res://tests/br_map_test.tscn
```

Expected: parse error — `BrMapKit` not found.

- [ ] **Step 3: Implement BrMapKit**

Create `scripts/maps/br/br_map_kit.gd`:

```gdscript
class_name BrMapKit
extends MapBase
## Shared construction kit for battle-royale maps (spec 2026-06-13-battle-
## royale-mode-design.md §2). Adds BR-only authoring on top of MapBase:
## ground + lethal water boundary, loot-spawn points, navmesh baking, and the
## parameterized district builders both BR maps compose from.

const NAV_GROUP := "br_nav_source"

var map_size := 200.0           # playable square edge length
var drop_height := 150.0        # spawn-disc altitude (spec §3)
var loot_spawn_points: Array[Vector3] = []
var nav_region: NavigationRegion3D

## Flat base ground spanning the playable square. Verticality comes from
## district platforms/shelves, never trimesh terrain (web + server physics).
func build_ground(ground_mat: Material) -> void:
	solid_box(Vector3(map_size, 1.0, map_size), Vector3(0, -0.5, 0), ground_mat)

## Water beyond the playable edge. Walking off the map drops the player into
## water below ground level; kill_y makes it lethal (grace warning is BR-2).
func build_water_boundary() -> void:
	kill_y = -1.5
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(map_size * 2.5, map_size * 2.5)
	water.mesh = plane
	var m := mat(Color(0.04, 0.13, 0.2), 0.08, 0.0)
	m.emission_enabled = true
	m.emission = Color(0.02, 0.1, 0.16)
	m.emission_energy_multiplier = 0.6
	water.material_override = m
	add_child(water)
	water.position = Vector3(0, -2.0, 0)

func add_loot_spawn(pos: Vector3) -> void:
	loot_spawn_points.append(pos)

## Author a seeded cluster of loot spawns around a district center.
func loot_cluster(center: Vector3, count: int, radius: float, rng: RandomNumberGenerator) -> void:
	for i in count:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(radius * 0.15, radius)
		add_loot_spawn(center + Vector3(cos(ang) * r, 0.5, sin(ang) * r))

## Bake a navmesh from every static collider in the map. Call LAST in _ready
## so all geometry exists. Synchronous: maps build once at load.
func bake_navmesh() -> void:
	add_to_group(NAV_GROUP)
	nav_region = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = NAV_GROUP
	nm.geometry_collision_mask = 1
	nm.agent_radius = 0.45
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.6
	nm.agent_max_slope = 46.0
	nm.cell_size = 0.3
	nm.cell_height = 0.2
	nav_region.navigation_mesh = nm
	add_child(nav_region)
	nav_region.bake_navigation_mesh(false)
```

- [ ] **Step 4: Import + run test to verify it passes**

```sh
$G --headless --import   # new class_name — MANDATORY before running anything
$G --headless --path . res://tests/br_map_test.tscn
```

Expected: all `[br-map]` checks `ok`, `[br-map] PASS`, exit 0.

If "navmesh has polygons" fails: baking must happen with the region inside the
tree — `bake_navmesh()` is called from `_ready` which is fine; if it still
fails, bake deferred (`call_deferred("bake_navmesh")` from the map's `_ready`)
and bump the test's settle loop to 40 frames.

- [ ] **Step 5: Commit**

```sh
git add scripts/maps/br/ tests/br_map_test.gd tests/br_map_test.tscn tests/*.uid
git commit -m "feat(br): BrMapKit base — ground, lethal water boundary, loot spawns, navmesh bake"
```

---

### Task 4: Neon Basin shell + Neon Core district

The map script with its environment, plus the central district. District
builders are **kit methods** (parameterized by center/scale/rng) so BR-5's
island reuses them; `NeonBasin` just composes.

District design rules (premium-3d-art-direction spec): no bare single-material
primitive larger than ~2 m — layer with `panel_wall`/`deco` trims, props,
emissive accents; every cover piece uses the `cover_low/mid/full` vocabulary;
structures must be enterable where stated and have logical routes.

**Files:**
- Modify: `scripts/maps/br/br_map_kit.gd` (add `district_neon_core`)
- Create: `scripts/maps/br/neon_basin.gd`

- [ ] **Step 1: Add the Neon Core district builder to BrMapKit**

Append to `scripts/maps/br/br_map_kit.gd`:

```gdscript
# ---------------------------------------------------------------------------
# District builders (spec §2: shared by Neon Basin and Duelverse Island).
# Each takes a ground-level center, a footprint half-extent `s`, and a seeded
# rng; authors its own loot spawns. Palettes mirror the source duel arenas.
# ---------------------------------------------------------------------------

## Dense CQB downtown block: two enterable shops with roof access, three
## window-shader towers, alley cover, neon signage. Hottest drop.
func district_neon_core(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var street := pbr_mat("asphalt010", 0.3, Color(0.55, 0.58, 0.62))
	var facade := pbr_mat("concrete033", 0.35, Color(0.5, 0.52, 0.58))
	var trim := mat(Color(0.1, 0.11, 0.13), 0.5, 0.4)
	deco_box(Vector3(s * 2, 0.04, s * 2), c + Vector3(0, 0.02, 0), street)
	# Three towers (sealed, window shaders, sign on the tallest)
	for t in [[Vector3(-s * 0.55, 0, -s * 0.55), 22.0, Color(0.1, 0.9, 0.8)],
			[Vector3(s * 0.6, 0, -s * 0.4), 16.0, Color(0.9, 0.3, 0.8)],
			[Vector3(s * 0.5, 0, s * 0.6), 19.0, Color(0.3, 0.6, 1.0)]]:
		var pos: Vector3 = c + t[0]
		var h: float = t[1]
		solid_box(Vector3(7, h, 7), pos + Vector3(0, h * 0.5, 0), facade)
		for face in 4:
			var yaw := face * PI * 0.5
			deco_box(Vector3(6.4, h - 2.0, 0.1),
				pos + Vector3(0, h * 0.5, -3.56).rotated(Vector3.UP, yaw),
				window_mat(t[2], Vector2(5, int(h / 2.2)), 0.4, rng.randf() * 10.0), yaw)
		deco_box(Vector3(7.4, 0.6, 7.4), pos + Vector3(0, h + 0.3, 0), trim)
	neon_sign("BASIN", c + Vector3(-s * 0.55, 23.5, -s * 0.55), Color(0.1, 0.9, 0.8))
	# Two enterable shops: 3 walls + doorway gap front, flat roof + stair up
	for shop in [[Vector3(-s * 0.5, 0, s * 0.45), 0.0], [Vector3(0, 0, -s * 0.1), PI]]:
		var p: Vector3 = c + shop[0]
		var yaw: float = shop[1]
		panel_wall(Vector3(10, 3.4, 0.4), p + Vector3(0, 1.7, -4).rotated(Vector3.UP, yaw),
			facade, trim, yaw)
		for side in [-1.0, 1.0]:
			panel_wall(Vector3(0.4, 3.4, 8), p + Vector3(side * 5, 1.7, 0)
				.rotated(Vector3.UP, yaw), facade, trim, yaw)
		# Front: two wall stubs leaving a 2.4m doorway
		for side in [-1.0, 1.0]:
			solid_box(Vector3(3.8, 3.4, 0.4), p + Vector3(side * 3.1, 1.7, 4)
				.rotated(Vector3.UP, yaw), facade, yaw)
		solid_box(Vector3(10.4, 0.4, 8.8), p + Vector3(0, 3.6, 0).rotated(Vector3.UP, yaw),
			facade, yaw)
		railing(9.6, p + Vector3(0, 3.8, -4.1).rotated(Vector3.UP, yaw), yaw, trim,
			Color(0.1, 0.9, 0.8))
		stairway(p + Vector3(6.2, 0, 3.4).rotated(Vector3.UP, yaw), yaw, 8, 0.45, 0.9,
			1.6, facade, trim)
		wall_light(p + Vector3(0, 3.0, 3.8).rotated(Vector3.UP, yaw), yaw,
			Color(0.95, 0.9, 0.8))
		loot_cluster(p, 4, 3.0, rng)
		add_loot_spawn(p + Vector3(0, 4.0, 0))  # roof
	# Alley cover
	cover_mid(c + Vector3(0, 0, s * 0.55), 0.3, trim)
	cover_low(c + Vector3(-s * 0.2, 0, 0), -0.4, trim)
	l_wall(c + Vector3(s * 0.15, 0, s * 0.2), rng.randf() * TAU, facade)
	for i in 3:
		crate_prop(c + Vector3(rng.randf_range(-s * 0.3, s * 0.3), 0,
			rng.randf_range(-s * 0.3, s * 0.3)), 1.3, rng.randf() * TAU)
	loot_cluster(c, 8, s * 0.7, rng)
```

Texture names (`asphalt010`, `concrete033`) must exist in `assets/textures/`
— run `ls assets/textures/ | head -40` first and substitute the closest
existing ambientCG sets (the duel maps show which are available; `pbr_mat`
hard-fails on a missing `_color.jpg`).

- [ ] **Step 2: Create the Neon Basin map script**

Create `scripts/maps/br/neon_basin.gd`:

```gdscript
class_name NeonBasin
extends BrMapKit
## Mini Royale map (spec §2b): ~200m, four districts — Neon Core (center),
## Foundry Yard (NW), Icy Overlook (NE shelf), Solar Flats (S).

func _ready() -> void:
	name = "NeonBasin"
	map_size = 200.0
	_environment()
	build_ground(pbr_mat("ground037", 0.12, Color(0.45, 0.48, 0.45)))
	build_water_boundary()
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xBA51  # fixed: layout is identical for every client/server
	district_neon_core(Vector3(0, 0, 0), 24.0, rng)
	_connective_tissue(rng)
	_spawns()
	bake_navmesh()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.05, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.45, 0.55)
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.3, 0.42, 0.5)
	env.fog_density = 0.004
	setup_environment(env, Color(0.75, 0.82, 1.0), 0.7, Vector3(-0.8, -0.5, -0.3))

## Scattered cover on the open ground between districts so rotations are
## dangerous but playable (spec §2a layout grammar).
func _connective_tissue(rng: RandomNumberGenerator) -> void:
	var rock := bumpy_mat(Color(0.35, 0.37, 0.4), 0.9, 0.0, 0.8)
	scatter_cover(rock, 7341, 26, 38.0, 92.0,
		[Vector3.ZERO, Vector3(-60, 0, -55), Vector3(55, 0, -60), Vector3(0, 0, 60)], 26.0)

func _spawns() -> void:
	add_spawn(Vector3(0, 0.2, 30), Vector3.ZERO)
	add_spawn(Vector3(-40, 0.2, -40), Vector3.ZERO)
	add_spawn(Vector3(40, 0.2, 40), Vector3.ZERO)
	add_spawn(Vector3(40, 0.2, -40), Vector3.ZERO)
```

(`ground037` — same caveat: substitute an existing grass/dirt/rock set from
`assets/textures/`.)

- [ ] **Step 3: Point the map test at NeonBasin and extend it**

In `tests/br_map_test.gd` replace `_make_map` and add basin assertions before
the PASS/FAIL block:

```gdscript
func _make_map() -> BrMapKit:
	return NeonBasin.new()
```

```gdscript
	_check("basin has plenty of loot spawns (got %d)" % map.loot_spawn_points.size(),
		map.loot_spawn_points.size() >= 12)  # raised to 80 in Task 6
	var in_bounds := true
	for p: Vector3 in map.loot_spawn_points:
		if absf(p.x) > map.map_size * 0.5 or absf(p.z) > map.map_size * 0.5:
			in_bounds = false
	_check("loot spawns inside playable square", in_bounds)
```

The stub-map assertions from Task 3 are superseded; delete the `StubBrMap`
class.

- [ ] **Step 4: Import + run**

```sh
$G --headless --import
$G --headless --path . res://tests/br_map_test.tscn
```

Expected: `[br-map] PASS`. A loot spawn authored on a roof must still pass the
grounded check (the ray starts 0.5 above and probes 4 down — roof counts as
ground).

- [ ] **Step 5: Commit**

```sh
git add scripts/maps/br/ tests/br_map_test.gd
git commit -m "feat(br): Neon Basin shell + Neon Core district"
```

---

### Task 5: Foundry Yard + Icy Overlook districts

**Files:**
- Modify: `scripts/maps/br/br_map_kit.gd` (two builders)
- Modify: `scripts/maps/br/neon_basin.gd` (compose them)

- [ ] **Step 1: Add the builders to BrMapKit**

```gdscript
## Industrial cluster: open-front warehouse, container maze, pipe runs.
## Mid-range lanes between machinery (Foundry Crossing's language).
func district_foundry_yard(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var steel := pbr_mat("corrugatedsteel005", 0.4, Color(0.55, 0.5, 0.45), 0.8, 0.4)
	var frame := mat(Color(0.12, 0.12, 0.13), 0.55, 0.6)
	var slab := pbr_mat("concrete033", 0.3, Color(0.42, 0.43, 0.45))
	deco_box(Vector3(s * 2, 0.05, s * 2), c + Vector3(0, 0.025, 0), slab)
	# Warehouse: roof on columns, one solid back wall, open front (drive-thru
	# fight space), catwalk-free v1
	var w := c + Vector3(-s * 0.35, 0, -s * 0.3)
	panel_wall(Vector3(16, 5.0, 0.5), w + Vector3(0, 2.5, -5.5), steel, frame)
	for cx in [-7.0, 0.0, 7.0]:
		column_prop(w + Vector3(cx, 0, 5.5), 5.0, frame, frame, 0.7)
	solid_box(Vector3(17, 0.5, 12.5), w + Vector3(0, 5.25, 0), steel)
	hazard_stripe(15.0, w + Vector3(0, 0.06, 5.9), 0.0)
	wall_light(w + Vector3(0, 4.4, -5.2), 0.0, Color(1.0, 0.7, 0.3))
	loot_cluster(w, 5, 5.0, rng)
	# Container maze SE of the warehouse
	for k in [[Vector3(s * 0.3, 0, s * 0.2), 0.2, Color(0.7, 0.3, 0.2)],
			[Vector3(s * 0.45, 0, -s * 0.15), 1.75, Color(0.2, 0.4, 0.6)],
			[Vector3(s * 0.1, 0, s * 0.5), -0.4, Color(0.6, 0.55, 0.2)]]:
		container_prop(c + k[0], k[1], k[2])
		add_loot_spawn(c + (k[0] as Vector3) + Vector3(0, 0.5, 3.0))
	pipe_run(c + Vector3(-s * 0.7, 0.6, s * 0.4), c + Vector3(s * 0.4, 0.6, s * 0.55),
		0.3, frame)
	for i in 4:
		barrel_prop(c + Vector3(rng.randf_range(-s * 0.5, s * 0.5), 0,
			rng.randf_range(-s * 0.5, s * 0.5)), Color(0.55, 0.2, 0.15))
	antenna_prop(c + Vector3(-s * 0.7, 0, -s * 0.6), 11.0)
	cover_mid(c + Vector3(0, 0, 0), rng.randf() * TAU, frame)
	loot_cluster(c, 6, s * 0.7, rng)

## Raised shelf (~12m): the sniper perch over the basin. Two access ramps,
## low parapet cover, comms gear on top (Icy Outpost's language).
func district_icy_overlook(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var ice := pbr_mat("snow006", 0.18, Color(0.85, 0.9, 0.98))
	var dark := mat(Color(0.16, 0.2, 0.26), 0.6, 0.3)
	var h := 12.0
	# The shelf: solid block with a walkable top
	solid_box(Vector3(s * 2, h, s * 1.7), c + Vector3(0, h * 0.5, 0), ice)
	deco_box(Vector3(s * 2 + 0.4, 0.5, s * 1.7 + 0.4), c + Vector3(0, h + 0.25, 0), dark)
	# Two long access ramps on opposite faces (south + west). No railings in
	# v1 — sloped-railing math isn't worth it; revisit if the Task 7
	# screenshots make the edges read poorly.
	for r in [[Vector3(0, 0, s * 0.85 + 14.0), 0.0], [Vector3(-s - 14.0, 0, 0), PI * 0.5]]:
		var base: Vector3 = c + r[0]
		var yaw: float = r[1]
		var ramp := solid_box(Vector3(4.0, 0.5, 30.5), Vector3.ZERO, dark, yaw)
		ramp.position = base + Vector3(0, h * 0.5, -14.0).rotated(Vector3.UP, yaw)
		ramp.rotation.x = -atan2(h, 28.0)
	# Parapet cover on the top edges + comms
	for e in [Vector3(-s * 0.7, h, -s * 0.6), Vector3(s * 0.7, h, -s * 0.6),
			Vector3(0, h, s * 0.65)]:
		cover_low(c + e, 0.0, dark)
	antenna_prop(c + Vector3(s * 0.5, h, s * 0.3), 9.0, Color(0.3, 0.8, 1.0))
	crate_prop(c + Vector3(-s * 0.3, h, s * 0.2), 1.4, 0.5, Color(0.7, 0.8, 0.9))
	loot_cluster(c + Vector3(0, h, 0), 6, s * 0.6, rng)
	loot_cluster(c, 4, s * 0.9, rng)  # ground level around the base
```

Verticality check: a sloped `solid_box` is climbable when
`atan2(12, 28) ≈ 23°` — under the default 45° floor-max-angle, fine.

- [ ] **Step 2: Compose them in neon_basin.gd**

In `NeonBasin._ready()` after `district_neon_core(...)`:

```gdscript
	district_foundry_yard(Vector3(-60, 0, -55), 18.0, rng)
	district_icy_overlook(Vector3(55, 0, -60), 16.0, rng)
```

- [ ] **Step 3: Import + run map test**

```sh
$G --headless --import
$G --headless --path . res://tests/br_map_test.tscn
```

Expected: `[br-map] PASS`. If a loot spawn on the shelf fails the grounded
check, its authored Y is wrong — shelf-top clusters must pass `c + (0, h, 0)`
as the center (the cluster helper adds 0.5 itself).

- [ ] **Step 4: Commit**

```sh
git add scripts/maps/br/
git commit -m "feat(br): Foundry Yard + Icy Overlook districts"
```

---### Task 6: Solar Flats district + full loot pass + navmesh/map assertions

**Files:**
- Modify: `scripts/maps/br/br_map_kit.gd` (last builder)
- Modify: `scripts/maps/br/neon_basin.gd` (compose; raise loot to ≥80)
- Modify: `tests/br_map_test.gd` (final thresholds + navmesh reachability)

- [ ] **Step 1: Add the Solar Flats builder**

```gdscript
## Open southern ground: tilted solar arrays as low cover rows, one pavilion,
## scattered crates. Rotation space, long sightlines (Solar Courtyard's language).
func district_solar_flats(c: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var panel := mat(Color(0.08, 0.12, 0.3), 0.15, 0.8)
	var stand := mat(Color(0.3, 0.3, 0.32), 0.6, 0.5)
	var stone := pbr_mat("concrete033", 0.3, Color(0.6, 0.58, 0.52))
	# Three rows of solar arrays: solid stands (crouch cover) + tilted deco panels
	for row in 3:
		var z := -s * 0.6 + row * s * 0.6
		for i in 4:
			var p := c + Vector3(-s * 0.75 + i * s * 0.5, 0, z)
			solid_box(Vector3(3.6, 1.1, 0.4), p + Vector3(0, 0.55, 0), stand)
			var top := deco_box(Vector3(3.8, 0.08, 2.6), p + Vector3(0, 1.35, -0.6), panel)
			top.rotation.x = -0.5
			if i == 1:
				add_loot_spawn(p + Vector3(0, 0.5, 1.2))
	# Pavilion: 4 columns + roof, open all sides
	var pv := c + Vector3(s * 0.55, 0, s * 0.55)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			column_prop(pv + Vector3(cx * 3.2, 0, cz * 3.2), 3.6, stone, stand, 0.8)
	solid_box(Vector3(8.4, 0.45, 8.4), pv + Vector3(0, 3.85, 0), stone)
	loot_cluster(pv, 4, 3.0, rng)
	for i in 3:
		crate_prop(c + Vector3(rng.randf_range(-s, s * 0.4), 0,
			rng.randf_range(-s * 0.4, s)), 1.5, rng.randf() * TAU)
	loot_cluster(c, 6, s * 0.8, rng)
```

- [ ] **Step 2: Compose + bring total loot spawns to ≥80**

In `NeonBasin._ready()` after the overlook line:

```gdscript
	district_solar_flats(Vector3(0, 0, 60), 20.0, rng)
```

And in `_connective_tissue`, add roaming loot between districts:

```gdscript
	for i in 24:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(35.0, 90.0)
		add_loot_spawn(Vector3(cos(ang) * r, 0.5, sin(ang) * r))
```

(`rng` must be passed into `_connective_tissue(rng)` — it already is.)

- [ ] **Step 3: Final test thresholds + navmesh reachability**

In `tests/br_map_test.gd`: raise the loot threshold to `>= 80`, and add a
cross-map path check after the existing assertions:

```gdscript
	var nav_map := map.get_world_3d().navigation_map
	var ground_path := NavigationServer3D.map_get_path(nav_map,
		Vector3(-60, 0.5, -55), Vector3(0, 0.5, 60), true)
	_check("navmesh connects Foundry Yard to Solar Flats (%d pts)"
		% ground_path.size(), ground_path.size() >= 2
		and ground_path[ground_path.size() - 1].distance_to(Vector3(0, 0.5, 60)) < 3.0)
	var shelf_path := NavigationServer3D.map_get_path(nav_map,
		Vector3(0, 0.5, 30), Vector3(55, 12.5, -60), true)
	_check("ramps connect ground to Overlook shelf",
		shelf_path.size() >= 2
		and shelf_path[shelf_path.size() - 1].distance_to(Vector3(55, 12.5, -60)) < 4.0)
```

- [ ] **Step 4: Import + run**

```sh
$G --headless --import
$G --headless --path . res://tests/br_map_test.tscn
```

Expected: `[br-map] PASS` including both path checks. If the shelf path fails,
the ramp slope/`agent_max_slope` interaction is the suspect: verify ramp
`rotation.x` ≈ −0.405 rad (23°) and that ramp top overlaps the shelf lip by
≥0.5 m so the navmesh stitches.

- [ ] **Step 5: Run the physics test against the real map (integration)**

Add at the end of `tests/br_map_test.gd._ready()` (before PASS/FAIL): drop a
DRIVEN player onto the map and confirm landing + navmesh coexist:

```gdscript
	var p := DuelPlayer.new()
	p.is_bot = true
	p.control_mode = DuelPlayer.ControlMode.DRIVEN
	p.arena = map
	add_child(p)
	p.fall_damage_enabled = true
	p.start_drop(Vector3(0, map.drop_height, 0))
	for i in 60 * 45:
		await get_tree().physics_frame
		if p.move_state == DuelPlayer.MoveState.NORMAL and p.is_on_floor():
			break
	_check("dropped player lands alive on the basin",
		p.alive and p.move_state == DuelPlayer.MoveState.NORMAL)
```

Run again: expected `[br-map] PASS`.

- [ ] **Step 6: Commit**

```sh
git add scripts/maps/br/ tests/br_map_test.gd
git commit -m "feat(br): Solar Flats district, 80+ loot spawns, navmesh reachability checks"
```

---

### Task 7: Fly-through screenshot harness + visual review loop

Iron rule 3: art is not done until the PNGs are LOOKED at. This harness is
both the review tool and the perf probe (spec §9 budgets: ≤600 draw calls).

**Files:**
- Create: `tests/br_shot.gd`, `tests/br_shot.tscn`

- [ ] **Step 1: Create the harness**

`tests/br_shot.gd`:

```gdscript
extends Node3D
## Neon Basin visual review: camera shot per district + wide aerial, with
## draw-call stats. Run WINDOWED: $G --path . res://tests/br_shot.tscn

var shots := [
	["aerial",   Vector3(0, 140, 130),  Vector3(0, 0, 0)],
	["neon_core", Vector3(28, 14, 34),  Vector3(0, 4, 0)],
	["foundry",  Vector3(-36, 10, -30), Vector3(-60, 2, -55)],
	["overlook", Vector3(28, 22, -38),  Vector3(55, 12, -60)],
	["solar",    Vector3(-24, 9, 86),   Vector3(0, 1, 60)],
	["boundary", Vector3(0, 6, 96),     Vector3(0, 0, 130)],
]
var step := -1
var wait := 3.0
var cam: Camera3D

func _ready() -> void:
	add_child(NeonBasin.new())
	cam = Camera3D.new()
	cam.fov = 70.0
	add_child(cam)
	cam.current = true

func _process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	if step >= 0:
		var path := "/tmp/dv_br_%s.png" % shots[step][0]
		get_viewport().get_texture().get_image().save_png(path)
		var calls := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("[br-shot] %s  draw_calls=%d  primitives=%d" % [path, calls, prims])
	step += 1
	if step >= shots.size():
		get_tree().quit()
		return
	cam.position = shots[step][1]
	cam.basis = Basis.looking_at((shots[step][2] as Vector3) - (shots[step][1] as Vector3))
	wait = 1.5
```

`tests/br_shot.tscn`:

```
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://tests/br_shot.gd" id="1"]

[node name="BrShot" type="Node3D"]
script = ExtResource("1")
```

- [ ] **Step 2: Import + run (windowed — rendering required)**

```sh
$G --headless --import
$G --path . res://tests/br_shot.tscn
```

Expected: six `[br-shot]` lines, PNGs in `/tmp/dv_br_*.png`.

- [ ] **Step 3: REVIEW the PNGs (Read tool, every one) and iterate**

Judge against `docs/superpowers/specs/2026-06-12-premium-3d-art-direction.md`
and the duel-arena screenshots (`$G --path . res://tests/screenshot_test.tscn`
produces `/tmp/dv_neon.png` etc. for the quality bar). Checklist per shot:
no large flat single-color surfaces; window shaders lit; signage/emissive
accents present; cover vocabulary readable; districts feel distinct;
boundary water reads as a hard edge; aerial shows four distinct districts
plus connective scatter, no floating/intersecting geometry.

Iterate: tweak district builder parameters → rerun harness → re-Read PNGs.
Budget gate: aerial shot draw_calls ≤ 600. If over, merge repeated deco into
fewer MeshInstances or thin the scatter counts.

This step is done only when you would show every PNG to a player.

- [ ] **Step 4: Commit**

```sh
git add tests/br_shot.gd tests/br_shot.tscn tests/*.uid scripts/maps/br/
git commit -m "feat(br): Neon Basin fly-through screenshot harness + art pass"
```

---

### Task 8: br_roam — playable drop-in + web perf check

The BR-1 exit criterion: drop in alone, run the whole map at 60 fps in-browser.

**Files:**
- Create: `tests/br_roam.gd`, `tests/br_roam.tscn`

- [ ] **Step 1: Create the roam scene**

`tests/br_roam.gd`:

```gdscript
extends Node3D
## Manual playtest: skydive into Neon Basin and free-roam. No bots, no zone.
## Run WINDOWED: $G --path . res://tests/br_roam.tscn   (Esc releases mouse)

var fps_accum := 0.0
var fps_frames := 0

func _ready() -> void:
	var map := NeonBasin.new()
	add_child(map)
	var p := DuelPlayer.new()
	p.arena = map
	p.fall_damage_enabled = true
	add_child(p)
	p.set_character_model(CharacterFactory.selected())
	p.start_drop(Vector3(0, map.drop_height, 0))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	fps_accum += delta
	fps_frames += 1
	if fps_accum >= 5.0:
		print("[br-roam] avg fps over 5s: %.1f" % (fps_frames / fps_accum))
		fps_accum = 0.0
		fps_frames = 0

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
```

`tests/br_roam.tscn`:

```
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://tests/br_roam.gd" id="1"]

[node name="BrRoam" type="Node3D"]
script = ExtResource("1")
```

Check `CharacterFactory.selected()`'s exact name in
`scripts/player/character_factory.gd` first (spec'd as `by_id/selected/
opponent`); adjust the call if the signature differs.

- [ ] **Step 2: Import + desktop playtest**

```sh
$G --headless --import
$G --path . res://tests/br_roam.tscn
```

Manual pass: steer the freefall, watch glide auto-deploy ~30 m, land without
damage, sprint/slide/jump across all four districts, take fall damage hopping
off the Overlook shelf without crouching, walk off the map edge → die in the
water. Console fps lines should hold ~60+.

- [ ] **Step 3: Web export + browser perf check**

```sh
$G --headless --path . --export-release "Web" build/web/index.html
python3 scripts/serve_web.py
```

Open `http://127.0.0.1:8060`, then in the browser console there is no scene
picker — temporarily set the roam scene as main for this check:

```sh
$G --path . res://tests/br_roam.tscn   # desktop verified above; for web:
```

Export the roam scene by running with the main scene overridden — simplest
reliable route: in `project.godot` temporarily change
`run/main_scene` to `res://tests/br_roam.tscn`, export, verify in Chrome
(60 fps target on this Mac; watch the `[br-roam]` fps prints in the JS
console), then **revert `project.godot`** before committing.

If under 60 fps in Chrome: largest wins first — reduce `scatter_cover` count,
lower tower window grid resolutions, cut `wall_light` OmniLights (each is a
real light), then re-measure. Record the final browser fps in the commit body.

- [ ] **Step 4: Full regression sweep**

```sh
$G --headless --path . res://tests/br_physics_test.tscn   # [br-phys] PASS
$G --headless --path . res://tests/br_map_test.tscn       # [br-map] PASS
$G --headless --path . res://tests/sim_test.tscn          # [sim] PASS (flaky: rerun)
$G --headless --path . res://tests/settings_test.tscn     # settings roundtrip
git diff project.godot                                    # MUST be clean
```

- [ ] **Step 5: Commit**

```sh
git add tests/br_roam.gd tests/br_roam.tscn tests/*.uid
git commit -m "feat(br): br_roam drop-in playtest scene — BR-1 complete (web 60fps verified)"
```

---

## Done criteria (from the spec, §13 BR-1)

- [ ] Drop in alone and free-roam all of Neon Basin (`br_roam`, desktop + browser)
- [ ] 60 fps in Chrome on this Mac; aerial shot ≤ 600 draw calls
- [ ] Every district PNG passes visual review against the premium-art spec
- [ ] `br_physics_test`, `br_map_test`, `sim_test`, `settings_test` all PASS
- [ ] Duel gameplay untouched (`fall_damage_enabled` defaults false; `MoveState.NORMAL` is the duel path)
