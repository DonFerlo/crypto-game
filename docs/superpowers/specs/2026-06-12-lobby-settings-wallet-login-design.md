# Duelverse: Professional Lobby, Settings, and Wallet Login — Design

Date: 2026-06-12
Status: approved (visual direction validated via mockup; user approved implementation)

## Goal

Replace the prototype main menu with a professional, Fortnite-style lobby; add a real
settings menu; add player identity via Phantom wallet login with an on-chain deposit
vault and on-chain username.

## Decisions made during brainstorming

| Question | Decision |
|---|---|
| What is "login"? | Solana wallet connect (Phantom). Player deposits SOL, then creates a username. |
| Platform | **Web only** for wallet features. Desktop build remains a dev tool / practice client. |
| Deposit model | **Player vault PDA**: extend the existing escrow program with a per-player, program-owned vault. Stakes draw from the vault, winnings return to it, owner-only withdrawals anytime. No wallet popup per match. |
| Username storage | **On-chain in the vault PDA** (username field, set at creation, changeable later). No server database. |
| Settings scope | Mouse sensitivity + ADS sensitivity, audio volumes, graphics quality presets, key rebinding. |
| Lobby style | Fortnite-style single screen (mockup approved, see below). |

## Lobby design (approved mockup)

Full-bleed 3D scene replaces the small podium: the penguin stands large, center-stage,
on a glowing floor with a neon skyline backdrop (reuses `CharacterFactory` +
`MapBase.glow` materials, camera pulled in close like Fortnite's locker view).

UI overlay:

- **Top-left tab bar** — skewed italic tabs: `PLAY` (active, white chip), `LOCKER`,
  `WALLET`, `LEADERBOARD`. For v1: PLAY and WALLET are functional; LOCKER and
  LEADERBOARD are visible but disabled ("COMING SOON" tooltip) to set the shape of
  the product without scope creep.
- **Top-right** — SOL balance chip (Solana green), username chip, settings gear button.
- **Bottom-left** — mode card: `RANKED DUEL · 1V1`, selected map name + tagline,
  `▸ change map` opens a map-select slide-out panel (the 5 existing maps as cards),
  stake stepper (`− ◎ x.xx +`, existing stake ladder) and pot note. Below the card:
  big slanted Solana-green **⚔ FIND DUEL** button (existing quick-match flow) and a
  smaller **🤖 PRACTICE** button (existing bot match).
- **Bottom-right** — party-style slots: the player's card (name + win count) and a
  dimmed `? OPPONENT` slot that fills when a match is found.
- Status text (CONNECTING…, WAITING FOR OPPONENT…) appears above the FIND DUEL button.

The manual server-address connect row moves out of the main screen into a small
"advanced" disclosure (dev tool, not a player-facing feature).

## Login / onboarding flow (web)

A title screen precedes the lobby on web builds:

1. **Title screen** — DUELVERSE logo, penguin scene, one button: `👻 CONNECT PHANTOM`.
   Uses `JavaScriptBridge` to call the Phantom provider (`window.solana.connect()`).
   The wallet address is the identity.
2. **Vault check** — client derives the player vault PDA and fetches it via RPC.
   - Vault exists → read username + balance → enter lobby.
   - No vault → onboarding:
3. **Deposit screen** — pick an amount, Phantom signs a `create_vault`+`deposit`
   transaction.
4. **Username screen** — pick a name (validated: 3–16 chars, A–Z 0–9 _), stored in the
   vault account on-chain (`set_username` instruction).
5. **Lobby** — balance chip shows vault balance; WALLET tab offers deposit / withdraw.

Desktop/non-web builds skip wallet UI entirely: local profile name, practice + free
online duels as today.

Server-side: when a client connects for a staked match, it presents its wallet pubkey
and signs a server-issued nonce; the server verifies the signature and reads
vault balance/username from chain. (Free duels keep the current name-only handshake.)

## On-chain changes (extend `solana/` escrow program)

New account: `PlayerVault` PDA, seeds `[b"vault", owner_pubkey]`:
`owner: Pubkey`, `username: [u8; 16]`, `wins: u32`, `losses: u32`. The spendable balance
is the PDA's lamports minus its rent-exempt minimum (no separate balance field to keep
in sync).

