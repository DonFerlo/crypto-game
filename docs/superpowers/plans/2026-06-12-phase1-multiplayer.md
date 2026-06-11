# Phase 1: Multiplayer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** two clients complete a full duel through a headless dedicated server (spec: `docs/superpowers/specs/2026-06-12-phase1-multiplayer-design.md`).

**Architecture:** `Net` autoload (role + transport + lobby), server/client match controllers beside the existing `MatchManager` (offline mode untouched), `control_mode` on `DuelPlayer`, FX/damage switches on `WeaponManager`.

**Tech Stack:** Godot 4.6 high-level multiplayer over `WebSocketMultiplayerPeer`; bash test harness spawning headless processes.

**Conventions for every task:** Godot binary is `/Applications/Godot.app/Contents/MacOS/Godot`. After adding any new `class_name` script run `--headless --path . --import` before tests. Regression gate: `--headless --path . res://tests/sim_test.tscn` prints `[sim] PASS`. Commit only files named by the task.

---

### Task A: Player control modes + weapon switches (no networking yet)

**Files:** Modify `scripts/player/player.gd`, `scripts/weapons/weapon_manager.gd`

- [ ] A1. Add `enum ControlMode { LOCAL, DRIVEN, PUPPET }` + `var control_mode := ControlMode.LOCAL` to `DuelPlayer`. Bots remain `is_bot=true` with mode `DRIVEN` semantics (brain writes intents) — keep `is_bot` for camera/model decisions, but gate `_gather_human_intents()` on `control_mode == LOCAL` instead of `not is_bot`. `PUPPET`: skip `_apply_movement` + gravity entirely (transform set externally); still run `_animate`.
- [ ] A2. `WeaponManager`: add `var fx_enabled := true` and `var damage_enabled := true`. In `_trace_shot`, wrap `victim.take_damage(...)`/`hit_confirmed` in `damage_enabled`, and all `FX.*`/audio calls in `fx_enabled`. Server runs damage without FX; client cosmetic fire runs FX without damage.
- [ ] A3. Run sim test → `[sim] PASS`. Commit: `feat(net): player control modes + weapon fx/damage switches`.

### Task B: Net autoload — roles, transport, lobby

**Files:** Create `scripts/net/net.gd` (autoload `Net` in `project.godot`)

- [ ] B1. Role detection: in `_ready`, parse `OS.get_cmdline_user_args()`; `--netserver [port=9050]` → start server (`WebSocketMultiplayerPeer.create_server(port)`), else role OFFLINE until menu calls `connect_to(host, port)`.
- [ ] B2. Lobby (all RPCs live on Net): client `register(name)`; server holds `peers: {id: {name, challenge}}` and `challenges: [{id, host_peer, map}]`; RPCs `create_challenge(map)`, `join_challenge(id)`, broadcast `lobby_state(challenges)` on change. On join → server picks both peers, emits `match_ready(p1, p2, map)` signal (consumed in Task C).
- [ ] B3. Signals for UI: `connected`, `connection_failed`, `disconnected`, `lobby_updated`, plus `is_server()`/`is_client()` helpers.
- [ ] B4. Smoke test `tests/net_smoke.sh`: start `--netserver`, then a headless client script that connects, creates a challenge, asserts `lobby_updated` fires with 1 challenge, exits 0. Commit: `feat(net): Net autoload with websocket lobby`.

### Task C: Server match controller

**Files:** Create `scripts/net/net_match_server.gd`, `scripts/net/net_messages.gd`; modify `scripts/net/net.gd`

