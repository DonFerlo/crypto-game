# Duelverse — Design Doc (v0.1)

**1v1 PvP arena shooter on Solana. Pure aim. Pure movement. Pure duels.**

## Vision
Players stake SOL, enter a 1v1 duel (first to 5 kills), winner takes the pot.
Visual identity from the key art: cyberpunk neon maps, chibi mascot characters
(penguin in white SOL hoodie vs frog in dark hoodie), Solana green/purple/cyan
palette. No building (unlike Fortnite) — pure gunfights.

## Scope of v0.1 (this build)
- **Engine:** Godot 4.6 (native macOS, real physics, easy multiplayer later).
- **Opponent:** bot AI. The bot drives the *same* `DuelPlayer` body through an
  intent interface (`intent_move`, `look_yaw`, `try_fire()`), so a networked
  human peer can replace it later with zero changes to movement/combat code.
- **Maps:** Neon City + Sky Platform (procedurally built; remaining 3 maps from
  the art — Solar Courtyard, Icy Outpost, Lava Pit — come later).
- **Weapons (keys 1–4):** Assault Rifle / Pump Shotgun / SMG / Sniper. Hitscan
  with spread, recoil, damage falloff, headshot multipliers, reload, ADS.
- **Movement:** sprint, jump w/ coyote time, crouch, slide, ADS slow-walk,
  120 Hz physics tick.
- **Health:** 100 HP + 100 shield; shield potion (Q) and heal kit (F).
- **Match:** 3s countdown → first to 5 kills or 5 min timer → victory screen
  showing the (fake) SOL pot transfer.
- **Out of scope for now:** real Solana integration, matchmaking, anti-cheat,
  building mechanics, cosmetics shop.

## Architecture
```
scenes/main_menu.tscn  → main_menu.gd  (lobby: 3D podium, map select, stake)
scenes/match.tscn      → match_manager.gd (owns everything below)
  ├── MapBase (NeonCity | SkyPlatform): geometry, spawns, waypoints, env
  ├── DuelPlayer ×2 (player.gd): movement, vitals, camera (human only)
  │     ├── WeaponManager: fire/reload/ammo/falloff/headshots
  │     ├── CharacterFactory model (penguin/frog + gun meshes)
  │     └── BotBrain (bot only): HUNT/COMBAT/RECOVER FSM
  └── HUD (CanvasLayer): bars, slots, score, killfeed, crosshair, overlays
GameState (autoload): map/stake selection, input map registration
FX (static): tracers, muzzle flash, particles, damage numbers, 2D audio
```

## Path to real PvP (later)
1. Godot high-level multiplayer (ENet): host/join, server-authoritative hits.
2. Solana: escrow program holds both stakes, server reports winner, payout.
3. Matchmaking lobby + stake-matching rules (equal stakes only at first).
