extends SceneTree
## Start signal, tuck, edges, drafting, pause, pursuit, records and tips.
const Motion := preload("res://scripts/ski_motion.gd")
const Tuck := preload("res://scripts/tuck.gd")
const Rules := preload("res://scripts/race_rules.gd")
const Athletes := preload("res://scripts/athletes.gd")
const Records := preload("res://scripts/race_records.gd")
const Field := preload("res://scripts/race_field.gd")
const STORE := "user://gameplay_test.cfg"
var game: BiathlonGame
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
	_tuck()
	_dropout()
	_records()
	_formats()
	game = load("res://scenes/main.tscn").instantiate()
	game.score_path = ""
	root.add_child(game)
	await process_frame
	game.set_process(false)
	_start_signal()
	_trail()
	_pause()
	_pursuit()
	_snapshots()
	_practice()
	_feedback()
	_headset()
	game.return_to_menu()
	await create_timer(.65).timeout
	print("Gameplay tests finished, %d failures" % failures)
	quit(1 if failures else 0)


func _tuck() -> void:
	var motion := Motion.new()
	var upright := motion.glide(10,.2,252,false)
	var tucked := motion.glide(10,.2,252,false,1,1)
	_check(tucked > upright,"Tucking keeps speed on a descent")
	_check(motion.glide(8,.2,0,false,.7,0,.7) < motion.glide(8,.2,0,false),"Steering across the trail scrubs speed")
	_check(motion.glide(8,.2,0,false,1,0,0,1) > motion.glide(8,.2,0,false),"A slipstream saves speed")
	_check(Motion.line_gain(90,2) > 1 and Motion.line_gain(90,-2) < 1 and Motion.line_gain(270,2) < 1,"The inside line is shorter in either direction")
	var pose := Tuck.new()
	pose.reset(1.7)
	var head := Transform3D(Basis.IDENTITY,Vector3(0,1.42,0))
	for i in 60:
		pose.track(head,Vector3(-.12,1.12,-.28),Vector3(.12,1.12,-.28),1.0/60)
	_check(pose.amount > .9,"Lowered head with hands at the chest is a tuck")
	for i in 60:
		pose.track(head,Vector3(-.3,.7,.35),Vector3(.3,.7,.35),1.0/60)
	_check(pose.amount < .1,"The end of a poling stroke is not a tuck")


func _dropout() -> void:
	for lost: int in [6,60]:
		var poling := DoublePoling.new()
		var total := 0.0
		for i in 91:
			var sweep := 1-absf(i*2/90.0-1)
			var hand := Vector3(0,-.65,1).normalized()*.75*sweep
			# Both controllers vanish halfway through the push.
			if i >= 20 and i < 20+mini(lost,6):
				poling.lose(lost/6.0/90)
			else:
				total += poling.sample(hand,hand,Transform3D.IDENTITY,1.0/90)
		_check(total > .4 and total < 1.0 if lost == 6 else total < .8,"A tracking dropout of %d ms never adds power" % roundi(lost*1000/90.0))


func _records() -> void:
	for leftover: String in ["",".new",".damaged"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(STORE+leftover))
	var old := ConfigFile.new()
	old.set_value("best","sprint",90.5)
	old.set_value(Records.BESTS,"sprint",140.5)
	old.set_value(Records.BESTS,"individual",0.0)
	old.set_value(Records.SPLITS,"sprint",[70.0,140.5])
	old.save(STORE)
	var records := Records.new()
	records.load_file(STORE)
	_check(records.best("sprint") == 140.5 and records.splits("sprint").size() == 2 and records.best("pursuit") == 0,"Bests from the shorter course do not count")
	_check(not records.submit("sprint",150,[]) and records.submit("pursuit",210,[70.0,140.0,210.0]),"Only a better time is stored")
	records.learn("tuck")
	records.flush()
	var again := ConfigFile.new()
	_check(again.load(STORE) == OK and again.get_value("best","sprint") == 90.5 and again.get_value(Records.BESTS,"sprint") == 140.5 and again.get_value(Records.BESTS,"pursuit") == 210.0
		and again.get_value("learned","tuck"),"Formats keep separate bests")
	var file := FileAccess.open(STORE,FileAccess.WRITE)
	file.store_string("[best\nsprint=")
	file.close()
	records = Records.new()
	Engine.print_error_messages = false
	records.load_file(STORE)
	Engine.print_error_messages = true
	_check(records.best("sprint") == 0 and FileAccess.file_exists(STORE+".damaged"),"A damaged file is set aside, not overwritten")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STORE+".damaged"))


