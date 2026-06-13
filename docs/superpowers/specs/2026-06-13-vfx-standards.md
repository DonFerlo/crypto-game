# VFX Standards

Date: 2026-06-13
Status: standing guide for adding/maintaining visual effects
Quality bar: `2026-06-12-premium-3d-art-direction.md` applies to anything
emissive or particle-based that ships.

VFX exist to make actions **read instantly** — a shot, a hit, a kill, a
pickup. Flashy is secondary to legible. An effect a player can't parse in a
0.2s firefight glance is noise.

## Where effects live

`scripts/weapons/fx.gd` — `FX`, a `RefCounted` of static one-shot spawners.
Every effect: spawn nodes into the scene, animate with a `Tween` or a
one-shot `CPUParticles3D`, and **always self-free** (`tween_callback(queue_free)`
or a `create_timer().timeout` → `queue_free`). Nothing accumulates.

Current vocabulary: `tracer`, `muzzle_flash`, `shell_casing`, `impact_spark`,
`blood_puff`, `damage_number`, `play_2d`. Map-ambient emitters
(`add_embers`, rain, steam, geysers) live on `MapBase`/maps as persistent
`GPUParticles3D`.

## The rules

1. **Self-cleaning, always.** A one-shot effect must free every node it
   spawns. Leaked lights/particles tank web framerate within a match. Tween
   the final `queue_free`; for particles, a timer slightly longer than
   `lifetime`.
2. **No shadows on FX.** Set `cast_shadow = SHADOW_CASTING_SETTING_OFF` on
   every effect mesh — they're transient and shadow-casting them is wasted
   cost and visual mush.
3. **Emissive + unshaded for "energy".** Use `FX._emissive()` (emission on,
   `SHADING_MODE_UNSHADED`, alpha transparency) for tracers/flashes/sparks so
   they glow regardless of scene lighting and pop through the bloom.
4. **Fast envelopes.** Combat FX punch and vanish: muzzle flash ~3 frames
   (0.06s), tracer flight `dist / 160`, impact ring ~0.25s, damage number
   ~0.6s. If it lingers, it clutters. Match these timings for new combat FX.
5. **Tie color to source.** Tracers/flashes/impacts take the weapon's
   `tracer_color`/`tint` so each gun reads distinctly; hostile vs friendly
   and team accents stay consistent with the weapon's emissive.
6. **Particle counts stay small.** Impact 12, blood 8 (14 headshot). This is
   a browser title — a burst is 8–16 particles, not hundreds. Use
   `CPUParticles3D` with `one_shot`/`explosiveness = 1.0` for bursts;
   `GPUParticles3D` only for persistent ambient emitters.
7. **Gate on the FX setting.** Combat callers check `WeaponManager.fx_enabled`
   before spawning; honor it so low-end/headless runs can suppress effects.
8. **Spawn into the scene, not the shooter.** One-shots add to
   `get_tree().current_scene` (or the passed `root`) so they persist
   independent of the actor that fired them (who may die/despawn mid-flight).

## Adding an effect (checklist)

1. Add a `static func` to `FX` following an existing one as the template.
2. Self-free everything; no shadows; emissive+unshaded if it should glow.
3. Keep the envelope fast and the particle count low.
4. Call it from the gameplay event (weapon_manager, player, pickup), gated on
   `fx_enabled` for combat FX.
5. Verify in `res://tests/gun_shot.tscn` (it freeze-frames muzzle/tracer/
   impact/casing) — **look at `/tmp/dv_gun_fx.png`** — and in a windowed run
   that nothing leaks (framerate steady over a sustained fight).

## HUD-side feedback (complementary)

Screen-space confirmation lives in `scripts/ui/hud.gd`, not FX: hitmarker on
landing a shot, kill flash, red damage vignette, kill feed, crosshair bloom.
When you add a world effect, check whether the player also needs a HUD tell —
a hit needs both the world `blood_puff`/`damage_number` AND the hitmarker.

## Prioritized backlog (not yet built)

1. **Death effect** — a burst/dissolve when a player dies (currently just the
   model tip-over tween). High-value kill confirmation.
2. **Pickup effects** — distinct collect bursts for health/shield/ammo/
   overdrive (loot currently relies on the pad glow only).
3. **Overdrive active aura** — a persistent emissive trail/glow while the
   damage buff is up, so it reads on opponents.
4. **Shield-break shatter** — visual when shield hits zero.
5. **Optional screenshake / hitstop** — deliberately absent today; if added,
   keep it tiny and settings-gated (motion sensitivity). Document the
   philosophy in the game-feel guide before implementing.

## Out of scope

Decals that persist (bullet holes that stay), GPU-heavy volumetrics, and
post-process stacks beyond the existing glow/SSAO/SSR (those are tuned per
map in `MapBase.setup_environment`).
