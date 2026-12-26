extends SceneTree
## Shooting, slapping, sight twisting and pole stealing with tracked hands, plus
## falls and the height setting. Trackers are synthetic, no runtime needed.
const Mischief := preload("res://scripts/mischief.gd")
const Strike := preload("res://scripts/pole_strike.gd")
const Rifle := preload("res://scripts/biathlon_rifle.gd")
const Wobble := preload("res://scripts/wobble.gd")
const Field := preload("res://scripts/race_field.gd")
const STEP := 1.0/90
var game: BiathlonGame
var bot: Field.Bot
var left: XRControllerTracker
var right: XRControllerTracker
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS ",message)
	else:
		failures += 1
		push_error(message)


func _run() -> void:
	_swing()
	_strike()
	game = load("res://scenes/main.tscn").instantiate()
	game.score_path = ""
	root.add_child(game)
	await process_frame
	game.set_process(false)
	_rival_on_the_mat()
	await _shoot()
	_shot_player()
	left = _tracker("left_hand")
	right = _tracker("right_hand")
	game.is_vr_active = true
	_slap_by_hand()
	_twist_by_hand()
	_steal_poles()
	_stolen_from_player()
	_trip()
	_height()
	_vr_menu()
	XRServer.remove_tracker(left)
	XRServer.remove_tracker(right)
	game.is_vr_active = false
	GameSettings.values.clear()
	game.return_to_menu()
	await create_timer(.65).timeout
	print("Mischief tests finished, %d failures" % failures)
	quit(1 if failures else 0)


func _swing() -> void:
	var gun := Transform3D(Basis(Vector3.UP,.7),Vector3(1,1.3,0))
	var push := gun.basis*Vector3(3,0,0)
	_check(Wobble.turn(gun,push,-.6).y < -1 and Wobble.turn(gun,push,.3).y > .5,"The muzzle follows the hand, the butt opposes it")
	var wobble := Wobble.new()
	wobble.knock(Wobble.turn(gun,push,-.6))
	var widest := 0.0
	var crossed := false
	for i in 180:
		wobble.step(STEP)
		widest = maxf(widest,wobble.angle.length())
		crossed = crossed or wobble.angle.y > .005
	_check(widest > .12 and widest < Wobble.LIMIT and crossed and wobble.resting(),"A slapped rifle swings out, back past the middle and settles (%.2f rad)" % widest)


func _strike() -> void:
	var strike := Strike.new()
	var skis: Array[Transform3D] = [Transform3D(Basis.IDENTITY,Vector3(-.115,0,0)),Transform3D(Basis.IDENTITY,Vector3(.115,0,0))]
	var plant := func(x: float, z: float) -> bool:
		var hit := false
		for y: float in [.3,.1,-.02,-.05]:
			var away := Transform3D(Basis.IDENTITY,Vector3(-.5,1.6,0))
			hit = strike.tick([away,Transform3D(Basis.IDENTITY,Vector3(x,Strike.LENGTH+y,z))],skis) or hit
		return hit
	_check(plant.call(0.0,-.2) and plant.call(.05,.3),"A tip planted between the skis is noticed")
	_check(not plant.call(.35,0.0) and not plant.call(-.3,0.0) and not plant.call(.115,0.0) and not plant.call(0.0,-1.4),"Beside, on or ahead of the skis is fine")
	strike.reset()
	var dragged := false
	for x: float in [.4,.2,0.0,-.1]:
		dragged = strike.tick([Transform3D(Basis.IDENTITY,Vector3(-.5,1.6,0)),Transform3D(Basis.IDENTITY,Vector3(x,Strike.LENGTH-.02,0))],skis) or dragged
	_check(not dragged,"Dragging a tip across is not a plant")


## One bot stands on its mat behind a drawn rifle, the player on theirs.
func _rival_on_the_mat() -> void:
	game.bot_count = 1
	game.start_race()
	game._process(.02)
	bot = game.field.bots[-1]
	bot.lap = 2 # standing
	bot.phase = Field.Bot.Phase.APPROACH
	bot.snapshot.ski = false
	bot.snapshot.pos = game._course.lane_position(bot.lane)
	bot.delay = 0
	game._set_state(game.GameState.SHOOTING)
	game.position = game._course.lane_position(game.lane)
	game._camera.rotation = Vector3.ZERO
	for i in 4:
		game._process(.02)
	bot.delay = 1e6
	_check(bot.snapshot.drawn and bot.snapshot.down and not game.field.racers[-1].ski,"A rival is shooting on the next mat")