New instructions:

- `create_vault(deposit_lamports)` — init PDA, transfer deposit.
- `deposit(lamports)` / `withdraw(lamports)` — owner-only; withdraw leaves rent.
- `set_username(name)` — owner-only, validated length/charset.
- Escrow create/join gain a vault-funded path: stake moves vault → match escrow,
  settle moves pot → winner's vault.

Existing escrow instructions and tests stay green; new tests cover vault lifecycle.

## Settings menu

Full-screen overlay (gear button or ESC in lobby), tabbed sections:

- **GAME** — mouse sensitivity slider, ADS sensitivity multiplier slider, FOV later.
- **AUDIO** — master and SFX volume sliders wired to audio buses.
- **VIDEO** — Low / Medium / High presets mapping to MSAA, screen-space AA, glow,
  shadow quality.
- **CONTROLS** — list of actions with current binding; click → "press a key" capture →
  rebind via `InputMap`. Reset-to-defaults button.

New autoload `Settings` (`scripts/autoload/settings.gd`): loads/saves a `ConfigFile`
at `user://settings.cfg` (web export persists `user://` to IndexedDB), applies values
on startup (audio bus volumes, video settings, InputMap overrides), and exposes
`sensitivity` / `ads_sensitivity` for the player controller (replacing its hardcoded
constants).

## Architecture / components

- `scripts/autoload/settings.gd` — new autoload, persistence + application of settings.
- `scripts/autoload/wallet.gd` — new autoload (web-only logic): Phantom connect,
  RPC reads, transaction build/sign via JavaScriptBridge; emits signals
  (`wallet_connected`, `vault_loaded`, `balance_changed`). Stubs cleanly on desktop.
- `scenes/title.tscn` + `scripts/ui/title_screen.gd` — connect/deposit/username flow
  (web); auto-skips to lobby on desktop.
- `scripts/ui/main_menu.gd` — rebuilt to the approved layout; split into smaller
  scripts if it grows past ~400 lines (e.g. `lobby_hud.gd`, `map_panel.gd`).
- `scripts/ui/settings_menu.gd` — the settings overlay, reusable from the pause menu
  later.
- `solana/` — program extension + tests as above.

## Build order (each phase ships independently)

1. **Phase 1 — Lobby visual overhaul + settings.** Pure Godot, no chain work. The
   wallet/balance chips render from placeholder local data; tabs LOCKER/LEADERBOARD
   disabled. Biggest visible win first.
2. **Phase 2 — Vault program.** Anchor program extension + tests on local validator.
3. **Phase 3 — Web wallet login.** Title screen flow, Phantom integration, server
   nonce-signature verification, balance-driven stakes.

## Error handling

- Phantom missing → title screen shows "PHANTOM NOT FOUND — install or play practice".
- RPC/connection failures → non-blocking toast + retry; never strand the player off
  the lobby (practice always reachable).
- Username taken is NOT enforced (no global registry in v1) — names are display-only;
  uniqueness can come later via a registry PDA.
- Settings file corrupt/missing → fall back to defaults, rewrite file.

## Testing

- Settings: headless unit test — save/load roundtrip, InputMap application.
- Lobby: existing screenshot test extended to capture the new lobby; manual visual pass.
- Net flows unchanged (bot-vs-bot smoke tests still pass).
- Vault: Anchor test suite on local validator (create/deposit/withdraw/username/
  stake-from-vault/settle-to-vault).
- Phantom flow: manual test in browser against devnet; JavaScriptBridge calls mocked
  in headless tests.
