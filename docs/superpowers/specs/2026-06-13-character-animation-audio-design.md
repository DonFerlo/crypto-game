# Character Animation, Creation Guide & Audio Direction

Date: 2026-06-13
Status: approved (user), implementing
Parents: premium art direction (quality bar), mascot pipeline (AGENTS.md)

## 1. Character animation upgrades

Approach: extend the existing **procedural pivot animation** (LegL/LegR
precedent) rather than skeletal rigs — chibi mascots suit bouncy procedural
motion, it stays deterministic for netplay, and there are no animation
assets to manage. Pieces:

- **Head pivot**: `mascot_models.py` adds a top-level `Head` empty per
  mascot (parents skull/face/eyes/hood-up parts). `player.gd` drives
  `Head.rotation.x` from `look_pitch` (×0.55, clamped) — opponents' vertical
  aim becomes readable; pitch already replicates to puppets.
- **Glide pose**: while `gliding`, legs trail back and the body pitches
  forward slightly (replaces the generic air-tuck during glide).
- **Landing squash**: short y-squash tween on floor contact after airtime.
- **Hit flinch**: small squash pulse in `take_damage`.
- **Idle breathing**: gentle bob when near-stationary (also livens the
  lobby/locker poses).

Existing motion kept as-is: hip leg swing, run bob, strafe lean, crouch
squash, death tip-over.

## 2. Character creation guide

`docs/superpowers/specs/2026-06-13-character-creation-guide.md` — the
end-to-end recipe for adding a mascot: concept sheet → build function in
`mascot_models.py` (conventions: feet origin, -Z facing, ~1.5u, top-level
LegL/LegR/Head pivots, hand positions, `Fabric` material name) → turntable
review → import → `CharacterFactory.by_id` + `Settings` registration →
locker tile → verification (locker_shot + sim).

## 3. Audio

- **Footsteps now**: `gen_audio.py` grows footstep (×2 variants), jump and
  land WAVs; `player.gd` plays steps on walk-cycle beats through a pooled
  `AudioStreamPlayer3D`, land sound on touchdown. Spatial: footsteps audible
  ~12m — they are information, not decoration.
- **Direction doc**: `2026-06-13-audio-direction.md` — inventory of existing
  sounds, generation workflow (gen_audio.py, stdlib-only), bus/mixing rules,
  spatial conventions, and the prioritized backlog (per-map ambience loops,
  UI hover/equip, shield break, low-health heartbeat, music stingers).

## Verification

- Regenerate mascot GLBs → import → `locker_shot` + turntable renders show
  heads intact, hood/face parts move with the pivot.
- Sim test (bots animate, no errors); net test untouched (pitch already in
  the state packet).
- Footsteps audible in a windowed run; no spam at walk start/stop.

## Out of scope

Skeletal rigs/IK, baked animation clips, music composition, voice. Revisit
rigs only if a future character can't be expressed with pivots.
