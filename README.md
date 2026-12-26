# Biathlon VR (Godot 4.8 / OpenXR)

Cross-platform **Godot 4.8 OpenXR** biathlon VR game targeting:
- **Windows (x86_64)** — PCVR via SteamVR / OpenXR
- **Valve Steam Frame (Linux ARM64 / SteamOS)** — Native ARM64 standalone builds with dynamic foveated rendering
- **Desktop Fallback** — Playable on a standard monitor with mouse & keyboard when no headset is attached

## Gameplay

Race through snowy alpine laps and steady your breathing on the 50m biathlon range:

- **Sprint Mode (2 Laps)** & **Individual Mode (4 Laps)** with alternating **prone** (lap 1, 3) and **standing** (lap 2, 4) shooting stances.
- **Skiing & Heart Rate**: Poling hard boosts speed and raises your heart rate (BPM), increasing breathing sway on the rifle.
- **50m Steel Target Bank**: 5 black knock-down bullseyes flip white when struck. Each miss adds a **+15s** time penalty.
- **Ballistics & Wind**: Procedural `.22 LR` bullets experience gravity drop and crosswind drift matching the animated range wind flags.
- **Self-Contained Procedural Audio**: Rifle crack, bolt cycle, metallic target ping, snow thud, ski swoosh, heartbeat, start beep, and finish horn are synthesized in GDScript (`AudioStreamWAV`).
- **Persistent Best Times**: Saved per mode to `user://biathlon_highscore.cfg`.

## Controls

### VR (OpenXR Controllers)
- **Trigger**: Fire rifle (range) / ski pole push (track) / click 3D menu buttons
- **Grip**: Ski pole push
- **Left Thumbstick**: Smooth poling forward
- **Right A/X Button**: Cycle dynamic foveation level (`0`–`3`)
- **Left B/Y or Menu Button**: Return to menu
- **Haptics**: Tactile pulses on firing and target hits

### Desktop Fallback (No HMD Required)
- **1 / 2**: Start Sprint (2 laps) / Individual (4 laps)
- **W / Space**: Ski forward on the track
- **Mouse / Left Click**: Capture cursor, aim, fire rifle, or click 3D menu buttons
- **F**: Cycle foveation level (`0`–`3`)
- **R**: Restart current mode
- **M**: Return to menu
- **ESC**: Release mouse cursor

## Release System (Windows & Steam Frame)

Automated GitHub Actions workflows live in `.github/workflows/`:
- **`ci.yml`**: Runs on every push/PR to `main` and manually via `workflow_dispatch`. Imports the project, runs the headless smoke test (`tests/smoke_test.gd`), and exports both `Windows Desktop` (`x86_64`) and `Linux ARM64` (Steam Frame) artifacts.
- **`release.yml`**: Triggered by pushing a version tag (`v*`) or manually via `workflow_dispatch` with a tag input. Builds both platforms, bundles `scripts/launch-steam-frame.sh` into the Steam Frame tarball, generates `SHA256SUMS.txt`, and publishes a **GitHub Release**:
  - `biathlon-vr-<tag>-windows-x86_64.zip`
  - `biathlon-vr-<tag>-steam-frame-linux-arm64.tar.gz`
  - `SHA256SUMS.txt`

### Cutting a Release

```bash
git tag v0.1.0
git push origin v0.1.0
```

## Deploying to Valve Steam Frame

Enable Developer Mode on your Steam Frame headset and deploy over SSH:

```bash
./scripts/deploy_steam_frame.sh deck@<steam-frame-ip>
```

## Local Testing & Export

With Godot 4.8 and its export templates installed:

```bash
# Import project & run automated headless smoke test
godot --headless --import --quit
godot --headless --script res://tests/smoke_test.gd

# Windows x86_64
godot --headless --export-release "Windows Desktop" build/windows/biathlon-vr.exe

# Steam Frame (Linux ARM64)
godot --headless --export-release "Linux ARM64" build/linux-arm64/biathlon-vr.arm64
```
