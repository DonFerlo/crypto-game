# Character Creation Guide — Adding a Mascot

Date: 2026-06-13
Status: standing recipe for adding playable characters/skins
Quality bar: `2026-06-12-premium-3d-art-direction.md`. Animation conventions:
`2026-06-13-character-animation-audio-design.md`.

A "character" here is a chibi mascot duelist (penguin, frog, …). They are
Blender→GLB models driven by **procedural** animation (no skeletal rig), so
adding one is: model it to the conventions, render-review, register it in
four code spots, add a locker tile, verify. Budget ~1–2 hours.

## Step 1 — Model in `tools/blender/mascot_models.py`

Add a `build_<name>()` function (copy `build_penguin` as the template).
Iterate: edit parameters → run → review `/tmp/dv_model_<name>_*.png` against
your concept sheet → tweak. Never hand-edit the glb.

**Conventions the build MUST follow (gameplay + animation depend on them):**

- Origin at the feet; character faces **+Y in Blender** (= -Z in Godot);
  ~1.5 units tall.
- Top-level pivot **empties** (so they end up direct children of the scene
  root — `player.gd` does non-recursive `get_node_or_null`):
  - `LegL` / `LegR` — hip pivots; parent each leg's mesh to them (walk swing).
  - `Head` — neck pivot; parent **every** head part to it (skull, face,
    eyes, beak/mouth, glasses, and a worn-up hood). Drives look-pitch; if a
    head part is left unparented it won't track aim and will detach visually.
- Hands near Godot `(0.10, 0.90, -0.60)` / `(-0.18, 0.93, -0.52)`; the gun
  attaches at `(0.12, 0.86, -0.48)`.
- Name the recolorable hoodie material **`Fabric`** (CharacterFactory tints
  it per-instance by name; same for weapon `Accent`/`Cell`).
- Hard-surface accessories (chains, packs) get bevels; organic body parts are
  smooth-shaded spheres/sculpts. Apply the anti-pattern rules.

Register the build in `main()`'s loop at the bottom so it exports + renders.
Run:

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/mascot_models.py
/Applications/Godot.app/Contents/MacOS/Godot --headless --import   # iron rule 1
```

## Step 2 — Register in code (four spots)

1. **`CharacterFactory`** (`scripts/player/character_factory.gd`): add a
   `static func <name>(hoodie_color := Color(...))` that calls
   `_model("<name>", hoodie_color)` with a primitive fallback, and a branch in
   `by_id()`. (`selected()`/`opponent()` route through `by_id`.)
2. **`Settings`** (`scripts/autoload/settings.gd`): extend the
   `selected_skin` comment/validation if you constrain values; default stays
   `"penguin"`. Save/load already persist any string.
3. **`opponent()`** logic: if you go beyond two skins, replace the
   binary penguin/frog flip with a "pick any other id" rule.
4. **Locker tile** — see Step 3.

## Step 3 — Locker tile

`scripts/ui/skin_art_preview.gd`:

- Add an entry to the `SKINS` dict: `title`, concept-sheet `base` path
  (`res://assets/skins/<name>-…`), silhouette/material blurb.
- Add `_add_skin_button(skin_row, "<name>")` next to the existing two.
- Drop the concept sheet PNG(s) in `assets/skins/` and import.

## Step 4 — Verify (all of it)

- Turntable renders match the concept sheet (front / 3-quarter / side / back).
- `res://tests/locker_shot.tscn` → inspect `/tmp/dv_locker_<name>.png`: head
  and hood intact, gun seated in the hands, materials separate.
- `res://tests/sim_test.tscn` (equip via `Settings.selected_skin`): the
  character walks (legs swing), takes hits (flinch), no errors. Flaky — rerun.
- Opponent view: confirm the `Head` pivot tracks aim (load it as the
  opponent and watch it look up/down) — the #1 thing that breaks if a head
  part was left unparented.

## Gotchas

- Forgetting `--headless --import` after the new glb → it loads as null and
  CharacterFactory silently falls back to the primitive build. If your
  character looks blocky in-game, this is almost always why.
- A head part not parented to `Head` floats in place while the rest pitches —
  check the parent loop covers every head mesh you add.
- Keep the silhouette readable at shooter distance, not just pretty in the
  locker; squint-test the turntable.
