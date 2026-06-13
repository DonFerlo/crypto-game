# Premium 3D Art Direction + Agent Prompt

Date: 2026-06-12
Status: standing requirement for map, character, weapon, prop, and environment work

## Goal

Duelverse should look like a real competitive arena shooter, not a graybox with
plain boxes. Every 3D change must improve both gameplay readability and visual
believability: recognizable places, purposeful routes, textured materials,
crafted silhouettes, environmental storytelling, and enough detail that a player
would believe the arena exists outside the duel.

This is the quality bar future agents must follow before touching maps,
characters, weapons, props, pickups, lobbies, or generated GLBs.

## Copy-Paste Prompt For Any Agent

You are working on Duelverse, a Godot 4.6 browser-first 1v1 arena shooter. Treat
premium 3D presentation as a core gameplay requirement, not decoration. Do not
ship plain blockout geometry as final art.

Before changing a map, character, gun, prop, or object:

1. Read `AGENTS.md`, the relevant spec in `docs/superpowers/specs/`, and this
   file.
2. Inspect the existing asset pipeline and current scene/code for the thing you
   are changing.
3. Define the fantasy in one sentence: what real or stylized place/object is
   this, why does it exist, and what should a player remember after one round?
4. Build a gameplay-first layout, then add art that supports it. Routes must
   connect logically; stairs, bridges, doors, rooftops, jump pads, and cover must
   have believable starts, ends, and purposes.
5. Replace "a box with a color" with layered construction: base form, bevels,
   trims, seams, surface material, wear, grime, cracks, panels, bolts, signage,
   lighting, decals, and scale cues.
6. Use PBR/triplanar materials from `assets/textures/` where possible. Large
   floors and walls need normal/roughness detail, not flat colors.
7. For complex 3D assets, edit or add source scripts under `tools/blender/` and
   regenerate GLBs. Never hand-edit generated `assets/models/*.glb`.
8. Keep browser performance in mind: prefer reusable modular meshes/materials,
   readable silhouettes, sensible particle counts, and collision that stays
   simple even when visuals are detailed.
9. Run the required import and verification commands from `AGENTS.md`. After
   screenshots render, actually inspect the PNGs and fix obvious blandness,
   incoherence, scale issues, or broken routes before claiming done.

10. Model every hero asset (weapon, character, signature prop) in Blender and
    export a GLB. Code-built primitive assemblies (`BoxMesh`/`CylinderMesh`
    stacked in GDScript) are blockout only — they may never ship as the final
    look of something a player stares at.

If the result still looks like boxes placed on a floor — or a gun made of
boxes glued together — the task is not done.

## The Blocky-Asset Anti-Pattern (Read This First)

The #1 recurring quality failure in this project: an agent assembles an asset
from a handful of axis-aligned boxes and cylinders, gives them nice materials
and a glow strip, and calls it premium. It is not. A bunch of cuboids joined
at right angles reads as a toy no matter how good the materials are, because
**realism lives in the silhouette and the edges**, not the albedo.

What makes a model read as real:

- **No raw 90° edges.** Every edge a player can see gets a bevel/chamfer
  (Blender Bevel modifier or bevelled loop cuts). Real manufactured objects
  have no infinitely sharp corners; this is the single highest-impact change.
- **Fused, continuous forms.** Parts must flow into each other (booleans,
  bridged loops, shared surfaces), not float as separate primitives that
  visibly interpenetrate. A receiver and a handguard are one continuous body
  with a seam line — not two boxes overlapping.
- **Curvature where the real object curves.** Grips are sculpted for a hand,
  stocks taper, magazines curve, barrels are tapered cylinders with a bored
  muzzle, trigger guards are loops with an actual hole (boolean cut), fenders
  and hulls are swept profiles. If the reference photo shows a curve, the
  model needs one.
- **Profile-driven shapes.** Build from a side-profile reference of the real
  object class (extrude/loop-cut a profile), instead of approximating it with
  stacked rectangles. Proportions come from the reference, not from taste.
