# Lobby Broadcast Hero Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Re-skin the code-built lobby to the approved "Broadcast Hero" layout (variant A) — slim underline-tab top bar, glass side rails, one bottom action dock — preserving every existing behavior.

**Architecture:** All changes live in `scripts/ui/ui_kit.gd` (3 new style helpers) and `scripts/ui/main_menu.gd` (layout builders rewritten; all signal handlers, gating, and online-lobby logic untouched). Spec: `docs/superpowers/specs/2026-06-13-lobby-broadcast-hero-design.md`; visual target: `previews/lobby-variants/a-broadcast-hero.html`.

**Tech Stack:** Godot 4.6 GDScript, code-built UI (no .tscn), verified via Godot headless compile + windowed screenshot harnesses.

**Verification model:** This is visual layout work in an engine without UI unit tests; the project's established verification is compile-clean headless runs plus screenshot inspection (CLAUDE.md iron rule 3). Each task ends with a headless compile gate; the final task does full visual verification against the mock.

---

### Task 1: UiKit helpers — `glass_panel`, `pill`, `tab_button`

**Files:**
- Modify: `scripts/ui/ui_kit.gd` (append after `panel()`, line ~97)

- [ ] **Step 1: Add the three helpers**

```gdscript
## Frosted "glass" panel from the Broadcast Hero mock: low-alpha dark bg,
## faint white border, larger radius, roomy margins.
static func glass_panel(radius := 14) -> PanelContainer:
	var p := PanelContainer.new()
	var s := flat_style(Color(0.03, 0.035, 0.085, 0.62), Color(1, 1, 1, 0.10),
		1, radius)
	s.content_margin_left = 16.0
	s.content_margin_right = 16.0
	s.content_margin_top = 14.0
	s.content_margin_bottom = 14.0
	p.add_theme_stylebox_override("panel", s)
	return p

## Pill-shaped chip (fully rounded) for the top bar account chips.
static func pill(text: String, border: Color, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",
		flat_style(Color(0.02, 0.015, 0.07, 0.7), border, 1, 18))
	p.add_child(label(text, 14, color))
	return p

## Slim underline tab: transparent body, muted text; the active tab gets
## white text and a 2px SOLANA bottom border. Hover underlines in CYAN.
static func tab_button(text: String, active := false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 15)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0, 0, 0, 0)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 10.0
	s.content_margin_bottom = 8.0
	if active:
		s.border_color = SOLANA
		s.border_width_bottom = 2
	var hover := s.duplicate() as StyleBoxFlat
	hover.border_color = CYAN
	hover.border_width_bottom = 2
	for state in ["normal", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, s)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_color_override("font_color", Color.WHITE if active else MUTED)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.46, 0.6))
	return b
```

- [ ] **Step 2: Compile gate**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/settings_test.tscn`
Expected: `[settings] PASS` (proves UiKit + autoloads still compile; no parse errors in output)

- [ ] **Step 3: Commit**

```bash
git add scripts/ui/ui_kit.gd
git commit -m "feat(ui): UiKit glass_panel/pill/tab_button helpers for Broadcast Hero lobby"
```

---

### Task 2: Top bar — two-tone brand, underline tabs, pill chips

**Files:**
- Modify: `scripts/ui/main_menu.gd:187-241` (`_build_top_bar`)

- [ ] **Step 1: Rewrite `_build_top_bar`**

Replace the function body. Behavior identical (handlers, disabled states, visibility); only widget construction changes:

```gdscript
func _build_top_bar() -> void:
	var bar := MarginContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	for m in ["margin_left", "margin_right", "margin_top"]:
		bar.add_theme_constant_override(m, 18)
	add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	bar.add_child(h)

	var brand := HBoxContainer.new()
	brand.add_theme_constant_override("separation", 0)
	brand.add_child(UiKit.label("DUEL", 24, Color.WHITE))
	brand.add_child(UiKit.label("VERSE", 24, SOLANA))
	h.add_child(brand)
	h.add_child(UiKit.spacer(0))

	var play := UiKit.tab_button("PLAY", true)
	h.add_child(play)
	var locker := UiKit.tab_button("LOCKER")
	locker.pressed.connect(_open_locker)
	h.add_child(locker)
	var wallet_tab := UiKit.tab_button("WALLET")
	if Wallet.available():
		wallet_tab.pressed.connect(func() -> void:
			_wallet_panel.visible = not _wallet_panel.visible)
	else:
		wallet_tab.disabled = true
		wallet_tab.tooltip_text = "WEB BUILD ONLY"
	h.add_child(wallet_tab)
	var board := UiKit.tab_button("LEADERBOARD")
	board.disabled = true
	board.tooltip_text = "COMING SOON"
	h.add_child(board)

	var stretch := Control.new()
	stretch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(stretch)

	_connect_btn = UiKit.button("👻 CONNECT PHANTOM", 15)
	_connect_btn.add_theme_color_override("font_color", SOLANA)
	_connect_btn.pressed.connect(func() -> void:
		_connect_btn.text = "OPENING PHANTOM…"
		Wallet.connect_wallet())
	h.add_child(_connect_btn)
	_balance_chip = UiKit.pill("◎ %.2f SOL" % GameState.vault_sol, SOLANA, SOLANA)
	h.add_child(_balance_chip)
	_name_chip = UiKit.pill("🐧 " + Settings.player_name, ACCENT, Color.WHITE)
	h.add_child(_name_chip)
	var wallet_connected := Wallet.available() and Wallet.is_connected_wallet()
	_connect_btn.visible = Wallet.available() and not Wallet.is_connected_wallet()
	_balance_chip.visible = not Wallet.available() or wallet_connected
	var gear := UiKit.button("⚙", 17)
	gear.pressed.connect(_open_settings)
	h.add_child(gear)
