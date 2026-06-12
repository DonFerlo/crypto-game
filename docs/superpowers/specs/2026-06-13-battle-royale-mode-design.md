# Duelverse — Battle Royale Mode (design / approach)

**Status:** design draft for review — no code yet.
**Goal:** a last-man-standing battle royale mode (CoD/Fortnite-style) alongside the
existing 1v1 wager duel, browser-first, with a SOL entry-fee prize pool.

This doc covers: scope, the map, movement & physics, the zone, loot, match flow,
networking, server architecture, the Solana wager model, web performance budget,
and a phased build order. Decisions are stated with the reasoning; genuinely open
calls are collected in **Open decisions** at the end.

---

## 1. Scope decision: how big is "battle royale"?

The single most important call. Warzone is 150 players; Fortnite is 100. We are a
browser game over WebSockets with a young playerbase.

| Option | Players | Verdict |
|---|---|---|
| A. "Mini royale" | 8–16, bots backfill | **Recommended for v1** |
| B. Mid royale | 24–40 | Later, if v1 proves out |
| C. Full royale | 60–100+ | Not realistic: WebSocket TCP head-of-line blocking, browser client perf, and matchmaking liquidity all break down |

**Decision: Option A — up to 16 players, bots backfill empty slots.**

Why this is the right v1:

- **Matchmaking liquidity.** A 1v1 needs 2 humans; a 100-player BR needs 100 or it
  never starts. With 16 slots + bot backfill, a lobby can launch with even 2–3
  humans and still *feel* like a BR. The existing `BotBrain` already drives
  `DuelPlayer` through the same intent interface as a net peer, so a bot slot and
  a human slot are interchangeable on the server.
- **Network math stays sane.** Snapshots grow O(N). 16 players × ~30 bytes packed
  state × 20 Hz ≈ 10 KB/s per client — fine over wss without interest management.
  At 60+ players we'd need area-of-interest filtering, delta compression, and
  probably WebRTC unreliable channels. All avoidable at 16.
- **Browser render budget.** One web client must draw the whole map + up to 15
  other characters. 16 is comfortably inside that budget with the fog/LOD plan in §9.
- **It's still a real BR.** Apex started life with 60; Spellbreak/Hyper Scape
  variants shipped small modes. 16 players on a right-sized map gives the same
  loop: drop → loot → rotate with the zone → final circle.

Everything below is designed so the player cap is a constant, not an assumption —
raising it later means tuning, not rearchitecting.

## 2. The map: "Duelverse Island"

One dedicated BR map, much larger than the arenas, built procedurally in code like
everything else (a `MapBase` subclass, premium art rules apply per
`2026-06-12-premium-3d-art-direction.md` — no graybox).

### Theme: the five arenas become districts

Instead of inventing a sixth art language, the BR map is the world the five duel
arenas live in. Each existing arena theme becomes a **POI (point of interest)
district**, scaled up and connected:

```
                 N
        ┌──────────────────────────┐
        │  ICY RIDGE     SKY DOCKS │   Icy Ridge — elevated north rim, long
        │   (high)      (platforms │   sightlines, sniper terrain
        │       \        over void │
        │        \         inlet)  │   Sky Docks — floating platforms over a
        │   NEON CITY              │   coastal void inlet; fall risk = reward
        │   (center,               │
        │    dense CQB)            │   Neon City — central downtown, densest
        │        /        \        │   loot, hottest drop
        │  FOUNDRY      SOLAR      │
        │  CROSSING    COURTYARD   │   Foundry — industrial west, mid-range
        │  (industrial) (open SE)  │   lanes through machinery
        │       \         /        │
        │      LAVA FISSURE        │   Solar Courtyard — open farmland/plaza
        │      (south scar)        │   SE, vehicle-free rotation ground
        └──────────────────────────┘
                 S                     Lava Fissure — southern canyon scar,
                                       environmental damage, chokepoint bridges
```

- **Size: ~400 m × 400 m** playable. For reference the duel arenas are ~40–60 m.
  At sprint speed that's ~60–90 s to cross — big enough for rotations to matter,
  small enough that 16 players collide constantly. (Fortnite is ~2.5 km for 100
  players; scaled per-player density, 400 m for 16 is comparable or slightly hotter.)
