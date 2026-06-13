# Cities & Relief — Construction Guide

Date: 2026-06-13
Status: standing technique guide for any map with urban blocks or terrain
Quality bar: `2026-06-12-premium-3d-art-direction.md` applies on top of this.
Living reference: `tests/relief_demo.gd` (render via `res://tests/relief_shot.tscn`
→ `/tmp/dv_relief_*.png`) shows every technique below working together.

## The Core Split

**Structures are authored on flats; terrain provides approaches.** Buildings,
streets, and districts sit on flat pads; relief shapes the ground *between*
them (ridgelines, shore drop-offs, valley routes). Never place architecture
on un-padded slopes — floating corners and clipped doorways are the instant
graybox tell.

## Relief (terrain with height)

Use `ReliefTerrain` (`scripts/maps/relief_terrain.gd`) instead of
`build_ground()` when a map needs rolling ground:

```gdscript
var t := ReliefTerrain.new()
t.size = 200.0
t.amplitude = 7.0          # ±meters of hill
t.noise_seed = 0xBA51      # FIXED seed — clients and server must agree
t.add_pad(Vector2(0, 0), 26.0, 0.5)      # flatten under each district
t.add_pad(Vector2(-60, -55), 20.0, 3.0)  # pads can sit at any height
t.material = pbr_mat("rock035", 0.12, Color(0.78, 0.82, 0.7))
add_child(t)
```

Why this implementation and not alternatives:

- One `FastNoiseLite` field drives **both** the visual mesh and a
  `HeightMapShape3D` collider — what you see is what you collide with.
- `HeightMapShape3D` is cheap and stable on web + headless server physics;
  **trimesh terrain stays banned** (the old BrMapKit rule still holds).
- The navmesh baker parses the heightmap collider, so bots path over hills
  with no extra work.
- Heights are quantized to 1cm and seeded — deterministic across peers.

Rules of thumb:

- **Walkability**: defaults give ~25° slopes. The navmesh accepts up to 46°,
  but fights on >30° ground feel bad. Raise `amplitude` only if you add pads
  and stair/ramp access (`stairway()`) to the steep parts.
- **Pads**: one per district/building cluster, radius ≥ footprint + 4m. Pads
  blend back to noise over radius × 1.6 — keep neighboring pads ≥ their
  combined blend apart or the seam ripples.
- **Shores**: edges auto-sink below `size * 0.41` from center, so a water
  plane (~`-6`) + `kill_y` makes an island. Match the BR water look from
  `build_water_boundary()`.
- **Seating props**: `t.height_at(x, z)` returns ground height — seat crags,
  palms, loot, and spawns with it (sink crags 0.3–0.5 so bases bury).
- **Hero terrain** (canyon walls, sculpted cliffs): heightfields can't
  overhang. Use crag GLBs (`glb_prop`) scaled large for cliff faces, or
  author a one-off mesh in `tools/blender/` per the art direction spec.

## Cities (urban blocks)

The district grammar lives in `BrMapKit.district_*` builders — compose those
when the fantasy matches (Neon Core, Foundry Yard, Icy Overlook, Solar Flats,
Sky Docks, Lava Fissure). For new urban work, follow their anatomy:

**Layout (in order):**

1. Streets first: an asphalt deco slab over the pad defines the district
   footprint; building fronts align to it.
2. Blocks of 2–4 buildings with alley gaps (2.5–4m) — alleys are CQB lanes,
   not decoration; check a player fits and a sightline breaks.
3. One landmark per district (tower, sign, antenna, rig) visible from the
   approach routes; secondary callout props (vending, stalls, barrels) at
   corners.
4. Loot/pickups staged on pads, in shops, on roofs — never floating.

**Building anatomy (minimum, per art spec):**

- Shell: `solid_box` with a *textured* facade (`concrete034` etc.), never a
  flat color.
- Parapet cap + ground-floor trim band (steel/contrast material) so top and
  bottom edges read.
- Window faces: `window_mat(color, grid, lit_ratio, seed)` deco planes on
  each big face — vary `lit_ratio` and color per building, vary heights per
  block (1.5–2× spread) so the skyline has rhythm.
- Enterable ground floors where gameplay wants them (see
  `district_neon_core` shops: doorway gaps + interior loot + roof access).
- Signage: `neon_sign()` with `flicker()` on at most one or two — sparingly.

**Scale rules:** doors ≥ 2.2m, ceilings ≥ 2.6m, building widths 7–12m,
tower heights 10–20m on a 200m map. The player is ~1.8m: stand a capsule
next to anything you build and sanity-check.

## Interiors (enterable buildings)

Full spec: `2026-06-13-interior-design-kit.md`. A shell with loot in it is
not an interior. Every enterable room gets `interior_pass(center, size, yaw,
style)` (styles: `shop`, `industrial`, `outpost`) or hand placement from the
same vocabulary: `counter_prop` (1.05m crouch cover), `shelf_unit`
(sightline breaker, loot stage; shots clear the top), `interior_light`
(emissive fixture + OmniLight), `table_set`, `locker_bank` (full height —
wall dressing only), `pallet_stack`.

Combat rules, non-negotiable:

- **≥2 entries per room** (door + back door or vaultable window). One-door
  rooms are camp boxes.
- Mid-room cover ≤1.1m so it's crouch cover, not a free full hide; full
  height only against walls, never beside a doorway.
- A clear entry lane: nothing within 1.2m of the doorway line.
- Lit entrances + lit loot zone (entering players must silhouette); no
  pitch-black corners.
- Floor material distinct from the street so being "inside" reads on the
  minimap of your feet.
- Loot/pickups sit on counters/shelves, not floating mid-air.

Verify with `tests/interior_shot.tscn` → `/tmp/dv_int_*.png` and look:
furnished, lit, lanes clear, bots still path through (BR loop / sim tests).

## Performance (web budget)

- Triplanar PBR materials everywhere on terrain/facades — no UV authoring,
  and one material instance shared per district.
- `apply_distance_culling()` after building: small meshes stop rendering at
  260m, fog hides the pop. Keep fog density low enough to read 200m
  (`0.0012` on Neon Basin).
- ReliefTerrain at `cell = 2.0` on a 200m map is ~20k triangles — fine. Do
  not drop below `cell = 1.0`.
- Collision stays primitive (boxes + the heightfield). Visual detail is deco.

## Verification (all of it, every time)

1. New `class_name` or GLB → `Godot --headless --import` first (iron rule 1).
2. Render `relief_shot.tscn` (for terrain work) or `map_shot.tscn`
   (`DUELVERSE_MAP=<id>`) and **look at the PNGs**: no floating/clipped
   buildings at pad edges, terrain texture reads, skyline has rhythm,
   landmark visible from approaches.
3. Walk it: routes from shore to district must not exceed comfortable slope;
   stairs/ramps where they do.
4. Bots: `bake_navmesh()` last in `_ready`; sim or BR loop test passes;
   waypoints/loot seated with `height_at`.

## Known gotchas

- SurfaceTool winding: ReliefTerrain's triangles are wound for upward
  normals; if you copy the pattern and the ground renders near-black, your
  winding is flipped (lit only by ambient).
- Spawn-camera screenshots lie — judge maps from `map_shot`/`relief_shot`
  vantages, not the in-match spawn frame.
- Pads at height (> ~1.5m) need stairs or a ramped approach on at least two
  sides, or the navmesh isolates them and bots ignore the district.
