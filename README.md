# Project 1v1

Competitive 1v1 FPS arena shooter combining **COD x Valorant x CSGO x Halo** elements, built in **Godot 4 (GDScript)**.

## Core Pillars
- **100% Mirrored 3-Lane Greybox Arena:** Procedurally built with exact 180-degree rotational symmetry (elevated center bridge, dual ramps, left/right flanks, head-glitch cover) so neither spawn has an advantage.
- **Shared Round Weapons (5-Weapon Pool):** Both players receive the exact same weapon every round:
  1. `AR-15V` Assault Rifle (M4 / Vandal feel)
  2. `BR-75` 3-Round Burst Battle Rifle (Halo BR feel)
  3. `S7-AWP` Bolt-Action Sniper (1-shot headshot / heavy body)
  4. `DE-50` Hand Cannon (Deagle / Sheriff)
  5. `MP-9X` SMG (high mobility & slide/hipfire speed)
- **Arena-Tactical Hybrid Feel:** Sprint, slide (`Ctrl`/`C` while sprinting), jump-peek, crisp ADS zoom, predictable recoil, and **Halo-style `50 HP + 100 recharging shield`** (recharges after 4s out of combat).
- **Competitive Round Structure:** First to 7 rounds (Bo13), 3s pre-round freeze countdown, 60s round timer with a **Center Overtime Capture Zone** to prevent camping.
- **Multiplayer & Solo Practice:**
  - Instant **Solo vs Practice Bot** mode for immediate local testing.
  - Authoritative **Headless Dedicated Server** over ENet UDP (`7777/udp`) with Quick-Match queue and 4-letter Room Codes, ready for Coolify (`1v1.hagenow.dev:7777`).

## Running Locally
Open `project.godot` in Godot 4 (4.4+ / 4.7.1) and press `F5`, or run from terminal:
```powershell
& "C:\Users\Chris\Desktop\Godot_v4.7.1-stable_win64.exe" --path "C:\Users\Chris\source\repos\project-1v1"
```

## Deploying Dedicated Server to Coolify
1. Point Coolify at `https://github.com/subnitrates/project-1v1` using the included `Dockerfile` or `docker-compose.yml`.
2. Map UDP port `7777:7777/udp` on your Coolify host (`1v1.hagenow.dev`).
3. Clients connect to `1v1.hagenow.dev:7777` by default (configurable in the main menu).

## Publishing Builds to Sub Studio Launcher
- **Stable release (`main`):** Push a version tag (`git tag v0.1.0 && git push origin v0.1.0`).
- **Beta branch build:** Push any non-`main` branch (e.g., `git push origin feat/new-map`) and GitHub Actions automatically publishes a `branch-<name>` prerelease that appears in Sub Studio Launcher's branch selector.
- **Discord Notifications:** Add `DISCORD_WEBHOOK_URL` to GitHub repository secrets to auto-post release embeds.
