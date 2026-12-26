extends SceneTree
## Synthetic input only. Never opens a device.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS ",message)
	else:
		push_error(message)
		failures += 1


func _run() -> void:
	var game: BiathlonGame = load("res://scenes/main.tscn").instantiate()
	game.score_path = ""
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game._on_menu_action("practice")
	_check(game._ready_to_shoot() and game.practice and game.field.lanes.size()==1,"Solo practice starts on assigned mat")
	game._pole_action()
	_check(game.heart_rate_bpm > 160,"Practice can simulate exertion without skiing")
	game._pole_action()
	var trace := PackedVector2Array()
	trace.resize(480)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1325
	game.lungs.phase = .04
	game.breath._active = true
	for i in 75:
		for j in trace.size():
			var energy := .001 if i < 55 else .035
			trace[j] = Vector2.ONE * (rng.randf()+rng.randf()+rng.randf()-1.5)*energy
		game.breath._detector.consume(trace,16000)
		if i >= 55:
			game._process(.03)
	_check(game.breath.live and game.lungs.vapor>.25,"Synthesized microphone burst drives exhalation")
	_check(game.fog.multimesh.visible_instance_count>0,"Exhale emits vapor")
	_check(game._rifle._breath==game.lungs.chest,"Respiratory movement reaches rifle")
	var payload := game._snapshot()
	_check(not payload.has("breath") and not payload.has("mic") and not payload.has("rate"),"No microphone fields in player packet")
	trace.fill(Vector2.ZERO)
	for i in 30:
		game.breath._detector.consume(trace,16000)
		game._process(.03)
	_check(game.lungs.settling and game.lungs.vapor < .03,"Exhale settles before next inhalation")
	game.breath._active = false
	var fallback := false
	for i in 180:
		game._process(.03)
		fallback = fallback or game.lungs.vapor > .5
	_check(fallback and game.fog.multimesh.visible_instance_count <= game.fog.LIMIT,"Automatic breath continues without input and uses bounded pool")
	game._rifle.desktop_key(KEY_G)
	game._rifle.desktop_key(KEY_L)
	for i in 5:
		game._rifle.desktop_key(KEY_B)
		game._rifle.desktop_key(KEY_B)
		game._camera.look_at(game._course.targets[i].global_position)
		game._process(.01)
		game._primary()
		for frame in 180:
			if game.incoming == 0:
				break
			await physics_frame
	_check(game.stage_done and game.logbook.impacts.size()==5,"Practice records one impact per shot")
	game._pole_action()
	_check(game.current_lap==2 and game._ready_to_shoot() and game.logbook.impacts.is_empty(),"Fresh standing practice set")
	_check(game.logbook.rows.is_empty() and game.best_individual_time==0,"Practice stays out of race records")
	game.return_to_menu()
	_check(game.fog.multimesh.visible_instance_count == 0 and not game.breath.enabled,"Menu clears vapor and capture")
	game.bot_count = 1
	game.start_race()
	game._process(.01)
	var rival: Dictionary = game.field.racers[-1]
	rival.pos = game._feet() + Vector3.RIGHT*3
	rival.progress = 3.0
	_check(game.field.place()==2 and game.field.drafting(game._feet(),Vector3.RIGHT,false),"Moving behind rival qualifies for draft")
	_check(not game.field.drafting(game._feet(),Vector3.RIGHT,true),"Cannot draft across routes")
	var crest := game._course.track_position(210).y
	_check(crest>7 and crest<7.4 and is_zero_approx(game._course.track_position(400).y),"Course climbs seven metres and returns to range level")
	game.return_to_menu()
	await create_timer(.65).timeout
	quit(1 if failures else 0)
