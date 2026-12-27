# Biathlon VR (Godot 4.8 / OpenXR)

Cross-platform **Godot 4.8 OpenXR VR-only** biathlon game targeting:
- **Windows (x86_64)** — PCVR via SteamVR / OpenXR
- **Valve Steam Frame (Linux ARM64 / SteamOS)** — Native ARM64 standalone builds with dynamic foveated rendering

An OpenXR VR headset is required to play. Launching the game without an active OpenXR headset displays a VR-headset-required screen.

## Race setup

Choose a format:

- **Sprint**: three laps, two visits to the range, ten shots.
- **Individual**: five laps, four visits, twenty shots.
- **Pursuit**: four laps, three visits and staggered starts. You set off in the middle of the field, and the first skier across the line wins. The stages are prone, prone and standing.

Cycle **Bots** before starting to fill up to six places including humans. Zero bots gives you a solo time trial or a humans-only race. **Rivals** sets them to Easy, Normal or Hard. Each bot is a named athlete with their own strengths, from quick skiers who miss to steady marksmen.

Races begin on the start clock beside the gate, which beeps through the last seconds. Push right after the long beep for a small boost. Pushing early costs you a moment.

For multiplayer, one player selects **Host LAN**. Everyone else selects **Join LAN** on the same local network. The game searches for the first open host for six seconds. Wait for the player count, then the host chooses a race. The grid closes at the start. Every player needs the same version of the game. Leaving to the main menu disconnects you. The host should stay on the results screen until everyone finishes.

Discovery uses IPv4 UDP broadcast on port 28501. Gameplay uses ENet on UDP 28502. Allow both through the local firewall and use a trusted network where devices can reach each other. The host runs the bots. Human racers simulate their own movement, hits and elapsed times.

## Conditions and settings

**Conditions** switches between clear midday, golden hour, snowfall and night under floodlights. The **Settings** page also holds:

- **Graphics**: Performance reduces the crowd, forest, shadows and snowfall for standalone headsets.
- **Race aids**: off by default. A race then shows only what a real athlete could see: the targets, the wind flags, the scoreboard and the watch on your left wrist with race time, lap and pulse. Turn it on for prompts, counters, name tags and music.
- **Aim assist**: steadies the rifle and gently pulls it toward your nearest standing target. Off by default.
- **Turning** and **Comfort vignette**: snap or smooth turning, and an optional darkened edge while moving in VR.
- **Volume**, **Music** and **Crowd** levels.
- **Your height**: set your real height in centimetres and the game puts your eyes at that level, also when you play seated or the headset's floor is off. Stand or sit upright when you first set it and when you start a race. *Automatic* trusts the headset. Hold + or − to change it quickly.

Settings are kept in `user://biathlon_settings.cfg`. **How to play** in the menu lists the controls for your current input.

## Breath and cold air

Select **Breath mic** in the menu or press **N** on desktop to enable your default microphone. Give it about 1.5 seconds of quiet to calibrate. An audible exhale should move the level bars in the menu. In the race, **Mic active** means the game detected a sustained breath-like sound. After two detections you can see an estimated cadence. Speech, wind and fans can fool the detector.

The game uses that signal to time visible vapor and rifle movement. Breath, heartbeat and the **Settled** indicator help you judge when your aim is steady. Breathe naturally. Silencing the microphone gives no lasting advantage. If the device is unavailable or stops detecting breaths, the game resumes an automatic cycle based on your skier's effort. Heart rate is simulated.

Microphone use is off by default. Audio is analyzed in memory on your device. It is never saved, played back, or sent to other racers. Rivals' breath clouds are simulated locally. Press **N** again or click the left stick in VR to disable input. Finishing, returning to the menu or quitting also closes the microphone.

## Practice range

Choose **Practice** or press **3** while offline. You start on your mat with poles down. Draw and load the rifle. Use **P** or **X on the left controller** to switch between a resting pulse and the simulated effort of arriving from the track. Five shots form a set. Use the same button after the last shot to start the next set with the other target size. Your sight settings carry over between sets.

Look at the targets for hits. Fire once the set is over, with a click or the right trigger, to change the wind for the next set. Practice does not affect race records.

## Pacing & Skiing Techniques

The circuit is 400 m long. It leaves the arch past the penalty loop, climbs through the forest to a hairpin in the east, follows a long back leg to the summit about 7 m above the range, then twists down past the grandstands into the stadium. Its character is modelled on the biathlon trails at Antholz in South Tyrol, at a fraction of their size.

