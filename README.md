# Biathlon VR (Godot 4.8 / OpenXR)

Cross-platform **Godot 4.8 OpenXR** biathlon VR game targeting:
- **Windows (x86_64)** — PCVR via SteamVR / OpenXR
- **Valve Steam Frame (Linux ARM64 / SteamOS)** — Native ARM64 standalone builds with dynamic foveated rendering
- **Desktop Fallback** — Playable on a standard monitor with mouse & keyboard when no headset is attached

## Race setup

Choose **Sprint** for two laps or **Individual** for four. Cycle **Bots +** before starting to fill up to six places including humans. Zero bots gives you a solo time trial or a humans-only race.

For multiplayer, one player selects **Host LAN**. Everyone else selects **Join LAN** on the same local network. The game searches for the first open host for six seconds. Wait for the player count, then the host chooses a race. The grid closes at the start. Returning to the menu disconnects you. The host should stay on the results screen until everyone finishes.

Discovery uses IPv4 UDP broadcast on port 28501. Gameplay uses ENet on UDP 28502. Allow both through the local firewall and use a trusted network where devices can reach each other. The host runs the bots. Human racers simulate their own movement, hits and elapsed times.

## Breath and cold air

Select **Breath mic** in the menu or press **N** on desktop to enable your default microphone. Give it about 1.5 seconds of quiet to calibrate. An audible exhale should move the level bars in the menu. In the race, **Mic active** means the game detected a sustained breath-like sound. After two detections you can see an estimated cadence. Speech, wind and fans can fool the detector.

The game uses that signal to time visible vapor and rifle movement. Breath, heartbeat and the **Settled** indicator help you judge when your aim is steady. Breathe naturally. Silencing the microphone gives no lasting advantage. If the device is unavailable or stops detecting breaths, the game resumes an automatic cycle based on your skier's effort. Heart rate is simulated.

Microphone use is off by default. Audio is analyzed in memory on your device. It is never saved, played back, or sent to other racers. Rivals' breath clouds are simulated locally. Press **N** again or click the left stick in VR to disable input. Finishing, returning to the menu or quitting also closes the microphone.

## Practice range

Choose **Practice** or press **3** while offline. You start on your mat with poles down. Draw and load the rifle. Use **P** or **X on the left controller** to switch between a resting pulse and the simulated effort of arriving from the track. Five shots form a set. Use the same button after the last shot to start the next set with the other target size. Your sight settings carry over between sets.

The small chart overlays shots relative to each target center. The middle ring marks the target radius. Mint dots are hits, orange dots are misses and a white ring marks the newest shot. Off-chart shots stay at the edge. Practice does not affect race records.

## Pacing

The blue circuit climbs about 6 m before descending to the range. Aim for roughly one complete stroke per second. Alternating your weight from side to side during timed pushes earns a small bonus. The HUD shows energy, signed grade and strokes per minute. **Sync** indicates a consistent rhythm. Coast to recover or follow within roughly 1–5 m behind a racer on the same loop to **Draft**. An all-out effort raises your pulse and makes it harder to steady the rifle.

Range wind gusts lift and turn the flags. A supported rifle and smaller prone stance motion reduce wobble. Check the impact feedback, adjust the rear sight and watch for other players changing its settings. The finish board separates skiing, range and penalty times. Later races show the difference from your personal best at each lap split.

## Racing

1. Follow the blue 250 m course. Look where you want to ski. Sweep both hands back and down together, then recover forward. Longer, better synchronized strokes add more speed, and faster repetition offsets drag. Effort raises your heart rate and rifle sway.
2. At the arch, walk to your highlighted numbered mat and put down both poles. Draw the rifle, insert a five-round magazine, then pull and close the bolt before each shot.
3. Align the rear aperture and front ring around a black target. Wind flags show crosswind. Each stage alternates between smaller prone and larger standing targets. Physical posture is optional. Only your own bank scores.
4. After five shots the rifle stows automatically. Collect your poles where they landed and return to the arch. Ski one orange 75 m loop for every target left black, including on the last lap. The clock runs through shooting, retrieval and penalties.
5. The finish board ranks completed times. Circuit records are saved separately in `user://biathlon_circuit_times.cfg`.

## Controls

| Action | OpenXR | Desktop |
| --- | --- | --- |
| Menu | Point right hand and press trigger | Click or use 1 / 2 for race, B for bots, H / J to host or join |
| Breath microphone | Select Breath mic in menu, click left stick to disable | N |
| Practice | Select Practice, left X changes pulse or starts next set | 3, then P |
| Ski and steer | Double pole and look, optional right stick snap turn | Hold W or tap Space, steer with mouse |
| Walk at range | Left stick or room-scale movement | WASD |
| Place / recover pole pair | Left X | P |
| Draw rifle | Right grip behind right shoulder | G |
| Load magazine | Hold left grip at left hip, bring magazine under receiver | L |
| Cycle bolt | Left grip on gold handle, pull back 7 cm then push forward | B twice |
| Aim and fire | Support fore-end with left hand, right trigger fires | Hold right mouse to brace, aim with mouse, left click to fire |
| Adjust sights | Flick right stick | Arrow keys |
| Tackle nearby skier | Left trigger on track | T |
| Slap nearby rifle | Swipe left controller past rifle or press left trigger | T |
| Change nearby rival's sights | Hold right stick in desired direction and tap left trigger | C for windage, V for elevation, Shift reverses |
| Throw nearby dropped poles | Right B | X, Shift reverses sideways direction |
| Cycle foveation | Right A | F |
| Return to menu / leave LAN | Left Y or Menu | M |
| Restart offline / release mouse | — | R / Escape |

Interference targets the nearest eligible rival. A tackle briefly slows a skier. A slap deflects the rifle momentarily. Sight changes persist until corrected or the race restarts. Thrown poles stay inside the walkable area. Bots can be targeted and recover their poles, but do not initiate interference.

## Graphics and profiling

The alpine environment uses vertex-colored terrain, culled groups of instanced trees, and a mipmapped trail surface. Each skier uses one articulated mesh. The menu and race display redraw their textures when the content changes. Directional shadows cover the nearest 36 m.

Run the desktop benchmark with the same renderer, resolution, and hardware for comparisons. It samples a six-skier grid for 150 frames and a scripted lap for 1,500 frames. Add `--capture` after `--lap` for menu, grid, range, breath, practice and sample result PNGs in the OS cache directory. Use a headset for stereo performance measurements.

```bash
godot --xr-mode off --disable-vsync --resolution 1280x720 --script res://tests/render_profile.gd -- --lap
```

## Release System (Windows & Steam Frame)

Automated GitHub Actions workflows live in `.github/workflows/`:
- **`ci.yml`**: Runs on every push/PR to `main` and manually via `workflow_dispatch`. Imports the project, runs the headless game tests, and exports both `Windows Desktop` (`x86_64`) and `Linux ARM64` (Steam Frame) artifacts.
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
for suite in smoke course ski_motion breath rifle race training; do
  godot --headless --xr-mode off --script "res://tests/${suite}_test.gd"
done

# Integration tests require LAN sockets and free UDP ports 28501 and 28502
godot --headless --xr-mode off --script res://tests/lan_test.gd
godot --headless --xr-mode off --script res://tests/lan_race_test.gd

# Windows x86_64
godot --headless --export-release "Windows Desktop" build/windows/biathlon-vr.exe

# Steam Frame (Linux ARM64)
godot --headless --export-release "Linux ARM64" build/linux-arm64/biathlon-vr.arm64
```
