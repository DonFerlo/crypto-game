# Phantom Wallet Login (Phase 3) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Web-build onboarding per the 2026-06-12 spec: connect Phantom → ensure vault (deposit) → ensure username → lobby, with the lobby's balance/username chips showing real on-chain data.

**Architecture:** All Solana logic lives in browser JS (`assets/web/solana_bridge.js`), evaluated at startup via `JavaScriptBridge.eval`; it lazy-loads `@solana/web3.js` from CDN and exposes `window.duelverse.*` async functions whose results land in `window.duelverse.results[id]` for GDScript to poll. A new `Wallet` autoload (`scripts/autoload/wallet.gd`) wraps that polling in signals and stubs itself out on non-web platforms. A new title scene (`scenes/title.tscn`) runs the onboarding flow and is the project's main scene; on desktop it immediately forwards to the lobby.

**Anchor instruction encoding (hand-rolled in JS, no Anchor client):** discriminator = first 8 bytes of sha256(`"global:<name>"`); args little-endian (u64 lamports, Borsh string = u32 len + bytes). `PlayerVault` layout after the 8-byte discriminator: owner(32) · username(16) · wins(u32) · losses(u32) · bump(1). Vault PDA seeds: `["vault", owner]`. Program ID `2A2Mkv1NnfMX2KzEUzHVyx1MH1MRWSyxTrFKJr6ipBY4`. Default RPC: devnet (overridable via `?rpc=` URL param for localnet testing; Phantom supports devnet/localnet in its developer settings).

**Out of scope (flagged for a later phase):** server-side nonce-signature verification (Godot has no ed25519 verify; needs a sidecar or GDExtension — until then the game server trusts the claimed pubkey for display purposes only; funds remain safe because all fund movement is signed by the wallet on-chain) and vault-funded match settlement wiring into the live game server.

---

### Task 1: JS bridge (`assets/web/solana_bridge.js`)

`window.duelverse` API (each async fn writes `{done, ok, value|error}` into `results[id]`):
- `connect(id)` — `window.solana.connect()`; value = pubkey base58. Detects missing Phantom.
- `getVault(id)` — fetch + decode vault PDA for connected pubkey; value = `{exists, lamports, spendable, username, wins, losses}`.
- `createVault(id, lamports)` / `deposit(id, lamports)` / `withdraw(id, lamports)` / `setUsername(id, name)` — build tx (hand-encoded instruction), `signAndSendTransaction`, confirm; value = signature.
- Helpers: dynamic-load web3.js from `https://unpkg.com/@solana/web3.js@1/lib/index.iife.min.js`, sha256 via `crypto.subtle`, RPC from `?rpc=` or devnet.

### Task 2: `Wallet` autoload (`scripts/autoload/wallet.gd`)

- `signal connected(pubkey)`, `signal vault_updated`, `signal tx_done(ok, what)`.
- State: `pubkey: String`, `vault_exists: bool`, `spendable_sol: float`, `username: String`, `wins/losses: int`.
- `available() -> bool` (web + bridge loaded). `connect_wallet()`, `refresh_vault()`, `create_vault(sol)`, `deposit(sol)`, `withdraw(sol)`, `set_username(name)` — each evals the JS call with a fresh id and polls `results[id]` on a timer (0.25s tick, 60s timeout).
- On desktop: `available()` false, everything no-ops.
- Registered after `Settings` in project.godot. On vault load: `GameState.vault_sol = spendable_sol`, `Settings.player_name = username` (if set).

### Task 3: Title scene (`scenes/title.tscn` + `scripts/ui/title_screen.gd`)

- Becomes `run/main_scene`. Non-web or `Wallet.available()==false`: `change_scene_to_file("res://scenes/main_menu.tscn")` after one frame (desktop keeps today's flow exactly).
- Web flow states: CONNECT (logo + "👻 CONNECT PHANTOM" + "PLAY WITHOUT WALLET" skip button) → DEPOSIT (amount field + DEPOSIT & CREATE VAULT; skipped if vault exists) → USERNAME (LineEdit, validated `^[A-Z0-9_]{3,16}$`, SET NAME; skipped if username set) → exit to lobby. Errors render in a status label; Phantom-missing shows install hint + skip. Reuses `UiKit` widgets and the same 3D backdrop builder as the lobby (extract `MenuBackdrop.build(parent)` into `scripts/ui/menu_backdrop.gd` so both scenes share it).

### Task 4: Lobby integration

- Balance chip: live `Wallet.spendable_sol` when available (updates on `vault_updated`), else `GameState.vault_sol` placeholder.
- WALLET tab becomes enabled on web: opens a small panel (deposit / withdraw amount + buttons, status line) using `Wallet` calls.
- Name chip prefers `Wallet.username`.

### Task 5: Verification

- `--headless --import` then settings + sim tests still PASS (desktop path untouched).
- Web export builds: `--headless --path . --export-release "Web" build/web/index.html`.
- Screenshot test still renders the menu (title scene forwards on desktop, so add the title scene as step 0 target — verify it forwards to the lobby).
- Manual (user, documented in README): serve `build/web`, open with Phantom on devnet, connect → deposit → name → lobby.
- Commit per task; merge to main when green.
