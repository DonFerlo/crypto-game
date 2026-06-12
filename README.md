# DUELVERSE

1v1 PvP arena shooter — pure aim, pure movement, pure duels. Solana-themed.

## Run it

Open the project in Godot 4.6 and press ▶, or from the terminal:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path . 
```

## Controls

| Input | Action |
|---|---|
| WASD | Move |
| Mouse | Aim |
| LMB / RMB | Fire / ADS |
| Shift | Sprint |
| Ctrl or C | Crouch (+sprint = slide) |
| Space | Jump |
| R | Reload |
| 1–4 | AR / Shotgun / SMG / Sniper |
| Q / F | Shield potion / Heal kit |
| Esc | Pause |

First to 5 kills takes the pot. See `docs/design.md` for the roadmap
(real multiplayer + Solana escrow come later).

## Dev

- Regenerate placeholder sounds: `python3 scripts/gen_audio.py`
- Headless combat sim test: `godot --headless --path . -s tests/sim_test.gd`
- Web build: export with `--headless --export-release "Web" build/web/index.html`,
  then `python3 scripts/serve_web.py` and open http://127.0.0.1:8060
- Dedicated server: `godot --headless --path . -- --netserver [port]` (default 9050).
  Clients connect via the ONLINE section in the main menu.
- Multiplayer e2e test (server + 2 bot clients): `bash tests/net_test.sh`
- Wallet login (web only): the title screen connects Phantom, then deposit →
  username → lobby. Defaults to devnet; append `?rpc=http://127.0.0.1:8899`
  to the URL for a local validator (switch Phantom to the matching network in
  its developer settings). The on-chain program lives in `solana/`
  (`anchor build && anchor deploy`). Desktop builds skip the wallet entirely.
