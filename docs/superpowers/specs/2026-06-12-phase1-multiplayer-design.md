# Phase 1: Server-Authoritative Multiplayer — Design

**Goal:** two humans duel over the network. A headless Godot server owns the
simulation; browser/desktop clients send inputs and render state. Done when two
clients complete a full match through a locally-running dedicated server, and a
headless bot-vs-bot network test passes in CI fashion.

## Decisions (made autonomously per user's "do everything" delegation)

| Decision | Choice | Why |
|---|---|---|
| Transport | `WebSocketMultiplayerPeer` + Godot high-level RPCs | Browsers can't use UDP; one transport for web + desktop |
| Authority | Server simulates everything: movement, weapons, damage, score | Money matches later; "trust the client" is not an option |
| Own-player feel | Client predicts its own movement locally with the same `DuelPlayer` code, server corrects softly when divergence exceeds a threshold | Full input-replay reconciliation deferred; on LAN/local server divergence is tiny |
| Opponent rendering | Snapshot interpolation (render ~100 ms in the past) | Standard; smooth at 20 Hz snapshot rate |
| Hit feedback | Client shows fire FX immediately; damage numbers/hitmarkers/kills only on server confirmation events | Honest server authority without dead-feeling guns |
| Scope | One lobby, one match at a time per server process | 1v1 game; multi-match hosting is Phase 2 |
| Lobby | Server-side open-challenge list (map + name); create or join | Simplest thing that matches the game |
| Bot mode | Untouched — offline play stays exactly as is | Regression safety |
| Lag compensation (rewind) | NOT in Phase 1 — server traces against current positions | Known limitation, noted for Phase 6 hardening |

## Architecture

```
Same Godot project, three roles decided at boot:
  OFFLINE (default)        — current game, untouched
  SERVER  (--netserver N)  — headless: lobby + match sim, no HUD/camera/FX
  CLIENT  (menu "ONLINE")  — connects, sends inputs, renders, predicts self

scripts/net/net.gd (autoload "Net")
  - role state machine, WebSocket peer setup
  - lobby RPCs: challenge list, create, join
  - match flow RPCs: match_setup, countdown, input, snapshot, events, result
scripts/net/net_match_server.gd — server match: 2 DuelPlayers driven by client
  inputs, full sim + weapons, snapshot broadcast at 20 Hz, score/phase/respawn
scripts/net/net_match_client.gd — client match: local predicted player +
  interpolated puppet, HUD, sends input at 60 Hz, applies events
scripts/net/net_input.gd / net_snapshot.gd — packed message formats
```

### Player roles (small changes to existing code)

`DuelPlayer` gains a `control_mode`: `LOCAL` (gathers Input — offline player
and the client's own predicted body), `DRIVEN` (server body — intents are set
externally each tick by the server match from the latest client input),
`PUPPET` (client-side opponent — physics off, transform/anim lerped from
snapshots). `BotBrain` keeps working against `DRIVEN`/`LOCAL` bodies unchanged.

`WeaponManager` gains `fx_enabled` (off on headless server) and
`damage_enabled` (off on client — client fire is cosmetic; server applies real
damage and broadcasts hit events).

### Message flow

```
client → server  (unreliable, 60 Hz): seq, intents bitfield, move vec, yaw, pitch,
                  fire/reload/switch/consume actions
server → clients (unreliable, 20 Hz): tick, per-player {pos, vel, yaw, pitch,
                  crouch/slide/aim flags, hp, shield, mag, weapon}
server → clients (reliable, on event): fired, hit(dmg, headshot), death(victim,
                  killer), pickup, phase change, score, match result
```

### Match flow

1. Client connects (`ws://host:port`), registers display name.
2. Lobby: create challenge (picks map) or join an open one.
3. When 2 players matched: server loads map, spawns both `DRIVEN` players,
   sends `match_setup(map, your_slot, names)`, runs 3 s countdown, FIGHT.
4. First to 5 kills / timer end → server sends result; clients show victory
   screen (existing one, fake pot for now); server returns both to lobby state.
5. Disconnect mid-match: other player wins by forfeit after 10 s grace.

## Testing

- **Unit-ish:** existing `sim_test.tscn` keeps passing (offline regression).
- **End-to-end headless:** `tests/net_test.sh` launches 1 headless server +
  2 headless clients whose local player is driven by `BotBrain` (bot-vs-bot
  over real WebSockets). PASS = both clients receive a match result and agree
  on the winner within 6 minutes.
- **Manual:** two Chrome windows vs a local server; full match checklist.

## Error handling

- Connect failure / server gone → menu error toast, back to offline menu.
- Mid-match disconnect → forfeit grace (server), "OPPONENT LEFT" overlay (client).
- Input/snapshot packets are idempotent + sequence-numbered; stale ones dropped.

## Out of scope (deferred)

Multiple concurrent matches per process (Phase 2), TLS/wss + public hosting
(Phase 2), reconnection to an in-progress match (Phase 5), rewind lag
compensation + cheat caps (Phase 6), spectating, chat.
