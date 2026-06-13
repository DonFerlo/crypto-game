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

Same pipeline as `weapon_models.py`: profile-driven, bevelled, smooth-shaded
GLBs exported to `assets/models/props/<id>.glb`, preview renders to
`/tmp/dv_prop_<id>.png`. Kit (YAGNI — only what the map passes below need):

- `palm` — trunk with curve + taper, frond crown (replaces Solar cone-stacks).
- `boulder_a`, `boulder_b`, `boulder_c` — displaced icospheres, irregular
  silhouettes (replace Lava plain cones; reusable on Icy).
- `antenna` — lattice mast with dishes/emissive beacon (Sky + Icy landmark).
- `barrel` — ribbed drum with welded rim seams (Icy/Neon dressing).

Loader: `PropFactory` (`scripts/maps/prop_factory.gd`), mirrors
`CharacterFactory._model`: loads the glb, returns null if missing — maps must
not ship primitive fallbacks for these.

### 2. Per-map passes (worst-first order)

Each pass touches only the map's `_ready`/build code: swap flat materials for
the PBR sets in `assets/textures/` (triplanar where UVs are absent), add the
four spec layers (material, macro shape, surface detail, purpose cues), tune
environment/lighting. Collision shapes and layout coordinates do not move.

- **Lava Pit**: `rock035` basalt ground, GLB boulders for the cone "rocks",
  emissive fissure strips in the floor, `metalplates006` catwalk/platform
  trims, warning lights at edges, fog/sky tuned from flat red void to a
  readable forge-site palette.
- **Sky Platform**: fix near-black rendering (sky/ambient energy), warning
  paint on platform edges, glass rails, support struts under bridges,
  antenna GLB as hero landmark.
- **Solar Courtyard**: GLB palms, `fabric030` awnings over the stalls,
  fountain/planter detail on the existing courtyard pieces.
- **Icy Outpost**: snowdrift wedges along walls, antenna GLB landmark,
  ice-buildup trims, boulder variants as snow-covered rocks.
- **Neon City**: lightest — material variation on building slabs, awnings,
  one or two extra holo signs.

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
