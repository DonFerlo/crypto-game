# First-Person Conversion Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Convert Duelverse to a first-person shooter: eye-level camera, FP weapon viewmodel with sway/bob/recoil/ADS, a real sniper scope overlay, and movement-feel polish (head bob, landing dip, tilt).

**Architecture:** All camera work stays inside `DuelPlayer` (`scripts/player/player.gd`) — the spring-arm third-person rig is replaced by an eye-height camera; the local player's own model is hidden via render layer 2 + camera cull mask so opponents still see it. A new `FPViewmodel` node (camera child) owns the on-screen gun. The scope is a HUD overlay gated by a new `DuelPlayer.scoped` flag. Bots, puppets, the net protocol, and `WeaponManager` hit logic are untouched.

**Tech Stack:** Godot 4.6 GDScript (typed, tabs, `##` docs). Spec: `docs/superpowers/specs/2026-06-13-first-person-conversion-design.md`.

**Verification ground rules (from CLAUDE.md):**
- `G=/Applications/Godot.app/Contents/MacOS/Godot`
- After adding ANY `class_name` script: `$G --headless --import` BEFORE running anything.
- `sim_test` is flaky (~50% bot never gets LOS) — rerun 1–2x before blaming a change.
- Run tests as SCENES, never `-s script.gd`.
- Actually LOOK at screenshots with the Read tool.

---

### Task 1: First-person camera rig

**Files:**
- Modify: `scripts/player/player.gd` (`_build_camera`, `_update_camera_feel`, `_set_crouch`, member vars)

- [ ] **Step 1: Replace the spring-arm camera with an eye-height camera**

In `scripts/player/player.gd`, delete the `spring: SpringArm3D` member (line 66) and replace `_build_camera()`:

```gdscript
const EYE_STAND := 1.6
const EYE_CROUCH := 1.05

func _build_camera() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.name = "CamPivot"
	cam_pivot.position = Vector3(0, EYE_STAND, 0)
	add_child(cam_pivot)
	camera = Camera3D.new()
	camera.fov = _base_fov
	camera.near = 0.05
	cam_pivot.add_child(camera)
	camera.current = true
```

- [ ] **Step 2: Rewrite `_update_camera_feel` without the spring arm**

Replace the whole function (currently lerps `spring.position.x` / `spring.spring_length`, which no longer exist):

```gdscript
func _update_camera_feel(delta: float) -> void:
	var d := weapons.current_def()
	var target_fov := _base_fov
	if intent_aim:
		target_fov = d.ads_fov
	elif _horizontal_speed() > WALK_SPEED + 0.5:
		target_fov = _base_fov + 7.0
	camera.fov = lerpf(camera.fov, target_fov, 12.0 * delta)
	var eye_y := EYE_CROUCH if (intent_crouch or _sliding) else EYE_STAND
	cam_pivot.position.y = lerpf(cam_pivot.position.y, eye_y, 10.0 * delta)
```

(Bob/dip/tilt land in Task 5; keep this function minimal here.)

- [ ] **Step 3: Run import + sim test**

```sh
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --headless --import
$G --headless --path . res://tests/sim_test.tscn
```
Expected: `[sim] PASS` (rerun once on the known LOS flake). No script errors mentioning `spring`.

- [ ] **Step 4: Grep for stale references**

