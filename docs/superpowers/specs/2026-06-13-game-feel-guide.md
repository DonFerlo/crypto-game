# Game Feel & Juice — Tuning Guide

Date: 2026-06-13
Status: standing guide — read before touching movement, weapons, or camera
feel, so "improvements" don't quietly wreck the responsiveness that's there.

Game feel is the moment-to-moment physicality: how a shot kicks, how the
camera breathes, how a strafe leans. It's mostly already tuned in
`player.gd`, `viewmodel.gd`, and `weapon_manager.gd`. This guide records the
**philosophy** so it survives edits, plus where every knob lives.

## First principles

1. **Input is sacred — never delay it.** Feedback effects (kick, bob, sway,
   FOV) decorate motion; they must never gate or lag the actual movement or
   aim. Recoil moves the *look angle* (`apply_recoil`), the kick animation is
   cosmetic on top. If a feel change adds input latency, it's wrong.
2. **Lead with the read, follow with the juice.** Every action gets immediate
   confirmation: fire → muzzle flash + tracer + recoil + viewmodel kick +
   sound, same frame. Hit → blood puff + damage number + hitmarker. Layered
   redundant feedback is how a fast fight stays legible.
3. **Snappy attack, soft settle.** Feel curves punch instantly then ease
   back: recoil kicks hard and recovers, FOV snaps toward ADS and lerps, the
   landing dip drops fast and springs. Use `Tween` EASE_OUT/BACK for the
   recover, or `lerpf`/`move_toward` per-frame toward a rest target.
4. **Everything returns to rest.** Sway, kick, bob, dip, lean, squash all
   decay to zero/neutral every frame (`move_toward`, `lerp`). No feel channel
   should be able to accumulate or stick — that's how you get drift and
   nausea.
5. **ADS calms everything.** Aiming suppresses head bob and sway and narrows
   FOV — precision reads as the world going still. Keep that contrast.
6. **Frame-rate independent.** All easing uses `delta`. Never hardcode
   per-frame step sizes that assume 60fps (web framerate varies).

## Where the knobs are

**Weapon kick / recoil**
- `WeaponDB` per-weapon `recoil := Vector2(yaw, pitch)` — the authored kick.
- `DuelPlayer.apply_recoil(pitch, yaw)` — moves the actual look angle
  (clamped pitch ±1.35).
- `FPViewmodel._on_fired` / `_process` — cosmetic gun kick (`_kick_z`,
  `_kick_pitch`) that recovers via `move_toward`.
- `DuelPlayer._gun_kick` — third-person (puppet/bot) body kick; camera-guarded
  so the local FP player uses the viewmodel instead (don't invert the guard).

**Camera feel** (`_update_camera_feel`)
- FOV: base, `+7` sprint, `+4` slide, narrows to weapon `ads_fov`; `lerp 12`.
- Eye height: `EYE_STAND`/`EYE_CROUCH`, `lerp 10`.
- Head bob: phase from speed, amplitude `0.035 * speed_frac`, **zero while
  ADS**; suppressed off-floor.
- Landing dip: scaled by impact fall speed, springs back `move_toward 1.4`.
- Strafe roll: `-intent_move.x * 0.025`, `0.07` while sliding, `lerp 8`.

**Viewmodel sway** (`viewmodel.gd`)
- `add_sway(mouse_rel)` — gun lags the look, `limit_length 0.05`, decays
  `lerp 8`. Hip vs ADS pose positions; reload dip + roll.

**Character animation** (`_animate`, third-person/opponent feel)
- Leg swing, glide pose, landing squash, hit flinch, idle breathing, strafe
  lean, head-pitch tracking. Single `scale.y` writer (crouch + squash folded).
  See `2026-06-13-character-animation-audio-design.md`.

**Audio feel** — footsteps on stride beats, jump/land; punchy short envelopes.
See `2026-06-13-audio-direction.md`.

## When tuning

- Change **one channel at a time** and feel it in a windowed run; feel is
  interaction, screenshots won't show it.
- Keep the magnitudes in proportion: kick/bob/sway are *small* (centimeters,
  hundredths of radians). Big numbers read as broken, not powerful.
- Per-weapon character comes from `WeaponDB` (recoil, rpm, spread, ads_fov) —
  tune feel there per gun, not by special-casing the shared feel code.
- If you're tempted to add screenshake or hitstop: both are deliberately
  absent. They can help kill-feel but hurt tracking in a 1v1 aim duel and
  cause motion discomfort. If added, make them tiny, kill-only, and
  settings-gated — and update this guide and the VFX backlog first.

## Verification

- Windowed playtest: fire each weapon (kick recovers, no drift), sprint→ADS
  (FOV snap + bob calms), strafe (lean), jump+land (dip springs), take a hit.
- `res://tests/sim_test.tscn` — confirms no errors / NaNs in the feel math
  under bot play (flaky; rerun).
- Net test if you touched anything that replicates (recoil moves look_pitch,
  which is in the state packet).
