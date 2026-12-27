# Project 1v1

Competitive Arena FPS and Custom Game sandbox, built in **Godot 4.8 (GDScript)**.

## Core Pillars
- **Orbital Depot Mega-Map (7 Zones, Selectively Sliced for 2-8+ Players):**
  - Built in Godot 4.8 using curated open-source **Kenney** 3D kits (CC0 1.0) across 7 distinct connected zones: **Central Combat Plaza**, **Elevated Catwalk Network**, **Control Interiors**, **Long-Sightline Freight Lane**, **Vertical Crane Tower**, **Slide-Only Vents**, and **Risky Skybridge**.
  - Auto-slices by player count or lets the host pick named slices (**Full Depot 8p**, **Foundry & Catwalks 6p**, **Plaza & Tower 4p**, **Plaza Duel 2p**, **Tower Duel 2p**), visibly sealing inactive zones with glowing laser blast doors.
- **Interactive Physics Toys & Expressive Movement:**
  - Jump pads, angled bounce pads, destructible glass panels & breakable crates, rotating crane bridge, looping Automated Cargo Tram, drivable Spaceport Utility Carts (`E`), wall-run/wall-hop panels, ziplines (`E`), and slide-only low vents.
- **Kenney Blaster Kit 3D Viewmodels & Data-Driven Custom Modes:**
  - **1v1 Duel:** First to 7 rounds, 3s freeze, 60s round timer, Center Overtime zone, shared weapon rotation.
  - **Team Deathmatch:** 2v2 to 6v6 respawn mode, first to 50 kills.
  - **Free-For-All:** 3-8 player FFA respawn mode, first to 25 kills, live leader pill & Tab scoreboard.
  - **Gun Game:** 5-weapon ladder progression on every elimination.
  - **Sniper Instagib:** Locked S7-AWP Sniper, 0 shield, low gravity, fast movement.
  - **King of the Hill:** Rotating capture hill objective, first to 120s held.
  - Full **Custom Settings** panel (score/time limits, vitals, gravity, speed, weapon rules, bot backfill) with local preset saving (`user://custom_presets.json`).
- **Shared 5-Weapon Pool:**
  1. `AR-15V` Assault Rifle
  2. `BR-75` 3-Round Burst Battle Rifle
  3. `S7-AWP` Bolt-Action Sniper
  4. `DE-50` Hand Cannon
  5. `MP-9X` SMG
- **Arena-Tactical Hybrid Feel:** Sprint, slide (`Ctrl`/`C` while sprinting), jump-peek, crisp ADS zoom, predictable recoil, and configurable **Halo-style `50 HP + 100 recharging shield`**.
- **Multiplayer & Solo Practice:**
  - Instant **Offline Custom Game & Bot Practice** for solo playtesting any preset or map.
  - Authoritative **Headless Dedicated Server** over **WebSocket TCP (`7777/tcp`, `wss://1v1.hagenow.dev`)** with Quick Match queue and 2-12 player Private Rooms using 4-letter invite codes.

## Running Locally
Open `project.godot` in Godot 4.8 and press `F5`, or run from terminal:
```powershell
& "D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --path "C:\Users\Chris\source\repos\project-1v1"
```

## Deploying Dedicated Server to Coolify
1. Point Coolify at `https://github.com/subnitrates/project-1v1` using the included `Dockerfile` or `docker-compose.yml`.
2. Expose TCP port `7777` behind your HTTPS/WSS reverse proxy (`wss://1v1.hagenow.dev`).
3. Clients connect to `wss://1v1.hagenow.dev` by default (configurable in Direct Connect).

## Publishing Builds to Sub Studio Launcher
- **Stable release (`main`):** Push a version tag (`git tag v0.9.0 && git push origin v0.9.0`).
- **Beta branch build:** Push any non-`main` branch (e.g., `git push origin feat/custom-game-multi-mode`) and GitHub Actions automatically publishes a `branch-<name>` prerelease that appears in Sub Studio Launcher's branch selector.
- **Discord Notifications:** Add `DISCORD_WEBHOOK_URL` to GitHub repository secrets to auto-post release embeds.
