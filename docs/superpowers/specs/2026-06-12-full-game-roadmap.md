# Duelverse — Roadmap to Full Release (v1.0)

**Goal:** take the current single-player-vs-bot build to a complete, playable-in-browser
1v1 wager game: real multiplayer, Solana escrow (stake → duel → winner takes pot),
matchmaking, and a path to mainnet.

**Primary platform: web (browser).** Players open a URL, connect their Phantom wallet,
stake, and duel. Desktop builds are a possible later bonus, not a v1.0 target.

---

## Where we are today (v0.1)

Working: 5 maps, 4 hitscan weapons, full movement set (sprint/slide/crouch/ADS),
health+shield with consumables, bot AI, HUD, match flow (countdown → first-to-5 →
victory screen with *fake* SOL pot).

Already future-proofed: the bot drives the same `DuelPlayer` body through an intent
interface (`intent_move`, `look_yaw`, `try_fire()`), so a networked peer can replace
the bot without touching movement/combat code.

Missing for v1.0: web export, real multiplayer, real Solana anything, matchmaking,
a server, account/session handling, anti-cheat.

---

## Architecture target

```
Browser client (Godot web export)
  │  WebSocket (wss)                      Phantom wallet (browser extension)
  ▼                                          │ sign stake tx
Dedicated game server (Godot headless, Linux VPS)
  │  - authoritative simulation: server decides hits, kills, winner
  │  - doubles as matchmaker for v1.0 (lobby list / stake matching)
  │  - holds the "authority" keypair that reports winners on-chain
  ▼
Solana escrow program (Anchor, Rust)         devnet first → mainnet later
  - create_match / join_match / settle(winner) / cancel_refund
```

