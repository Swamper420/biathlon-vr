extends SceneTree
## Run in a window with --xr-mode off --disable-vsync --resolution 1280x720.
## Fixed six-skier start grid. Keep the world still to compare identical views.
var game: BiathlonGame


func _initialize() -> void:
	_run.call_deferred()


func _capture(label: String) -> void:
	for frame in 15:
		await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		root.get_texture().get_image().save_png(OS.get_cache_dir().path_join("biathlon_" + label + ".png"))


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.score_path = ""
	root.add_child(game)
	await _capture("menu")
	game.bot_count = 5
	game.start_race()
	for bot in game.field.bots.values():
		bot.speed = 7
		bot.distance = 6 + bot.lateral * .6
		bot.delay = 60
		bot.snapshot.pos = game._course.track_position(bot.distance,bot.lateral)
	var args := OS.get_cmdline_user_args()
	if "--perf" in args:
		GameSettings.values["quality"] = 0
		game._apply_settings()
	var sun: DirectionalLight3D = game.get_node("SunLight")
	var sun_before := sun.global_basis
	var orig_yaw := game.rotation.y
	game.rotate_y(PI * 0.75)
	var sun_after := sun.global_basis
	game.rotation.y = orig_yaw
	if not sun_before.is_equal_approx(sun_after):
		push_error("SunLight rotated with XROrigin3D! before=%s after=%s" % [sun_before, sun_after])
		quit(1)
		return
	await _capture("ski")
	var times := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	for frame in 150:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now-start)*.001)
		start = now
	times.sort()
	var mode_label := "Perf" if GameSettings.value("quality") == 0 else "High"
	print("Grid [%s] " % mode_label,root.size," median %.2f ms, p95 %.2f ms, %d draws, %d primitives" % [
		times[75],times[142],Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	if "--lap" in args:
		await _moving_lap()
	game._set_state(game.GameState.SHOOTING)
	game.position = game._course.lane_position(game.lane)
	game._camera.rotation = Vector3.ZERO
	game._pole_action()
	game._rifle.desktop_key(KEY_G)
	game._update_hud()
	await _capture("aim")
	if "--capture" in OS.get_cmdline_user_args():
		game.start_race("practice")
		game.lungs.phase = .43
		await create_timer(.92).timeout
		await _capture("breath")
		game._rifle.desktop_key(KEY_G)
		game._rifle.desktop_key(KEY_L)
		for index in 5:
			game._rifle.desktop_key(KEY_B)
			game._rifle.desktop_key(KEY_B)
			game._camera.look_at(game._course.targets[index].global_position)
			await process_frame
			game._primary()
			await create_timer(.26).timeout
		await _capture("practice")
		game.start_race()
		game.race_time = 95.4
		for i in 2:
			game.logbook.arrive(i*48 + 27)
			game.logbook.departure = i*48+39
			game.logbook.shot_results.assign([true,true,false,true,true])
			game.logbook.complete(i*48+47)
		game.total_hits = 8
		game.total_shots = 10
		game._set_state(game.GameState.FINISHED)
		await create_timer(.16).timeout
		await _capture("results")
	await create_timer(.6).timeout
	quit()


func _moving_lap() -> void:
	# Step the competitors and controller at 60 Hz to sample a whole circuit
	# independent of the renderer's speed. Include HUD refresh and skinning.
	game.set_process(false)
	for bot in game.field.bots.values():
		bot.delay = 0
		bot.speed = 9.8
	var times := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	for frame in 2150:
		var ahead := game._course.track_direction(game.ski_progress)
		game._camera.rotation.y = atan2(-ahead.x,-ahead.z)
		game.ski_velocity = 10
		game._process(1.0/60)
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now-start)*.001)
		start = now
	times.sort()
	print("Moving lap median %.2f ms, p95 %.2f ms, p99 %.2f ms" % [times[1075], times[2042], times[2128]])
	game.set_process(true)