```

Note: `_refresh_wallet_chips` does `(_balance_chip.get_child(0) as Label)` — `pill()` keeps a Label as child 0, so it still works.

- [ ] **Step 2: Compile gate**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/settings_test.tscn`
Expected: `[settings] PASS`, no parse errors.

- [ ] **Step 3: Commit**

```bash
git add scripts/ui/main_menu.gd
git commit -m "feat(ui): lobby top bar — two-tone brand, underline tabs, pill chips"
```

---

### Task 3: Left rail — queue panel + duel party (party moves from right)

**Files:**
- Modify: `scripts/ui/main_menu.gd:281-377` (replace `_build_bottom_left`) and `_build_ui`

- [ ] **Step 1: Replace `_build_bottom_left` with `_build_left_rail`**

Mode pills, the stake card, FIND DUEL, and `_online_status` are NOT built here anymore — they move to the dock (Task 5). `kills_to_win` joins the copy line. The party panel (previously in `_build_right_stack`) is built here with avatar squares.

```gdscript
## Left rail (Broadcast Hero): queue headline panel + duel party panel.
## Mode buttons, stake, and FIND DUEL live in the bottom dock.
func _build_left_rail() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	box.position = Vector2(18, 84)
	box.add_theme_constant_override("separation", 10)
	add_child(box)

	var card := UiKit.glass_panel()
	card.custom_minimum_size = Vector2(310, 0)
	box.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	card.add_child(cv)

	var eyebrow := HBoxContainer.new()
	cv.add_child(eyebrow)
	eyebrow.add_child(UiKit.label("RANKED QUEUE", 11, UiKit.MUTED))
	eyebrow.add_child(_hfill())
	eyebrow.add_child(UiKit.label("● LIVE", 11, SOLANA))

	cv.add_child(UiKit.label("PURE AIM.", 32, Color.WHITE))
	cv.add_child(UiKit.label("PURE DUELS.", 32, SOLANA))
	var copy := UiKit.label(
		"Stake SOL, lock a map, and enter a first-to-%d arena duel built around movement, tracking, and clean gunfights."
		% GameState.kills_to_win, 12, UiKit.MUTED)
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.custom_minimum_size = Vector2(280, 0)
	cv.add_child(copy)

	var party := UiKit.glass_panel()
	party.custom_minimum_size = Vector2(310, 0)
	box.add_child(party)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	party.add_child(pv)
	var phead := HBoxContainer.new()
	pv.add_child(phead)
	phead.add_child(UiKit.label("DUEL PARTY", 11, UiKit.MUTED))
	phead.add_child(_hfill())
	phead.add_child(UiKit.label("2 SLOTS", 11, UiKit.MUTED))
	var me := HBoxContainer.new()
	me.add_theme_constant_override("separation", 10)
	pv.add_child(me)
	me.add_child(_avatar_square("🐧"))
	var me_names := VBoxContainer.new()
	me.add_child(me_names)
	me_names.add_child(UiKit.label(Settings.player_name, 14, Color.WHITE))
	_party_skin_label = UiKit.label(SKIN_NAMES.get(Settings.selected_skin, ""), 10, SOLANA)
	me_names.add_child(_party_skin_label)
	me.add_child(_hfill())
	me.add_child(UiKit.label("READY", 12, SOLANA))
	var opp := HBoxContainer.new()
	opp.add_theme_constant_override("separation", 10)
	pv.add_child(opp)
	opp.add_child(_avatar_square("❓"))
	var opp_names := VBoxContainer.new()
	opp.add_child(opp_names)
	opp_names.add_child(UiKit.label("MATCHMAKING", 14, UiKit.MUTED))
	opp_names.add_child(UiKit.label("FINDING OPPONENT", 10, UiKit.MUTED))
	opp.add_child(_hfill())
	opp.add_child(UiKit.label("OPEN", 12, CYAN))

static func _avatar_square(glyph: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.flat_style(
		Color(0.08, 0.94, 0.65, 0.14), Color(0.08, 0.94, 0.65, 0.35), 1, 8))
	p.custom_minimum_size = Vector2(40, 40)
	var l := UiKit.label(glyph, 18, Color.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p
```

