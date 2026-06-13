# Tropical Maps — Design Spec (Tropic Atoll + Duelverse Archipelago)

**Date:** 2026-06-13
**Status:** Approved
**Concepts:** `previews/map-concepts/mini-arena-bird-concept.png` (mini),
`previews/map-concepts/battle-royale-bird-concept.png` (full).
**Depends on:** `2026-06-13-tropical-art-foundation-design.md`, the BR mode design,
and `2026-06-13-cities-and-relief-guide.md` (pads, district grammar).

## Why

These two top-down renders are the target look for the game's Mini Royale and
Battle Royale maps. We build them faithfully to the concept (layout, POIs,
silhouette) and adapt spacing/routes/cover for balance. They become the **default**
mini/full BR maps; the existing `NeonBasin`/`DuelverseIsland` stay reachable via the
`DUELVERSE_BR_MAP=neon` override in `BrConfig.make_map()`.

Sizes are fixed by the tuned zone tables in `BrConfig`: **mini = 200m**,
**full = 400m**. Both build on `ReliefTerrain` with district pads (height 0) and
`build_relief_water()` so the playfield reads as land sinking into turquoise sea.

---

## Map A — Tropic Atoll (Mini Royale, `tropic_atoll.gd`, 200m)

A compact, roughly star-shaped tropical island: a temple/totem hub at center with
radial **dirt paths** out to ~6 outer huts on the arms, sand shoreline, palms,
crags, wooden bridges over shallow gaps. Hottest fight is the center.

**Atmosphere:** bright tropical noon (foundation preset). `footstep_surface = ""`.
Optional surf/wind ambience.

**Relief:** `build_relief_ground(grass_tropic, amplitude≈4.0, SEED, pads)` with one
pad per POI; gentle rolling between arms; edges sink to water. `build_relief_water()`
(turquoise). Sand applied as a shoreline ring (deco band + beach landing pad).

**POIs (pad center / radius / roof tint):**
| POI | dir | roof | enterable | role |
|---|---|---|---|---|
| **Totem Temple** | center, r≈28 | terracotta (GLB roof + `totem_crystal`) | yes (open shrine) | landmark, top loot, center fight |
| Blue Longhouse | NW, r≈14 | blue `roof_tile` | yes (`"hut"`) | rotate point |
| Red Workshop | E, r≈13 | red `roof_tile` | yes | side loot |
| Green Canopy Camp | SE, r≈13 | green `roof_tile`/canvas | yes | foliage cover |
| Stilt Hut | S over shallows, r≈12 | thatch | yes | risky water-side loot |
| Watchtower | NE, r≈12 | thatch + platform | partial (climb) | high ground + jump pad |
| Beach Landing | SW, r≈12 | open palapa | no | sand drop-in, palms |

**Buildings:** code-built tropic_wood walls with ≥2 doorways, `thatch_roof`/tinted
`roof_tile` caps (use a small roof helper — pitched/hipped prisms, not flat slabs),
furnished via `interior_pass(..., "hut")`. Scale sanity: doors ≥2.2m, ceilings ≥2.6m.

**Routes:** radial `dirt_path` strips from center to each arm; 1–2 **wooden bridges**
across the gaps between adjacent arms; `add_jump_pad` at the Watchtower and one arm
for vertical play. Shoreline crag ring + palms/bushes via `scatter_terrain_cover`.

**Loot/spawns:** `loot_cluster` per POI + scattered open-ground spawns seated with
`seat()`; 4 `add_spawn` around the rim facing in. `bake_navmesh()` last.

---

## Map B — Duelverse Archipelago (Battle Royale, `duelverse_archipelago.gd`, 400m)

A large archipelago of distinct biome districts around a central green forest hub,
connected by **dirt roads, wooden bridges over water inlets, and ziplines** between
high points. Faithful to the concept's biome placement.

**Atmosphere:** tropical daytime, slightly more aerial-perspective fog than the mini
(400m depth). Volcano adds local embers; frozen peak reads cool.

**Relief:** `build_relief_ground(grass_tropic, amplitude≈6.0, SEED, pads)` (7 pads),
`build_relief_water()`. Biome ground swapped per-district by each builder's own floor
pad (snow/volcanic/jungle/sand), matching the existing district pattern.

**Districts (concept → builder):** new tropical builders live in
`scripts/maps/br/tropic_districts.gd` so the neon `BrMapKit` builders are untouched;
adapt their proven structure (towers/ramps/shelf/panels) with daytime palettes.
| District | dir | basis | features |
|---|---|---|---|
| **Festival Grove** | center | new (forest hub) | round market structure, pavilion tents, `blossom_tree` cluster, dense loot — hottest |
| **Frozen Peak** | NW | adapt `district_icy_overlook` | raised snow shelf, comms towers, ramps, `snow006` |
| **Volcano Bastion** | NE | adapt `district_lava_fissure` as a peak | `volcanic_rock`, lava channels (`hazard_floor`), ruined fort, embers |
| **Solar Array** | E | adapt `district_solar_flats` | tilted panel rows, pavilion, open sightlines |
| **Coastal Town** | W | adapt `district_neon_core` (daytime) | clustered enterable colored-roof houses, plaza, market |
| **Harbor Docks** | SW (edge/water) | adapt `district_sky_docks`/`foundry_yard` | blue platform on `dock_post` stilts, cranes, warehouse, zipline anchor |
| **Canyon Arena** | SE | new (desert/rock) | round arena structure, rocky cover, low ground |

**Connective tissue:** main `dirt_path` ring road touching each district; wooden
bridges over water inlets between landmasses; **ziplines** (Area3D + visual cable)
from high points (Frozen Peak, Volcano, Harbor crane) down toward the hub — fast
rotation, reward for taking high ground. Shoreline crag ring; `scatter_terrain_cover`
between districts; loot scatter.

**Perf/nav:** `apply_distance_culling()` then `bake_navmesh()` last.

**Spawns:** ring of `add_spawn` near the shoreline facing inland (drop-style), seated.

---

## Wiring
`scripts/br/br_config.gd` `make_map()`:
```gdscript
func make_map() -> BrMapKit:
    if str(OS.get_environment("DUELVERSE_BR_MAP")) == "neon":
        return DuelverseIsland.new() if max_players > 8 else NeonBasin.new()
    return DuelverseArchipelago.new() if max_players > 8 else TropicAtoll.new()
```

## Verification
Per the foundation spec for art, then per-map:
1. `Godot --headless --import`.
2. Render overview + eye-level shots of each map (extend the BR/relief screenshot
   harness; `DUELVERSE_BR_MAP` selects). **Look at the PNGs** vs the concepts: no
   floating/clipped geometry at pad edges, terrain/textures read, landmarks visible
   from approaches, shoreline reads as land, water turquoise.
3. Enter buildings (interior shot harness): furnished, lit, lanes clear, loot on
   furniture.
4. `res://tests/sim_test.tscn` + BR sim/roam: bots path across bridges/ramps/
   ziplines without snagging; navmesh baked last; spawns/loot seated on relief.
5. Scale sanity (doors/ceilings vs ~1.8m capsule); web perf (culling, particle/light
   budgets).