- **Layout grammar per district:** each POI is a cluster of enterable structures
  (3–8 buildings/setpieces) + loot, connected by open terrain with scattered cover
  (rocks, wrecks, crates) so rotations are dangerous but playable. Reuse and adapt
  the construction helpers/material palettes from the five arena scripts rather
  than duplicating them — promote shared builders into `MapBase` or a
  `BrMapKit` helper.
- **Verticality:** Icy Ridge sits ~25 m above Neon City; Sky Docks platforms step
  down toward the void; Lava Fissure cuts ~15 m below grade. Height advantage and
  fall risk shape rotations.
- **Terrain:** a heightmap-ish ground built from large smoothed meshes (not flat),
  with the existing `kill_y` plane only under the Sky Docks void inlet and map
  edges (water). No swimming in v1 — water at the boundary is lethal after a
  grace warning, doubling as the hard map edge.
- **Navigation data:** `waypoints` get replaced for BR by a baked
  `NavigationRegion3D` (Godot navmesh) so 15 bots can path across 400 m without
  hand-placed waypoint webs. The duel maps keep their waypoint system untouched.

### Why one map, not procedural-per-match

Hand-tuned (in code, but deterministic) beats randomized terrain for a wager game:
players must be able to learn the map, and the server and all clients must agree
on geometry byte-for-byte. The map *script* is the source of truth, identical on
client and server, so there is nothing to download or sync — a huge win for a
browser game. Loot placement (§5) is the per-match randomness.

## 3. Drop-in: how a match starts

**Skydive + glide, no bus (v1).** All players spawn airborne at ~150 m in a loose
ring/disc over the island center with a free-look dive:

1. **Freefall:** gravity-driven descent, steerable with WASD (air control caps
   horizontal speed ~12 m/s), pitch controls dive angle. Diving steeper = faster.
2. **Auto-deploy glide at 30 m above ground:** descent clamps to ~5 m/s vertical,
   horizontal glide ~10 m/s. Player can deploy early to travel farther.
3. **Land → match live.** No weapons until landed; no damage during descent.

Why not a flying bus: the bus is a whole vehicle path + jump-timing system for
marginal gain at 16 players. A spawn disc gives the same "choose your drop"
agency. The descent reuses `DuelPlayer`'s physics body with a `DROPPING` state —
new movement mode, not a new entity.

## 4. Movement & physics

Keep the duel movement set (sprint/slide/crouch/jump/ADS) exactly as-is — it's
tuned and net-predicted already. BR adds:

- **Fall damage.** New for Duelverse (arenas only had void kills). Above a ~6 m
  fall: damage scales with impact speed, capped so no full-health player dies
  from terrain alone (max ~70). Sliding on landing within a small window halves
  it. Needed because the BR map has real verticality.
- **Drop/glide state** (§3): two new entries in the player movement state machine,
  server-simulated like everything else.
- **Zone damage** (§6): periodic tick applied by the server, not a physics effect.
- **Environmental damage:** Lava Fissure floor ticks damage like the lava arena
  already does — reuse that mechanism.
- **No vehicles, no swimming, no building (Fortnite-style construction) in v1.**
  Each is a project on its own; none is required for the BR loop. Explicitly out
  of scope.
- **Downed-but-not-out: NO for v1.** DBNO only matters for squads; v1 is solo.
  Death is death (and triggers spectate, §7).

Physics authority is unchanged: the server simulates every body; clients predict
self and interpolate others. The BR map lives in one isolated `World3D` via the
existing `NetMatchPool` viewport mechanism — a BR match is just a bigger tenant
in the same pool.

## 5. Loot & inventory

Today players spawn with a full loadout. BR inverts that: you land with nothing.

- **Floor loot:** weapons, ammo, heal kits, shield potions spawn at deterministic
  *spawn points* (authored in the map script, ~250 across the island, denser in
  POIs) with per-match randomized *contents* rolled from a rarity table using a
  server-chosen RNG seed shared at match start (clients re-derive the same
  table deterministically — see §8).
