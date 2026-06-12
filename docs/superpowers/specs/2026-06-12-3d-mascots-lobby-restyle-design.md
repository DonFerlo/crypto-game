# 3D Mascot Models + Lobby Restyle — Design

Date: 2026-06-12
Status: approved (user sign-off in session)

## Goal

Replace the primitive-shape mascots with real sculpted 3D models matching the
CodeX concept art (`assets/skins/*.png`), and restyle the in-game lobby to
match the approved HTML mock (`previews/lobby-redesign/lobby-preview.html`).

## 1. Character model pipeline (Blender → glb → Godot)

- `tools/blender/mascot_models.py` — a headless Blender (5.1) Python script
  that builds both characters parametrically: subdivision-surface sculpted
  hoodie torso with kangaroo pocket and drawstrings, hood draped around a
  modeled head (penguin: dark head, white face patch, orange beak, shades;
  frog: green head, eye bulges with heavy lids, wide mouth, gold chain),
  sleeves with elbow bend, legs with soled sneakers.
- Run: `/Applications/Blender.app/Contents/MacOS/Blender -b -P
  tools/blender/mascot_models.py` → exports `assets/models/penguin.glb`
  and `assets/models/frog.glb`, plus turntable preview renders to
  `/tmp/dv_model_*.png` for visual review against the concept sheets.
- Conventions preserved from the current factory (so callers don't change):
  origin at feet, character faces **-Z**, ~1.5 units tall, hip-pivot empties
  named `LegL`/`LegR` (child mesh `Limb`) for the walk cycle, materials are
  PBR (matte knit fabric, glossy eyes/glasses, rubber soles, metallic gold).
- The script stays in the repo: the model is iterated by editing parameters
  and re-running, never by hand-editing the glb.

## 2. CharacterFactory integration

- `CharacterFactory.penguin()/frog()` keep their signatures; they load the
  glb scene when `assets/models/<id>.glb` exists, falling back to the old
  primitive build otherwise. Hoodie tint argument applies to the fabric
  material. The `SOL` chest print and gun attach behavior stay as-is.
- Lobby backdrop, locker, and in-match player all pick up the new models
  through the factory with zero call-site changes.

## 3. Skin selection

- `GameState.selected_skin: String` (`"penguin"` default, persisted via
  Settings). Locker gains a rotating 3D model stage next to the concept art
  and a `USE THIS SKIN` button that sets the skin; the lobby center-stage
  character and the in-match third-person body use the selected skin.

## 4. Lobby restyle (match the mock)

- Keyart: `previews/lobby-redesign/assets/duelverse-lobby-keyart.png` is
  copied to `assets/ui/lobby_keyart.png` (game assets never load from the
  gdignored `previews/`); drawn full-bleed behind the 3D stage with a dark
  vignette. Backdrop palette shifts purple → dark-teal/green; the random
  neon boxes go away.
- Left panel = mock's queue card: `RANKED QUEUE · LIVE` eyebrow, "PURE AIM.
  / PURE DUELS." headline, copy line, mode pills (1V1 RANKED active /
  PRACTICE / PRIVATE — PRACTICE triggers the existing practice-bot flow,
  PRIVATE opens the existing server/advanced panel), stake card with
  -/+ stepper, FIND DUEL primary button.
- Right stack = map card (thumbnail strip, selected map title + blurb,
  selectable map rows), DUEL PARTY panel (replaces current party slots),
  VAULT STATUS strip wired to the existing wallet state.
- Center stage keeps the 3D character, adds the VS badge and status chips
  (selected map / 5 KILLS TO WIN / pot).

## Out of scope

- Skeletal animation/rigging beyond the existing hip-pivot walk cycle.
- New maps, matchmaking, or wallet changes.

## Verification

- `--headless --import` then `res://tests/sim_test.tscn` (flaky: rerun) for
  gameplay regression; `res://tests/locker_shot.tscn` screenshots lobby +
  locker, compared by eye against the mock and concept sheets; Blender
  turntable renders reviewed against concept art before import.