```sh
grep -rn 'spring' scripts/ tests/ --include='*.gd'
```
Expected: no hits in `player.gd` (other files don't reference it; `hud.gd` only uses `mm.player.camera`, which still exists).

- [ ] **Step 5: Commit**

```sh
git add scripts/player/player.gd
git commit -m "feat(fp): first-person eye-height camera replaces third-person spring arm"
```

---

### Task 2: Hide your own body from your own camera

**Files:**
- Modify: `scripts/player/player.gd` (`_build_camera`, `set_character_model`, `_refresh_gun`)

The local model must keep existing (puppet pose snapshots, opponent rendering, bot LOS raycasts all rely on it) — it just moves to render layer 2, which the FP camera culls.

- [ ] **Step 1: Cull layer 2 on the FP camera**

In `_build_camera()` add after `camera.near = 0.05`:

```gdscript
	camera.cull_mask &= ~(1 << 1)  # don't render layer 2: the player's own body
```

- [ ] **Step 2: Move the local model (and its gun) to layer 2**

Add a helper and call it from `set_character_model()` right after `add_child(model)`:

```gdscript
func _hide_from_own_camera() -> bool:
	return control_mode == ControlMode.LOCAL and not is_bot

func _set_layer_recursive(n: Node, layer: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = layer
	for c in n.get_children():
		_set_layer_recursive(c, layer)
```

In `set_character_model()` after `add_child(model)`:

```gdscript
	if _hide_from_own_camera():
		_set_layer_recursive(model, 2)
```

In `_refresh_gun()` the third-person gun is rebuilt on every weapon switch and would pop back onto layer 1 — replace the body:

```gdscript
func _refresh_gun() -> void:
	for c in gun_mount.get_children():
		c.queue_free()
	var g := CharacterFactory.gun(weapons.current_def())
	gun_mount.add_child(g)
	if _hide_from_own_camera():
		_set_layer_recursive(g, 2)
```

- [ ] **Step 3: Run sim test (bots/puppets unaffected)**

```sh
$G --headless --path . res://tests/sim_test.tscn
```
Expected: `[sim] PASS` — bot LOS raycasts hit physics bodies, not visuals, so nothing changes.

- [ ] **Step 4: Commit**

```sh
git add scripts/player/player.gd
git commit -m "feat(fp): hide local player body via render layer 2 + camera cull mask"
```

---

### Task 3: First-person viewmodel

**Files:**
- Create: `scripts/player/viewmodel.gd` (new `class_name` → MUST `--import` after)
- Modify: `scripts/player/player.gd` (build/wire viewmodel, sway feed, `_gun_kick` guard)
- Modify: `scripts/weapons/weapon_manager.gd` (`_muzzle_position`)

- [ ] **Step 1: Create `scripts/player/viewmodel.gd`**

```gdscript
class_name FPViewmodel
extends Node3D
## First-person weapon viewmodel: rebuilds the current gun mesh under the
## camera and drives procedural sway, walk bob, recoil kick, ADS pose, and a
## reload dip. Pure cosmetics — hit logic stays in WeaponManager.

const HIP_POS := Vector3(0.28, -0.24, -0.55)
const ADS_POS := Vector3(0.0, -0.17, -0.42)
const RELOAD_OFFSET := Vector3(0.0, -0.16, 0.06)

var player: DuelPlayer
var _mount: Node3D
var _sway := Vector2.ZERO
var _kick_z := 0.0
var _kick_pitch := 0.0
var _bob_phase := 0.0

func setup(p: DuelPlayer) -> void:
	player = p
	_mount = Node3D.new()
	_mount.name = "Mount"
	add_child(_mount)
	_rebuild_gun()
	p.weapons.weapon_changed.connect(func(_i: int) -> void: _rebuild_gun())
	p.weapons.fired.connect(_on_fired)

func _rebuild_gun() -> void:
	for c in _mount.get_children():
		c.queue_free()
	_mount.add_child(CharacterFactory.gun(player.weapons.current_def()))

## Player feeds raw mouse deltas here; the gun lags behind the look direction.
func add_sway(mouse_rel: Vector2) -> void:
	_sway = (_sway + mouse_rel * 0.0016).limit_length(0.05)

func _on_fired() -> void:
	_kick_z = 0.07
	_kick_pitch = 0.09

## Where tracers/flash originate for the local player (camera-space gun tip).
func muzzle_global() -> Vector3:
	return _mount.global_position - _mount.global_transform.basis.z * 0.45

func _process(delta: float) -> void:
	visible = player.alive and not player.scoped
	if not visible:
		return
	var aiming := player.intent_aim
	var target := ADS_POS if aiming else HIP_POS
	if player.weapons.is_reloading():
		target += RELOAD_OFFSET
	var sp := player._horizontal_speed()
	if player.is_on_floor() and sp > 0.5 and not aiming:
		_bob_phase += sp * delta * 1.9
	var bob_amp := 0.0 if aiming else 0.012 * clampf(sp / DuelPlayer.SPRINT_SPEED, 0.0, 1.0)
	var bob := Vector3(cos(_bob_phase) * bob_amp, absf(sin(_bob_phase)) * bob_amp, 0.0)
	_sway = _sway.lerp(Vector2.ZERO, 8.0 * delta)
	_kick_z = move_toward(_kick_z, 0.0, 0.55 * delta)
	_kick_pitch = move_toward(_kick_pitch, 0.0, 0.8 * delta)
	position = position.lerp(target + bob + Vector3(-_sway.x, _sway.y, _kick_z), 14.0 * delta)
	rotation.x = lerpf(rotation.x, _kick_pitch + _sway.y * 0.6, 14.0 * delta)
	rotation.y = lerpf(rotation.y, _sway.x * 0.8, 14.0 * delta)
	var target_roll := 0.35 if player.weapons.is_reloading() else 0.0
	rotation.z = lerpf(rotation.z, target_roll, 8.0 * delta)
```

Note: `player.scoped` doesn't exist until Task 4 — add the field in Step 2 below so this compiles now.

- [ ] **Step 2: Wire the viewmodel into `player.gd`**

Add members near `camera`:

```gdscript
var viewmodel: FPViewmodel
var scoped := false  ## true while the sniper scope overlay is up (set in Task 4)
```

At the end of `_build_camera()`:

```gdscript
	viewmodel = FPViewmodel.new()
	viewmodel.name = "Viewmodel"
	camera.add_child(viewmodel)
```

`_build_camera()` runs in `_ready()` before `set_character_model()` is called by MatchManager/NetMatchClient, but `weapons` exists by then — call `viewmodel.setup(self)` from `_ready()` right after `weapons` is added AND the camera is built:

```gdscript
	if not is_bot:
		_build_camera()
		viewmodel.setup(self)
```

In `_unhandled_input`, after the `look_pitch` update inside the mouse-motion branch:

```gdscript
		if viewmodel:
			viewmodel.add_sway(event.relative)
```

Guard `_gun_kick()` (third-person kick is now puppet/remote-only; the local body is hidden):

```gdscript
func _gun_kick() -> void:
	if not gun_mount or camera:
		return
```

- [ ] **Step 3: Muzzle FX from the on-screen gun**

In `scripts/weapons/weapon_manager.gd` replace `_muzzle_position`:

```gdscript
func _muzzle_position(origin: Vector3, dir: Vector3) -> Vector3:
	# Local FP player: tracers/flash from the on-screen viewmodel gun.
	if owner_player.viewmodel and owner_player.viewmodel.visible:
		return owner_player.viewmodel.muzzle_global()
	# Bots / remote players: approximate muzzle in front of the chest.
	var chest := owner_player.chest_position()
	return chest + dir * 0.9 + Vector3(0, 0.15, 0)
```

- [ ] **Step 4: Import (new class_name!) then run sim test**

```sh
$G --headless --import
$G --headless --path . res://tests/sim_test.tscn
```
Expected: `[sim] PASS`. If scripts fail to compile with "FPViewmodel not found", the import step was skipped.

- [ ] **Step 5: Commit**

```sh
git add scripts/player/viewmodel.gd scripts/player/viewmodel.gd.uid scripts/player/player.gd scripts/weapons/weapon_manager.gd
git commit -m "feat(fp): first-person weapon viewmodel with sway, bob, recoil, ADS pose"
```

---

### Task 4: Sniper scope

**Files:**
- Modify: `scripts/weapons/weapon_db.gd` (sniper gets `"scope": true`)
- Modify: `scripts/player/player.gd` (set `scoped` each frame)
- Modify: `scripts/ui/hud.gd` (full-screen scope overlay; crosshair defers to it)

- [ ] **Step 1: Mark the sniper as scoped in `weapon_db.gd`**

In the sniper dict, after `"ads_fov": 24.0,` add:

```gdscript
			"scope": true,
```

Other weapons stay unmarked; readers use `def.get("scope", false)`.

- [ ] **Step 2: Compute `scoped` in `player.gd`**

At the top of `_update_camera_feel()` (before the FOV code), set:

```gdscript
	var d := weapons.current_def()
	scoped = intent_aim and bool(d.get("scope", false)) \
		and camera.fov < float(d.ads_fov) + 8.0
```

(The `+ 8.0` makes the overlay appear only once the FOV lerp is ~done — a short zoom-in transition for free. Releasing RMB clears `intent_aim`, so `scoped` drops instantly; death stops `_physics_process`, and the HUD also checks `alive`.)

- [ ] **Step 3: Add the scope overlay to `hud.gd`**

Add a member: `var _scope: Control`. In `_build()`, right after the `_crosshair` block:

```gdscript
	_scope = Control.new()
	_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope.draw.connect(_draw_scope)
	root.add_child(_scope)
	_scope.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scope.visible = false
```

In `_process(delta)`, next to `_crosshair.queue_redraw()`:

```gdscript
	_scope.visible = mm.player.scoped and mm.player.alive
	if _scope.visible:
		_scope.queue_redraw()
```

Add the draw function in the Drawing section:

```gdscript
func _draw_scope() -> void:
	var s := _scope.size
	var c := s / 2.0
	var r := minf(s.x, s.y) * 0.42
	var black := Color(0.01, 0.01, 0.02, 0.99)
	# Blacked-out surround: one fat annulus stroke from the scope edge out
	# past the screen corners (cheaper than masking).
	var outer := s.length()
	_scope.draw_arc(c, r + outer / 2.0, 0, TAU, 96, black, outer)
	# Scope ring + cyan accent
	_scope.draw_arc(c, r, 0, TAU, 96, Color(0.05, 0.05, 0.07), 6.0)
	_scope.draw_arc(c, r - 5.0, 0, TAU, 96, Color(UiKit.CYAN, 0.4), 2.0)
	# Reticle: hairline cross + mil ticks
	var ret := Color(0, 0, 0, 0.9)
	_scope.draw_line(c - Vector2(r, 0), c + Vector2(r, 0), ret, 1.5)
	_scope.draw_line(c - Vector2(0, r), c + Vector2(0, r), ret, 1.5)
	for frac: float in [0.25, 0.5, 0.75]:
		var t := r * frac
		for off: Vector2 in [Vector2(t, 0), Vector2(-t, 0), Vector2(0, t), Vector2(0, -t)]:
			var perp := Vector2(off.y, off.x).normalized() * 7.0
			_scope.draw_line(c + off - perp, c + off + perp, ret, 1.5)
	_scope.draw_circle(c, 2.0, Color(UiKit.CYAN, 0.9))
```

- [ ] **Step 4: Crosshair defers to the scope**

In `_draw_crosshair()`, replace the old sniper special-case block (`if mm.player.intent_aim and w.current_def().id == "sniper": ...` through its `return`) with:

```gdscript
	if mm.player.scoped:
		return  # full scope overlay owns the screen
```

- [ ] **Step 5: Run sim + settings tests**

```sh
$G --headless --path . res://tests/sim_test.tscn
$G --headless --path . res://tests/settings_test.tscn
```
Expected: both PASS (`[sim] PASS`; settings roundtrip output unchanged).

- [ ] **Step 6: Commit**

```sh
git add scripts/weapons/weapon_db.gd scripts/player/player.gd scripts/ui/hud.gd
git commit -m "feat(fp): sniper scope overlay — vignette, reticle, viewmodel hidden while scoped"
```

---

### Task 5: Movement feel polish

**Files:**
- Modify: `scripts/player/player.gd` (`_update_camera_feel`, `_apply_movement`, `AIR_ACCEL`)

- [ ] **Step 1: Track landings in `_apply_movement`**

Add members:

```gdscript
var _land_dip := 0.0
var _was_on_floor := true
```

In `_apply_movement()`, capture fall speed before `move_and_slide()` and detect the landing after it (replace the bare `move_and_slide()` line):

```gdscript
	var fall_speed := velocity.y
	move_and_slide()
	if is_on_floor() and not _was_on_floor:
		_land_dip = clampf(-fall_speed * 0.012, 0.0, 0.22)
	_was_on_floor = is_on_floor()
```

- [ ] **Step 2: Head bob, landing dip, tilt, slide FOV punch**

Extend `_update_camera_feel()` (full function after this task — `scoped` line comes from Task 4):

```gdscript
var _head_bob_phase := 0.0

func _update_camera_feel(delta: float) -> void:
	var d := weapons.current_def()
	scoped = intent_aim and bool(d.get("scope", false)) \
		and camera.fov < float(d.ads_fov) + 8.0
	var target_fov := _base_fov
	if intent_aim:
		target_fov = d.ads_fov
	elif _horizontal_speed() > WALK_SPEED + 0.5:
		target_fov = _base_fov + 7.0
	if _sliding:
		target_fov += 4.0
	camera.fov = lerpf(camera.fov, target_fov, 12.0 * delta)
	# Eye height follows crouch/slide
	var eye_y := EYE_CROUCH if (intent_crouch or _sliding) else EYE_STAND
	cam_pivot.position.y = lerpf(cam_pivot.position.y, eye_y, 10.0 * delta)
	# Head bob (suppressed while ADS)
	var sp := _horizontal_speed()
	if is_on_floor() and sp > 0.5 and not intent_aim:
		_head_bob_phase += sp * delta * 1.9
	var bob_amp := 0.0 if intent_aim else 0.035 * clampf(sp / SPRINT_SPEED, 0.0, 1.0)
	var bob_y := sin(_head_bob_phase * 2.0) * bob_amp
	var bob_x := cos(_head_bob_phase) * bob_amp * 0.6
	# Landing dip springs back
	_land_dip = move_toward(_land_dip, 0.0, 1.4 * delta)
	camera.position = Vector3(bob_x, bob_y - _land_dip, 0.0)
	# Roll: strafe lean, stronger while sliding
	var target_roll := -intent_move.x * 0.025
	if _sliding:
		target_roll = 0.07
	camera.rotation.z = lerpf(camera.rotation.z, target_roll, 8.0 * delta)
```

- [ ] **Step 3: Snappier air control**

```gdscript
const AIR_ACCEL := 20.0
```
(was 14.0 — jump strafing actually responds now; ground feel unchanged.)

- [ ] **Step 4: Run sim test (movement constants affect the bot too)**

```sh
$G --headless --path . res://tests/sim_test.tscn
```
Expected: `[sim] PASS` (rerun once on the LOS flake — AIR_ACCEL is the only behavior change and applies symmetrically).

- [ ] **Step 5: Commit**

```sh
git add scripts/player/player.gd
git commit -m "feat(fp): movement feel — head bob, landing dip, strafe/slide tilt, snappier air control"
```

---

### Task 6: FP screenshot harness + visual verification

**Files:**
- Create: `tests/fp_shot.gd`, `tests/fp_shot.tscn`

- [ ] **Step 1: Create `tests/fp_shot.gd`** (modeled on `tests/gun_shot.gd`)

```gdscript
extends Node
## One-off visual check of the first-person view: hip, sprint, ADS (AR),
## and sniper scope. Run windowed:
## godot --path . res://tests/fp_shot.tscn -> /tmp/dv_fp_*.png

var mm: MatchManager
var step := 0
var wait := 2.0

func _ready() -> void:
	var scene: PackedScene = load("res://scenes/match.tscn")
	mm = scene.instantiate()
	add_child(mm)
	# MatchManager captures the mouse, which makes _gather_human_intents()
	# overwrite our scripted intents every physics tick — release it.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	var p: DuelPlayer = mm.player
	match step:
		0:
			_shoot("/tmp/dv_fp_hip.png")
			p.intent_move = Vector2(0, -1)
			p.intent_sprint = true
			wait = 0.6
		1:
			_shoot("/tmp/dv_fp_sprint.png")
			p.intent_move = Vector2.ZERO
			p.intent_sprint = false
			p.intent_aim = true
			wait = 0.6
		2:
			_shoot("/tmp/dv_fp_ads_ar.png")
			p.weapons.switch_to(3)  # sniper
			wait = 0.8
		3:
			_shoot("/tmp/dv_fp_scope.png")
			get_tree().quit()
	step += 1

func _shoot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[fp_shot] saved ", path)
```

Why the mouse-mode line matters: `_gather_human_intents()` only runs while the mouse is captured, and MatchManager captures it on `_ready` — releasing it lets the harness write intents directly. `intent_aim = true` with the sniper drives the FOV lerp → `scoped` flips → overlay renders, exactly the live path.

- [ ] **Step 2: Create `tests/fp_shot.tscn`**

```
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://tests/fp_shot.gd" id="1"]

[node name="FpShot" type="Node"]
script = ExtResource("1")
```

- [ ] **Step 3: Import, run the harness, LOOK at the output**

```sh
$G --headless --import
$G --path . res://tests/fp_shot.tscn
```
Expected prints: 4 × `[fp_shot] saved /tmp/dv_fp_*.png`, then exit. Then Read each PNG and verify:
- `dv_fp_hip.png`: gun lower-right, NO penguin/frog body visible, crosshair center.
- `dv_fp_sprint.png`: slightly wider FOV, gun bobbed.
- `dv_fp_ads_ar.png`: gun centered, zoomed (FOV 55).
- `dv_fp_scope.png`: black vignette circle, reticle, no gun, no crosshair.

If the body is visible or the gun floats detached, STOP and fix (likely the layer-2 recursion or viewmodel transform) before proceeding.

- [ ] **Step 4: Full regression sweep**

```sh
$G --headless --path . res://tests/sim_test.tscn
$G --headless --path . res://tests/settings_test.tscn
$G --path . res://tests/screenshot_test.tscn
```
Expected: sim `[sim] PASS` (rerun on flake), settings PASS, and `/tmp/dv_*.png` menu/map shots unchanged (Read the menu one to confirm no regression).

- [ ] **Step 5: Commit**

```sh
git add tests/fp_shot.gd tests/fp_shot.gd.uid tests/fp_shot.tscn
git commit -m "test(fp): first-person screenshot harness — hip/sprint/ADS/scope stills"
```

---

## Out of scope (per spec)

Dedicated FP arm models, dash/double-jump, a separate viewmodel render camera, and any net protocol / bot AI changes.