func _formats() -> void:
	_check([1,2,3].map(func(lap: int) -> bool: return Rules.standing("pursuit",lap)) == [false,false,true],"Pursuit is prone, prone, standing")
	_check(Rules.standing("sprint",2) and not Rules.standing("individual",3),"Other formats alternate")
	var gaps := Rules.gaps("pursuit",[1,77],4,5)
	_check(gaps[1] == gaps[77] and gaps[-1] == 0 and gaps[1] > gaps[-2] and gaps[-3] > gaps[1],"Humans share a gap in the middle of the field")
	_check(gaps == Rules.gaps("pursuit",[1,77],4,5) and gaps != Rules.gaps("pursuit",[1,77],4,6),"Peers draw the same gaps from the seed")
	_check(Rules.gaps("sprint",[1],5,5).values().max() == 0,"Mass starts have no gaps")
	_check(Athletes.clean("Ünal\n[b]<x>\u202e' O. A very long name","BOT 1").length() <= Athletes.NAME_LENGTH and Athletes.clean(42,"BOT 1") == "BOT 1"
		and Athletes.clean("\n\t","BOT 1") == "BOT 1","Names are capped and stripped")
	for athlete: Dictionary in Athletes.ROSTER:
		if Athletes.clean(athlete.name,"") != athlete.name:
			_check(false,"%s does not survive the network" % athlete.name)


func _start_signal() -> void:
	game.bot_count = 1
	game.start_race()
	game.countdown = 3.0
	game._process(.5)
	_check(game.race_time == 0 and game._hud.content.get("countdown") == "3" and game.field.elapsed == 0,"Clock waits for GO")
	game._process(2.2)
	var bot: Field.Bot = game.field.bots[-1]
	_check(bot.pace == 0 and game.ski_velocity == 0,"Everybody is held on the grid")
	game._process(.5)
	_check(is_equal_approx(game.race_time,.2) and is_equal_approx(game.field.elapsed,.2),"Clock starts exactly at GO")
	game.simulate_ski_push()
	var boosted := game.ski_velocity
	game.start_race()
	game.race_time = 1
	game.simulate_ski_push()
	_check(boosted > game.ski_velocity+1,"A stroke right after GO gets a boost")
	game.start_race()
	game.countdown = 1.0
	game.simulate_ski_push()
	game._process(1.1)
	game.simulate_ski_push()
	_check(game.stun > .5 and game.ski_velocity == 0 and game.feedback.splash.title == "FALSE START","Pushing early costs time")
	game._process(.9)
	game.simulate_ski_push()
	_check(game.ski_velocity > 0,"The fumble is brief")


func _trail() -> void:
	game.bot_count = 1
	game.start_race()
	game.ski_progress = 60
	game.lateral = 3.6
	for i in 40:
		var tangent := game._course.track_direction(game.ski_progress)
		game._camera.look_at(game._camera.global_position+tangent+tangent.cross(Vector3.UP)*.6)
		game.ski_velocity = 8
		game._ski(.05)
	_check(game.lateral > 3.7 and game.lateral < 4.45,"Loose snow holds a skier before the edge (%.2f)" % game.lateral)
	_check(game.ski_velocity < 7.95,"Loose snow is slow")
	var bot: Field.Bot = game.field.bots[-1]
	game.start_race()
	bot = game.field.bots[-1]
	game._process(.01)
	game.lateral = bot.lateral-.2
	game.ski_progress = 0
	for i in 40:
		bot.snapshot.pos = game._course.track_position(game.ski_progress,bot.lateral)
		bot.snapshot.progress = game.ski_progress
		game._camera.look_at(game._camera.global_position+game._course.track_direction(game.ski_progress))
		game.ski_velocity = 5
		game._ski(.05)
	_check(absf(game.lateral-bot.lateral) > .7,"Touching skiers slide apart (%.2f)" % absf(game.lateral-bot.lateral))