- **Detail at three scales.** Primary form (silhouette), secondary forms
  (cutouts, vents, rails, panel insets — modeled, not painted), tertiary
  detail (screws, seams, grip stippling, wear — geometry or normal map).
- **Shading care.** Mark sharp/smooth edges deliberately, use weighted
  normals or autosmooth; a faceted cylinder with default flat shading screams
  placeholder.

Hard reject test before claiming done: open the render and ask, "can I point
at any visible part that is an obvious unbevelled cuboid?" and "would I
recognize this silhouette as the real object in 0.5 seconds?" If the first is
yes or the second is no, keep modeling. Browser budgets are not an excuse —
a 3–8k triangle weapon with bevels and good normals is cheap and looks real;
twenty boxes look cheap at any poly count.

## Visual Quality Bar

Every major visible surface needs four layers:

- **Primary material:** concrete, asphalt, brick, metal plate, snow, ice, lava
  rock, fabric, rubber, glass, ceramic, wood, or another specific material.
- **Macro shape:** bevels, thickness, broken edges, slopes, columns, arches,
  alcoves, pipes, vents, rooflines, supports, frames, or carved terrain.
- **Surface detail:** cracks, seams, tile divisions, scuffs, stains, dents,
  chipped paint, moss, snow buildup, soot, rust, dust, puddles, scorch marks,
  emission strips, or decals.
- **Purpose cues:** signs, cables, doors, railings, drainage, crates, machinery,
  market objects, benches, banners, lights, barricades, control panels, or other
  props that explain why the structure exists.

No large wall, floor, platform, stair, ramp, bridge, tower, building, or weapon
body should remain a single unbroken primitive with a flat color unless it is
temporary blockout code clearly marked as such.

## Map Creation Rules

### Start With A Place, Not Obstacles

A map is a believable place adapted for duels. Do not start by scattering
cover. Start with a readable concept:

- Neon City: rainy backstreet, rooftops, shopfronts, vents, holo signs, wet
  asphalt, service ladders, awnings, alley clutter.
- Sky Platform: engineered floating arena, maintenance struts, warning paint,
  vents, antennas, glass rails, drop hazards, readable bridge supports.
- Lava Pit: basalt mining site or ritual forge, cracked rock, glowing fissures,
  heat haze, metal catwalks, ash, warning lights, lava-safe architecture.
- Icy Outpost: research/military station, snowdrifts, antenna masts, insulated
  walls, ice buildup, watchtowers, roof access, supply crates.
- Solar Courtyard: sunlit market/temple/arcade space, stone paving, fabric
  shade, fountains, solar panels, railings, planters, stall details.
- Foundry Crossing: industrial crossing, furnaces, crane rails, catwalks, pipes,
  slag channels, hazard striping, soot, metal plates.

Each map should have one hero landmark visible from most areas and two to four
secondary landmarks that help players call out positions.

### Make Routes Logical

Before detailing, trace each route:

- Spawn to center.
- Spawn to high ground.
- Spawn to flank.
- High ground back down.
- Health/shield pickup approach and escape.
- Bot waypoint path through each important lane.

Reject geometry that creates nonsense:

- Stairs that end at a wall.
- Doors that cannot be approached.
- Bridges with no support or destination.
- Cover that blocks every sightline without counterplay.
- Rooftops with no believable access.
- Props that trap players or bots.
- Decorative clutter that hides pickups or makes silhouettes unreadable.

### Build With A Three-Pass Workflow

1. **Blockout pass:** simple collision, route timing, spawn safety, sightlines,
   pickup placement, bot waypoints, first-to-five duel flow.
2. **Architectural pass:** replace raw blocks with believable structures:
   thickness, trims, stairs with landings, railings, ledges, supports, door
   frames, roofs, columns, ramps, and modular pieces.
3. **Set-dressing pass:** add materials, decals, wear, props, lights, VFX, signs,
   sound-ready landmarks, and small asymmetrical details that do not break
   fairness.

Do not skip pass 2. Set dressing on raw boxes still looks unfinished.

