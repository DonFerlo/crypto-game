# Buildings — standalone enterable structures

Five finished, premium, **textured** building GLBs. **Not placed on any map** —
drop them onto a map when needed. Source of truth is
`tools/blender/building_models.py`; never hand-edit the `.glb`.

Regenerate:  `/Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/building_models.py`
(then `Godot --headless --import`). `DV_ONLY=hospital,villa ...` rebuilds a subset.
Previews render to `/tmp/dv_bld_<name>_<view>.png`.

## Shared conventions

- **Units:** metres, real scale. Player ~1.8m; doors ≥2.2m, ceilings ≥2.6m.
- **Origin:** ground centre (X/Z plane), Y up in Godot. Sits flush on a flat pad.
- **Facing:** main entrance faces **-Z (forward)** in Godot.
- **Materials:** real UV-mapped PBR sets from `assets/textures/` (concrete034,
  metalplates006, pavingstones070, planks021, tropic_wood, temple_stone,
  asphalt010, grass_tropic, fabric030 — color+roughness+normal), embedded in the
  GLB as JPEG (world-scale cube-projected UVs, consistent texel density). Glass /
  signage / accents are flat translucent or emissive materials.
- **Interiors:** walk-in — real wall openings, distinct floor material, furniture,
  emissive ceiling lights, ≥2 entries (the hospital/villa have many rooms).
- **Collision:** none baked in. Add simple Godot box colliders per wall/floor when
  you place it (keep colliders primitive; visual mesh ≠ collider).

## Models

| File | What it is | Footprint | Height | Entrances |
|---|---|---|---|---|
| `hospital.glb` | Large 3-storey hospital, many rooms | 40 × 22 m | ~11 m | main portico + ER bay + side-wing door + 2 rear doors |
| `skyscraper.glb` | 6-storey glass office tower | 18 × 18 m | ~29 m (+6 m mast) | front storefront + left side door |
| `yacht.glb` | Beached luxury motor yacht | 5.4 × 20 m | ~7 m | stern swim platform → salon door |
| `gas_station.glb` | Fuel canopy + mini-mart | store 10 × 7.5 m; lot 30 × 22 m | canopy 4.8 m | storefront + rear service door |
| `villa.glb` | Luxury gated villa compound | house 20 × 13 m; plot 44 × 36 m | ~6.6 m | gated drive → front door + rear glass sliders |

### hospital
Three floors over a central-corridor plan: each floor has MANY rooms off both
sides of a long corridor (ground = offices, upper = wards with beds + bedside
tables). Ground-floor lobby with reception + waiting. Two internal stairwells.
Entrances: glazed main entrance under a 2-storey column portico (red cross +
hospital sign), a side **EMERGENCY** ambulance bay with its own canopy, a side-
wing door, and two rear doors. Rooftop: parapet, plant rooms, HVAC, vents, and a
marked **helipad**.

### skyscraper
Six floors (lobby + 5) — deliberately leaner than a mega-tower, effort spent on
quality. Walk-in double-height lobby: marble floor, reception desk, wood feature/
logo wall, lounge sofas + table, planters, elevator core. Furnished Level-2 office
(desk pods, glass-partition meeting room with boardroom table) is visible/enterable
through the curtain wall. Crown with parapet, HVAC, mast + beacon, lit logo.

### yacht
Lofted displacement hull (pointed bow, square transom, flared topsides, boot
stripe, portholes), teak decks. Coherent superstructure: glazed salon (settee,
table, galley) with a flybridge seated **on** the salon roof (forward helm console
+ wheel, aft sun lounge, radar arch). Foredeck sun pad + windlass + bow pulpit;
aft cockpit settee + table; boardable transom swim platform. Authored upright —
tilt + seat on a sand berm to "beach" it.

### gas_station
Tall fuel canopy (red fascia, recessed down-lights) on square steel columns over
two pump islands (four pumps + bollards). Mini-mart: glazed storefront, stone back
wall, parapet + lit fascia sign, stocked shelving aisles, drinks cooler, counter,
tiled floor. Forecourt: asphalt with lane paint, roadside pylon price sign, air
pump, trash.

### villa
Gated compound on a walled, lawned plot. Sliding metal gate + piers, paved
driveway. Two-storey house: open-plan living (sofas, media/TV wall) + kitchen
(island, counter run, fridge) + dining, opening through rear glass sliders to the
backyard; upstairs a master suite (king bed, wardrobe) + two more bedrooms behind
hall partitions; cantilevered glass-rail balcony. Backyard: large pool with stone
coping + lit water, sun loungers, a timber pergola/cabana, planters.
