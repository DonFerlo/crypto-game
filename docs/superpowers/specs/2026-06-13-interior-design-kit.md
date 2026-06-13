# Interior Design Kit — Enterable Buildings

Date: 2026-06-13
Status: approved (user), implementing
Parents: `2026-06-12-premium-3d-art-direction.md` (quality bar),
`2026-06-13-cities-and-relief-guide.md` (city grammar — interiors extend it)

## Problem

Enterable buildings (Neon Core shops, Foundry warehouse, Icy outpost) are
bare shells: no floor material, no furniture, no interior light, loot floating
in an empty box. Players fight inside buildings; inside must be as authored
as outside.

## Components

### 1. Furniture vocabulary (MapBase helpers)

All pieces are player-scale, rectilinear by nature (counters/shelves ARE
boxes — the Blocky-Asset rule targets hero silhouettes, not furniture), built
with material layering + trim, simple box collision:

- `counter_prop(pos, yaw, length, style_mat, top_mat)` — 1.05m service
  counter: body, overhanging worn top, kick plate. Crouch cover.
- `shelf_unit(pos, yaw, length)` — 1.8m open double-sided shelving: posts +
  three shelf boards, sees feet/heads through it. Sightline breaker and the
  canonical loot stage (loot spawns ON shelves, not floating).
- `interior_light(pos, color, energy)` — ceiling emissive strip + OmniLight.
  Placement rule: one over each entrance, one over the loot zone.
- `table_set(pos, yaw)` — table + two stools (diner/break-room flavor).
- `locker_bank(pos, yaw, count)` — full-height lockers against a wall
  (industrial flavor; wall dressing, not mid-room cover).
- `pallet_stack(pos, yaw, layers)` — planks pallet pile (warehouse flavor,
  low cover).

### 2. interior_pass(center, size, yaw, style)

One call dresses a rectangular shell interior:

- Floor slab with a style material distinct from the street outside
  (`shop` planks / `industrial` + `outpost` concrete-metal mixes).
- Ceiling lights per the entrance/loot rule (positions passed by caller, or
  defaults to front-door + center).
- Furniture arrangement guaranteeing: a clear entry lane (nothing within
  1.2m of the doorway line), one crouch spot (counter), one sightline
  breaker (shelf row), wall dressing per style.

Styles: `shop`, `industrial`, `outpost`.

### 3. Combat rules (added to the cities guide)

- Every enterable room has ≥2 entries (door + back door or vaultable
  window). The Neon Core shops currently have one door — add a back door.
- Interior mid-room cover stays ≤1.1m (crouch) — full-height hides go
  against walls only (lockers), never beside a door.
- Ceilings ≥2.6m clear; doorways ≥2.2m.
- Entrances lit so entering players silhouette; no pitch-black corners
  (every room gets at least center + door lights).

### 4. Application

- Neon Core shops (`district_neon_core`): interior_pass `shop` + back door.
- Foundry warehouse (`district_foundry_yard`): interior_pass `industrial`.
- Icy outpost building (`icy_outpost.gd`): interior_pass `outpost`.

## Verification

- New eye-level interior screenshots (extend `map_shot` camera list or a
  dedicated interior vantage) — inspect the PNGs: lit, furnished, lanes clear.
- `bake_navmesh` still succeeds; BR loop test + duel sims pass (bots must
  still path through the shops).
- Loot spawns sit on shelves/counters, not in air.

## Out of scope

Roofed multi-storey interiors, doors that open/close, interior-specific
audio/decals, Blender furniture GLBs (revisit only if the primitive+trim
furniture fails visual inspection).