Key consequence of choosing web: browsers cannot use UDP/ENet, so all game traffic
is WebSocket (`WebSocketMultiplayerPeer` in Godot's high-level multiplayer API).
That's fine for a 1v1 at 120 Hz tick with interpolation — and it forces the
client-server model we need anyway for money matches.

---

## Phase 0 — Web export baseline — DONE (2026-06-12)

Make the current game run in a browser before adding anything new.

- Add Godot web export preset; host behind a static server with the
  cross-origin-isolation headers Godot 4 needs (COOP/COEP for SharedArrayBuffer).
- Fix whatever breaks: shader compatibility, audio autoplay restrictions
  (browsers require a user gesture before sound), pointer-lock for mouse aim,
  performance pass (web is slower than native — check the heavy maps).
- **Done when:** a friend can open a URL and play a full bot match in Chrome.

## Phase 1 — Two humans, one duel — CODE DONE (2026-06-12)

Implemented and verified: headless `--netserver`, WebSocket lobby, server-owned
simulation, client prediction + snapshot interpolation, forfeit handling, and a
passing bot-vs-bot e2e (`tests/net_test.sh`). Remaining: a manual two-browser
playtest against a local server (plan Task G1).

Server-authoritative multiplayer with the simplest possible matchmaking.

- Split the game into **client** and **server** roles in one codebase
  (Godot feature tags / `--headless --server` flag).
- Server owns the simulation: both `DuelPlayer` bodies, hit detection, vitals,
  match state. Clients send inputs (move intent, look, fire) and render
  interpolated state. The existing intent interface is exactly the seam to cut at.
- Client-side prediction for your own movement + lag compensation for hitscan
  (server rewinds to the shooter's view time to validate hits) — without these,
  a shooter feels terrible over real internet.
- Minimal lobby: server keeps a list of open challenges; client creates or joins one.
- **Done when:** two people in different homes finish a full match that feels fair.

## Phase 2 — Real server in the cloud (~small/medium)

- Linux headless Godot build, containerized, on a small VPS (Hetzner/DO, ~$10/mo)
  with TLS (wss) via a reverse proxy. One box handles many concurrent 1v1s at this scale.
- Ops basics: auto-restart, logs, a `/health` endpoint, server picks per-match ports
  or multiplexes matches in one process.
- (Later, if popular: Hathora/Edgegap for regional auto-scaling. Not v1.0.)
- **Done when:** matches run on the public server 24/7 without a laptop involved.

## Phase 3 — Escrow program on devnet (~medium, Rust)

The Anchor smart contract, built and tested in isolation from the game.

- Instructions:
  - `create_match(stake)` — player A deposits SOL into a match PDA (escrow vault).
  - `join_match` — player B matches the stake; match becomes locked.
  - `settle(winner)` — only callable by the **authority** (game server keypair);
    pays pot minus house fee (e.g. 2–5%) to the winner.
  - `cancel` — A can refund if nobody joined; timeout refund if the server never
    settles (e.g. 1 h), so funds can never be stuck.
- Full Anchor test suite (TypeScript) covering happy path, double-join, wrong
  authority, timeout refunds. Deployed and exercised on **devnet** (free fake SOL).
- Reference points: the classic two-party escrow pattern
  ([solana-escrow-gambling](https://github.com/dariusjvc/solana-escrow-gambling),
  [solana-escrow-smart-contract](https://github.com/rustjesty/solana-escrow-smart-contract));
  [Football GG](https://dappradar.com/dapp/football-gg-2026) ships this exact model in production.
- **Done when:** a CLI script can run a complete stake → settle → payout cycle on devnet.

## Phase 4 — Wallet in the game (~medium)

- Integrate the [Godot Solana SDK](https://github.com/Virus-Axel/godot-solana-sdk)
  (GDExtension; web export supported; wallet adapter for Phantom/Solflare/Backpack;
  [docs](https://zenwiki.gitbook.io/solana-godot-sdk-docs)).
- Main menu: Connect Wallet button → show address + devnet SOL balance.
  The current fake stake selector becomes real: creating a challenge signs the
  `create_match` transaction; joining signs `join_match`.
- Wallet identity becomes player identity (no separate accounts system needed).
- **Done when:** two players stake devnet SOL from inside the game and see the
  escrow on a block explorer.

## Phase 5 — Close the loop (~medium)

Connect server, contract, and matchmaking into one trustless-ish flow.

- Server verifies on-chain that both deposits exist before starting the match.
- On victory, server signs `settle(winner)`; victory screen shows the **real**
  payout transaction (link to explorer).
- Edge cases: disconnect mid-match (grace period to reconnect, then forfeit),
  draw at timer (split pot or refund), server crash mid-match (timeout refund
  from Phase 3 is the backstop).
- Stake-matching lobby UI: filter open challenges by stake size.
- **Done when:** strangers can stake, duel, and get paid with no manual steps.

## Phase 6 — Hardening & launch decision (~ongoing)

- **Anti-cheat (pragmatic tier):** server-side sanity checks — movement speed
  caps, fire-rate caps, impossible-angle rejection. Server authority already
  kills the worst cheats (damage/ammo/teleport hacks). Perfect aimbot detection
  is out of scope for v1.0.
- **Polish:** sound design pass (current sounds are generated placeholders),
  spectate-after-death, match history, basic stats.
- **Security review** of the Anchor program before any real money — at minimum a
  thorough self-audit + community review; a paid audit if stakes get serious.
- **Legal gate — the real launch blocker:** real-SOL wagering on a skill game is
  regulated gambling in many jurisdictions (and "skill game" carve-outs vary).
  Everything above can ship on **devnet** (play money) with zero risk. Flipping
  to mainnet is a legal/business decision: jurisdiction, terms of service,
  geo-blocking, possibly an entity. Do not skip this step.
- **Done when:** you consciously decide devnet-only "play money" launch vs.
  mainnet, with eyes open.

---

## Order & dependencies

```
Phase 0 (web) ─→ Phase 1 (multiplayer) ─→ Phase 2 (cloud server) ─┐
                                                                  ├─→ Phase 5 ─→ Phase 6
Phase 3 (contract, parallel-friendly) ─→ Phase 4 (wallet UI) ─────┘
```

Phase 3 can be built in parallel with 0–2 since it's tested standalone.

## Rough cost picture

- VPS: ~$10/mo. Domain + TLS: ~$15/yr. RPC: free tier (Helius/QuickNode) is plenty at first.
- Devnet deploys: free. Mainnet program deploy: a few SOL of rent. Audit (if mainnet): $$$.

## Out of scope for v1.0

Cosmetics/NFT shop, tournaments, ranked MMR, mobile, voice chat, replays,
desktop builds, regional server fleet.

## Next step

Each phase gets its own brainstorm → spec → implementation plan when we start it.
First up: **Phase 0 (web export)** — small, immediately demo-able, and surfaces
web-platform problems before they're entangled with networking.