- **Rarity tiers (v1: 3):** Common / Rare / Epic. Same 4 hitscan weapons as duels;
  rarity scales damage ~10% per tier and reload speed. Color-coded glow on the
  ground pickup (white / cyan / `UiKit.SOLANA` green-violet). No new weapon
  models needed for v1 — tier shown by glow + HUD.
- **Inventory:** 2 weapon slots (swap on pickup, drop the old one as floor loot),
  ammo per weapon class, up to 3 heal kits + 3 shield potions (existing
  consumables). The current `WeaponManager` carries all 4 weapons; BR mode caps
  it to 2 and adds pickup/drop — this is the largest gameplay-code change and
  needs a clean `inventory_mode` seam in `WeaponManager`, not a fork.
- **Death loot:** on a kill, the victim's weapons + remaining consumables drop at
  the body.
- **Pickup mechanics:** extend the existing `Pickup` node — add weapon-type
  payloads and an interact-to-take option for weapons (walk-over auto-take stays
  for ammo/consumables).
- **No airdrops, no care packages in v1.** Late-game tension comes from the zone.

## 6. The zone (shrinking circle)

Classic storm circle, server-owned:

- **Phases (≈12-minute max match, tuned for 400 m / 16 players):**

| Phase | Wait | Shrink | End radius | Damage/s |
|---|---|---|---|---|
| 1 | 50 s | 60 s | 140 m | 1 |
| 2 | 40 s | 50 s | 90 m | 2 |
| 3 | 35 s | 40 s | 55 m | 4 |
| 4 | 30 s | 35 s | 30 m | 7 |
| 5 | 25 s | 30 s | 12 m | 10 |
| 6 | 20 s | 30 s | 0 m | 15 |

- Each next circle center is rolled by the server inside the current circle
  (uniform, biased away from the void inlet so endgames don't degenerate into
  ring-out roulette).
- **Visual:** a translucent emissive cylinder wall (shader, two-sided, scrolling
  noise) + minimap ring + HUD "zone closing" timer. Outside the wall: blue-violet
  fog tint and a heartbeat audio cue.
- **Implementation:** pure server state `{center, radius, next_center,
  next_radius, t}` interpolated linearly during shrink, included in snapshots
  (5 floats). Damage is a 1 Hz server tick on players whose XZ distance exceeds
  the radius. Client renders the wall from snapshot state — no physics body at all.

## 7. Match flow & states

```
LOBBY (BR queue: min 2 humans, fills to 16 with bots after 60 s or when full)
  → STAKE LOCK (everyone's entry fee verified on-chain, §10)
  → DROP (spawn disc, freefall/glide, ~20 s)
  → LIVE (zone phases run; kills are permanent)
  → last player/bot alive → RESULT (placement screen) → SETTLE (payout) → lobby
```

