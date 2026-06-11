# Maps + HUD Polish Pass — Design

Date: 2026-06-11
Status: approved by user ("full pass on both")

## Goal

Make Duelverse feel like a game you could grind for hours: rich combat
feedback in the HUD, and maps with verticality, route choice, and landmarks
instead of flat floors with boxes. Purely visual/layout/HUD — no new weapons,
modes, sounds, or netcode.

## HUD (scripts/ui/hud.gd + small hooks in match_manager.gd)

Combat feedback:
1. Directional damage indicators — red wedges around the crosshair pointing
   toward the attacker, fading over ~1s. Driven by `player.damaged`.
2. Kill banners + streaks — "ELIMINATED <name>" center-screen with streak
   escalation (DOUBLE KILL / TRIPLE KILL / KILLING SPREE / UNSTOPPABLE).
   MatchManager tracks current/best streak.
3. Smart crosshair — turns red when aiming at the enemy (center raycast),
   expands/flashes on kill.
4. Death screen — "ELIMINATED BY <name>" + respawn countdown while dead.

State warnings:
5. Low-HP pulse — persistent pulsing red vignette under 30 HP.
6. Ammo warnings — counter yellow at ≤30% mag, red at 0 with "RELOAD [R]"
   prompt.
7. Numeric values on HP/shield bars.

Stats:
8. MatchManager tracks per-side: shots fired, hits, damage dealt/taken,
   headshots, best streak. Hold Tab → scoreboard overlay. End screen shows a
   stats breakdown (K/D, accuracy, damage, headshots, best streak).
9. Small FPS counter top-right.

Floating world-space damage numbers already exist (FX.damage_number) — keep.

## Maps (scripts/maps/*.gd)

Shared: MapBase gains `add_jump_pad()` (Area3D launcher). Every map's
waypoint list is extended to cover new routes so bots use them.

- Neon City — accessible rooftop walkway along the north wall with ramp
  access both ends; back-alley lane behind containers; street props
  (vending machines, awnings, holo ad boards).
- Sky Platform — narrow bridges linking the corner pods around the rim,
  two jump pads onto high ground, extra rim cover.
- Lava Pit — climbable basalt column clusters of varied heights, rock
  bridges from the main platform to two of the islands, geyser ember
  bursts.
- Icy Outpost — enterable outpost building (doorways + roof sniper nest
  with stair counter-route), watchtowers at lane ends, aurora bands in the
  sky, icicles and snowdrifts.
- Solar Courtyard — arcade roofs made walkable with stairs + railings,
  central fountain basin with spray, market stalls.

## Verification

- `tests/sim_test.tscn` still passes (bots fight to completion on all maps).
- `tests/screenshot_test.tscn` renders menu + all 5 maps; visually inspect
  the PNGs in /tmp.
