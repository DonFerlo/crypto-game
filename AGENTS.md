# Duelverse — Agent Guide

Godot 4.6 browser-first 1v1 arena shooter with SOL wagers (Solana devnet).
Players connect Phantom, stake from a vault, and duel first-to-five.
Roadmap: `docs/superpowers/specs/2026-06-12-full-game-roadmap.md`.
Design specs in `docs/superpowers/specs/`, implementation plans in
`docs/superpowers/plans/` — read the relevant ones before changing a system.
Premium 3D quality is a core requirement: before changing maps, characters,
weapons, props, or generated art, read
`docs/superpowers/specs/2026-06-12-premium-3d-art-direction.md`.
For urban blocks or terrain with height, also read
`docs/superpowers/specs/2026-06-13-cities-and-relief-guide.md`
(ReliefTerrain heightfields, district grammar, pads; live demo in
`tests/relief_demo.gd`). For enterable building interiors read
`2026-06-13-interior-design-kit.md`. To add a playable mascot follow
`2026-06-13-character-creation-guide.md` (procedural animation, Head/Leg
pivots). For sound see `2026-06-13-audio-direction.md` (gen_audio.py, SFX
bus, spatial rules). For visual effects read `2026-06-13-vfx-standards.md`
(FX one-shots, self-cleaning, cheap bursts); before touching movement/
weapon/camera feel read `2026-06-13-game-feel-guide.md`.

## Toolchain (nothing is on PATH)

| Tool | Path |
|---|---|
| Godot 4.6 | `/Applications/Godot.app/Contents/MacOS/Godot` |
| Blender 5.1 | `/Applications/Blender.app/Contents/MacOS/Blender` |
| Solana/Agave | `export PATH="$HOME/.local/share/solana/install/active_release/bin:$PATH"` (NOT homebrew solana) |

## Iron rules

1. **After adding a `class_name` script, new assets (png/glb), or regenerating
   models, run `Godot --headless --import` BEFORE anything else.** Skipping
   this is the #1 source of "mystery" failures: stale class cache makes every
   dependent script fail to compile, un-imported textures/models load as null,
   and headless tests hang forever instead of exiting.
2. **Never hand-edit `assets/models/*.glb`.** The Blender script is the source
   of truth — edit its parameters and re-run (see 3D pipeline below).
3. **Verify visually with the screenshot harnesses** (below) after UI/art
   changes; verify gameplay with the sim test after anything touching
   player/weapons/net. Don't claim done without both.
4. **Don't put non-game files where Godot imports them.** Design mocks/HTML go
   in `previews/` (has a `.gdignore`). Game assets live in `assets/`.
5. Sim/settings tests must run as SCENES (`res://tests/sim_test.tscn`), never
   `-s script.gd` — script mode has no autoloads, so GameState/Settings are missing.
6. **Do not ship final graybox art.** Maps, characters, guns, and props need
   believable structure, material detail, logical routes, and visual inspection
   per `docs/superpowers/specs/2026-06-12-premium-3d-art-direction.md`.
7. **Hero assets (guns, characters, signature props) must be Blender→GLB,
   never primitive stacks.** An asset assembled from `BoxMesh`/`CylinderMesh`
   in GDScript reads as a toy regardless of materials — real silhouettes need
   bevelled edges, fused forms, and curvature, which only the Blender pipeline
   gives you. Characters come from `tools/blender/mascot_models.py`, weapons
   from `tools/blender/weapon_models.py`; the primitive builds left in
   `character_factory.gd` are missing-glb fallbacks only — never extend them.
   Read the "Blocky-Asset Anti-Pattern" section of the art direction spec
   before modeling anything.

## Verification commands

```sh
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --headless --import                                # ALWAYS after new assets/classes
$G --headless --path . res://tests/sim_test.tscn      # combat sim, prints "[sim] PASS"
$G --headless --path . res://tests/settings_test.tscn # settings roundtrip
$G --path . res://tests/screenshot_test.tscn          # windowed: menu + 5 maps -> /tmp/dv_*.png
$G --path . res://tests/locker_shot.tscn              # windowed: lobby + locker + equip -> /tmp/dv_lobby*.png, /tmp/dv_locker_*.png
$G --path . res://tests/gun_shot.tscn                 # windowed: each weapon model + combat FX still -> /tmp/dv_gun_*.png
```

- `sim_test` is FLAKY (~half of runs: bot never gets line of sight on the idle
  player; signature `los=false` throughout / `damage=-1`). Rerun 1–2x before
  blaming your change. `DUELVERSE_MAP=sky|solar|icy|lava` picks the map.