- [ ] **Step 2: Update `_build_ui` call list**

```gdscript
func _build_ui() -> void:
	_build_top_bar()
	_build_left_rail()
	_build_right_rail()
	_build_dock()
	_build_advanced_panel()
	_build_wallet_panel()
	_build_skin_panel()
```

(`_build_right_rail` and `_build_dock` arrive in Tasks 4–5; this task won't compile alone, so Tasks 3–5 land as one commit batch — see Task 5 step 4.)

- [ ] **Step 3: Continue to Task 4 (no separate compile/commit; batched through Task 5)**

---

### Task 4: Right rail — map pool + vault status

**Files:**
- Modify: `scripts/ui/main_menu.gd:381-461` (replace `_build_right_stack`), `_select_map` (line ~680), member vars (~line 19-24)

- [ ] **Step 1: Replace `_build_right_stack` with `_build_right_rail`**

The big map-name/tagline header is dropped; the header right-label shows `<NAME> SELECTED`. Map rows keep today's toggle buttons and `_select_map` behavior.

```gdscript
## Right rail (Broadcast Hero): map pool panel + vault status panel.
func _build_right_rail() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.position += Vector2(-18, 84)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.add_theme_constant_override("separation", 10)
	add_child(box)

	var map_card := UiKit.glass_panel()
	map_card.custom_minimum_size = Vector2(330, 0)
	box.add_child(map_card)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	map_card.add_child(mv)
	var head := HBoxContainer.new()
	mv.add_child(head)
	head.add_child(UiKit.label("MAP POOL", 11, UiKit.MUTED))
	head.add_child(_hfill())
	_map_sel_label = UiKit.label("", 11, SOLANA)
	head.add_child(_map_sel_label)
	mv.add_child(UiKit.spacer(2))
	for map_id: GameState.MapId in GameState.map_names.keys():
		var b := UiKit.button("%s   ·   %s" % [GameState.map_names[map_id],
			GameState.map_taglines[map_id]], 12)
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(300, 40)
		b.pressed.connect(_select_map.bind(map_id))
		mv.add_child(b)
		_map_buttons.append(b)
	_select_map(GameState.selected_map)

	var vault := UiKit.glass_panel()
	vault.custom_minimum_size = Vector2(330, 0)
	box.add_child(vault)
	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 4)
	vault.add_child(vv)
	var vhead := HBoxContainer.new()
	vv.add_child(vhead)
	vhead.add_child(UiKit.label("VAULT STATUS", 11, UiKit.MUTED))
	vhead.add_child(_hfill())
	vhead.add_child(UiKit.label("DEVNET" if Wallet.available() else "LOCAL", 11, CYAN))
	_vault_status_label = UiKit.label("", 11, Color.WHITE)
	_vault_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vault_status_label.custom_minimum_size = Vector2(300, 0)
	vv.add_child(_vault_status_label)
```

- [ ] **Step 2: Update member vars and `_select_map`**

Replace `var _map_name_label: Label` / `var _map_tag_label: Label` with `var _map_sel_label: Label`. In `_select_map`, replace the last three lines (`_map_name_label.text = …`, `_map_tag_label.text = …`, `_refresh_center_chips()`) with:

```gdscript
	_map_sel_label.text = "%s SELECTED" % GameState.map_names[map_id].to_upper()
```

- [ ] **Step 3: Continue to Task 5 (batched commit)**

---

### Task 5: Bottom action dock + removal of center chips

**Files:**
- Modify: `scripts/ui/main_menu.gd` — add `_build_dock`, delete `_build_center_chips`/`_refresh_center_chips` (lines ~463-491), drop `_chip_map_label`/`_chip_pot_label` vars, fix `_change_stake`, move `_advanced_panel` up

- [ ] **Step 1: Add `_build_dock`**

One bottom-wide glass dock: 5 two-line mode buttons (same handlers as the old pills), stake block with stepper, FIND DUEL CTA + hint, and `_online_status` centered underneath.

```gdscript
## Bottom action dock (Broadcast Hero): mode buttons, stake stepper, and the
## FIND DUEL CTA in one glass bar; online status line beneath it.
func _build_dock() -> void:
	var wrap := VBoxContainer.new()
	wrap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wrap.add_theme_constant_override("separation", 6)
	add_child(wrap)
	var margin := MarginContainer.new()
	for m in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(m, 18)
	wrap.add_child(margin)

	var dock := UiKit.glass_panel(16)
	margin.add_child(dock)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	dock.add_child(h)

	h.add_child(_mode_button("1V1 RANKED", "FIRST TO %d" % GameState.kills_to_win,
		true, Callable()))
	h.add_child(_mode_button("PRACTICE", "VS BOT", false, _start_match))
	h.add_child(_mode_button("MINI ROYALE", "8 PLAYERS", false, func() -> void:
		GameState.br_variant = "mini"
		get_tree().change_scene_to_file("res://scenes/br_match.tscn")))
	h.add_child(_mode_button("BATTLE ROYALE", "16 PLAYERS", false, func() -> void:
		GameState.br_variant = "full"
		get_tree().change_scene_to_file("res://scenes/br_match.tscn")))
	h.add_child(_mode_button("PRIVATE", "OWN SERVER", false, func() -> void:
		_advanced_panel.visible = not _advanced_panel.visible))

	h.add_child(_hfill())

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 0)
	h.add_child(sv)
	sv.add_child(UiKit.label("STAKE", 10, UiKit.MUTED))
	_stake_label = UiKit.label("◎ %.2f" % _stakes[_stake_idx], 24, Color.WHITE)
	sv.add_child(_stake_label)
	_pot_label = UiKit.label("WINNER TAKES ◎ %.2f" % GameState.pot(), 10, UiKit.MUTED)
	sv.add_child(_pot_label)
	var minus := UiKit.button("−", 18)
	minus.custom_minimum_size = Vector2(44, 44)
	minus.pressed.connect(_change_stake.bind(-1))
	h.add_child(minus)
	var plus := UiKit.button("+", 18)
	plus.custom_minimum_size = Vector2(44, 44)
	plus.pressed.connect(_change_stake.bind(1))
	h.add_child(plus)

	var cta_box := VBoxContainer.new()
	cta_box.add_theme_constant_override("separation", 4)
	h.add_child(cta_box)
	_duel_btn = UiKit.cta_button("FIND DUEL")
	_duel_btn.custom_minimum_size = Vector2(240, 62)
	_duel_btn.pressed.connect(_find_online_duel)
	cta_box.add_child(_duel_btn)
	_duel_hint = UiKit.label("", 12, Color(1.0, 0.75, 0.3))
	_duel_hint.visible = false
	cta_box.add_child(_duel_hint)

	_online_status = UiKit.label("", 13, CYAN)
	_online_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_online_status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wrap.add_child(_online_status)
	wrap.add_child(UiKit.spacer(8))

## Two-line dock mode button: bold title + muted sublabel. `on_press` may be
## an empty Callable for the always-active ranked mode.
func _mode_button(title: String, sub: String, active: bool, on_press: Callable) -> Button:
	var b := UiKit.button("%s\n%s" % [title, sub], 12)
	b.custom_minimum_size = Vector2(0, 52)
	if active:
		var style := UiKit.flat_style(Color(0.04, 0.28, 0.20, 0.9), SOLANA, 2, 10)
		b.add_theme_stylebox_override("normal", style)
		b.add_theme_stylebox_override("hover", style)
	if not on_press.is_null():
		b.pressed.connect(on_press)
	return b
```

- [ ] **Step 2: Delete `_build_center_chips` and `_refresh_center_chips`; drop `_chip_map_label` and `_chip_pot_label` vars; in `_change_stake` remove the `_refresh_center_chips()` call and change the stake-label format to `"◎ %.2f"`. Keep the old "MINI ROYALE on Neon Basin / BATTLE ROYALE on Duelverse Island" tooltips by adding `b.tooltip_text` via the call sites if desired (optional, skip if noisy).**

- [ ] **Step 3: Move `_advanced_panel` clear of the dock**

In `_build_advanced_panel`, change `_advanced_panel.position -= Vector2(0, 90)` to `_advanced_panel.position -= Vector2(0, 220)`.

- [ ] **Step 4: Compile gate + commit Tasks 3–5**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/settings_test.tscn`
Expected: `[settings] PASS`, no `SCRIPT ERROR`/parse errors mentioning `main_menu.gd`.

```bash
git add scripts/ui/main_menu.gd
git commit -m "feat(ui): lobby Broadcast Hero layout — side rails + bottom action dock"
```

---

### Task 6: Equipped-skin label pill over the stage

**Files:**
- Modify: `scripts/ui/main_menu.gd` — new `_build_skin_pill` (call from `_build_ui` after `_build_dock`), update `_on_skin_equipped`, add `var _skin_pill_label: Label` member

- [ ] **Step 1: Build the pill**

```gdscript
var _skin_pill_label: Label

func _build_skin_pill() -> void:
	var pill := UiKit.pill("%s · EQUIPPED" % SKIN_NAMES.get(Settings.selected_skin, ""),
		SOLANA, SOLANA)
	pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pill.position -= Vector2(0, 132)
	add_child(pill)
	_skin_pill_label = pill.get_child(0) as Label
```

- [ ] **Step 2: Update `_on_skin_equipped`**

After the existing `_party_skin_label` update, add:

```gdscript
	if _skin_pill_label:
		_skin_pill_label.text = "%s · EQUIPPED" % SKIN_NAMES.get(Settings.selected_skin, "")
```

- [ ] **Step 3: Compile gate + commit**

Run: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/settings_test.tscn`
Expected: `[settings] PASS`.

```bash
git add scripts/ui/main_menu.gd
git commit -m "feat(ui): equipped-skin pill over the lobby stage"
```

---

### Task 7: Visual verification + fixes

**Files:**
- Read: `/tmp/dv_lobby.png`, `/tmp/dv_lobby_locker.png`, `/tmp/dv_menu.png` (outputs)
- Compare: `previews/lobby-variants/a-broadcast-hero.html` / `/tmp/dv_lobbyvar_a-broadcast-hero.png`

- [ ] **Step 1: Screenshot harnesses (windowed)**

```sh
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --path . res://tests/locker_shot.tscn      # lobby + locker stills
$G --path . res://tests/screenshot_test.tscn  # menu + maps
```

- [ ] **Step 2: LOOK at the PNGs (Read tool)**

Check against the mock: underline tabs render, rails sit top-left/top-right without overlapping the character, dock spans the bottom with all 5 modes + stake + CTA visible, skin pill floats above the dock, no clipped/overflowing labels. Exercise the gated state visually if Wallet is unavailable (LOCAL MODE text in vault panel).

- [ ] **Step 3: Fix any layout issues found, re-run, re-look (iterate until clean)**

- [ ] **Step 4: Regression gates**

```sh
$G --headless --path . res://tests/settings_test.tscn   # expect [settings] PASS
$G --headless --path . res://tests/sim_test.tscn        # expect [sim] PASS (flaky: rerun 1-2x)
```

- [ ] **Step 5: Final commit**

```bash
git add scripts/ui/main_menu.gd scripts/ui/ui_kit.gd
git commit -m "feat(ui): lobby Broadcast Hero redesign — visual polish pass"
```

---

## Self-review notes

- Spec coverage: top bar (T2), left rail incl. party move (T3), right rail incl. dropped map header (T4), dock + center-chip removal + kills_to_win relocation + status line (T5), skin pill (T6), floating-panel reposition (T5 step 3), verification (T7). Non-goals untouched.
- `_refresh_center_chips` callers: `_build_center_chips` (deleted), `_select_map` (T4 step 2), `_change_stake` (T5 step 2) — all addressed.
- `pill()` keeps Label as child 0 (matches `_refresh_wallet_chips` and `_open_settings` accessors).
- Tasks 3–5 are one compile unit (builders cross-reference); batched into a single commit deliberately.