func _pause() -> void:
	game.start_race()
	game._process(.1)
	game.vr_sim_button("menu_button", true)
	var before := [game.race_time,game.heart_rate_bpm,game.field.elapsed]
	_check(game.paused and game._menu_root.visible and game._menu_root.pages.page == "pause","Menu button pauses a solo race")
	game._process(2)
	game.vr_sim_button("ax_button", true)
	game.simulate_ski_push()
	_check(before == [game.race_time,game.heart_rate_bpm,game.field.elapsed] and game.ski_velocity == 0,"Nothing moves while paused")
	game.vr_sim_button("menu_button", true)
	game._process(.1)
	_check(not game.paused and game.race_time > before[0],"Menu button resumes")
	game.vr_sim_button("by_button", true)
	_check(game.paused and game.state == game.GameState.SKIING,"Left Y does not end the race")
	game._on_menu_action("settings")
	game._on_menu_action("back")
	_check(game._menu_root.pages.page == "pause","Settings lead back to the race menu")
	game._on_menu_action("quit")
	_check(not game.paused and not game.menu_open and game.state == game.GameState.MENU,"Leave ends the race")
	game.start_race()
	game.lan.connected = true
	game.open_menu()
	before = [game.race_time,game.heart_rate_bpm,game.field.elapsed]
	game._process(.1)
	_check(game.menu_open and not game.paused and game.race_time > before[0] and game._menu_root.is_locked("restart"),"A LAN race runs on behind the menu")
	game.lan.connected = false
	game.return_to_menu()


func _pursuit() -> void:
	game.bot_count = 5
	game.start_race("pursuit")
	_check(game.total_laps == 4 and game._gap > 3 and game.held(),"Pursuit starts the player mid-field")
	var ahead := 0
	while game.held():
		game.simulate_ski_push(.86,true)
		game._process(.05)
	for bot: Field.Bot in game.field.bots.values():
		ahead += int(bot.distance > 0)
	_check(ahead == 3 and game.ski_velocity == 0 and game.field.place() == 4,"Leaders are away before the player")
	_check(game.feedback.gaps(game.field).size() == 2 and game.feedback.map(game.field).size() == 6,"HUD shows both neighbours and the map")
	game.current_lap = 4
	game.race_time = 200
	game.logbook.departure = 190
	game._depart()
	_check(game.state == game.GameState.FINISHED and is_equal_approx(game.best_pursuit_time,200-game._gap) and game.best_sprint_time == 0,"Pursuit keeps its own record without the start gap")


func _snapshots() -> void:
	game.bot_count = 4
	game.start_race()
	game._process(.01)
	var state := game._snapshot()
	state.bots = game.field._packed_bots()
	var size := var_to_bytes(state).size()
	_check(size < 1300,"Host with four bots fits one ENet packet (%d bytes)" % size)
	var bot: Dictionary = game.field.bots[-1].snapshot
	bot.drawn = true
	bot.prone = true
	var packed := game.field._packed_bots()
	game.field.racers.erase(-1)
	game.field._unpack_bot(-1,packed[-1])
	_check(game.field.racers.has(-1) and game.field.racers[-1].prone and game.field.racers[-1].drawn and game.field.racers[-1].ski,"Bot flags survive packing")
	for bad: Array in [["pos",Vector3(INF,0,0)],["pos",Vector3(1e6,0,0)],["progress",NAN],["progress",99999.0],["time",INF],["time",-1.0],
			["hits",-1],["hits",4096],["lap",9],["sights",Vector2i(999,0)],["prone",1],["gun",Transform3D(Basis().scaled(Vector3.ZERO),Vector3.ZERO)]]:
		var forged := state.duplicate()
		forged[bad[0]] = bad[1]
		if game.field._valid(forged):
			_check(false,"Accepted a forged %s" % bad[0])
	_check(game.field._valid(state),"Accepts an honest snapshot")
	game.field._unpack_bot(-1,["nonsense"])


func _practice() -> void:
	game.start_race("practice")
	_check(game.wind_vector.x > 0 and not game.held(),"Practice starts at once")
	game.stage_done = true
	game._primary()
	game._primary()
	game._pole_action()
	_check(game.practice_wind == 2 and is_equal_approx(absf(game._wind_base),4.4),"Wind strength is chosen between sets")


func _feedback() -> void:
	game.bot_count = 2
	game.start_race()
	var news := ""
	for i in 300:
		game.current_lap = 1
		game.ski_progress = i*.7
		game.ski_velocity = 0
		for id: int in game.field.bots:
			var bot: Field.Bot = game.field.bots[id]
			bot.distance = 90+i*.2+id*10
			bot.pace = 4
		game._process(.05)
		if game.notice.begins_with("Passed") or game.feedback.splash.get("title","") == "INTO THE LEAD":
			news += game.notice
	_check("Passed" in news and game.field.place() == 1,"Overtaking makes the news")
	var gap: Dictionary = game.feedback.gaps(game.field)[0]
	_check(not gap.ahead and gap.gap > 1 and gap.gap < 15,"Gap in seconds to the racer behind (%.1f)" % gap.gap)
	game.race_time = game.field.elapsed
	game._set_state(game.GameState.FINISHED)
	game._process(.05)
	var rows: Array = game._hud.content.results_rows
	_check(rows.size() == 3 and rows[0].local and rows[0].time > 0 and rows[1].time == 0 and game._hud.content.medal == "gold","Finish board lists the whole field")