- [ ] C1. `net_messages.gd` (`class_name NetMsg`): pack/unpack input `{seq:int, move:Vector2, yaw:float, pitch:float, buttons:int}` (buttons bitfield: jump/sprint/crouch/aim/fire/reload/shield/heal + weapon slot in high bits) and snapshot `{tick:int, players:[{pos:Vector3, vel:Vector3, yaw, pitch, flags:int, hp, shield, weapon:int, mag:int}]}` as Arrays (Godot RPC serializes Variants natively — no manual bytes in Phase 1).
- [ ] C2. `net_match_server.gd`: on `Net.match_ready`, build map (reuse `MatchManager._build_map` logic — extract `MapBase.create(GameState.MapId)` static factory into `map_base.gd` to avoid duplication), spawn 2 `DRIVEN` DuelPlayers, apply latest input per peer each physics tick (intents + look + fire/reload/etc. edges), countdown → FIGHT → first-to-5/timer → result. Broadcast snapshot every 6th physics frame (120/6 = 20 Hz). Reliable event RPCs: `evt_fired(slot)`, `evt_hit(dmg, headshot, victim_slot)`, `evt_death(victim_slot, killer_slot)`, `evt_score(k1,k2)`, `evt_phase(phase, countdown)`, `evt_result(winner_slot)`. Disconnect → 10 s grace → forfeit result.
- [ ] C3. Commit: `feat(net): server-side match simulation + snapshots`.

### Task D: Client match controller + prediction/interpolation

**Files:** Create `scripts/net/net_match_client.gd`, `scenes/net_match.tscn`; modify `scripts/ui/hud.gd` (only where it reads `MatchManager`-specific fields)

- [ ] D1. Scene with `net_match_client.gd` root: builds same map, spawns own player as `LOCAL` (predicted, camera) and opponent as `PUPPET`. Sends `NetMsg` input at every physics tick. Own weapons: `damage_enabled=false` (cosmetic); HUD ammo comes from snapshot.
- [ ] D2. Snapshot handling: own player — if `pos.distance_to(server_pos) > 0.75` lerp-correct at 10/s (snap if > 3.0); vitals/ammo always from server. Puppet — buffer 2 snapshots, render interpolated 100 ms behind, apply flags to anim intents.
- [ ] D3. Events → HUD killfeed/hitmarkers/damage numbers/score; `evt_result` → existing victory screen; disconnect → "OPPONENT LEFT" + menu return.
- [ ] D4. HUD: it takes a `MatchManager` in `setup()` — introduce a thin duck-typed interface (HUD reads `player`, `phase`, `countdown`, `time_left`, `player_kills`, `bot_kills`, signals). Make `net_match_client.gd` expose the same property names so `hud.setup(self)` just works; rename nothing in `MatchManager`.
- [ ] D5. Commit: `feat(net): client match — prediction, interpolation, HUD`.

### Task E: Menu integration

**Files:** Modify `scripts/ui/main_menu.gd`, `scripts/autoload/game_state.gd`

- [ ] E1. "ONLINE" section in menu: server address field (default `127.0.0.1:9050`), connect → lobby panel (challenge list, CREATE with current map selection, JOIN). On `match_ready` client-side → change scene to `net_match.tscn`. Errors → toast, stay in menu. Offline "DUEL VS BOT" flow untouched.
- [ ] E2. Commit: `feat(net): online lobby UI in main menu`.

### Task F: End-to-end headless net test

**Files:** Create `tests/net_client_bot.gd` + `tests/net_client_bot.tscn`, `tests/net_test.sh`

- [ ] F1. `net_client_bot.gd`: headless client that connects, creates-or-joins a challenge, and during the match drives its LOCAL player's intents with `BotBrain` (target = puppet). Prints `[netbot] RESULT win|lose` and quits on `evt_result`.
- [ ] F2. `tests/net_test.sh`: server + 2 bot clients, 6-min timeout, PASS iff both clients print RESULT and exactly one says `win`. 
- [ ] F3. Run it → PASS. Run `sim_test.tscn` → PASS. Commit: `test(net): headless bot-vs-bot match over websockets`.

### Task G: Web build + manual verification

- [ ] G1. Re-export web build; serve; start local `--netserver`; two Chrome windows complete a full match (manual checklist: connect, lobby, countdown, combat feel, killfeed, victory, forfeit-on-close).
- [ ] G2. Update README (online section) + roadmap Phase 1 → DONE. Commit.
