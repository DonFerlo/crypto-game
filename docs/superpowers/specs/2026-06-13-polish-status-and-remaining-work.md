# Polish Status & Remaining Work

Date: 2026-06-13
Status: handoff snapshot of the art / animation / audio / game-feel effort

This captures the state of the presentation-and-feel work so the next session
(or a fresh reader) knows what's done, what's verified, and what's genuinely
left — without re-deriving it from the git log.

## What was built (this effort)

All of the following is implemented, verified, committed to `main`, and has a
standing guide under `docs/superpowers/specs/`.

| Area | Outcome | Guide |
|---|---|---|
| Weapons | 4 Blender→GLB guns (AR/shotgun/SMG/sniper) replacing primitive box-stacks; per-weapon emissive tint | `2026-06-12-premium-3d-art-direction.md` (weapons §) |
| Props | Organic GLB kit: palm, jagged crags, boulders | premium art direction |
| Maps | Premium pass on all 5 duel maps (crags/palms, Lava relit) | `2026-06-13-map-premium-pass-design.md` |
| Relief | `ReliefTerrain` heightfield (visual + collider from one noise field, navmesh-bakeable) | `2026-06-13-cities-and-relief-guide.md` |
| Interiors | Furniture kit + `interior_pass()` for enterable buildings; back doors added | `2026-06-13-interior-design-kit.md` |
| Characters | Procedural animation: head-pitch tracking, glide pose, landing squash, hit flinch, idle breathing | `2026-06-13-character-animation-audio-design.md` |
| Audio | Footsteps (+ surface variants), jump/land, pickup, shield-break, low-HP heartbeat, UI hover/equip, per-map ambience | `2026-06-13-audio-direction.md` |
| VFX | Death burst, pickup burst, shield shatter, overdrive aura | `2026-06-13-vfx-standards.md` |
| Game feel | Tuning philosophy + knob map documented | `2026-06-13-game-feel-guide.md` |
| Character pipeline | End-to-end "add a mascot" recipe | `2026-06-13-character-creation-guide.md` |

Verification harnesses added: `tests/map_shot.tscn`, `tests/relief_shot.tscn`,
`tests/interior_shot.tscn`, `tests/anim_shot.tscn`, `tests/fx_shot.tscn`,
`tests/gun_shot.tscn`. Each renders to `/tmp/dv_*` for visual inspection.

## How it was verified

- Every art change inspected in rendered PNGs (not assumed from "it compiles").
- Combat sims pass per map (with the documented `sim_test` flake reruns).
- BR loop test + net test green.
- Animation proven *in motion* (head pitch ±, flinch squash) via `anim_shot`,
  not just a static locker render.

## Remaining work

### Deliberately deferred (design choices, not gaps)
- **Screenshake / hitstop** — intentionally absent; they hurt aim tracking in
  a 1v1 duel and cause motion discomfort. If ever added: tiny, kill-only,
  settings-gated. See game-feel guide.
- **Music / score** — needs a real composer or sourced audio; the
  `gen_audio.py` synth is for SFX, not a soundtrack.

### Needs the user (cannot be done autonomously)
- **Playtest for feel & mix.** Everything mechanically verifiable is verified,
  but responsiveness (kick weight, glide read, footstep cadence) and audio
  balance (ambience dB, heartbeat, hover-tick loudness) are subjective. These
  are one-line nudges in `gen_audio.py` / the `add_ambience` calls once heard.

### Lower-priority polish backlog (optional, not blocking)
- UI: per-button click coverage beyond the current per-action `ui_click`.
- Audio: distinct loot-by-type sounds; music stingers for round start/win/lose.
- VFX: persistent bullet-hole decals (currently transient impact only).
- Characters: more skins (the creation guide makes this a ~1–2h task each).

## Not part of this effort (live in the repo, owned elsewhere)

A parallel track is mid-flight and has its own in-progress/uncommitted work —
left untouched here:
- BR networking (NetBrServer/Client), staked-royale wiring, minimap.
- Lobby "Broadcast Hero" redesign.
- Relief-terrain integration into the BR map kit.

## Bottom line

The art / animation / audio / feel polish thread is complete. The next move is
a hands-on playtest; after that, the biggest *new* directions are product-level
(Solana wager-flow polish, new maps/characters via the now-documented
pipelines) rather than leftover work.
