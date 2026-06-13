# Reload Animations — Design

Date: 2026-06-13
Status: approved design, ready for implementation plan

## Goal

Give every gun a real, part-aware **first-person reload animation**. The reload
*mechanic* already exists (`WeaponManager` tracks `reload_time`, plays
`reload.wav`, auto-reloads on empty, manual reload bound to `R` in
`player.gd:232`). What is missing is the animation — today `viewmodel.gd` only
applies a static downward dip + roll while `is_reloading()`.

The gun GLBs export their parts as **separately named MeshInstance3D nodes**
(not joined — `weapon_models.py` exports with `use_selection=True`, no join),
and Godot preserves glTF node names. So we can animate the actual magazine
dropping out, the pump racking, and the bolt cycling — no Blender re-export.

## Scope

- **In scope:** first-person viewmodel only (the on-screen gun the local player
  holds). All four weapons: ar, shotgun, smg, sniper.
- **Out of scope:** third-person reload poses on opponents/bots (they still
  reload mechanically — timing + audio — but their held gun shows no distinct
  reload motion). New audio assets. Per-shell shotgun loading.

## Constraints (from CLAUDE.md + game-feel guide)

- Purely cosmetic: **no change to hit logic, ammo bookkeeping, or timing.**
- Everything returns to rest every frame (`move_toward`/`lerp`); no channel may
  accumulate or stick. Frame-rate independent (driven by `delta` / progress, no
  hardcoded 60fps steps).
- Snappy attack, soft settle. Magnitudes small and proportionate.
- Must degrade gracefully: if a GLB is missing and `CharacterFactory.gun()`
  returns the primitive fallback (different/absent part names), fall back to the
  current whole-gun gesture rather than erroring.

## Architecture (3 touch points)

### 1. `WeaponManager` (scripts/weapons/weapon_manager.gd)

Add two signals; emit them — no logic change otherwise:

- `signal reload_started`
- `signal reload_finished`

Emit `reload_started` at the end of `start_reload()` (after `_reloading = true`).
Emit `reload_finished` when `_reload_left <= 0.0` completes in `_process`, and
also on cancel — `switch_to()` already sets `_reloading = false`, so emit
`reload_finished` there when a reload was in progress. `reload_progress()`
(already 0→1 over `reload_time`) is the animation clock.

### 2. `FPViewmodel` (scripts/player/viewmodel.gd)

The bulk of the work. On `_rebuild_gun()`:

- After adding the gun mesh, **resolve named sub-parts** via `find_child(name,
  true, false)` and cache, per part, a reference + its **rest `Transform3D`**
  (local to its parent).
- Classify the current weapon into a **reload style** from `current_def().id`:
  - `"ar"`, `"smg"` → `mag_swap`
  - `"shotgun"` → `pump`
  - `"sniper"` → `bolt`
  - if the expected parts for that style are not found → `gesture` (fallback).
- Connect `reload_started` / `reload_finished` (in `setup()`), or detect the
  rising/falling edge of `is_reloading()` in `_process`. Use the signals.

Part groups by style (names from `weapon_models.py`):

| Style    | Magazine cluster                      | Action part(s)            |
|----------|---------------------------------------|---------------------------|
| mag_swap | `Mag`, `MagPlate`, `CellMagWin`       | `ChargingHandle`          |
| pump     | — (`MagTube` is fixed)                | `Pump`, `ActionBar`       |
| bolt     | `Mag`, `CellMagWin`                   | `Bolt`, `BoltKnob`        |

Collect the magazine cluster by gathering children whose name starts with `Mag`
plus `CellMagWin` (note `MagWell`/`MagFrame`/`MagTube`/`MagPlate` — exclude the
well/tube/frame, which stay fixed; include `Mag`, `MagPlate`, `CellMagWin`).
Resolve the exact include/exclude list against the real GLB node tree during
implementation.

Each frame:
- If reloading: `p := player.weapons.reload_progress()`; compute per-part local
  offset transforms from a style function `_reload_pose_<style>(p)` and apply
  `part.transform = rest * offset`. Keep the existing whole-gun cant/roll as the
  base layer of the choreography.
- If not reloading: `lerp` each cached part back toward its rest transform
  (snappy settle) so a cancel/switch/death never leaves a part displaced.

`reset()` must also snap all parts to rest.

### 3. `tests/reload_shot.tscn` (+ small driver script)

New windowed harness for visual proof (motion can't be seen in `gun_shot`
stills). For each weapon: build the viewmodel gun, force a reload, and capture
at `p ≈ 0.3 / 0.6 / 0.9` → `/tmp/dv_reload_<id>_<p>.png`. Confirms the
magazine/pump/bolt visibly move at the right phases.

## Per-weapon choreography

Progress `p ∈ [0,1]` scaled to each gun's `reload_time`. Ease phase sub-ranges
(EASE_OUT/BACK feel). Offsets are small (centimeters / fractions of a radian).

**mag_swap (ar 1.9s, smg 1.6s):**
- `p<.15` — cant gun inward + down (base whole-gun pose).
- `.15–.40` — magazine cluster drops down-and-slightly-back, out of the well.
- `.40–.65` — fresh magazine snaps up into the well (overshoot + settle).
- `.65–.85` — `ChargingHandle` racks back along its axis, then springs forward.
- `.85–1.0` — return to rest.

**pump (shotgun 2.4s):**
- cant + feed gesture early; near the end `Pump` + `ActionBar` rack back (~5cm
  toward shooter) then slam forward — reads as a pump cycle. `MagTube` fixed.

**bolt (sniper 2.8s):**
- `p<.20` — `Bolt`/`BoltKnob` rotate up + pull back.
- `.20–.45` — magazine cluster out.
- `.45–.70` — magazine in.
- `.70–1.0` — `Bolt` push forward + rotate down to lock; settle.

**gesture (fallback):** the existing whole-gun dip + roll (current behavior).

## Audio

Keep the single existing `reload.wav` played at `start_reload()`. No new assets.
(Optional future polish: a click at mag-in and a rack clack — out of scope.)

## Edge cases

- **Weapon switch mid-reload:** `switch_to` cancels reload and `_rebuild_gun`
  fires → parts re-cached at rest. Emit `reload_finished` on cancel.
- **Death mid-reload:** `visible=false`; on respawn `reset()` snaps to rest.
- **Missing GLB → primitive fallback gun:** named parts absent → `gesture`
  style. No error.
- **Reload completes early-topped (mag already full):** `start_reload()` returns
  before setting `_reloading` — no animation, correct.

## Verification

- `Godot --headless --import` first (new scene + script).
- `tests/reload_shot.tscn` (windowed) → inspect `/tmp/dv_reload_*.png`: mag/pump/
  bolt displaced at mid-reload, gun at rest before/after.
- `tests/sim_test.tscn` — no errors/NaNs in feel math under bot play (flaky;
  rerun 1–2x).
- Windowed playtest: reload each weapon (R and on-empty), confirm parts move and
  fully return to rest; switch mid-reload doesn't strand a part.
- No net test needed — reload animation is local-cosmetic and not replicated
  (reload state isn't in the state packet).