func _track(tracker: XRPositionalTracker, at: Vector3) -> void:
	tracker.set_pose("default",Transform3D(Basis.IDENTITY,at),Vector3.ZERO,Vector3.ZERO,XRPose.XR_TRACKING_CONFIDENCE_HIGH)


## Synthetic trackers in place of a runtime. Covers the paths only VR takes.
func _headset() -> void:
	var trackers: Array[XRPositionalTracker] = []
	for hand: String in ["left_hand","right_hand"]:
		var tracker := XRControllerTracker.new()
		tracker.name = hand
		XRServer.add_tracker(tracker)
		trackers.append(tracker)
		_track(tracker,Vector3(0,1.2,-.3))
	game.is_vr_active = true
	game._camera.rotation = Vector3.ZERO
	game._camera.position = Vector3(.6,1.7,.4)
	game.bot_count = 0
	game.start_race()
	_check(game._feet().distance_to(game._course.track_position(0,game.lateral)) < .01,"A player off-centre in the room starts on the trail")
	GameSettings.values.turning = 1
	GameSettings.values.vignette = 1
	var before := game._camera.global_position
	trackers[1].set_input("primary",Vector2(1,0))
	for i in 9:
		game._controllers(.02)
	_check(game._camera.global_position.distance_to(before) < .001 and absf(game.rotation.y+PI/2) > .2,"Smooth turning pivots around the head")
	trackers[1].set_input("primary",Vector2.ZERO)
	game.rotation.y = -PI/2
	for i in 270:
		var sweep := 1-absf(fmod(i/90.0,1)*2-1)
		var hand := Vector3(0,1.4,-.4)+Vector3(0,-.65,1).normalized()*.75*sweep
		_track(trackers[0],hand)
		_track(trackers[1],hand)
		game._process(1.0/90)
	_check(game.logbook.strokes == 3 and game.ski_velocity > 3,"Tracked hands ski")
	_check(game.vignette.visible,"Vignette follows speed when enabled")
	game._camera.position.y = 1.4
	game.lateral = 0
	for i in 90:
		var ahead := game._course.track_direction(game.ski_progress)
		game._turn(atan2(-ahead.x,-ahead.z)-game.rotation.y)
		_track(trackers[0],Vector3(.48,1.1,.12))
		_track(trackers[1],Vector3(.72,1.1,.12))
		game._process(1.0/90)
	_check(game.tuck.amount > .9 and game._hud.content.telemetry.ends_with("Tuck"),"Tracked tuck is recognised")
	for tracker in trackers:
		tracker.invalidate_pose("default")
	for i in 90:
		game._process(1.0/90)
	_check(game.tuck.amount < .1 and "controllers" in game._hud.content.hint,"Lost controllers release the tuck and tell the player")
	_track(trackers[0],Vector3(-.2,1.2,-.3))
	_track(trackers[1],Vector3(.2,1.2,-.3))
	var snap := game._snapshot()
	_check(snap.has("lhand") and snap.has("rhand") and snap.has("head") and snap.has("head_h") and snap.has("tech") and snap.has("item") and snap.has("fall_t"),
		"VR snapshot carries real hand poses and avatar state")
	_check(not game.has_method("_unhandled_input"),"Desktop keyboard/mouse fallback removed")
	game.return_to_menu()
	game.vr_required_blocked = true
	game._show_vr_required_notice()
	game.start_race("sprint")
	_check(game.is_vr_required_screen_shown() and game.state == game.GameState.MENU,"VR-headset-required notice blocks starting without headset")
	game.vr_required_blocked = false
	if game._vr_notice_layer:
		game._vr_notice_layer.hide()
	GameSettings.values.clear()
	for i in 200:
		game._process(1.0/90)
	_check(not game.vignette.visible,"Vignette is hidden when disabled")
	game.is_vr_active = false
	game._camera.position = Vector3(0,1.55,0)
	for tracker in trackers:
		XRServer.remove_tracker(tracker)
