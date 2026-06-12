# First-Person Conversion + Movement Feel + Scope — Design

**Date:** 2026-06-13
**Status:** Approved (option A: procedural viewmodel, no dedicated FP arm models yet)

## Goal

Convert Duelverse from the over-the-shoulder third-person camera to true
first-person, add a first-person weapon viewmodel with sway/bob/ADS, give the
sniper a real scope overlay, and polish movement feel (head bob, landing dip,
slide/strafe tilt, FOV kick) so the existing mechanics — sprint, crouch,
slide, ADS — actually read and feel good.

## Context (what already exists)

`scripts/player/player.gd` (`DuelPlayer`) already implements sprint
(`SPRINT_SPEED`), crouch, crouch-slide (`SLIDE_IMPULSE`), coyote-time jumps,
and ADS speed/sensitivity handling. `WeaponDB` has per-weapon `ads_fov` and
ADS spread. Inputs are bound at startup in `game_state.gd` (Shift sprint,
Ctrl/C crouch, RMB aim). The problem is presentation: the spring-arm
third-person camera (`_build_camera`) hides all of this feel.

## Design

### 1. First-person camera (`player.gd`)

- Remove the `SpringArm3D` rig for the local player. `cam_pivot` stays at eye
  height and the `Camera3D` parents directly to it at local origin.
- Eye height follows crouch/slide: pivot Y lerps between ~1.6 (stand) and
  ~1.05 (crouch/slide), reusing the `_set_crouch` lerp rate.
- `aim_origin()`/`aim_direction()` keep using the camera — now exactly at the
  eyes, which makes hitscan honest (no more shoulder-offset ray).
- `eye_position()` and the bot/puppet/server paths are unchanged: bots and
  `DRIVEN`/`PUPPET` bodies never build a camera today and that stays true.

### 2. Hiding your own body (render layers)

- Local player's character model meshes move to VisualInstance3D layer 2
  (recursively on `set_character_model` when `control_mode == LOCAL && !is_bot`);
  the FP camera's `cull_mask` excludes layer 2.
- Shadows: set those meshes' `cast_shadow = SHADOW_CASTING_SETTING_ON`; the
  shadow pass ignores cull_mask only per-light, so if self-shadow proves
  unreliable it is acceptable to lose it (1v1 arena, minor).
- Opponents/puppets/bots stay on layer 1 — visible as before. The walk-cycle
  `_animate()` keeps running on the hidden local model so the networked pose
  snapshot pipeline is untouched.

### 3. First-person viewmodel

- New `scripts/player/viewmodel.gd` (`class_name FPViewmodel`, Node3D) parented
  to the camera. It owns a gun mount and rebuilds the gun mesh from
  `CharacterFactory.gun(def)` on `weapons.weapon_changed`.
- Hip pose ~`(0.28, -0.24, -0.55)` camera-local; ADS pose centers the gun
  ~`(0.0, -0.17, -0.42)`; lerp between them at ~12/s.
- Procedural feel, all camera-local offsets in `_process`:
  - **Sway:** lag opposite recent mouse delta (small clamped offset/rotation).
  - **Bob:** sin bob driven by `_horizontal_speed()`, stronger when sprinting,
    suppressed while ADS.
  - **Recoil kick:** on `weapons.fired`, pull back on Z + pitch up, spring back
    (replaces the third-person `_gun_kick`, which becomes puppet/remote-only).
  - **Reload dip:** lower + tilt the gun while `weapons.is_reloading()`.
- Viewmodel rendering stays simple for v1: meshes live on layer 1 like any
  world geometry, no depth-test tricks. Guns are short (< 0.6u) so wall
  clipping is rare and acceptable. (A dedicated viewmodel camera is out of
  scope.)
- `_muzzle_position()` in `weapon_manager.gd` switches to the viewmodel muzzle
  when the owner has one (local player), so tracers/flash originate from the
  on-screen gun; bots/server keep the chest approximation.

### 4. ADS + sniper scope

- Non-sniper ADS: FOV lerps to `def.ads_fov` (already in
  `_update_camera_feel`), viewmodel moves to ADS pose, crosshair tightens.
- Sniper (`def.scope = true`, new WeaponDB field): on ADS, after a short
  ~0.12s transition, show a full-screen scope overlay drawn in `hud.gd`
  UiKit-style (black vignette with circular cutout, thin reticle lines,
  `UiKit.CYAN` accents), hide the viewmodel and crosshair, FOV to 24.
  `Settings.ads_mult` already scales sensitivity while aiming.
- Leaving ADS (release RMB, reload, switch, death) instantly removes the
  overlay and restores the viewmodel.

### 5. Movement feel polish (camera feel, `player.gd`)

- **Head bob:** small vertical/lateral sin bob on the camera scaled by ground
  speed; off while ADS; amplitude exposed as a constant.
- **Landing dip:** on floor-contact after airtime, dip camera Y proportional
  to fall speed and spring back (~0.18s).
- **Tilt:** roll camera ±~1.5° opposite strafe input; ~4° roll while sliding.
- **FOV kick:** keep the existing sprint +7 FOV, add a brief +4 punch when a
  slide starts.
- **Air control:** raise `AIR_ACCEL` 14 → ~20 so jump strafing feels
  responsive (tuning value, validated in sim/manual play).

## Not in scope

- Dedicated FP arm/flipper models (Blender pipeline) — possible follow-up.
- Dash/double-jump or other new movement abilities.
- Separate viewmodel render camera / depth hacking.
- Any change to the net protocol, snapshots, or bot AI.

## Testing

- `res://tests/sim_test.tscn` must still PASS (bots/DRIVEN path untouched;
  rerun for known flake).
- `res://tests/screenshot_test.tscn` and `gun_shot.tscn` reviewed by eye.
- New manual/screenshot check: in-duel FP frames (hip, ADS, sniper scope) —
  extend `gun_shot.tscn` or capture via a small harness; verify the gun is
  on-screen, own body invisible, scope overlay renders.
- Settings test unchanged.