- **Elimination & spectate:** on death you see a kill-cam-less death screen with
  placement (#7 of 16), then spectate the killer (cycle alive players) or leave.
  Leaving after elimination is final — placement is already locked.
- **Disconnect mid-match:** body stays for 30 s grace (idle, lootable target),
  reconnect resumes control; after grace the player is eliminated at current
  placement. No forfeit-win concept — BR placement handles it naturally.
- **Bots in the money?** Bots cannot win the pot. If the last human dies while
  bots remain, the last human standing among humans takes 1st-place money;
  bot "placements" are cosmetic. (Bots exist for game-feel, not as house players —
  this also dodges the obvious "house bots take your entry fee" trust disaster.)
- **Win check:** `alive_humans == 1 && alive_bots == 0` → that human wins
  outright; `alive_humans == 1 && alive_bots > 0` → they can keep fighting for
  the clean win, but their *payout placement* is already secured as best human.
  Simplest fair rule; revisit if it feels weird in playtests.

## 8. Networking & server architecture

Extend, don't replace, the Phase-1 stack:

- **`NetBrServer` alongside `NetMatchServer`** (sibling class, shared helpers
  pulled into a `NetGameServer` base): N fighters instead of 2, zone state,
  loot table, placement tracking. Lives in a `NetMatchPool` isolated world like
  any duel — one server process keeps hosting many duels *and* a BR.
- **Tick & snapshots:** keep 120 Hz simulation. Snapshot rate 20 Hz; payload is
  `[tick, zone_state, [packed_player × alive_count], events]`. Dead players drop
  out of snapshots. At 16 alive that's ~0.5 KB/snapshot — no interest management
  needed (revisit at 24+).
- **Relevance optimization (cheap version):** full-rate (20 Hz) state for players
  within 75 m of the receiver, 5 Hz beyond. Halves typical bandwidth and is ~30
  lines, not an AOI system.
- **Client prediction:** unchanged for self. Other players interpolate as today.
- **Lag compensation:** the duel hitscan rewind generalizes — server keeps a
  short position history per fighter; cost scales linearly and is trivial at 16.
- **Loot sync:** loot spawn table sent once at match start (seeded, so it can be
  a single RNG seed + the deterministic map script); pickup/drop events are
  reliable RPCs. No per-frame loot state.
- **Bots:** run server-side only (`BotBrain` upgraded to use the navmesh +
  loot-seeking + zone-awareness — see §11). Clients see them as just another
  packed player.
- **Capacity:** one BR (16 bodies + big map) ≈ 8 duels of physics load. The pool's
  `MAX_MATCHES` becomes a weighted budget (BR costs 8 slots) instead of a count.

## 9. Web performance budget (the real constraint)

A 400 m map in a browser needs discipline the 50 m arenas never did:

- **Draw distance ~250 m** with distance fog hiding the cull; the zone shrinks the
  relevant world anyway as matches progress.
- **LOD:** districts built at two detail levels — full meshes near, merged
  low-poly impostor shells far. Build both in the map script; swap by distance.
  Godot's automatic mesh LOD helps for the generated meshes; the script should
  also merge static district geometry (`MeshInstance3D` count, not triangle
  count, is what kills web).
- **Budget targets:** ≤ 600 draw calls, ≤ 1.5 M visible triangles, 60 fps on a
  mid laptop in Chrome. Measure with the screenshot harness extended to print
  `RenderingServer` stats per district viewpoint.
- **Server headless cost:** static geometry has no render cost server-side;
  physics uses simplified collision (boxes/hulls, never trimesh for buildings).
- **Verification harness:** `tests/br_screenshot_test.tscn` (fly-through of all
  six districts → PNGs) and `tests/br_sim_test.tscn` (16 bots, no humans,
  headless, asserts a winner is produced and the match ends inside the phase
  timetable). The bot-vs-bot full match is also the perf canary: log slowest
  physics frame.

## 10. SOL wagers: entry fee → prize pool

Extend the escrow model from 2-party to N-party:

- **New Anchor instructions** (same program, new account type `RoyaleMatch`):
  - `create_royale(entry_fee, max_players)` — server (authority) opens the match
    PDA; defines the pool parameters.
  - `enter_royale` — each player deposits `entry_fee` into the PDA vault;
    capped at `max_players` entries.
  - `settle_royale(placements)` — authority submits the human placement order;
    program pays out per the fixed payout table, minus house fee.
  - `cancel_royale` / timeout refund — if the match never settles within ~1 h,
    any entrant can reclaim their stake. Same backstop philosophy as the duel.
- **Payout table (v1):** winner-take-most — 1st: 70 %, 2nd: 20 %, 3rd: 10 % of
  the pool after a 3 % house fee. Top-3 payouts soften variance enough that a
  16-player entry doesn't feel like a lottery ticket. (Solo-winner-takes-all is a
  config alternative; table is a program parameter, not hardcoded.)
- **Bots stake nothing and win nothing** (§7). Pool = humans only; payouts rank
  humans only. A 3-human match pays 70/20/10 of 3 entries.
- **Stake lock before drop:** server verifies all `enter_royale` deposits
  on-chain before the spawn disc, exactly like the duel's pre-match verification.
  Anyone whose deposit isn't confirmed by lobby timeout is dropped from the
  roster (and can refund).