### Arena Gameplay Constraints

Keep the arena fair and readable:

- Two viable routes from each spawn to the main fight.
- At least one counter-route to every strong high-ground position.
- Sightlines long enough for rifles but broken enough for movement and healing.
- Cover heights that intentionally support crouch, head peeks, full-body cover,
  and slide paths.
- Pickups placed in contestable spaces, not free safe corners.
- Map edges readable through rails, lights, color, warning paint, or geometry.
- Collision simple and predictable. Visual detail may be non-colliding when it
  would snag player movement.

## Characters

Characters must read instantly at shooter distance while still looking premium
up close in the lobby and locker.

Required qualities:

- Strong silhouette from front, side, and three-quarter view.
- Face, clothing, hands, and feet modeled as recognizable forms, not stacked
  primitives.
- Materials that separate fabric, skin/fur, rubber, metal, glass, and emission.
- Outfit details: hood seams, drawstrings, zipper, pockets, cuffs, soles,
  accessories, badges, prints, stitching, or color breaks.
- Gun attach points and gameplay pivots preserved exactly as documented in
  `AGENTS.md`.
- Turntable renders compared against `assets/skins/*.png` before import.

The mascot GLBs are generated by `tools/blender/mascot_models.py`. Iterate the
script, regenerate, inspect `/tmp/dv_model_<char>_<view>.png`, then run Godot
import. Do not manually edit `assets/models/penguin.glb` or
`assets/models/frog.glb`.

## Weapons

Guns must look like functional firearms a player would recognize from any
modern shooter — not colored bars, and not boxes joined at right angles.

**Pipeline requirement:** weapons are Blender→GLB assets, exactly like the
mascots. The current code-built guns in
`scripts/player/character_factory.gd` (`gun()` and the `_gun_*` helpers,
assembled from `_box`/`_cyl_z` primitives) are legacy blockout. Any task that
touches weapon visuals must replace or extend them via a Blender script
(`tools/blender/weapon_models.py` or similar) exporting to
`assets/models/weapons/<id>.glb`, with `CharacterFactory.gun()` loading the
GLB and keeping the primitive build only as a missing-file fallback. Do not
add more primitive geometry to the GDScript builders as "final" art.

**Modeling workflow per weapon:**

1. Pick a real-world reference class (AR-15-pattern rifle, pump shotgun,
   bullpup SMG, bolt sniper…) and match its side-profile proportions:
   barrel-to-receiver length ratio, grip angle (~70–75°, never vertical),
   magazine position relative to trigger, stock drop, sight height.
2. Block the profile in Blender from the side view, then give it width with
   varying thickness — receivers are wider than barrels, handguards are
   octagonal or rounded, grips are narrowest at the web of the hand.
3. Cut real features with booleans/insets: trigger guard with a real hole,
   ejection port, magazine well, muzzle bore, handguard vents, optic window.
4. Bevel everything visible; weighted normals/autosmooth; check the
   silhouette from the player's actual viewmodel angle, not just the side.
5. Apply layered materials per the anti-pattern section: gunmetal body,
   polymer/rubber furniture, glass optic with emissive reticle, sci-fi
   energy-cell accents in `def.tint`. Wear on edges (lighter metal on
   bevels) sells realism cheaply.
6. Render previews to `/tmp/`, compare against the reference, iterate; then
   export GLB, run Godot import, and verify in the gun screenshot harness
   AND in first-person viewmodel scale.

**Gameplay constraints to preserve:**

- Muzzle tip position drives flash/tracer origin — keep it where
  `weapon_manager`/`fx` expect, or update the attach math with it.
- The gun attaches at the documented hand socket; origin and -Z facing must
  match the existing convention.
- Distinct class silhouettes at a glance: long heavy sniper, stubby SMG,
  twin-tube shotgun, mid-length AR. The per-weapon `def.tint` emissive is
  the team/rarity accent — keep it visible but secondary.
- Budget: roughly 3–10k triangles per weapon is fine for the browser. Spend
  triangles on bevels and silhouette, not hidden internals.

