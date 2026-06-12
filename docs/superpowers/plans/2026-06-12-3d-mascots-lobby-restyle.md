# 3D Mascot Models + Lobby Restyle Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Real sculpted .glb mascot models (penguin + frog) replacing the primitive characters everywhere, plus a lobby restyle matching `previews/lobby-redesign/lobby-preview.html`.

**Architecture:** A headless Blender python script is the model source of truth; it exports glbs that `CharacterFactory` loads (primitive build stays as fallback). Skin choice lives in `GameState`/`Settings`. The lobby UI is rebuilt in `main_menu.gd` using `UiKit`, backdrop in `menu_backdrop.gd`.

**Tech Stack:** Blender 5.1 (`/Applications/Blender.app/Contents/MacOS/Blender -b -P …`), Godot 4.6 (`/Applications/Godot.app/Contents/MacOS/Godot`), GDScript.

**Conventions every task must preserve:** character origin at feet, faces **-Z**, ~1.5u tall; hip pivots `LegL`/`LegR` (child `Limb`) for the walk cycle; gun is attached by callers at ≈`(0.12, 0.86, -0.48)` local.

---

### Task 1: Blender model script — penguin

**Files:**
- Create: `tools/blender/mascot_models.py`
- Output: `assets/models/penguin.glb`, preview renders `/tmp/dv_model_penguin_*.png`

- [ ] Script builds penguin from concept art (`assets/skins/penguin-sol-skin-sheet*.png`): subdivided/smooth-shaded sculpted forms — hoodie torso (squashed sphere + pocket + drawstrings + hood torus draped back), dark head sphere inside hood, white face patch, cone beak, sunglasses, bent sleeves ending in flipper hands, hip empties `LegL`/`LegR` each with `Limb` leg mesh + sneaker (sole + toe cap). PBR materials: knit fabric (rough 0.92), gloss black shades (rough 0.15), orange beak, white rubber sneakers.
- [ ] Script renders 4 turntable previews (front/3-4/side/back, transparent bg, studio lights) to `/tmp/dv_model_penguin_*.png` and exports `assets/models/penguin.glb` (Y-up, +Z forward flipped to face -Z, apply modifiers).
- [ ] Run headless; Read the preview renders and compare against the concept sheet. Iterate parameters until silhouette/materials match (hood shape, beak, shades, stance).
- [ ] Commit script + glb.

### Task 2: Blender model script — frog

**Files:**
- Modify: `tools/blender/mascot_models.py`
- Output: `assets/models/frog.glb`, previews `/tmp/dv_model_frog_*.png`

- [ ] Same skeleton as Task 1 with frog parts per `assets/skins/frog-sol-skin-sheet*.png`: green head (wider than tall), eye bulges on top with heavy lids + white/black pupils, wide mouth crease, dark hoodie, gold chain torus, dark cargo legs, black sneakers.
- [ ] Render previews, compare to concept art, iterate; export `assets/models/frog.glb`; commit.

### Task 3: CharacterFactory loads glb models

**Files:**
- Modify: `scripts/player/character_factory.gd`

- [ ] Add `static func _model(id: String, hoodie_color: Color) -> Node3D` that loads `res://assets/models/%s.glb` when it exists, instantiates it, renames root to match old names, applies hoodie tint to the fabric material (find material named `Fabric`), returns null when missing.
- [ ] `penguin()`/`frog()` return `_model(...)` if non-null, else existing primitive build (rename old bodies to `_penguin_primitives()` etc.).
- [ ] Run `--headless --import`, then `res://tests/locker_shot.tscn`; lobby screenshot must show the new model. Verify walk pivots: `find_child("LegL")` non-null (sim test exercises player spawn).
- [ ] Run `res://tests/sim_test.tscn` (rerun once if flaky). Commit.

### Task 4: Skin selection state

**Files:**
- Modify: `scripts/autoload/game_state.gd`, `scripts/autoload/settings.gd`, `scripts/player/player.gd` (whichever builds the third-person body), `scripts/ui/menu_backdrop.gd`

- [ ] `GameState.selected_skin := "penguin"`; persisted through `Settings` (load on boot, save on change). `CharacterFactory.by_id(id)` helper returning penguin/frog.
- [ ] `MenuBackdrop.build` + player body construction use `CharacterFactory.by_id(GameState.selected_skin)`.
- [ ] Sim test passes; commit.

### Task 5: Locker 3D stage + USE THIS SKIN

**Files:**
- Modify: `scripts/ui/skin_art_preview.gd`

- [ ] Add a `SubViewport` 3D stage (mini glow disc + key/rim lights + rotating model via `CharacterFactory.by_id`) shown beside the hero art; swap model when skin changes.
- [ ] `USE THIS SKIN` button sets `GameState.selected_skin`, persists, emits so the lobby rebuilds its center character; button shows `EQUIPPED` for the active skin.
- [ ] Extend `tests/locker_shot.gd` to screenshot the locker with the 3D stage; verify renders. Commit.

### Task 6: Lobby restyle — backdrop + keyart

**Files:**
- Modify: `scripts/ui/menu_backdrop.gd`; Create: `assets/ui/lobby_keyart.png` (copied from previews assets)

- [ ] Copy keyart into `assets/ui/`; backdrop draws it as full-rect TextureRect (cover) behind the SubViewport, SubViewport gets `transparent_bg = true`; remove random neon boxes; retint env/lights dark-teal/green per mock; keep glow disc + character.
- [ ] Screenshot lobby, compare to mock. Commit.

### Task 7: Lobby restyle — left queue panel

**Files:**
- Modify: `scripts/ui/main_menu.gd` (`_build_bottom_left` → full left card)

- [ ] Rebuild left card per mock: eyebrow row (`RANKED QUEUE` + `LIVE` dot), headline `PURE AIM.` / `PURE DUELS.` (second line green), copy text, mode pills `1V1 RANKED` (active) / `PRACTICE` / `PRIVATE` — PRACTICE starts the existing practice-bot flow, PRIVATE toggles the existing advanced/server panel; stake card (`CURRENT STAKE`, `SOL n.nn`, -/+ stepper) reusing existing stake logic; `FIND DUEL` primary; ghost row `PRACTICE BOT` / `SERVER` removed (now pills).
- [ ] Screenshot vs mock; commit.

### Task 8: Lobby restyle — right stack + center chips

**Files:**
- Modify: `scripts/ui/main_menu.gd` (`_build_map_panel`, `_build_party_slots`, top-of-stage chips)

- [ ] Right stack: map card (selected map title + `SELECTED` tag + blurb + map rows from `GameState` map list, row click selects), `DUEL PARTY · 2 SLOTS` panel (player chip with skin name + `READY`, `MATCHMAKING / FINDING OPPONENT` placeholder), `VAULT STATUS` strip wired to wallet state (connected/devnet/balance text reuse `_update_duel_gate` data).
- [ ] Center: `VS` badge + status chips strip (`<MAP> SELECTED`, `5 KILLS TO WIN`, `SOL <pot> POT`) updating with stake/map.
- [ ] Screenshot vs mock; run sim test + settings test; commit.

### Task 9: Final verification

- [ ] `--headless --import`; sim test (rerun if flaky); `locker_shot.tscn`; full `screenshot_test.tscn`.
- [ ] Compare final lobby + locker screenshots against mock + concept sheets; fix visual gaps.
- [ ] Update memory notes; final commit.
