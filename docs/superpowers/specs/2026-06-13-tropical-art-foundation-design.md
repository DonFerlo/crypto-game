# Tropical Art Foundation — Design Spec

**Date:** 2026-06-13
**Status:** Approved (plan: tropical maps)
**Depends on:** `2026-06-12-premium-3d-art-direction.md` (4-layer surface bar,
Blocky-Asset Anti-Pattern), `2026-06-13-cities-and-relief-guide.md`,
`2026-06-13-interior-design-kit.md`, `2026-06-13-vfx-standards.md`.

## Why

Two new maps (a mini-royale tropical island and a battle-royale archipelago) are
authored from top-down concept art in `previews/map-concepts/`. They are bright,
daytime, **tropical** — a palette the project has never built. The existing PBR
texture sets (rock/concrete/snow/lava/asphalt/…) don't cover sand, grass, packed
dirt, thatch, painted island roofs, or temple stone, and the existing daylight
maps don't exist either. This spec defines the **shared art foundation** both maps
draw from: generated textures, new organic props, a tropical interior style, a
daytime atmosphere preset, and turquoise water.

## 1. Procedural texture generator (`tools/gen_textures.py`)

Python (numpy + Pillow), CLI-shaped like `scripts/gen_audio.py`. Bakes **seamless,
tiling** PBR sets into `assets/textures/` so `MapBase.pbr_mat("<name>", …)` picks
them up with zero extra wiring (it already auto-loads `_color/_normalgl/_roughness/
_emission`).

**Output format (match existing sets):** 1024×1024 RGB JPEG, names
`<id>_color.jpg`, `<id>_normalgl.jpg`, `<id>_roughness.jpg`, optional
`<id>_emission.jpg`. Triplanar mapping means no UV authoring; tiles must be
seamless in both axes.

**Technique:**
- Tileable value/fractal noise via **periodic** lattice (wrap coordinates) so every
  layer tiles. Domain-warp for organic surfaces, Worley/cellular for pebbles &
  cells, directional banding for planks/thatch.
- Build a single-channel **height field** per surface; derive `normalgl` with a
  Sobel gradient (OpenGL/+Y green) and `roughness` from a height/cavity blend +
  per-material base. Albedo = base color ramp modulated by height + grain.
- Every surface must satisfy the 4-layer bar: macro pattern, surface detail
  (grain/cracks/weave), and tonal variation — never a flat fill.

**Surfaces (id → use):**
| id | use | notes |
|---|---|---|
| `sand_beach` | shorelines, beach landing | fine grain + soft ripples, warm |
| `grass_tropic` | island/biome ground | lush clumpy green, subtle patches |
| `dirt_path` | radial paths, roads | packed earth, footworn, pebbles |
| `jungle_floor` | forest hub ground | leaf litter over dark soil |
| `thatch_roof` | hut roofs | woven straw, directional rows |
| `tropic_wood` | hut walls, decks, docks | warm plank with grain & gaps |
| `roof_tile` | painted hut/town roofs | **white base**, tinted per building via `pbr_mat` tint (blue/red/green/orange) |
| `temple_stone` | totem platform, ruins | carved volcanic block, mossy seams |
| `volcanic_rock` | volcano bastion | dark basalt, fine cracks (+ optional emission veins) |
| `water_normal` | water shader normal | dual-scale ripples for the animated plane |

**Reuse (don't regenerate):** `rock035` (crags/cliffs), `snow006` (frozen peak),
`lava004` (lava flows) already match their biomes.

**Verify:** open every PNG; confirm seamless tiling (no visible repeat seam) and
that each reads as its material. Then `Godot --headless --import`.

## 2. Organic props (`tools/blender/prop_models.py`, extend)

Same conventions as the existing pipeline (Z-up, origin at base, neutral material
that maps override via `glb_prop(..., override)`; renders previews to
`/tmp/dv_prop_*.png`). The existing `palm`, `crag_a/b`, `boulder_a/b` stay.

Add organic shapes primitives can't fake:
- `jungle_tree` — broadleaf canopy tree (forest filler).
- `fern_bush` / `banana_bush` — low foliage clump (ground cover / soft cover).
- `bamboo` — clustered tall stalks.
- `blossom_tree` — the pink/magenta festival tree from the BR concept hub.
- `driftwood` — beached log (shore decoration / low cover).
- `dock_post` — mooring piling for piers/stilt huts.

Signature landmark GLBs (the concept's hero focal point):
- `totem_crystal` — the glowing blue idol/crystal core of the central temple
  (authored white-emissive "Cell"-style material so the map tints it).
- `temple_roof` — the terracotta conical/tiered temple roof (a fused curved form
  primitives read as a toy).

Generic huts/buildings stay **code-built** via the MapBase kit (solid_box +
layered deco), per the art direction — only organics/hero shapes go to Blender.

**Verify:** `Blender -b -P tools/blender/prop_models.py`, review `/tmp/dv_prop_*.png`
against the concept, iterate, then `Godot --headless --import`.

## 3. Tropical interior style (`MapBase.interior_pass` "hut")

Add a `"hut"` style alongside `shop`/`industrial`/`outpost`:
- Floor: `tropic_wood` (warm planks).
- Light color: warm lantern (`Color(1.0, 0.86, 0.62)`).
- Dressing: crouch counter + shelf sightline-breaker (existing furniture), plus a
  woven/crate accent. Same fairness guarantees (≥2 entries handled by the caller,
  clear door lane, ≤1.05m mid-room cover, lit door + center, loot on furniture).

## 4. Daytime tropical atmosphere (reuse `BrMapKit.br_atmosphere`)

`br_atmosphere` is already palette-driven; no code change needed beyond a documented
**preset** the maps pass. Bright tropical noon:
- Sky: deep blue zenith, bright pale-cyan horizon, sandy ground bounce.
- Sun: warm-white, high energy, **higher angle** (short shadows) — set
  `sun_angle` steeper than the neon maps; strong key.
- Fog: thin, warm/cyan, **low density** (clear tropical air; just enough aerial
  perspective on the 400m map). Minimal height fog.
- Fill: cool sky-blue bounce, low energy.
- Motes: warm pollen/dust (`add_light_motes` with a pale-gold color), sparse.

## 5. Turquoise water (`BrMapKit.build_relief_water`, enhance)

Replace the flat dark plane material with a tropical look while staying
web-safe and deterministic:
- Turquoise albedo, depth-tinted toward deep teal; low roughness with a faint
  specular sheen; gentle emission so shallows glow.
- Animated normals from `water_normal` (scrolling UV via a small shader **or**
  two scrolling `NoiseTexture2D` layers if a shader is overkill). No reflection
  probes (Forward+-only). Keep `kill_y` behavior unchanged.

## Verification (foundation)
1. `python3 tools/gen_textures.py` → inspect all PNGs (seamless, reads correctly).
2. `Blender -b -P tools/blender/prop_models.py` → review `/tmp/dv_prop_*.png`.
3. `Godot --headless --import`.
4. A relief-demo-style still confirming the new materials/props apply on terrain
   and water reads turquoise before building full maps.