- Don't pipe sim output through `sort`/buffering filters — errors stay
  invisible until an exit that never comes.
- After screenshots, actually LOOK at the PNGs (Read tool) and compare against
  `assets/skins/*.png` (character concept art) or
  `previews/lobby-redesign/lobby-preview.html` (lobby design target).

## 3D character + weapon pipeline (Blender → glb → Godot)

```sh
B=/Applications/Blender.app/Contents/MacOS/Blender
$B -b -P tools/blender/mascot_models.py   # penguin/frog glbs + turntables
$B -b -P tools/blender/weapon_models.py   # ar/shotgun/smg/sniper glbs + stills
$G --headless --import                    # required after regenerating glbs
```

Weapons (`assets/models/weapons/<id>.glb`, previews
`/tmp/dv_weapon_<id>_<view>.png`): profile-driven hard-surface builds — side
outlines extruded + bevelled, boolean-cut brakes/sight windows. Muzzle faces
-Z in Godot, origin above the grip, length ≤ ~1.1. Emissive surfaces named
`Accent`/`Cell` are authored white; `CharacterFactory._tint_emissive` recolors
them per weapon with `def.tint`. Verify with `gun_shot.tscn` after changes.

- Rebuilds `assets/models/{penguin,frog}.glb` AND renders preview turntables to
  `/tmp/dv_model_<char>_<view>.png` (Cycles CPU, ~90s total). Review the
  renders against the concept sheets before importing into the game.
- To change a character's look, edit the build functions' parameters
  (positions/radii/materials) in `mascot_models.py` and re-run. Iterate render
  → compare → tweak; never edit the glb.
- Conventions the script MUST preserve (gameplay depends on them):
  - Origin at feet, character faces **-Z** in Godot (+Y in Blender), ~1.5u tall.
  - Hip pivots are **top-level** objects named `LegL`/`LegR` (player.gd does a
    non-recursive `get_node_or_null("LegL")` for the walk cycle).
  - Hands near Godot `(0.10, 0.90, -0.60)` / `(-0.18, 0.93, -0.52)` — callers
    attach the gun at `(0.12, 0.86, -0.48)`.
  - Hoodie material is named `Fabric` (CharacterFactory tints it by name).
- `CharacterFactory.by_id/selected/opponent` load the glbs and fall back to the
  old primitive build if a glb is missing. Skin choice persists as
  `Settings.selected_skin` ("penguin" | "frog"); the locker equips it.

## Web build

```sh
$G --headless --path . --export-release "Web" build/web/index.html
python3 scripts/serve_web.py   # serves with required COOP/COEP headers
# open http://127.0.0.1:8060
```

Export templates live under
`~/Library/Application Support/Godot/export_templates/4.6.3.stable/`.
Export preset bundles `all_resources` minus `solana/*, docs/*` (+ gdignored
`previews/`) — check `export_presets.cfg` before adding big files.

## Solana workspace (`solana/`)

- Anchor program + TS tests + devnet demo. anchor-cli 1.0.2 with anchor-lang
  0.31.1 builds fine despite the mismatch warning.
- `anchor test` wants `surfpool` — don't. Instead:
  ```sh
  solana-test-validator -r --gossip-port 8010   # port 8000 is taken on this Mac
  ANCHOR_PROVIDER_URL=http://127.0.0.1:8899 ANCHOR_WALLET=~/.config/solana/id.json \
    npx ts-mocha -p tsconfig.json -t 1000000 tests/escrow.ts
  ```
- e2e demo: `npx ts-node scripts/devnet_demo.ts` (same env vars).
- Devnet airdrops are rate-limited via CLI; use https://faucet.solana.com.
- Dev wallet `~/.config/solana/id.json` (localnet/devnet only).

## Code conventions

- All UI is code-built (no .tscn UI) via `UiKit` helpers
  (`scripts/ui/ui_kit.gd`) — match that style; palette is dark-teal/green per
  the lobby mock, accents `UiKit.SOLANA`/`UiKit.CYAN`.
- Characters/bots/net peers all drive the same `DuelPlayer` through the intent
  interface (`intent_move`, `look_yaw`, `try_fire()`) — keep that seam clean.
- GDScript: typed (`:=` where inferable; explicit types where Godot can't
  infer, e.g. values from untyped Arrays/Variants), tabs, `##` doc comments.
- Commit style: `feat(scope): …` / `fix: …` / `docs: …`, direct to `main`.
- UI panels built in `_init()` aren't in the tree yet — use
  `Basis.looking_at(...)` instead of `look_at()` for cameras there.