func _shoot() -> void:
	game._pole_action()
	game._rifle.desktop_key(KEY_G)
	game._rifle.desktop_key(KEY_L)
	for victim: String in ["rival","target"]:
		game._rifle.desktop_key(KEY_B)
		game._rifle.desktop_key(KEY_B)
		var at: Vector3 = bot.snapshot.pos+Vector3.UP*1.2 if victim == "rival" else game._course.targets[2].global_position
		game._camera.look_at(at)
		game._process(.01)
		bot.delay = 0 if victim == "rival" else bot.delay
		game._primary()
		for i in 180:
			if game.incoming == 0:
				break
			await physics_frame
		if victim == "rival":
			_check(bot.down_for > 0 and bot.delay >= 2 and "You shot" in game.logbook.last_shot,"A bullet knocks a rival over")
			_check(game.total_hits == 0 and game.logbook.shot_results == [false],"That round counts as a miss")
			bot.delay = 1e6
			game._process(.05)
			_check(game.field.racers[-1].fallen and game.field.struck(game._camera.global_position,at).is_empty(),"Bullets pass over a fallen rival")
	_check(game.total_hits == 1,"The range still works with a rival beside it")
	bot.down_for = 1.0
	var frames := 0
	while bot.snapshot.fallen and frames < 100:
		game._process(.05)
		frames += 1
	bot.interfere("shoot",{})
	_check(not bot.snapshot.fallen,"Nobody is shot again right after getting up")
	game._rifle.reset_stage()


func _shot_player() -> void:
	var eye := game._camera.global_position.y
	game._affected("shoot",{},-1)
	_check(game.fallen > 2 and not game._ready_to_shoot() and game.feedback.splash.title == "SHOT!","A shot player goes down")
	for i in 60:
		game._process(STEP)
	_check(game._camera.global_position.y < eye-.6 and absf(game._feet().y) < .001 and game._snapshot().fallen,"The view drops but the feet stay on the snow")
	for i in 200:
		game._process(STEP)
	_check(game.fallen <= 0 and absf(game._camera.global_position.y-eye) < .01 and is_zero_approx(game._camera.rotation.z),"And gets up again")
	_check(not game.tumble("",""),"With a moment of mercy")


func _tracker(hand: String) -> XRControllerTracker:
	var tracker := XRControllerTracker.new()
	tracker.name = hand
	XRServer.add_tracker(tracker)
	return tracker


