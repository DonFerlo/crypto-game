# All-Maps Premium Art Pass — Design

Date: 2026-06-13
Status: approved (user), implementing
Parent: `2026-06-12-premium-3d-art-direction.md` (quality bar, anti-pattern rules)

## Goal

Bring all five duel maps up to the premium bar set by the gun rebuild: no
graybox surfaces, believable places, GLB props instead of primitive stacks.
Gameplay geometry (collision, routes, spawns, pickups, bot paths) stays
unchanged — this is a materials/lighting/set-dressing pass only.

## Components

### 1. Shared prop kit — `tools/blender/prop_models.py`

Same pipeline as `weapon_models.py`: GLBs exported to
`assets/models/props/<id>.glb`, preview renders to `/tmp/dv_prop_<id>.png`.
Scoped during implementation to the organic shapes primitives can't fake
(MapBase's construction kit already covers antennas, barrels, crates, etc.):

- `palm` — leaning segmented trunk with collar rings, drooping bent fronds,
  coconuts (replaces Solar cone-stacks).
- `crag_a`, `crag_b` — noise-displaced jagged spires, 1.0 unit tall so maps
  scale them (replace Lava and Icy horizon cones).
- `boulder_a`, `boulder_b` — displaced faceted icospheres (rim dressing).

Loader: `MapBase.glb_prop(id, pos, scale, yaw, override)` — deco-only, warns
and returns null when the glb is missing (no primitive fallback). The
`override` material lets the shared crag geometry wear each biome's triplanar
PBR (basalt on Lava, ice on Icy).

### 2. Per-map passes (worst-first order)

Each pass touches only the map's `_ready`/build code: swap flat materials for
the PBR sets in `assets/textures/` (triplanar where UVs are absent), add the
four spec layers (material, macro shape, surface detail, purpose cues), tune
environment/lighting. Collision shapes and layout coordinates do not move.

Implementation note: overview/eye-level inspection (`tests/map_shot.tscn`)
showed the maps were already heavily dressed — the old spawn-camera
screenshots had exaggerated the problems. The pass therefore narrowed to the
genuine offenders:

- **Lava Pit**: smooth-cone horizon crags → jagged crag GLBs in charred
  basalt PBR; boulder piles on the arena rim; environment retuned for value
  range (near-black smoke sky, brighter warm sun 1.15, fog density halved)
  so the basalt reads instead of drowning in uniform mid-red.
- **Icy Outpost**: smooth-cone glacier spires → crag GLBs wearing the ice
  PBR materials.
- **Solar Courtyard**: cone-stack palms → palm GLBs (trunk collision and
  stone planters kept).
- **Sky Platform**: inspection showed it was already solid — only ambient
  (1.5→1.8) and sun (1.3→1.6) raised; the "near-black" original screenshot
  was the spawn camera against a pylon.
- **Neon City**: inspection showed no changes needed.

### 3. Verification (per map, before moving to the next)

1. `Godot --headless --import` after any new glb/texture.
2. Screenshot harness; READ the PNG and answer the spec review questions.
3. `DUELVERSE_MAP=<id>` sim test (rerun for flake) — bots still fight.

## Error handling

Missing glb → `PropFactory` returns null and the map logs a push_warning;
maps must degrade by omitting the prop, never by spawning a primitive stand-in.

## Out of scope

Foundry Crossing (already Blender-built), BR maps (separate effort), any
layout/route changes, new pickups.
