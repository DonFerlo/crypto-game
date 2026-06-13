# Lobby Redesign — Broadcast Hero (Variant A)

**Date:** 2026-06-13
**Status:** Approved direction (chosen from 4 HTML mocks in `previews/lobby-variants/`)
**Reference mock:** `previews/lobby-variants/a-broadcast-hero.html`
(open `previews/lobby-variants/index.html` to compare all variants)

## Goal

Re-skin the lobby (`scripts/ui/main_menu.gd`) to the "Broadcast Hero" layout:
full-bleed 3D scene with the equipped character center stage, a slim
underline-tab top bar, glass side rails, and **all play actions consolidated
into one bottom action dock**. This is a layout/visual change only — every
existing behavior (duel gating, quick-match, wallet/escrow flows, locker,
settings, private server panel) is preserved verbatim.

## Layout (1920×1080 reference, anchors-based like today)

```
┌──────────────────────────────────────────────────────────────────┐
│ DUELVERSE   PLAY LOCKER WALLET LEADERBOARD      ◎4.20  name  ⚙  │  top bar
│                                                                  │
│ ┌─ QUEUE ─────────┐                          ┌─ MAP POOL ──────┐ │
│ │ RANKED QUEUE ●  │                          │ Neon City  ✓    │ │
│ │ PURE AIM.       │        (3D character     │ Sky Platform    │ │
│ │ PURE DUELS.     │         center stage,    │ Solar Courtyard │ │
│ │ copy…           │         MenuBackdrop)    │ Icy Outpost     │ │
│ └─────────────────┘                          │ Lava Foundry    │ │
│ ┌─ DUEL PARTY ────┐                          └─────────────────┘ │
│ │ me      READY   │      [skin label pill]   ┌─ VAULT STATUS ──┐ │
│ │ ???     OPEN    │                          │ status text     │ │
│ └─────────────────┘                          └─────────────────┘ │
│ ┌─ ACTION DOCK ──────────────────────────────────────────────── │
│ │ [1V1 RANKED][PRACTICE][MINI ROYALE][BATTLE ROYALE][PRIVATE]   │
│ │            STAKE ◎1.00  −/+  pot        ▕  FIND DUEL ▶        │
│ └──────────────────────────────────────────────────────────────┘│
│            online/status line (cyan, centered)                  │
└──────────────────────────────────────────────────────────────────┘
```

### Top bar (`_build_top_bar`)

- Brand label `DUELVERSE` with `VERSE` tinted `UiKit.SOLANA` (two labels in an
  HBox, no logo mark).
- Tabs PLAY / LOCKER / WALLET / LEADERBOARD become **underline tabs**: no box,
  muted text, active tab white with a 2px `SOLANA` bottom border
  (StyleBoxFlat with only `border_width_bottom`). Same handlers and disabled
  states as today (LEADERBOARD disabled, WALLET web-only).
- Right side unchanged in content (connect button / balance chip / name chip /
  gear) but chips become **pill-shaped** (corner radius ≥ 18).

### Left rail (top-left anchor, width ~300)

1. **Queue panel** (glass): eyebrow row `RANKED QUEUE / ● LIVE`, headline
   `PURE AIM.` + `PURE DUELS.` (solana), copy paragraph. No buttons here —
   mode pills and stake move to the dock.
2. **Duel party panel** (glass) — moves from the right stack. Same two slots
   and labels as today, plus the skin-emoji avatar squares from the mock
   (🐧/❓ in a bordered square).

### Right rail (top-right anchor, width ~300)

1. **Map pool panel** (glass): header `MAP POOL / <name> SELECTED`; the five
   map rows keep today's toggle behavior (`_select_map`) but render as
   name-left/tagline-right rows; selected row gets solana border + tint.
   The big map-name/tagline header block is dropped (redundant with rows).
2. **Vault status panel** (glass): unchanged content
   (`_vault_status_label`, DEVNET/LOCAL tag).

### Center stage

- `MenuBackdrop.build()` 3D character + slow rotation stays as-is.
- New **skin label pill** above the dock, centered: `<SKIN NAME> · EQUIPPED`
  (solana border pill; updates in `_on_skin_equipped`).
- The `VS` chip and the 3-chip center-bottom status strip are **removed**;
  their info lives in the dock (stake/pot) and the map panel (selection).
  `kills_to_win` moves into the queue panel copy line ("first-to-five").

### Bottom action dock (bottom-wide anchor, the centerpiece)

One full-width glass PanelContainer with an HBox:

- **Mode buttons** (5): `1V1 RANKED · FIRST TO FIVE`, `PRACTICE · VS BOT`,
  `MINI ROYALE · 8 PLAYERS`, `BATTLE ROYALE · 16 PLAYERS`,
  `PRIVATE · OWN SERVER`. Two-line buttons (title + muted sublabel, VBox
  inside the button or `\n` with smaller second line). Same pressed handlers
  as today's pills; 1V1 RANKED renders active (solana tint).
- **Stake block**: `STAKE` eyebrow, `◎ %.2f` value, `WINNER TAKES ◎ %.2f`
  pot line, and the −/+ stepper (same `_change_stake`).
- **FIND DUEL CTA**: right-aligned, `UiKit.cta_button` (keep the skew —
  it's the existing brand element), same `_find_online_duel` + gating
  (`_duel_btn`, `_duel_hint` renders inside the dock under the CTA).
- Below the dock: `_online_status` (cyan, centered). No fake online-count —
  only real status text.

### Floating panels (unchanged)

Wallet panel, advanced/private server panel, settings, and the locker
(`SkinArtPreview`) keep their current behavior; only reposition if they
overlap the new dock.

## Style tokens

- Glass panel: bg `Color(0.03, 0.035, 0.085, 0.62)`, border
  `Color(1, 1, 1, 0.10)` 1px, **corner radius 14** (vs today's 12), content
  margins 16. Add `UiKit.glass_panel()` helper; keep `UiKit.panel()` for the
  floating panels.
- Pills/chips: radius ≥ 18. Add a `radius` param to `UiKit.chip()` or a
  `UiKit.pill()` helper.
- Underline tab: transparent normal style, 2px solana bottom border when
  active. Add `UiKit.tab_button(text, active)` helper.
- Palette unchanged: `UiKit.SOLANA` / `UiKit.CYAN` accents on dark teal.

## Non-goals

- No map thumbnails (variant C element — rejected for now).
- No vault log/terminal styling (variant B element — rejected).
- No HUD, locker, or settings restyle; lobby screen only.
- No new networking/wallet behavior.

## Testing / verification

- All existing handlers are reused, so behavior coverage is unchanged;
  `res://tests/settings_test.tscn` and `res://tests/sim_test.tscn` must
  still pass (lobby is the entry scene for nothing in those, but import +
  compile must stay green).
- Visual: `res://tests/locker_shot.tscn` (lobby + locker stills) and
  `res://tests/screenshot_test.tscn`; compare `/tmp/dv_lobby*.png` against
  `previews/lobby-variants/a-broadcast-hero.html` (or
  `/tmp/dv_lobbyvar_a-broadcast-hero.png`).
- Manual: wallet-gated states (no wallet / connected / vault short) all
  render in the dock without overflow at 1280×720 and 1920×1080.
