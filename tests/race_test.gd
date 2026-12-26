extends SceneTree
## Exercise the main scene, including live projectile collisions and the final penalties.
var game: BiathlonGame
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)
	else:
		print("PASS ",message)


func _loop() -> void:
	var start := game.ski_progress
	for i in 500:
		var ahead := game._course.track_direction(game.ski_progress,game.on_loop())
		game._camera.rotation.y = atan2(-ahead.x,-ahead.z)
		game.ski_velocity = 10
		game._ski(.1)
		if game.state != game.GameState.SKIING or game.ski_progress < start:
			return
		start = game.ski_progress
	_check(false,"Loop never ended")


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.score_path = ""
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game._on_menu_action("bots")
	game.start_race("sprint")
	game._process(.01)
	_check(game.field.racers.size() == 2,"Bot joins race")
	game.field.contact("tackle")
	_check(game.field.bots[-1].delay > 0,"Tackle delays nearby bot")
	for lap in [1,2]:
		_loop()
		_check(game.current_lap == lap and game.state == game.GameState.SHOOTING,"Track leads to range")
		var mat := game._course.lane_position(game.lane)
		_check(game._feet().x < mat.x and mat.x-game._feet().x < 7,"Stops just before the own mat")
		game.vr_sim_button("ax_button", true)
		game.vr_sim_rifle("draw")
		_check(not game.poles_down and not game._rifle.drawn,"Cannot drop or draw on the trail")
		game.position = game._course.lane_position(game.lane)
		game.vr_sim_rifle("draw")
		_check(not game._rifle.drawn,"Cannot draw with poles")
		game.vr_sim_button("ax_button", true)
		game.vr_sim_rifle("draw")
		game.vr_sim_rifle("load")
		if lap == 2:
			_check(game._rifle.ammo_in_mag == 0 and not game._rifle.seated,"The old magazine comes out first")
			game.vr_sim_rifle("load")
		_check(game._rifle.ammo_in_mag == 5,"Load on mat")
		game.heart_rate_bpm = 72
		for i in 5:
			game.vr_sim_rifle("bolt")
			game.vr_sim_rifle("bolt")
			# Fire at four distinct targets and repeat one hit.
			var target: BiathlonTarget = game._course.targets[mini(i,3)]
			game.vr_sim_aim(target.global_position)
			game._process(.01)
			game.vr_sim_primary()
			for frame in 180:
				if game.incoming == 0:
					break
				await physics_frame
		_check(game.stage_done and game.penalties == 1,"Duplicate hit incurs one loop")
		game._affected("throw",{"landing": Vector3(3,0,4)},-1)
		game.vr_sim_button("ax_button", true)
		_check(game.poles_down,"Must retrieve displaced poles")
		game.position = game.poles
		game.vr_sim_button("ax_button", true)
		game.position = mat+Vector3(1.5,0,5)
		var before := game._feet()
		game._walk(.01)
		_check(game.penalties == 1 and game.state == game.GameState.SKIING and not game.on_loop(),"Ski on from the mat")
		_check(game._feet().distance_to(before) < .1 and game.ski_progress > game._course.stop_at(game.lane),"Joins the trail where the player stands, further along")
		_loop()
		_check(game.on_loop() and game.ski_progress < 1,"The arch leads onto the penalty loop")
		_loop()
		_check(game.current_lap == lap+1 and game.penalties == 0,"The loop ends at the arch and the next lap begins")
	_loop()
	_check(game.state == game.GameState.FINISHED and game.total_hits == 8,"The last lap passes the range and ends at the finish")
	_check(game.logbook.rows.size() == 3 and game.logbook.rows[2].range == 0 and game.logbook.rows[2].hits == -1,"The last lap is all skiing")
	for i in 2000:
		game._process(.2)
		if game.field.results.size() == 2:
			break
	_check(game.field.results.size() == 2,"Host keeps simulating bots after finish")
	game.return_to_menu()
	_check(game.field.racers.is_empty(),"Clean race teardown")
	await create_timer(.65).timeout
	quit(1 if failed else 0)
