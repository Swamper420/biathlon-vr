extends SceneTree
## Headless automated smoke test for Biathlon VR CI.
## Run with: godot --headless --script res://tests/smoke_test.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	_assert(packed != null, "main.tscn loads cleanly")
	if packed == null:
		quit(1)
		return

	var game := packed.instantiate() as BiathlonGame
	_assert(game != null, "main.tscn instantiates as BiathlonGame")
	root.add_child(game)
	current_scene = game

	await process_frame
	await process_frame

	_assert(game.state == BiathlonGame.GameState.MENU, "Starts in MENU state")
	_assert(game._course != null and game._course.targets.size() == 5, "Course spawns 5 biathlon targets")
	_assert(game._rifle != null, "Biathlon rifle initialized")

	# Start Sprint race
	game.start_race("sprint")
	await process_frame
	_assert(game.state == BiathlonGame.GameState.SKIING, "Transitions to SKIING state")
	_assert(game.total_laps == 3, "Sprint mode sets 3 laps")
	game.simulate_ski_push(1.0)
	_assert(game.held() and game.ski_velocity == 0.0 and game.race_time == 0.0, "Countdown holds the skier and the clock")
	game.countdown = 0

	# Simulate ski poling push raising heart rate and velocity
	var prev_hr := game.heart_rate_bpm
	game.simulate_ski_push(1.0)
	_assert(game.ski_velocity > 0.0, "Ski push adds forward velocity")
	_assert(game.heart_rate_bpm > prev_hr, "Ski push increases heart rate")

	# Transition to shooting range and test target flipping
	game._set_state(BiathlonGame.GameState.SHOOTING)
	await process_frame
	_assert(game.state == BiathlonGame.GameState.SHOOTING, "Transitions to SHOOTING state")
	_assert(game._rifle.ammo_in_mag == 0, "Rifle starts unloaded at range")

	var t0: BiathlonTarget = game._course.targets[0]
	var hit_ok := t0.register_hit()
	_assert(hit_ok and t0.is_hit, "Target registers hit and flips")
	_assert(game._course.get_hits_count() == 1, "Course reports 1 hit target")

	# Verify foveation cycling wraps 0..3
	var start_fov := game.foveation_level
	var next_fov := game.cycle_foveation()
	_assert(next_fov == posmod(start_fov + 1, 4), "Foveation cycling wraps 0..3")

	# Verify clean return to menu
	game.return_to_menu()
	await process_frame
	_assert(game.state == BiathlonGame.GameState.MENU, "Returns cleanly to MENU")

	await create_timer(.3).timeout
	if _failures.is_empty():
		print("ALL SMOKE TESTS PASSED")
		quit(0)
	else:
		push_error("SMOKE TESTS FAILED (%d)" % _failures.size())
		quit(1)
