# Project 1v1

Competitive Arena FPS and Custom Game sandbox combining **COD x Valorant x CSGO x Halo** elements, built in **Godot 4 (GDScript)**.

## Core Pillars
- **Two Procedural Arenas:**
  - **Mirrored Arena (46m x 32m):** 180-degree rotationally symmetrical 3-lane duel map with open center spawn sightlines, elevated center bridge, dual ramps, and flank cover.
  - **Yard (64m x 48m):** Scaled modular arena with 4-way center hub, side catwalks, courtyard cover, and 12 tagged spawn points for 4-12 player lobbies.
- **Data-Driven Custom Game Modes & 6 Presets:**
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
