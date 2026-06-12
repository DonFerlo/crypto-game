# Concurrent Matches

**Goal:** one server process hosts many simultaneous 1v1s, so a public link
(see `docs/self-hosting.md`) doesn't make players queue behind a single duel.

**Status (2026-06-12, evening):**

| Piece | State |
|---|---|
| `scripts/net/match_pool.gd` (`NetMatchPool`) | DONE, committed |
| `tests/match_pool_test.tscn` (world isolation) | DONE — `[pool] PASS` |
| Wiring into `net.gd` lobby | DONE in working tree — **uncommitted**, see below |
| `tests/net_test_concurrent.sh` (2 simultaneous duels, 4 bots) | DONE — `[conctest] PASS` |
| Regressions (`net_test.sh`, `sim_test`) | PASS after wiring |

**Commit note:** the `net.gd` wiring is interleaved with the in-flight
wager/wallet work in the same file, so it ships in that work's commit (or one
combined commit) rather than separately. Everything below it is committed.

## How it works

Each duel runs inside a `SubViewport` with `own_world_3d = true` and rendering
disabled. That gives every match a private `World3D`/physics space, so all
maps can sit at the origin without fighters colliding or raycasting across
matches. `WeaponManager` traces via `owner_player.get_world_3d()`, which
resolves through the viewport — `NetMatchServer` needed zero changes.
`tests/match_pool_test.tscn` proves the isolation (two bodies at identical
coordinates, each world's ray hits only its own body).

Input/snapshot routing was already match-safe: every `NetMatchServer` filters
`Net.net_input` by its own `peer_ids` and sends snapshots/events with
`rpc_id`, so multiple instances coexist on the signal level.

## Integration steps (do after the wager work is committed)

All in `scripts/net/net.gd` — line numbers from the pre-wager revision,
adjust as needed:

1. Replace the single-match field with a pool (near the top, `_active_match`):

```gdscript
# was: var _active_match: Node = null
var match_pool := NetMatchPool.new()
```

   and in `_ready()` (or `start_server`): `add_child(match_pool)`.

2. In `rpc_join_challenge`, swap the guard:

```gdscript
# was: if _active_match != null and is_instance_valid(_active_match): return
if not match_pool.has_capacity():
    return  # optionally: rpc a "server full" toast to the joiner
```

3. Same function, swap match creation:

```gdscript
# was: var m := NetMatchServer.new(); m.setup(...); _active_match = m; add_child(m)
var m := match_pool.start_match([host, joiner], map_id, names)
if m == null:
    return
```

4. `grep -n "_active_match" scripts/net/net.gd` — remove any other reference.

5. Wager interplay: if the in-flight work attaches escrow state to a match,
   it attaches to the `NetMatchServer` instance exactly as before — the pool
   only changes WHERE the node lives (inside a viewport), not its API or
   lifecycle (it still `queue_free`s itself ~1 s after the result; the pool
   reaps the viewport on `tree_exited`).

## Verification (run all after wiring)

1. `tests/match_pool_test.tscn` → `[pool] PASS` (already passing).
2. `bash tests/net_test.sh` → `[nettest] PASS` (single match regression).
   Kill stale listeners first if port 9050 is busy: `pkill -f netserver`.
3. New `tests/net_test_concurrent.sh` — same pattern as `net_test.sh` but
   FOUR bot clients (two host, two join staggered so they pair into two
   matches). PASS = 4 RESULT lines, exactly 2 wins, and the server log shows
   two `[match] started` lines before the first `[match] over`:

```bash
#!/bin/bash
set -u
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
cd "$(dirname "$0")/.."
"$GODOT" --headless --path . -- --netserver > /tmp/dv_conc_server.log 2>&1 &
SRV=$!; trap 'kill $SRV 2>/dev/null' EXIT; sleep 3
for i in 1 2; do
  "$GODOT" --headless --path . res://tests/net_client_bot.tscn -- --netbot host \
    > /tmp/dv_conc_h$i.log 2>&1 & sleep 2
  "$GODOT" --headless --path . res://tests/net_client_bot.tscn -- --netbot join \
    > /tmp/dv_conc_j$i.log 2>&1 & sleep 2
done
wait %2 %3 %4 %5 2>/dev/null
RESULTS=$(grep -h "RESULT" /tmp/dv_conc_[hj]*.log | wc -l | tr -d ' ')
WINS=$(grep -h "RESULT win" /tmp/dv_conc_[hj]*.log | wc -l | tr -d ' ')
OVERLAP=$(awk '/match. started/{s++} /match. over/{if(s>=2 && !o) print "yes"; o=1}' /tmp/dv_conc_server.log)
[ "$RESULTS" = 4 ] && [ "$WINS" = 2 ] && [ "$OVERLAP" = "yes" ] \
  && echo "[conctest] PASS" || { echo "[conctest] FAIL (results=$RESULTS wins=$WINS overlap=$OVERLAP)"; exit 1; }
```

   Caveat: `net_client_bot.gd` joins the FIRST open challenge it sees — with
   two hosts up, both joiners may target the same one. The stagger usually
   avoids it; if flaky, make the bot join a random open challenge instead.

4. Manual: three browser windows → one pair duels, third creates a second
   challenge and a fourth window joins → both matches run simultaneously.

## Follow-ups (not this task)

- "SERVER FULL" feedback instead of silently ignoring joins past MAX_MATCHES.
- Per-match log prefixes (`[match #id]`) once logs interleave.
- Phase 2 (cloud/TLS) and Phase 6 (lag comp, cheat caps) per the roadmap.
