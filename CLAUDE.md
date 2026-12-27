# Biathlon VR

Read `docs/REALISM.md` before changing anything visible, audible or interactive. It is the standard
for this project, and it holds the performance budgets and the roadmap.

- Godot 4, Mobile renderer, OpenXR only. The world is built in code by `scripts/`.
- Tests: `godot --headless --xr-mode off --script res://tests/<name>_test.gd`. Suites are independent and can
  run in parallel, except `lan` and `lan_race`, which share UDP ports 28501 and 28502.
- Look at the result: `godot --xr-mode off --disable-vsync --resolution 1280x720 --script res://tests/look.gd`
- Rebuild baked assets with the scripts in `tools/`. Never edit files in `assets/` by hand.
