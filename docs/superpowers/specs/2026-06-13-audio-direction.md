# Audio Direction

Date: 2026-06-13
Status: standing guide for adding/maintaining game sound

Audio is half of game feel. Sounds are **information first, flavor second** —
a player should locate an enemy by footsteps and read a fight by its mix.

## How sound is made here

All SFX are **procedurally generated** by `scripts/gen_audio.py` (Python
stdlib only — `wave`, `math`, `random`; no samples, no external deps) into
22kHz mono WAVs under `audio/`. To add or change a sound: add a `write_wav(...)`
call using the synth helpers (`gunshot`, `tone`, `footstep`, `mix`, `delayed`,
`lowpass`), run `python3 scripts/gen_audio.py`, then
`Godot --headless --import`. Keep it deterministic (`random.seed` is fixed) so
regenerating is reproducible.

This is placeholder-grade by design. When real audio is sourced, drop WAV/OGG
into `audio/` under the same names and the code picks them up unchanged.

## Current inventory

- **Weapons**: `shot_ar`, `shot_smg`, `shot_shotgun`, `shot_sniper`, `reload`.
- **Combat feedback**: `hit` (you landed a shot), `kill`.
- **Movement**: `step_a` / `step_b` (alternated per stride), `jump`, `land`.
- **Match/UI**: `round_start`, `victory`, `defeat`, `ui_click`.

## Routing & mixing

- One **`SFX` bus** (created in `Settings._ensure_sfx_bus`), sends to Master;
  `Settings.sfx_volume` drives its linear gain — the single mute/volume gate.
  Every gameplay sound MUST route through `bus = &"SFX"`, never play on Master
  directly, or the volume slider won't touch it.
- **Spatial vs 2D**: world events (shots, footsteps, impacts) use
  `AudioStreamPlayer3D` so direction and distance carry; UI/match-state cues
  (click, round start, victory) use non-positional `AudioStreamPlayer`.
- **Distance tuning** (already set, keep consistent): gunfire
  `max_distance 80, unit_size 14` (carries across a duel arena); footsteps
  `max_distance 18, unit_size 4` (close-range tells, not map-wide spam).
- **Local player silence rule**: the local first-person player does NOT play
  its own footsteps/jump/land (`_play_move_sound` early-returns when `camera`
  is set) — own-step noise glued to the camera is annoying and uninformative.
  Bots and PUPPET opponents are audible. This mirrors the `_gun_kick`
  camera-guard pattern; do not invert it.

## Adding a sound (checklist)

1. Add the `write_wav` call in `gen_audio.py`; regenerate; import.
2. Play it through a pooled player on the `SFX` bus (reuse one
   `AudioStreamPlayer3D`, set `.stream` then `.play()` — see
   `WeaponManager._audio` and `DuelPlayer._move_audio`). Don't spawn a player
   per shot.
3. Decide spatial vs 2D and set `max_distance`/`unit_size` to its gameplay
   range.
4. Guard spam: gate on an event edge (stride down-beat, state change), not
   every frame.
5. Verify audible in a windowed run; confirm the SFX slider mutes it.

## Prioritized backlog (not yet built)

1. **Per-map ambience loops** — wind (Sky/Icy), lava rumble (Lava), city hum
   (Neon), crowd/market (Solar). Low-volume bus, one streamed loop per map.
2. **Shield break / low-health heartbeat** — survival information the HUD
   alone doesn't convey.
3. **UI hover + equip/confirm** — the lobby/locker only has `ui_click`.
4. **Pickup + loot sounds** — health/shield/ammo/overdrive each distinct.
5. **Footstep surface variants** — metal catwalk vs snow vs stone (swap the
   step stream by the material under the player).
6. **Music stingers** — round start build, victory/defeat themes (currently
   single tones). Out of scope until a composer/source exists.

## Out of scope

Voice lines, a full music score, dynamic/adaptive music systems. Real
recorded SFX libraries (revisit when sourced — the pipeline already supports
dropping them in by filename).