## Put a hand somewhere in the world for one frame.
func _hand(tracker: XRControllerTracker, at: Vector3, basis := Basis.IDENTITY, grip := 0.0) -> void:
	var pose := game.global_transform.affine_inverse()*Transform3D(basis,at)
	tracker.set_pose("default",pose,Vector3.ZERO,Vector3.ZERO,XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	tracker.set_input("grip",grip)
	game._process(STEP)


func _beside_rival() -> void:
	game.position = bot.snapshot.pos+Vector3(-.9,0,.2)-game._head_offset()
	game.field.cooldown = 0
	game.field.elapsed += 5
	_hand(right,game._camera.global_position+Vector3(.3,-.8,-.1))


func _slap_by_hand() -> void:
	_beside_rival()
	var middle: Vector3 = bot.snapshot.gun*Vector3(0,.02,-.4)
	for i in 9:
		_hand(left,middle+Vector3(-.2+i*.012,0,0))
	_check(bot.swing.resting(),"A slow hand moves nothing")
	_hand(left,middle+Vector3(-.4,0,0))
	for i in 24:
		_hand(left,middle+Vector3(-.4+i*.035,0,0))
	_check(not bot.swing.resting() and bot.swing.speed.y+bot.swing.angle.y*8 < 0,"A fast hand swings the muzzle its own way")
	var before: Vector3 = bot.snapshot.gun.basis.z
	for i in 8:
		_hand(left,middle+Vector3(1,0,0))
	_check(before.angle_to(bot.snapshot.gun.basis.z) > .01,"Everybody sees the rifle move")
	for i in 150:
		game._process(STEP)


func _twist_by_hand() -> void:
	_beside_rival()
	var gun: Transform3D = bot.snapshot.gun
	for knob: Array in [["windage",Vector3.RIGHT,Vector3(.05,0,0)],["elevation",Vector3.UP,Vector3(0,.05,0)]]:
		bot.snapshot.sights = Vector2i.ZERO
		var at: Vector3 = gun*(Rifle.REAR+knob[2])
		_hand(left,at)
		_hand(left,at)
		_check(game.mischief._ring.visible,"The %s knob lights up" % knob[0])
		_hand(left,at,Basis.IDENTITY,1)
		var axis: Vector3 = (gun.basis*knob[1]).normalized()
		for i in 41:
			_hand(left,at,Basis(axis,i/40.0*Mischief.DETENT*3.5),1)
		var sights: Vector2i = bot.snapshot.sights
		_check(sights == (Vector2i(3,0) if knob[0] == "windage" else Vector2i(0,3)),"Twisting it turns the rival's %s (%s)" % [knob[0],sights])
		for i in 41:
			_hand(left,at,Basis(axis,(1-i/40.0)*Mischief.DETENT*3.5),1)
		_check(absi(bot.snapshot.sights.x)+absi(bot.snapshot.sights.y) <= 1,"And back")
		_hand(left,at)
	_check(not game.mischief.busy(0),"Opening the hand lets go of the knob")


func _steal_poles() -> void:
	game.field.elapsed += 5
	game.poles_down = true
	game.position = bot.snapshot.poles+Vector3(0,0,.6)-game._head_offset()
	var from: Vector3 = bot.snapshot.poles+Vector3.UP*.1
	_hand(left,from)
	_hand(left,from)
	_hand(left,from,Basis.IDENTITY,1)
	_hand(left,from+Vector3.UP*.02,Basis.IDENTITY,1)
	_check(game.mischief.victim == -1 and game.field.thief_of(-1) == 1 and game.field.views[-1].loot is Transform3D,"Poles come up in the hand")
	var state := game._snapshot()
	state.bots = game.field._packed_bots()
	_check(game.field._valid(state) and var_to_bytes(state).size() < 1300,"Carrying poles fits in the packet (%d bytes)" % var_to_bytes(state).size())
	state.loot = Transform3D(Basis.IDENTITY,Vector3(90,0,0))
	_check(not game.field._valid(state),"Nobody holds poles at a distance")
	# Run off with them, out of the owner's reach.
	game.position += Vector3(4,0,4)
	bot.phase = Field.Bot.Phase.RECOVER
	bot.delay = 0
	var at: Vector3 = from+Vector3(4,1,4)
	for i in 5:
		_hand(left,at,Basis.IDENTITY,1)
	_check(bot.snapshot.down,"The owner has to come and get them")
	# Swing forward and let go.
	for i in 12:
		at += Vector3(-.03,.02,.02)
		_hand(left,at,Basis.IDENTITY,1)
	var hand := game._left_hand.global_position
	_hand(left,at)
	var landed: Vector3 = bot.snapshot.poles
	_check(game.mischief.victim == 0 and landed.x < hand.x-1.5 and landed.z > hand.z+.8 and landed.y == 0,"They fly the way they were thrown (%s from %s)" % [landed,hand])
	game._process(STEP)
	_check(game.field.thief_of(-1) == 0 and game.field.views[-1]._flight < 1,"And tumble through the air")
	bot.delay = 1e6
	_check(Mischief.landing(Vector3.UP*50,Vector3.ZERO).y == 0,"Whatever is dropped lands")


func _stolen_from_player() -> void:
	game.stage_done = true
	game.poles_down = true
	game.poles = Vector3(5,0,2)
	game._process(STEP)
	bot.snapshot.carry = 1
	bot.snapshot.loot = Transform3D(Basis.IDENTITY,bot.snapshot.pos+Vector3(0,1,-.3))
	game._process(STEP)
	_check(game.field.thief_of(1) == -1 and "has your poles" in game._range_prompt(),"The HUD names the thief")
	game.position = game.poles-game._head_offset()
	game._pole_action()
	_check(game.poles_down,"The empty spot has no poles")
	game.position = bot.snapshot.pos+Vector3(.5,0,0)-game._head_offset()
	game._pole_action()
	_check(not game.poles_down,"Catching the thief gets them back")
	bot.snapshot.erase("carry")
	bot.snapshot.erase("loot")
	game.stage_done = false


func _trip() -> void:
	game.start_race()
	for i in 3:
		game._process(STEP)
	var view: Node3D = game.field.views[1]
	# Hands wide first, then one tip comes down in the middle.
	for fast: bool in [false,true]:
		game.stun = 0
		game.fallen = -game.MERCY
		game.strike.reset()
		for y: float in [.3,.2,.1,-.02,-.06]:
			game.ski_velocity = 6.0 if fast else 1.0
			var between: Vector3 = (view.ski_pose[0].origin+view.ski_pose[1].origin)*.5
			_hand(left,game._camera.global_position+Vector3(0,0,-.7))
			_hand(right,between+Vector3.UP*(Strike.LENGTH+y))
			if game.fallen > 0:
				break
		if fast:
			_check(game.fallen > 2 and game.ski_velocity == 0 and game.stun > 2 and game.feedback.splash.title == "TUMBLE!","A pole between the skis is a tumble")
		else:
			_check(game.fallen <= 0,"Standing still it is harmless")
	game.simulate_ski_push()
	_check(game.ski_velocity == 0,"No pushing from the ground")
	for i in 300:
		game._process(STEP)
	game.simulate_ski_push()
	_check(game.ski_velocity > 0,"Up and skiing again")


func _height() -> void:
	game.return_to_menu()
	game._camera.position = Vector3(0,1.2,0)
	GameSettings.set_height(180)
	game.calibrate()
	_check(is_equal_approx(game._camera.global_position.y-game._course.track_position(312,.7).y,1.69),"A seated player gets the eyes of someone 180 cm tall")
	_check(is_equal_approx(game._menu_root.global_position.y-game._course.track_position(312,.7).y,1.35),"The menu stays where it is")
	game.start_race()
	_check(is_equal_approx(game._camera.global_position.y,1.69) and is_zero_approx(game._feet().y),"Also in the race, with the feet on the snow")
	game._camera.position.y = .5
	game.open_menu()
	game._on_menu_action("settings")
	game._on_menu_action("height_up")
	_check(GameSettings.height() == 181 and is_equal_approx(game._camera.global_position.y,1.0),"One press is one centimetre, even lying down")
	game._on_menu_action("opt_height")
	_check(GameSettings.height() == 0 and is_equal_approx(game._camera.global_position.y,.5),"Automatic trusts the headset")
	for i in 300:
		GameSettings.set_height(maxi(1,GameSettings.height()-1))
	_check(GameSettings.height() == GameSettings.HEIGHTS.x,"Heights stay within reason")
	GameSettings.set_height(0)
	game._close_menu()
	game._camera.position.y = 1.6


func _vr_menu() -> void:
	for state: int in [game.GameState.SKIING,game.GameState.SHOOTING,game.GameState.FINISHED]:
		game._set_state(state)
		for button: String in ["menu_button","by_button"]:
			game._on_vr_button_pressed(button,true)
			_check(game.state == state and game.menu_open and game._menu_root.visible,"%s opens a menu in state %d" % [button,state])
			var ahead := -game._camera.global_basis.z
			_check((game._menu_root.global_position-game._camera.global_position).normalized().dot(ahead) > .9,"It opens in front of the player")
			game._on_vr_button_pressed(button,true)
			_check(game.state == state and not game.menu_open and not game._menu_root.visible,"And closes again")
	game.return_to_menu()
	game._on_menu_action("help")
	game._on_vr_button_pressed("menu_button",true)
	_check(game.state == game.GameState.MENU and game._menu_root.pages.page == "main","In the main menu it goes back to the first page")
