# BR-3: Networked Mini Royale Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Mini Royale over the wire — N-player server simulation in the match
pool, BR queue with bot backfill, client prediction + puppet interpolation for
up to 8 fighters, zone/loot sync, spectate after death, headless e2e
(spec §8/§13 BR-3).

**Architecture:** `NetBrServer` (sibling of `NetMatchServer`, lives in a
`NetMatchPool` isolated world; weighted capacity) simulates peers + backfill
bots (`BrBotBrain`); loot is one seed + reliable taken/drop events; zone state
rides in every snapshot (9 floats). `NetBrClient` mirrors `BrMatchManager`'s
surface so `BrHud` works unchanged (its `mm` becomes duck-typed). Queue RPCs
live on the `Net` autoload like the duel lobby.

## Wire format

- Snapshot (20 Hz, unreliable): `[tick, zone[cx,cz,r,ncx,ncz,nr,phase,shrink,t_left], [packed_player × max_players]]` — dead fighters still packed (8 players ≈ 1 KB; distance-tiered rates deferred to BR-5/16p).
- New `NetMsg.Evt`: `BR_PHASE(phase, shrinking)`, `ELIMINATED(v_slot, k_slot, placement, alive)`, `LOOT_TAKEN(id)`, `LOOT_DROP(id, weapon, rarity, pos)`, `BR_RESULT(winner_slot, my_placement_by_slot)`.
- Setup RPC: `rpc_br_setup(slot, names, loot_seed, total_players)`.

## Queue rules (v1 deviations from spec, deliberate)

- Min **1** human (spec said 2 for money matches — that gate returns in BR-4
  with stakes); bots fill to `max_players` after `BR_QUEUE_WAIT` (10 s, env
  `DUELVERSE_BR_WAIT` override) or instantly when full.
- Reconnect-resume deferred to hardening: disconnect = idle body for 30 s
  grace, then eliminated at current placement.
- Test acceleration: env `DUELVERSE_BR_FAST=1` on the server shrinks the zone
  table to ~25 s total and `DUELVERSE_BR_PLAYERS=4` caps the lobby — the e2e
  finishes in under a minute.

## Tasks

1. **NetMsg + pool weighting.** BR event enum entries; `NetMatchPool` gets
   weighted capacity (duel = 1, BR = 4, `MAX_WEIGHT = 16`) and
   `start_br_match(peer_ids, names, config, seed)`.
2. **NetBrServer.** Map + zone (no visual) + seeded `LootPickup`s (ids,
   `fx_enabled=false`) + fighters (peers DRIVEN by `rpc_input`, bots with
   `BrBotBrain`); drop ring → zone start; eliminations → events + death-drop
   loot; disconnect grace; snapshots + result; frees itself like the duel
   server.
3. **Net queue RPCs.** `client_join_br_queue/leave`, server-side queue +
   wait timer + backfill + `rpc_br_setup` fan-out; `peer_left` handling in
   queue. Commit only these hunks (net.gd is shared with parallel work).
4. **NetBrClient.** Own predicted body (reuse duel correction constants),
   per-slot puppet interpolation, zone wall + HUD state from snapshots, loot
   mirror (seed + events), `BrHud` duck-typing, spectate cycle, `--netbot-br`
   pilot (forward-walk + fire inputs) for the e2e.
5. **Menu + e2e.** "ROYALE ONLINE" button beside MINI ROYALE (joins queue via
   the existing server address flow); `tests/br_net_test.sh`: headless server
   (fast env) + 2 headless pilot clients → both print BR_RESULT, exit 0.
   Full regression sweep.

**Done when:** `br_net_test.sh` passes; two real browser/desktop clients can
queue, drop, fight bots + each other, spectate, and see the result screen;
duel netcode untouched (`net_test.sh` still passes).