Master all five VR cross-country skiing techniques:
- **Double Poling**: sweep both hands back and down together for explosive acceleration on flats and sprints.
- **Diagonal Stride**: alternate left and right arm strokes for superior climbing torque and lower fatigue on uphill grades.
- **Skate Skiing**: combine rhythmic side-to-side head/body sway with poling for high top speed on flats and sweeping turns.
- **Aero Tuck**: crouch with both hands tucked to your chest on descents to cut air drag dramatically and build downhill speed.
- **Snowplow Brake**: flare both hands/poles wide out to the sides to scrub speed smoothly before hairpins and the shooting range.

With **Race aids** on, the display shows energy, signed grade, active technique, strokes per minute and **Flow** combo. Coast to recover or follow within roughly 1–5 m behind a racer on the same loop to **Draft**. An all-out effort raises your pulse and makes it harder to steady the rifle, so ease off or brake before the range. Tactile VR controller haptics give physical feedback for left/right pole plants, snow carving, drafting slipstream, bolt clicks, magazine snaps, rifle recoil, and steel target hits.

## Controls (OpenXR VR)

| Action | OpenXR VR |
| --- | --- |
| Menu | Point right hand and press trigger |
| Breath microphone | Select Breath mic in menu, click left stick to disable |
| Practice | Select Practice, left X changes pulse or starts next set |
| Ski techniques | Double pole (both hands), Diagonal stride (alternating hands), Skate (sway + pole), Aero tuck (crouch + hands to chest), Snowplow brake (flare hands wide) |
| Steer & turn | Look where you want to ski, right stick to snap/smooth turn |
| Walk at range | Left stick or room-scale movement |
| Place / recover pole pair | Left X |
| Draw rifle | Right grip behind right shoulder |
| Take out the old magazine | Left grip on the magazine under the receiver, pull down, let go |
| Load magazine | Left grip on a magazine in the right side of the stock, push it up into the well |
| Cycle bolt | Left grip on the bolt handle, pull back 7 cm then push forward |
| Aim and fire | Support fore-end with left hand (virtual stock bracing), right trigger fires |
| Adjust sights | Flick right stick |
| Tackle nearby skier | Left trigger on track |
| Slap nearby rifle | Hit it with a free hand, or left trigger |
| Change nearby rival's sights | Grip a knob of their rear sight and twist: top for elevation, right side for windage |
| Throw nearby dropped poles | Grip them, swing and let go, or right B |
| Shoot a rival | Aim at them from your mat |
| Cycle foveation | Right A |
| Race menu: continue, restart, settings, leave | Left Y or Menu |

The race menu never ends anything until you choose **Leave to main menu**. It stops the clock offline. A LAN race goes on behind it.

The magazine stays in the rifle after a stage. At your next visit to the range, take the empty one out before you load a full one from the stock.

A bullet knocks a rival down for about two and a half seconds, on the mats or out on the trail behind you, but the round is spent and the target still costs a loop. A slapped rifle swings the way you hit it and settles within a second. Sight changes persist until corrected or the race restarts. The owner of stolen poles can take them back by catching up with the thief and pressing the pole button. Thrown poles stay inside the walkable area. A tackle briefly slows a skier. Bots can be targeted and recover their poles, but do not initiate interference.

In VR, planting a pole between your own skis while moving makes you tumble. So keep the tips outside your skis.

## Graphics and profiling

[docs/REALISM.md](docs/REALISM.md) is the standard for everything visible and audible. It also holds the performance budgets and the plan.

The valley is built from elevation data of the real one around Antholz. Skies, snow, rock, wood and branches come from photographs and scans. The scripts in `tools/` bake them into `assets/`, and [assets/CREDITS.md](assets/CREDITS.md) lists every source. Trees near the trail are meshes, those further away are pictures of the same meshes. Each skier uses one articulated mesh. Directional shadows cover the nearest 34 m. The layout was drawn by hand with the Antholz trails on [OpenStreetMap](https://www.openstreetmap.org/copyright) (© OpenStreetMap contributors) as a reference.

Render views of the game in any weather to PNG files with `tests/look.gd`; its header lists the arguments.

Run the desktop benchmark with the same renderer, resolution, and hardware for comparisons. It samples a six-skier grid for 150 frames and a scripted lap for 2,150 frames. Add `--capture` after `--lap` for menu, grid, range, breath, practice and sample result PNGs in the OS cache directory. Use a headset for stereo performance measurements.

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
for suite in audio bot_race breath course gameplay mischief race rifle ski_motion smg_and_vr_ux smoke training ui; do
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