## Props And Pickups

Props must explain the world and support player navigation.

Good props:

- Fit the map fantasy and location.
- Have believable scale relative to the player.
- Avoid blocking movement unless intentionally used as cover.
- Use material/detail layering, even when simple.
- Help callouts: "vending," "fountain," "tower," "forge," "market stall,"
  "antenna," "crane," "bridge."

Pickups should be staged like game objects: pads, glow rings, decals, hazard
markings, small bases, light cones, or nearby props. Do not leave pickups
floating in empty space unless the map fiction supports it.

## Materials And Texture Direction

Prefer the existing PBR texture sets in `assets/textures/`:

- `asphalt010` for roads and worn dark ground.
- `concrete034` for walls, barriers, and urban structures.
- `corrugatedsteel005` and `metalplates006` for industrial panels, bridges,
  catwalks, and weapon parts.
- `pavingstones070` for courtyards and old city floors.
- `planks021` for stalls, ramps, crates, or temporary structures.
- `rock035`, `lava004`, `snow006`, and `ice004` for biome-specific maps.
- `fabric030` for awnings, banners, soft props, or character clothing where
  appropriate.

Use triplanar mapping or proper UVs so textures do not stretch. Vary tint and
scale by object type. Add roughness and normal maps for large surfaces.

## Lighting And Atmosphere

Lighting should make routes readable and the scene memorable:

- Use warm/cool contrast to separate lanes and landmarks.
- Put subtle light at doorways, stairs, pickups, jump pads, and map edges.
- Avoid flat ambient-only scenes.
- Keep enemies readable; do not drown playable space in bloom, fog, or glare.
- Use VFX sparingly but meaningfully: rain, steam, sparks, snow, lava embers,
  fountain mist, hologram flicker, aurora bands.

Every map should have a distinct color script, but do not make the entire scene
one hue. Use accents and material contrast.

## Blender And Asset Pipeline

Use Blender scripts when building substantial meshes:

- Put source scripts in `tools/blender/`.
- Export generated game assets under `assets/models/` or `assets/maps/`.
- Render preview images to `/tmp/` for visual review.
- Preserve scale, origin, facing, named sockets/pivots, and collision needs.
- Run `/Applications/Godot.app/Contents/MacOS/Godot --headless --import` after
  adding or regenerating GLBs, PNGs, textures, or class-name scripts.

If the asset is gameplay-critical, keep collision in Godot simple and separate
from visual mesh complexity.

## Definition Of Done

A 3D art task is not complete until all applicable checks pass:

- The work has a clear fantasy and at least one memorable landmark or
  silhouette.
- No visible part of a hero asset (weapon, character, signature prop) is an
  unbevelled axis-aligned primitive; forms are fused and curved per the
  anti-pattern section, and hero assets ship as Blender-generated GLBs.
- No final large surface is a plain untextured flat color.
- Stairs, ramps, doors, bridges, rooftops, and platforms connect logically.
- Every strong position has a counter-route.
- Materials include texture/normal/roughness detail where appropriate.
- Props and details reinforce the world instead of random clutter.
- Collision and bot paths still support combat.
- Godot import has been run after new/regenerated assets.
- Relevant sim/settings tests pass, with flaky sim rerun as documented.
- Relevant screenshot harnesses have been run.
- The generated PNGs were visually inspected before reporting completion.

## Review Questions Before Claiming Done

Ask these directly while looking at the screenshot:

- Would a player remember this arena after one match?
- Could a player describe locations with natural callouts?
- Does this look like a place, or just obstacles?
- Would the gun/character pass as an asset from a commercial shooter, or can
  you still see the individual boxes it was built from?
- Are floor/wall/stair materials believable up close?
- Are there enough cracks, seams, trims, panels, supports, signs, lights, and
  wear to avoid the graybox look?
- Can bots and players move through every route without snagging?
- Is the scene fair enough for wagers, where players will blame the map if
  readability is poor?

If any answer is weak, keep iterating.