- Devnet only until the roadmap's Phase-6 legal gate, same as duels.

## 11. Bots for BR

`BotBrain` today is a duel brain (one enemy, waypoints). BR needs:

- Navmesh pathing (replaces waypoints on this map).
- A simple utility loop: `loot → rotate inside zone → engage if enemy within
  range & LOS → flee when low`. Zone awareness = path toward next circle center
  when outside or when shrink is imminent.
- Loot interaction: pick up first weapon found, prefer higher rarity, use heals
  out of combat.
- Drop behavior: pick a random POI weighted by distance from other bots' picks.

This is a new `BrBotBrain` (or a strategy layer over `BotBrain`'s combat
micro) — the aim/fire/strafe micro-combat is reusable as-is.

## 12. UI/HUD additions

All code-built via `UiKit` per convention:

- **Lobby:** BR card in the play menu — entry fee selector, live "9/16 joined,
  starting in 0:42" state.
- **In-match HUD:** alive counter, kill count, zone timer + "zone shrinking"
  banner, minimap (top-down ortho render or pre-rendered map image + blips for
  self/zone only — *no* enemy blips), inventory bar (2 weapons + consumables),
  compass strip.
- **Death/placement screen:** placement, kills, damage dealt, pot status,
  spectate / leave buttons.
- **Victory:** placement podium + real payout tx link (mirrors duel victory).

The minimap is the only genuinely new UI tech; v1 uses a static pre-rendered
top-down image of the island (generated once by the screenshot harness) with
overlay markers — no live viewport cost.

## 13. Build order (each phase is its own plan doc)

The mode only ships when fun *and* fair; phases are gated on the sim test +
visual review like everything else.

1. **BR-1: The island, offline.** `BrMap` (six districts, navmesh, loot spawn
   points, premium-art pass per district), fall damage, drop/glide state,
   fly-through screenshot harness. *Done when: you can drop in alone, run the
   whole island at 60 fps in-browser, and every district passes visual review.*
2. **BR-2: The loop, offline vs bots.** Zone, loot/inventory (2-slot
   WeaponManager mode, rarity, death drops), placement/spectate flow,
   `BrBotBrain`, `br_sim_test` (16 bots → winner). *Done when: a solo human vs
   15 bots match is genuinely fun and the headless sim passes repeatedly.*
3. **BR-3: Networked.** `NetBrServer`, N-player snapshots + distance-tiered
   rates, BR lobby/queue with bot backfill, reconnect grace, spectate over the
   wire, e2e bot-client test (extend `net_test.sh` to a 4-client royale).
   *Done when: 4 browsers + 12 server bots finish a match that feels fair.*
4. **BR-4: Money.** `RoyaleMatch` Anchor instructions + TS tests, stake-lock
   lobby flow, settle with placements, refund paths, devnet e2e script.
   *Done when: a devnet script and then real browsers run entry → drop →
   placements → on-chain payout with no manual steps.*

BR-4 (Anchor work) can start in parallel with BR-2/3, mirroring how the duel
escrow was built standalone.

## 14. Out of scope for BR v1

Squads/duos, vehicles, swimming, building/construction, DBNO/revive, airdrops,
killcam, ranked BR, map rotation/procedural maps, mobile controls, >16 players.

## 15. Open decisions (need a human call before BR-1 ends)

1. **Map size 400 m vs 300 m** — start at 400 in the script with all distances
   parameterized; the 16-bot sim + playtest decides. Shrinking is cheap if
   rotations feel empty.
2. **Payout split** — 70/20/10 proposed; winner-take-all is more "degen" and
   simpler to message. Program takes it as a parameter either way.
3. **Entry-fee tiers** — same selector values as duels, or BR-specific (lower,
   since variance is higher)?
4. **Last-human-vs-bots win rule** (§7) — payout locks when last human stands,
   or must they clear the bots? Proposed: payout locks; playtest the feel.
5. **Match length** — the §6 timetable targets ≤ 12 min; browser sessions may
   want ≤ 8 min (compress phases 1–2).
