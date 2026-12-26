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


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	game._unhandled_input(event)


func _loop() -> void:
	for i in 300:
		game._camera.rotation.y = -PI/2 - TAU * game.ski_progress / game._length()
		game.ski_velocity = 10
		game._ski(.1)
		if game.state != game.GameState.SKIING or game.ski_progress == 0:
			return
	_check(false,"Loop never ended")


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.score_path = ""
	root.add_child(game)
	await process_frame
	game.set_process(false)
	_key(KEY_B)
	_key(KEY_1)
	game._process(.01)
	_check(game.field.racers.size() == 2,"Bot joins race")
	_key(KEY_T)
	_check(game.field.bots[-1].delay > 0,"Tackle delays nearby bot")
	for lap in [1,2]:
		_loop()
		_check(game.current_lap == lap and game.state == game.GameState.SHOOTING,"Track leads to range")
		_key(KEY_P)
		_key(KEY_G)
		_check(not game.poles_down and not game._rifle.drawn,"Cannot drop or draw at arch")
		game.position = game._course.lane_position(game.lane)
		_key(KEY_G)
		_check(not game._rifle.drawn,"Cannot draw with poles")
		_key(KEY_P)
		_key(KEY_G)
		_key(KEY_L)
		_check(game._rifle.ammo_in_mag == 5,"Load on mat")
		game.heart_rate_bpm = 72
		for i in 5:
			_key(KEY_B)
			_key(KEY_B)
			# Fire at four distinct targets and repeat one hit.
			var target: BiathlonTarget = game._course.targets[mini(i,3)]
			game._camera.look_at(target.global_position)
			game._process(.01)
			game._primary()
			for frame in 180:
				if game.incoming == 0:
					break
				await physics_frame
		_check(game.stage_done and game.penalties == 1,"Duplicate hit incurs one loop")
		game._affected("throw",Vector3(3,0,4),1)
		_key(KEY_P)
		_check(game.poles_down,"Must retrieve displaced poles")
		game.position = game.poles
		_key(KEY_P)
		game.position = game._course.START
		game._walk(.01)
		_check(game.penalties == 1 and game.state == game.GameState.SKIING,"Depart onto penalty course")
		_loop()
	_check(game.state == game.GameState.FINISHED and game.total_hits == 8,"Finish after final loop")
	for i in 2000:
		game._process(.2)
		if game.field.results.size() == 2:
			break
	_check(game.field.results.size() == 2,"Host keeps simulating bots after finish")
	game.return_to_menu()
	_check(game.field.racers.is_empty(),"Clean race teardown")
	await create_timer(.65).timeout
	quit(1 if failed else 0)
