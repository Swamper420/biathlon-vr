class_name BiathlonGame
extends XROrigin3D
## Main OpenXR / Desktop bootstrap and Biathlon VR race loop.
## Supports Windows PCVR (x86_64) and Valve Steam Frame (Linux ARM64).

enum GameState { MENU, SKIING, SHOOTING, FINISHED }

var score_path := "user://biathlon_circuit_times.cfg"
const START_DELAY := 3.6
const FUMBLE := .8
const SOFT_EDGE := 3.7
## Seconds from hitting the snow to standing again, then seconds without another fall.
const TUMBLE := 2.4
const MERCY := 3.0
const FALL_DEPTH := .8
## A pole between the skis is harmless below this speed.
const TRIP_SPEED := 1.5
## Practice wind choices: name, crosswind in m/s, gust strength.
const WINDS := [["Light",1.2,1.0],["Fresh",2.8,1.0],["Strong",4.4,1.3],["Calm",0.0,0.0]]
const Field = preload("res://scripts/race_field.gd")
const Rules = preload("res://scripts/race_rules.gd")
const Athletes = preload("res://scripts/athletes.gd")
const Network = preload("res://scripts/lan_session.gd")
var lan := Network.new()
var field := Field.new()
var poling := DoublePoling.new()
const Logbook = preload("res://scripts/race_log.gd")
const Motion = preload("res://scripts/ski_motion.gd")
const Respiration = preload("res://scripts/respiration.gd")
var logbook := Logbook.new()
var lungs := Respiration.new()
var breath := preload("res://scripts/breath_sensor.gd").new()
var fog := preload("res://scripts/condensation.gd").new()
var ski_motion := preload("res://scripts/ski_motion.gd").new()
var atmosphere := preload("res://scripts/atmosphere.gd").new()
var stadium := preload("res://scripts/stadium.gd").new()
var snow := preload("res://scripts/snow_fx.gd").new()
var impacts := preload("res://scripts/impact_fx.gd").new()
var hands := preload("res://scripts/player_hands.gd").new()
var records := preload("res://scripts/race_records.gd").new()
var coach := preload("res://scripts/coach.gd").new(records)
var feedback := preload("res://scripts/race_feedback.gd").new()
var tuck := preload("res://scripts/tuck.gd").new()
var vignette := preload("res://scripts/comfort_vignette.gd").new()
var mischief := preload("res://scripts/mischief.gd").new()
var strike := preload("res://scripts/pole_strike.gd").new()
var drafting := false
var draft := 0.0
var practice := false
## Seconds until the race clock starts. The player's own start may be later.
var countdown := 0.0
var paused := false
## The menu is open over a race. Only an offline race stops behind it.
var menu_open := false
var practice_wind := 0
var _gap := 0.0
var _waiting := false
var _early := false
var _strokes_seen := 0
var _go_time := 0.0
var _edge_depth := 0.0
var _edge_pulse := 0.0
var _anchor := Vector3.ZERO
var _exhaling := false
var _stride := 0.0
var _carry := Vector3.ZERO
var _untracked := 0.0
var _assisted := -1
var _wind_base := 0.0
var _gusts := 1.0
var _normal_fov := 75.0
var _shot_time := 0.0
var bot_count := 0
var lane := 0
var lateral := 0.0
var penalties := 0
## Skiing on from the range towards the arch.
var leaving := false
var poles_down := false
var poles := Vector3.ZERO
var stage_done := false
var incoming := 0
var stun := 0.0
## Seconds left of a fall. Negative while the player cannot fall again.
var fallen := -MERCY
## Metres the tracking space stands above the snow, from the height setting and falls.
var _lift := 0.0
var _raise := 0.0
var _repeat := 0.0
var _measured := false
var _companion: Node3D
var notice := ""
var notice_time := 0.0
var _left_trigger := false
var _turned := false
var _projectiles := Node3D.new()

var xr_interface: OpenXRInterface
var is_vr_active: bool = false
var foveation_level: int = 0

var state: GameState = GameState.MENU
var selected_mode: String = "sprint"  # "sprint", "individual", "pursuit" or "practice"
var total_laps: int = 2
var current_lap: int = 1
var ski_progress: float = 0.0
var ski_velocity: float = 0.0
var heart_rate_bpm: float = 72.0
var race_time: float = 0.0
var total_hits: int = 0
var total_shots: int = 0
var wind_vector: Vector3 = Vector3(1.2, 0.0, 0.0)
var best_sprint_time: float = 0.0
var best_individual_time: float = 0.0
var best_pursuit_time: float = 0.0

var _camera: XRCamera3D
var _left_hand: XRController3D
var _right_hand: XRController3D
var _course: BiathlonCourse
var _rifle: BiathlonRifle
var _sfx: BiathlonSoundFX
const Display = preload("res://scripts/race_display.gd")
var _menu_root := Display.new()
var _hud := Display.new()
var _hovered := ""
var _hud_time := 0.0
var _desktop_yaw: float = 0.0
var _desktop_pitch: float = 0.0
var _last_trigger_pressed: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_load_high_scores()

	_camera = get_node_or_null("XRCamera3D") as XRCamera3D
	_left_hand = get_node_or_null("LeftController") as XRController3D
	_right_hand = get_node_or_null("RightController") as XRController3D

	_normal_fov = _camera.fov
	_camera.add_child(vignette)
	add_child(breath)
	add_child(fog)
	_sfx = BiathlonSoundFX.new()
	add_child(_sfx)

	_course = BiathlonCourse.new()
	add_child(_course)
	_course.add_child(stadium)
	stadium.build(_course)
	add_child(atmosphere)
	atmosphere.setup($WorldEnvironment.environment,$SunLight)
	add_child(snow)
	add_child(impacts)

	_rifle = BiathlonRifle.new()
	_rifle.fired.connect(_on_rifle_fired)
	_rifle.handled.connect(func(sound: String) -> void:
		# Pulling a magazine is the insert, lower and duller.
		_sfx.play("mag_in" if sound == "mag_out" else sound,-8,.8 if sound == "mag_out" else 1.0))
	add_child(_rifle)
	add_child(hands)
	hands.build(Field.View.COLORS[2])
	add_child(_projectiles)
	_projectiles.top_level = true
	lan.name = "Session"
	add_child(lan)
	lan.race_started.connect(_begin)
	lan.disconnected.connect(_menu)
	add_child(field)
	field.setup(lan, _course)
	field.affected.connect(_affected)
	add_child(mischief)
	mischief.setup(field)
	feedback.overtaken.connect(_on_overtaken)
	field.rival_shot.connect(_on_rival_shot)

	_init_openxr()
	_build_hud()
	_build_menu()
	if not score_path.is_empty():
		GameSettings.load_file()
	_apply_settings()
	_menu()


func _apply_settings() -> void:
	var preset := GameSettings.value("conditions")
	var quality := GameSettings.value("quality")
	atmosphere.apply(preset,quality)
	stadium.apply(preset,quality)
	_sfx.apply_settings()


## Stand the player at their real height. The headset is taken to be at eye
## level right now, whether they stand, sit, or have a floor that is set wrong.
## So call this only when they are upright: in the menu, never on the mat.
func calibrate() -> void:
	_raise = 0.0
	if is_vr_active:
		if GameSettings.height() > 0 and _camera.position.y > .3:
			_raise = GameSettings.eye_height()-_camera.position.y
	elif state != GameState.MENU:
		_camera.position.y = _desktop_eye()
	_set_lift()


func _desktop_eye() -> float:
	return GameSettings.eye_height() if GameSettings.height() > 0 else 1.55


func _set_lift() -> void:
	var lift := _raise - FALL_DEPTH*_sunk()
	position.y += lift-_lift
	_lift = lift
	if state == GameState.MENU:
		_menu_root.position.y = 1.6-_lift


## How far down a falling player is, from 0 to 1.
func _sunk() -> float:
	var t := TUMBLE-fallen
	return smoothstep(0,.32,t)*(1-smoothstep(TUMBLE-.9,TUMBLE,t))


func _init_openxr() -> void:
	xr_interface = XRServer.find_interface("OpenXR") as OpenXRInterface
	if xr_interface and not xr_interface.is_initialized():
		xr_interface.initialize()
	if xr_interface and xr_interface.is_initialized():
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
		if xr_interface.is_foveation_supported() and foveation_level > 0:
			get_viewport().vrs_mode = Viewport.VRS_XR
		is_vr_active = true
		_apply_foveation_level(foveation_level)
		var hz := xr_interface.get_display_refresh_rate()
		if hz > 0.0:
			Engine.physics_ticks_per_second = int(round(hz))
		if _right_hand:
			_right_hand.button_pressed.connect(_on_vr_button_pressed.bind(false))
		if _left_hand:
			_left_hand.button_pressed.connect(_on_vr_button_pressed.bind(true))
	else:
		is_vr_active = false
		if _camera:
			_camera.position = Vector3(0.0, 1.55, 0.0)


func _apply_foveation_level(level: int) -> void:
	foveation_level = posmod(level, 4)
	if xr_interface and is_vr_active and xr_interface.is_foveation_supported():
		get_viewport().vrs_mode = Viewport.VRS_XR if foveation_level > 0 else Viewport.VRS_DISABLED
		xr_interface.set_foveation_level(foveation_level)
		xr_interface.set_foveation_dynamic(foveation_level > 0)


func cycle_foveation() -> int:
	_apply_foveation_level(foveation_level + 1)
	_update_hud()
	return foveation_level


func start_race(mode: String = "sprint") -> void:
	if lan.busy or (mode == "practice" and lan.connected):
		return
	if mode == "practice":
		_begin(mode,0,[1])
	elif lan.connected:
		if state == GameState.MENU and lan.is_host:
			var race_seed := randi()
			lan.start_race(mode,bot_count,{"seed": race_seed,"names": Athletes.pick(race_seed,bot_count)})
	else:
		_begin(mode, bot_count, [1])


func _begin(mode: String, count: int, ids: Array) -> void:
	_close_menu()
	_clear_shots()
	selected_mode = mode
	practice = mode == "practice"
	ski_velocity = 0
	ski_progress = 0
	ski_motion.reset()
	logbook = Logbook.new()
	logbook.previous_best = 0.0 if practice else records.best(mode)
	feedback.reset()
	lungs = Respiration.new()
	fog.clear()
	_shot_time = 0
	_wind_base = 1.2
	_gusts = 1.0
	drafting = false
	draft = 0
	total_laps = Rules.laps(mode)
	current_lap = 1
	heart_rate_bpm = 78.0
	race_time = 0
	total_hits = 0
	total_shots = 0
	penalties = 0
	leaving = false
	stun = 0
	fallen = -MERCY
	mischief.reset()
	strike.reset()
	if state == GameState.MENU:
		calibrate()
	_set_lift()
	notice_time = 0
	poles_down = false
	stage_done = false
	practice_wind = 0
	_strokes_seen = 0
	_go_time = 0
	_edge_depth = 0
	_untracked = 0
	_carry = Vector3.ZERO
	_early = false
	tuck.reset(_camera.position.y)
	var race_seed: int = randi() if not lan.connected else hash(lan.details.get("seed",0))
	var titles: Variant = lan.details.get("names") if lan.connected else Athletes.pick(race_seed,count)
	field.grid(ids,count,mode,race_seed,titles if titles is Array else [])
	_gap = field.gaps[lan.local_id]
	logbook.start = _gap
	# Tests race without a records file and expect to ski immediately.
	countdown = 0.0 if practice or score_path.is_empty() else START_DELAY
	_waiting = not practice
	lane = field.lanes[lan.local_id]
	lateral = field.offset(lan.local_id)
	_course.select_lane(lane)
	_course.reset_targets(false)
	_rifle.reset_stage(true)
	if practice:
		_sfx.play("start_beep", -2.0)
	if is_vr_active:
		rotation.y = -PI/2 - _camera.rotation.y
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_camera.position.y = _desktop_eye()
		_desktop_yaw = -PI/2
		_desktop_pitch = 0
		_camera.rotation = Vector3(0,_desktop_yaw,0)
	if practice:
		_practice_stage()
	else:
		_ride(0)


func _practice_stage() -> void:
	if is_vr_active:
		rotation.y = -_camera.rotation.y
	else:
		_desktop_yaw = 0
		_desktop_pitch = 0
		_camera.rotation = Vector3.ZERO
	position = _course.lane_position(lane) - _head_offset() + Vector3.UP*_lift
	penalties = 0
	_set_state(GameState.SHOOTING)
	_pole_action()


## rolling keeps the speed and the unfinished stroke of a skier on the track.
func _ride(from: float, rolling := false) -> void:
	ski_progress = from
	if not rolling:
		ski_velocity = 0
		poling.reset()
		# Stand on the chosen line wherever the player is in their room.
		_anchor = -_head_offset()
	position = _course.track_position(from,lateral,on_loop()) + _anchor + Vector3.UP*_lift
	_set_state(GameState.SKIING)


## The head's position on the floor relative to the tracking origin.
func _head_offset() -> Vector3:
	return (_camera.global_position-global_position)*Vector3(1,0,1)


## Turn the tracking space around the head, never the camera itself.
func _turn(angle: float) -> void:
	var before := _head_offset()
	rotate_y(angle)
	var shift := before-_head_offset()
	position += shift
	_anchor += shift
	vignette.turned()


## Waiting behind the start line, for the clock or for the own pursuit gap.
func held() -> bool:
	return state == GameState.SKIING and (countdown > 0 or race_time < _gap)


func _count_down(before: float) -> void:
	var left := _until_start()
	if left > 0:
		if left <= 3 and ceili(left) != ceili(before):
			_sfx.play("count",-4)
		return
	_waiting = false
	_go_time = .9
	_sfx.play("go",-2)
	_react("start")
	if _early:
		stun = FUMBLE
		feedback.banner("FALSE START","Wait for GO before you push",false,1.6)


func _until_start() -> float:
	return countdown + maxf(0,_gap-race_time)


## Open the menu over the race. Nothing is lost until the player picks Leave.
func open_menu() -> void:
	if state == GameState.MENU or menu_open:
		return
	menu_open = true
	_pause(true)
	poling.lose(1)
	for hand in 2:
		mischief.lose(hand)
	_companion.hide()
	# Straight ahead of the headset but upright. A monitor shows it centred.
	if is_vr_active:
		var turn := Basis(Vector3.UP,_camera.rotation.y)
		_menu_root.transform = Transform3D(turn,_camera.position+turn*Vector3(0,-.1,-2.9))
	else:
		_camera.fov = _normal_fov
		_menu_root.transform = _camera.transform*Transform3D(Basis.IDENTITY,Vector3(0,0,-3.05))
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_panels()
	_menu_root.open("pause")
	_update_hud()


func _close_menu() -> void:
	if not menu_open:
		return
	menu_open = false
	_pause(false)
	poling.reset()
	strike.reset()
	if not is_vr_active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_show_panels()
	_update_hud()


func _show_panels() -> void:
	_menu_root.visible = state == GameState.MENU or menu_open
	_hud.visible = not _menu_root.visible
	# Bare hands point at the buttons.
	_rifle.visible = state in [GameState.SKIING,GameState.SHOOTING] and not (menu_open and is_vr_active)


## Only a solo race can stop. The whole simulation freezes with its clock,
## so a pause cannot calm the pulse or line up a shot.
func _pause(value: bool) -> void:
	if paused == value or (value and (lan.connected or not state in [GameState.SKIING,GameState.SHOOTING])):
		return
	paused = value
	var mode := Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT
	for node: Node in [_projectiles,_rifle,_course,impacts,fog]:
		node.process_mode = mode
	_sfx.glide(0,0,false)


func _exit_tree() -> void:
	records.flush()


func _notification(what: int) -> void:
	# Automated runs lose focus all the time and have no records to protect.
	# A headset keeps playing while the window on the desktop is in the background.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not score_path.is_empty() \
			and not is_vr_active and not lan.connected and state in [GameState.SKIING,GameState.SHOOTING]:
		open_menu()


func return_to_menu() -> void:
	lan.leave()
	_menu()


func _menu() -> void:
	_close_menu()
	_clear_shots()
	feedback.reset()
	records.flush()
	countdown = 0
	_waiting = false
	field.clear()
	breath.set_enabled(false)
	fog.clear()
	practice = false
	rotation.y = 0
	stun = 0
	fallen = -MERCY
	mischief.reset()
	_lift = _raise
	# The last bend before the stadium, where the trail runs north.
	position = _course.track_position(312,.7) + Vector3.UP*_lift
	_menu_root.transform = Transform3D(Basis(Vector3.UP,.16),Vector3(-1.42,1.6-_lift,-3.05))
	_companion.show()
	if not is_vr_active:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_camera.rotation = Vector3.ZERO
		_camera.fov = _normal_fov
		_camera.position.y = 1.45
		_desktop_yaw = 0
		_desktop_pitch = 0
	_course.select_lane(-1)
	_rifle.reset_stage()
	_set_state(GameState.MENU)


func _clear_shots() -> void:
	for bullet in _projectiles.get_children():
		_projectiles.remove_child(bullet)
		bullet.queue_free()
	incoming = 0
	impacts.clear()
	snow.clear()


func simulate_ski_push(intensity: float = 1.0, automatic := false) -> void:
	if state != GameState.SKIING or stun > 0 or intensity <= 0 or paused:
		return
	if held():
		# Shuffling on the line is fine. A real push before GO is not.
		if not automatic and intensity > .3 and not _early and _until_start() < START_DELAY:
			_early = true
			notice = "Too early!"
			notice_time = 1.2
			_sfx.play("alert",-6)
		return
	var gain := ski_motion.stroke(intensity,automatic)
	if gain.x <= 0:
		return
	logbook.strokes += 1
	_strokes_seen += 1
	# A tracked stroke registers when its sweep ends, so it gets a longer window.
	if _strokes_seen == 1 and not automatic and not practice and race_time-_gap < (.95 if is_vr_active else .4):
		gain.x += 1.3
		notice = "Perfect start!"
		notice_time = 1.5
	if _strokes_seen == 4:
		records.learn("poling")
	ski_velocity = minf(ski_velocity + gain.x, ski_motion.MAX_SPEED)
	heart_rate_bpm = minf(heart_rate_bpm + gain.y, 186.0)
	if is_vr_active:
		for hand in [_left_hand,_right_hand]:
			hand.trigger_haptic_pulse("haptic",80,minf(gain.x*.08,.45),.035,0)
	snow.plant(gain.x)
	_sfx.play("pole_plant",-10)
	_sfx.play("ski_push",-6)


func _set_state(new_state: GameState) -> void:
	state = new_state
	_hud_time = 0
	_sfx.glide(0,0,false)
	_show_panels()
	_assisted = -1
	if state == GameState.SHOOTING:
		_course.reset_targets(Rules.standing(selected_mode,current_lap))
		_rifle.reset_stage()
		stage_done = false
		poles_down = false
		logbook.arrive(race_time)
		_shot_time = 0
		_wind_base = [1.2,-2.8,3.7,-1.9][(current_lap-1)%4]
		if practice:
			_wind_base = WINDS[practice_wind][1] * (1 if current_lap%2 == 1 else -1)
			_gusts = WINDS[practice_wind][2]
		wind_vector = Vector3(_wind_base,0,0)
	elif state == GameState.FINISHED:
		breath.set_enabled(false)
		fog.clear()
	_update_hud()


func _feet() -> Vector3:
	return _camera.global_position * Vector3(1,0,1) + Vector3.UP*(position.y-_lift)


func _ready_to_shoot() -> bool:
	return state == GameState.SHOOTING and fallen <= 0 and not menu_open and not stage_done and poles_down and _course.on_mat(_feet(),lane)


func _process(delta: float) -> void:
	_hud_time -= delta
	if is_vr_active and not _measured:
		var head := XRServer.get_tracker("head") as XRPositionalTracker
		var pose := head.get_pose("default") if head else null
		if pose and pose.has_tracking_data:
			_measured = true
			calibrate()
	if state == GameState.MENU or menu_open:
		_menu_input(delta)
	if paused:
		return
	_get_up(delta)
	_shot_time -= delta
	# Hold the clock until GO, then start it with what is left of this frame.
	var clock := maxf(0,delta-countdown)
	var before := _until_start()
	countdown = maxf(0,countdown-delta)
	if state == GameState.SHOOTING:
		wind_vector.x = _wind_base + _gusts*(.85*sin(race_time*.83) + .38*sin(race_time*2.35))
	_course.update_wind(delta, wind_vector)
	notice_time -= delta
	stun -= delta
	_go_time -= delta
	if state != GameState.MENU:
		if state != GameState.FINISHED:
			race_time += clock
			if _waiting:
				_count_down(before)
			if state == GameState.SHOOTING:
				_walk(delta)
			elif held():
				_strokes(delta)
			else:
				_ski(delta)
			_update_body(delta)
		field.tick(delta,_snapshot(),_left_hand if is_vr_active else null,_right_hand if is_vr_active else null,clock)
		if not practice:
			var news := feedback.tick(delta,field,state != GameState.FINISHED)
			if news and notice_time <= 0:
				notice = news
				notice_time = 1.9
		else:
			feedback.tick(delta,field,false)
	if is_vr_active and not menu_open:
		_controllers(delta)
	var speed := ski_velocity if state == GameState.SKIING else 0.0
	# Falling moves the view without the head, so it always narrows.
	if is_vr_active and fallen > .5:
		vignette.turned()
	vignette.tick(delta,is_vr_active and (GameSettings.value("vignette") == 1 or fallen > 0) and state != GameState.MENU,speed)
	hands.tick(delta,_camera,_left_hand,_right_hand,is_vr_active,_rifle,not poles_down)
	atmosphere.tick(delta,_camera,wind_vector,speed)
	stadium.tick(delta,_feet(),wind_vector)
	stadium.race_clock(race_time)
	snow.tick(delta,field.racers,field.views,lan.local_id,speed)
	_sfx.tick(delta,state,wind_vector,_camera.global_transform)
	if _hud_time <= 0 and state != GameState.MENU and not menu_open:
		_hud_time = .09
		stadium.scoreboard([] if practice else feedback.rows(field))
		_update_hud()


## Point, click and keep the panel up to date, over a stopped race too.
func _menu_input(delta: float) -> void:
	_update_button_hover()
	if is_vr_active:
		var pressed := _right_hand.get_float("trigger") > .65
		if pressed and not _last_trigger_pressed:
			_primary()
		_last_trigger_pressed = pressed
		_repeat_button(delta,pressed)
		if paused:
			hands.tick(delta,_camera,_left_hand,_right_hand,true,_rifle,false)
	else:
		_repeat_button(delta,Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	if state == GameState.MENU and _hud_time <= 0:
		_hud_time = .09
		stadium.scoreboard([])
	_update_hud()


## Holding a height button keeps counting.
func _repeat_button(delta: float, held_down: bool) -> void:
	if not held_down or not _hovered.begins_with("height_"):
		_repeat = -.45
		return
	_repeat += delta
	if _repeat > .07:
		_repeat = 0.0
		_change_height(1 if _hovered == "height_up" else -1)


func _change_height(step: int) -> void:
	var before := GameSettings.height()
	if before > 0:
		GameSettings.set_height(before+step)
		if is_vr_active:
			# Works lying down too, where the headset says nothing about height.
			_raise += (GameSettings.height()-before)*.01
			_set_lift()
			return
	else:
		# Start from what the headset measures.
		GameSettings.set_height(roundi((_camera.position.y+GameSettings.CROWN)*100) if is_vr_active and _camera.position.y > 1.2 else 175)
	calibrate()


## Go down in the snow. what is shown to the player.
func tumble(title: String, what: String) -> bool:
	if fallen > -MERCY or not state in [GameState.SKIING,GameState.SHOOTING]:
		return false
	fallen = TUMBLE
	heart_rate_bpm = minf(heart_rate_bpm+10,186)
	if state == GameState.SKIING:
		stun = TUMBLE
		ski_velocity = 0
		tuck.hold(0,1)
		poling.reset()
	else:
		_carry = Vector3.ZERO
		_rifle.slap(Vector2(_rng.randf_range(1.5,3),_rng.randf_range(-3,3)))
	feedback.banner(title,what,false,TUMBLE)
	_sfx.play("bump",0)
	_sfx.play("poles",-6)
	impacts.burst(_feet()-_camera.global_basis.z*Vector3(1,0,1)*.7+Vector3.UP*.05)
	_react("miss")
	if is_vr_active:
		for hand in [_left_hand,_right_hand]:
			hand.trigger_haptic_pulse("haptic",60,.9,.3,0)
	return true


func _get_up(delta: float) -> void:
	if fallen <= -MERCY:
		return
	fallen = maxf(fallen-delta,-MERCY)
	_set_lift()
	if not is_vr_active:
		_camera.rotation.z = .5*_sunk()


## Audible breaths follow the vapor. Silent with the microphone on, so speakers
## can never drive the detector.
func _breathe() -> void:
	var out := lungs.vapor > .3
	if out != _exhaling and not breath.enabled:
		var effort := clampf((heart_rate_bpm-95)/75,0,1)
		if effort > 0:
			_sfx.play("exhale" if out else "inhale",lerpf(-26,-14,effort))
	_exhaling = out


func _update_body(delta: float) -> void:
	logbook.top_speed = maxf(logbook.top_speed,ski_velocity)
	logbook.peak_bpm = maxf(logbook.peak_bpm,heart_rate_bpm)
	var last_beat := lungs.beat
	lungs.advance(delta,heart_rate_bpm,breath.live,breath.exhale)
	if lungs.beat < last_beat and heart_rate_bpm > 115:
		var volume := lerpf(-18,-5,clampf((heart_rate_bpm-115)/70,0,1))
		_sfx.play("heartbeat",volume)
	_breathe()
	var braced := not is_vr_active and _ready_to_shoot() and _rifle.drawn and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if not is_vr_active:
		_camera.fov = lerpf(_camera.fov,42 if braced else _normal_fov,1-exp(-delta*14))
		var magnification := tan(deg_to_rad(_normal_fov)*.5) / tan(deg_to_rad(_camera.fov)*.5)
		_hud.position.z = -2*magnification
	_rifle.set_motion(delta,lungs.chest,lungs.pulse,not Rules.standing(selected_mode,current_lap),braced)
	_update_assist()
	_rifle.update_pose(_camera,_left_hand,_right_hand,is_vr_active,_ready_to_shoot(),heart_rate_bpm)
	if state != GameState.FINISHED:
		fog.tick(delta,_camera,lungs.vapor,ski_velocity,wind_vector.x,field.racers,lan.local_id,race_time)


## Tell the rifle which targets are left, only when that changes.
func _update_assist() -> void:
	var left := _course.get_hits_count() if _ready_to_shoot() else 9
	if left == _assisted or not "assist_targets" in _rifle:
		return
	_assisted = left
	var open: Array[BiathlonTarget] = []
	if left < 9:
		for target in _course.targets:
			if not target.is_hit:
				open.append(target)
	_rifle.set("assist_targets",open)


func _snapshot() -> Dictionary:
	var mask := 0
	for target in _course.targets:
		if target.is_hit:
			mask |= 1 << target.target_index
	var order := Logbook.progress(current_lap,ski_progress,state == GameState.SHOOTING,logbook.shot_results.size(),penalties,leaving)
	if state == GameState.FINISHED:
		order = total_laps*1000.0
	# Say prone only when the rifle really is low. Physical posture is optional.
	var prone := _rifle.drawn and _rifle.global_position.y < .9 and not Rules.standing(selected_mode,current_lap)
	var sent := {"progress": order,"prone": prone,"fallen": fallen > .7,"pos": _feet(), "yaw": _camera.global_rotation.y, "ski": state == GameState.SKIING,
		"sights": Vector2i(_rifle.windage,_rifle.elevation),
		"gun": _rifle.global_transform, "drawn": _rifle.drawn, "hits": mask, "lap": current_lap,
		"down": poles_down, "poles": poles, "time": race_time if state == GameState.FINISHED else 0.0}
	if mischief.victim:
		sent.carry = mischief.victim
		sent.loot = mischief.loot
	return sent


func _strokes(delta: float) -> void:
	if menu_open:
		tuck.hold(0,delta)
		return
	if is_vr_active:
		if _left_hand.get_has_tracking_data() and _right_hand.get_has_tracking_data():
			_untracked = 0
			simulate_ski_push(poling.sample(_left_hand.position,_right_hand.position,_camera.transform,delta))
			tuck.track(_camera.transform,_left_hand.position,_right_hand.position,delta)
			_trip()
		else:
			_untracked += delta
			poling.lose(delta)
			strike.reset()
			tuck.hold(0,delta)
	else:
		var low := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_CTRL)
		tuck.hold(float(low),delta)
		if not low and Input.is_key_pressed(KEY_W) and ski_motion.auto_ready():
			simulate_ski_push(.86,true)


## A pole planted between the skis stops them dead.
func _trip() -> void:
	if not field.views.has(lan.local_id):
		return
	var view: Field.View = field.views[lan.local_id]
	if strike.tick([_left_hand.global_transform,_right_hand.global_transform],view.ski_pose) \
			and ski_velocity > TRIP_SPEED and stun <= 0:
		tumble("TUMBLE!","Your pole went between your skis")


func _ski(delta: float) -> void:
	_strokes(delta)
	var penalty := on_loop()
	var tangent := _course.track_direction(ski_progress,penalty)
	var right := tangent.cross(Vector3.UP)
	var heading := (-_camera.global_basis.z * Vector3(1,0,1)).normalized()
	var forward := heading.dot(tangent)
	var edging := absf(heading.dot(right))
	draft = field.drafting(_feet(),tangent,penalty)
	if ski_velocity < 3 or forward < .85:
		draft = 0
	drafting = draft > .2
	# Folding down after a push is not a tuck until the arms have come to rest.
	var low := tuck.amount if ski_motion.coasting() > .45 else 0.0
	var metres := ski_velocity*Motion.line_gain(ski_progress,lateral,penalty)*delta
	var step := _course.advance(ski_progress,lateral,heading,metres,penalty)
	ski_progress = minf(step.x,_length())
	_hold_line(step.y,delta)
	position = _course.track_position(ski_progress,lateral,penalty) + _anchor + Vector3.UP*_lift
	ski_velocity = ski_motion.glide(ski_velocity,delta,ski_progress,penalty,forward,low,edging,draft)
	_recover(delta,low)
	_sfx.glide(ski_velocity,maxf(edging,_edge_depth),drafting)
	coach.practise("tuck",low > .6 and ski_motion.grade < -2,delta,2)
	coach.practise("draft",drafting,delta,3)
	coach.practise("rhythm",ski_motion.rhythm > .7,delta,5)
	if ski_progress < _length():
		return
	if penalty:
		penalties -= 1
		_sfx.play("lap_chime", -3.0)
		if penalties == 0:
			records.learn("penalty")
		_depart()
	elif leaving:
		leaving = false
		_sfx.play("lap_chime", -3.0)
		_depart()
	elif current_lap == total_laps:
		# The last lap leads past the range to the finish.
		logbook.arrive(race_time)
		logbook.departure = race_time
		_depart()
	else:
		if heart_rate_bpm < 135:
			records.learn("ease")
		_sfx.play("lap_chime", -3.0)
		_carry = tangent*ski_velocity
		ski_velocity = 0
		_set_state(GameState.SHOOTING)


## Steer to the new line. Loose snow beside the track eases skis back instead
## of stopping them at an invisible wall, and touching skiers slide apart.
func _hold_line(target: float, delta: float) -> void:
	var side := signf(lateral)
	_edge_depth = clampf((absf(lateral)-SOFT_EDGE)/(_course.HALF_WIDTH-SOFT_EDGE),0,1)
	if _edge_depth > 0:
		var outward := (target-lateral)*side
		if outward > 0:
			target -= side*outward*_edge_depth
		target -= side*_edge_depth*1.3*delta
		ski_velocity = maxf(0,ski_velocity-_edge_depth*1.2*minf(1,ski_velocity)*delta)
	var push := field.traffic.push
	lateral = clampf(target+push*delta,-_course.HALF_WIDTH,_course.HALF_WIDTH)
	if push != 0:
		ski_velocity *= exp(-absf(push)*.12*delta)
	_edge_pulse -= delta
	if is_vr_active and _edge_pulse <= 0 and ski_velocity > 1 and maxf(_edge_depth,absf(push)) > .15:
		_edge_pulse = .14
		var hand := _right_hand if (push < 0 or (push == 0 and side > 0)) else _left_hand
		hand.trigger_haptic_pulse("haptic",55,.22,.05,0)


## Effort settles while gliding, faster in a tuck and slower on an empty reserve.
func _recover(delta: float, low: float) -> void:
	var rest := 76 + (100-ski_motion.stamina)*.14
	var easing := smoothstep(1.0,2.0,ski_motion.coasting())
	heart_rate_bpm = lerpf(heart_rate_bpm,rest,1-exp(-delta*(.10+.02*easing+.03*low+.015*draft)))


func on_loop() -> bool:
	return penalties > 0 and not leaving


## Metres on this circuit until the arch, or until the stop beside the own mat.
func _length() -> float:
	if on_loop() or leaving or current_lap == total_laps:
		return CoursePath.length(on_loop())
	return _course.stop_at(lane)


func _walk(delta: float) -> void:
	ski_motion.rest(delta)
	# Slow enough that the pulse a skier arrives with is still there to shoot with.
	heart_rate_bpm = lerpf(heart_rate_bpm,72,1-exp(-delta*.055))
	var stick := Vector2.ZERO
	if menu_open or fallen > 0:
		pass
	elif is_vr_active:
		stick = _left_hand.get_vector2("primary")
		if stick.length() < .2:
			stick = Vector2.ZERO
	else:
		stick.x = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		stick.y = float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	stick = stick.limit_length()
	var motion := Vector3(stick.x,0,-stick.y).rotated(Vector3.UP,_camera.global_rotation.y)
	if _course.on_mat(_feet(),lane):
		_carry = Vector3.ZERO
		if logbook.ready <= 0:
			logbook.ready = race_time
	# Glide to a stop out of the last stroke instead of freezing on the trail.
	position = (position + (motion*3.1+_carry)*delta).clamp(Vector3(-20,_lift,-1),Vector3(19,_lift,13))
	_carry = _carry.move_toward(Vector3.ZERO,delta*15)
	_stride += motion.length()*3.1*delta
	if _stride > .74:
		_stride = 0
		_sfx.play("step",-12)
	if stage_done and not poles_down and absf(_feet().z - _course.START.z) <= SOFT_EDGE:
		_ski_on()


## Back on the trail beside the own mat. The arch ahead leads to the penalty
## loop or the next lap, so nobody ever turns back.
func _ski_on() -> void:
	logbook.departure = race_time
	leaving = true
	lateral = _feet().z - _course.START.z
	_ride(clampf(_course.beside(_feet().x),0,CoursePath.LAP-1))


func _pole_action() -> void:
	if state != GameState.SHOOTING:
		return
	if paused or menu_open or fallen > 0:
		return
	if practice and not stage_done and poles_down:
		heart_rate_bpm = 76 if heart_rate_bpm > 105 else 166
		notice = "Race pulse" if heart_rate_bpm > 105 else "Resting pulse"
		notice_time = 1.4
		return
	if stage_done and practice:
		current_lap += 1
		_practice_stage()
		return
	if stage_done and poles_down and _feet().distance_to(_own_poles()) < 1.6:
		poles_down = false
	elif not stage_done and not poles_down and _course.on_mat(_feet(),lane):
		poles_down = true
		poles = _course.lane_position(lane) + Vector3.LEFT*.75
	else:
		return
	_sfx.play("poles",-5)


## On the snow, or in the hand of whoever took them.
func _own_poles() -> Vector3:
	return field.poles_of(lan.local_id) if field.thief_of(lan.local_id) else poles


## Pass the arch.
func _depart() -> void:
	if penalties > 0:
		_ride(0,true)
		return
	logbook.complete(race_time)
	if current_lap >= total_laps:
		_finish()
		return
	var prior := records.splits(selected_mode)
	notice = "Lap %d    %s" % [current_lap,Logbook.clock(race_time)]
	if prior.size() >= current_lap:
		notice += "    %+.1f s vs best" % (race_time-_gap-prior[current_lap-1])
	notice_time = 3.2
	current_lap += 1
	if current_lap == total_laps:
		feedback.banner("LAST LAP","Leave nothing in the tank",true)
	_react("lap")
	_ride(0,true)


func _finish() -> void:
	# A pursuit is decided on the line, but the record is the skier's own time.
	logbook.record = _record_high_score(selected_mode,race_time-_gap)
	_sfx.play("finish_horn", -2.0)
	if feedback.medal(field) != "":
		_sfx.play("medal",-5)
	_react("record" if logbook.record else "finish")
	_set_state(GameState.FINISHED)
	records.flush()


func _affected(action: String, what: Dictionary, sender: int) -> void:
	var rival: String = field.names.get(sender,"Somebody")
	match action:
		"throw":
			poles = what.landing
			notice = "%s threw your poles!" % rival
		"slap":
			_rifle.slap(what.twist)
			notice = "%s slapped your rifle!" % rival
			if is_vr_active:
				_right_hand.trigger_haptic_pulse("haptic",90,.8,.12,0)
		"shoot":
			tumble("SHOT!","%s hit you" % rival)
			return
		"tackle":
			ski_velocity *= .15
			stun = 1.25
			notice = "Tackled!"
		"windage", "elevation":
			_rifle.adjust_sights(what.clicks if action == "windage" else 0,what.clicks if action == "elevation" else 0)
			notice = "%s changed your sights!" % rival
	notice_time = 1.5
	_sfx.play("ui_click" if action in ["windage","elevation"] else "bump",-3)


func _on_rifle_fired(muzzle_pos: Vector3, direction: Vector3) -> void:
	breath.suppress(.35)
	logbook.fired(race_time)
	total_shots += 1
	incoming += 1
	_sfx.play("rifle_shot",-1.5)
	impacts.muzzle(muzzle_pos,direction,wind_vector)
	var bullet := BiathlonProjectile.new()
	_projectiles.add_child(bullet)
	bullet.hit_target.connect(_on_bullet_hit_target)
	bullet.missed.connect(_on_bullet_missed)
	bullet.hit_racer.connect(_on_bullet_hit_racer)
	bullet.racers = field.struck
	bullet.launch(muzzle_pos, direction * BiathlonRifle.MUZZLE_SPEED, wind_vector)
	if is_vr_active:
		_right_hand.trigger_haptic_pulse("haptic",120,.65,.07,0)


func _on_bullet_hit_target(target: BiathlonTarget, _hit_pos: Vector3) -> void:
	if target in _course.targets and target.register_hit():
		total_hits += 1
		logbook.shot(_hit_pos,_course.targets,true)
		_sfx.play_at("target_hit",_hit_pos,-1)
		impacts.impact(_hit_pos,true)
		_react("hit")
		if is_vr_active:
			_right_hand.trigger_haptic_pulse("haptic",220,.35,.05,0)
		_resolved()
	else:
		_on_bullet_missed(_hit_pos)


func _on_bullet_missed(_hit_pos: Vector3) -> void:
	logbook.shot(_hit_pos,_course.targets,false)
	_sfx.play_at("target_miss",_hit_pos,-5)
	impacts.impact(_hit_pos,false)
	_react("miss")
	_resolved()


## The round is spent, so the target it was meant for still costs a loop.
func _on_bullet_hit_racer(id: int, hit_pos: Vector3) -> void:
	field.act(id,"shoot",{})
	logbook.shot(hit_pos,_course.targets,false)
	logbook.last_shot = "You shot %s" % field.names.get(id,"a skier")
	_sfx.play_at("bump",hit_pos,0)
	impacts.burst(hit_pos)
	_react("miss")
	_resolved()


## Quiet enough to place a rival on the range without masking your own rifle.
func _on_rival_shot(muzzle: Vector3) -> void:
	var distance := muzzle.distance_to(_feet())
	if distance < 60:
		_sfx.play_at("rifle_shot",muzzle,-6,_rng.randf_range(.92,1.06))


## Rush of air from a skier close enough to feel. Places also change at a distance.
func _on_overtaken(rival: String) -> void:
	for id: int in field.racers:
		var pos: Vector3 = field.racers[id].pos
		if field.names[id] == rival and state == GameState.SKIING and pos.distance_to(_feet()) < 9:
			_sfx.play_at("pass",pos+Vector3.UP,-6)


## One entry point for the crowd so sound and animation stay together.
func _react(event: String) -> void:
	stadium.react(event)
	_sfx.react(event)


func _resolved() -> void:
	_shot_time = 1.5
	incoming -= 1
	if lungs.settling and logbook.shot_results.back():
		records.learn("settle")
	if incoming == 0 and _rifle.ammo_in_mag == 0:
		penalties = BiathlonCourse.TARGET_COUNT - _course.get_hits_count()
		stage_done = true
		var pace := "%.1f s on the mat   •   fastest shot %.1f s" % [logbook.finished_shooting-logbook.ready,logbook.fastest_shot]
		if penalties == 0:
			feedback.banner("CLEAN",pace,true,3)
			_sfx.play("lap_chime",-3)
			_react("clean")
		elif practice:
			feedback.banner("%d / 5" % (5-penalties),pace,true)
		else:
			feedback.banner("%d PENALTY LOOP%s" % [penalties,"" if penalties == 1 else "S"],pace,false)
		_rifle.reset_stage()


func _on_vr_button_pressed(action_name: String, left: bool) -> void:
	if action_name == "menu_button" or (left and action_name == "by_button"):
		_toggle_menu()
	elif menu_open:
		return
	elif action_name == "ax_button":
		if left:
			_pole_action()
		else:
			cycle_foveation()
	elif action_name == "by_button":
		field.contact("throw")
	elif action_name == "primary_click" and left and breath.enabled:
		_toggle_mic()


## The menu button never ends anything by itself.
func _toggle_menu() -> void:
	if menu_open:
		_close_menu()
	elif state == GameState.MENU:
		_menu_root.open("main")
	else:
		open_menu()


func _toggle_mic() -> void:
	if state != GameState.FINISHED:
		breath.set_enabled(not breath.enabled)
		notice = breath.status
		notice_time = 1.2


func _controllers(delta: float) -> void:
	# A snap turn rotates the tracking space. Strokes still use local hand deltas.
	# At the range the stick turns until the rifle needs it.
	if state == GameState.SKIING or (state == GameState.SHOOTING and not _rifle.drawn):
		var turn := _right_hand.get_vector2("primary").x
		if GameSettings.value("turning") == 1:
			if absf(turn) > .15:
				_turn(-signf(turn)*smoothstep(.15,1.0,absf(turn))*1.75*delta)
		elif absf(turn) > .75 and not _turned:
			_turn(-signf(turn)*PI/6)
			_turned = true
		elif absf(turn) < .35:
			_turned = false
	var trigger := _right_hand.get_float("trigger")
	if state == GameState.SHOOTING and _rifle.has_method("trigger_feedback"):
		_rifle.call("trigger_feedback",trigger,_right_hand)
	var pressed := trigger > .65
	if pressed and not _last_trigger_pressed:
		_primary()
	_last_trigger_pressed = pressed
	var contact := _left_hand.get_float("trigger") > .65
	if contact and not _left_trigger and fallen <= 0:
		field.contact("tackle" if state == GameState.SKIING else "slap")
	_left_trigger = contact
	_meddle(delta)


## Hands that are not holding the own rifle can reach for the rivals' things.
func _meddle(delta: float) -> void:
	mischief.begin()
	for i in 2:
		var hand := _left_hand if i == 0 else _right_hand
		var working := _rifle.drawn and (i == 1 or _rifle.supported or _rifle.manipulating() != "")
		if state != GameState.SHOOTING or fallen > 0 or working or not hand.get_is_active():
			mischief.lose(i)
			continue
		var grip := hand.get_float("grip") > .55 or hand.is_button_pressed("grip_click")
		match mischief.track(i,delta,hand.global_transform,global_transform,grip,poles_down):
			"slap":
				hand.trigger_haptic_pulse("haptic",70,.9,.08,0)
				_sfx.play("bump",-6,1.4)
			"click":
				hand.trigger_haptic_pulse("haptic",180,.35,.018,0)
				_sfx.play("ui_click",-14)
			"grab": hand.trigger_haptic_pulse("haptic",120,.4,.04,0)
			"throw": _sfx.play("pass",-8)


func _primary() -> void:
	if state == GameState.MENU or menu_open:
		var button := _raycast_button()
		if button:
			_on_menu_action(button.action_id)
	elif practice and stage_done:
		practice_wind = (practice_wind+1) % WINDS.size()
		_sfx.play("ui_click",-5)
	elif _ready_to_shoot() and not _rifle.try_fire():
		_sfx.play("dry_fire",-7)


func _unhandled_input(event: InputEvent) -> void:
	if is_vr_active:
		return
	if menu_open:
		_open_menu_input(event)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sensitivity := .0022
		if _rifle.drawn and _ready_to_shoot():
			# Slow in front of the targets, quicker when turning on a rival.
			sensitivity = .00026 if _rifle.supported else lerpf(.00055,.0018,smoothstep(.3,.7,absf(wrapf(_desktop_yaw,-PI,PI))))
		_desktop_yaw -= event.relative.x * sensitivity
		_desktop_pitch = clampf(_desktop_pitch - event.relative.y * sensitivity, -1.3, 1.3)
		_camera.rotation = Vector3(_desktop_pitch,_desktop_yaw,_camera.rotation.z)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if state != GameState.MENU and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			_primary()
	elif event is InputEventKey and event.pressed and not event.echo:
		if state == GameState.MENU:
			match event.keycode:
				KEY_1: start_race("sprint")
				KEY_2: start_race("individual")
				KEY_3: start_race("practice")
				KEY_H: _on_menu_action("host")
				KEY_J: _on_menu_action("join")
				KEY_B: _on_menu_action("bots")
				KEY_4: _on_menu_action("pursuit")
				KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT: _menu_root.navigate(event.keycode)
				KEY_ENTER, KEY_KP_ENTER when _menu_root.pages.focus != "": _on_menu_action(_menu_root.pages.focus)
				KEY_ESCAPE, KEY_BACKSPACE: _menu_root.open("main")
		elif _ready_to_shoot():
			_rifle.desktop_key(event.keycode)
		var direction := -1 if event.shift_pressed else 1
		match event.keycode:
			KEY_N: _toggle_mic()
			KEY_SPACE: simulate_ski_push()
			KEY_P: _pole_action()
			KEY_T: field.contact("tackle" if state == GameState.SKIING else "slap",direction)
			KEY_X: field.contact("throw",direction)
			KEY_C: field.contact("windage",direction)
			KEY_V: field.contact("elevation",direction)
			KEY_F: cycle_foveation()
			KEY_R: _restart()
			KEY_M, KEY_ESCAPE: open_menu()


func _restart() -> void:
	if not lan.connected and state != GameState.MENU:
		start_race(selected_mode)


func _open_menu_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_primary()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT: _menu_root.navigate(event.keycode)
			KEY_ENTER, KEY_KP_ENTER when _menu_root.pages.focus != "": _on_menu_action(_menu_root.pages.focus)
			KEY_ESCAPE when _menu_root.pages.page != "pause": _menu_root.open("pause")
			KEY_M, KEY_ESCAPE: _close_menu()
			KEY_R: _restart()


func _raycast_button() -> DiegeticButton:
	var origin := _right_hand.global_position if is_vr_active else _camera.global_position
	var dir := -_right_hand.global_basis.z if is_vr_active else _camera.project_ray_normal(get_viewport().get_mouse_position())
	var space_state := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 20.0)
	query.collision_mask = 2
	var res := space_state.intersect_ray(query)
	if not res.is_empty() and res["collider"] is DiegeticButton:
		return res["collider"] as DiegeticButton
	return null


func _update_button_hover() -> void:
	var button := _raycast_button()
	var hovered := button.action_id if button else ""
	if is_vr_active:
		_menu_root.aim(_right_hand)
		if hovered != _hovered and hovered != "":
			_right_hand.trigger_haptic_pulse("haptic",190,.22,.018,0)
	if hovered != _hovered and hovered != "":
		_sfx.play("ui_hover",-14)
	_hovered = hovered


func _build_hud() -> void:
	_camera.add_child(_hud)
	_hud.build(false)
	_hud.position.z = -2
	# The numbers behind the strings, so the display can size and color each one.
	_hud.source = func() -> Dictionary: return {"speed": ski_velocity,"bpm": heart_rate_bpm,"time": race_time,
		"penalties": penalties,"loop": on_loop(),"togo": _length()-ski_progress if penalties == 0 and not leaving else 0.0, "finish": current_lap == total_laps,
		"stamina": ski_motion.stamina,"grade": ski_motion.grade,"cadence": ski_motion.cadence,"rhythm": ski_motion.rhythm,
		"drafting": drafting,"beat": lungs.beat,"breath_phase": lungs.phase,"wind": wind_vector.x,"ammo": _rifle.ammo_in_mag,
		"mask": _course.targets.reduce(func(sum: int, t: BiathlonTarget) -> int: return sum | int(t.is_hit) << t.target_index,0),
		"standing": _course.targets[0].disk_radius > .23,"hits": total_hits,"shots": total_shots,"streak": logbook.best_chain,
		"top_speed": logbook.top_speed,"peak_bpm": logbook.peak_bpm,"strokes": logbook.strokes,"previous_best": logbook.previous_best}


func _build_menu() -> void:
	add_child(_menu_root)
	_menu_root.transform = Transform3D(Basis(Vector3.UP,.16),Vector3(-1.42,1.6,-3.05))
	_menu_root.build(true)
	_menu_root.add_pointer()
	# A stationary skier beside the menu gives a sense of controller/body scale.
	var skier := Field.View.new()
	_menu_root.add_child(skier)
	skier.build(1,false)
	skier.display({"pos": _menu_root.transform.affine_inverse()*Vector3(1.24,.025,-2.88), "yaw": 2.45-_menu_root.rotation.y,
		"drawn": false, "ski": false, "down": false, "label": ""},0)
	skier.tag.hide()
	_companion = skier
	for page: String in Display.Menu.PAGES:
		var rects := Display.Menu.rects(page)
		for id: String in rects:
			var btn := DiegeticButton.new()
			btn.setup(id,rects[id],Display.Menu.SIZE,Display.Menu.SCALE,page)
			_menu_root.add_button(btn)


func _on_menu_action(id: String) -> void:
	if _menu_root.is_locked(id):
		_sfx.play("dry_fire",-10)
		return
	_menu_root.pages.press(id)
	_sfx.play("ui_click",-3)
	if id == "opt_height":
		# Off, or a first guess to adjust from.
		if GameSettings.height() > 0:
			GameSettings.set_height(0)
			calibrate()
		else:
			_change_height(0)
		return
	if id.begins_with("height_"):
		_change_height(1 if id == "height_up" else -1)
		return
	if id.begins_with("opt_"):
		GameSettings.cycle(id.trim_prefix("opt_"))
		_apply_settings()
		return
	match id:
		"sprint","individual","pursuit","practice": start_race(id)
		"settings","help": _menu_root.open(id)
		"back": _menu_root.open("pause" if menu_open else "main")
		"resume": _close_menu()
		"restart": _restart()
		"quit": return_to_menu()
		"mic": _toggle_mic()
		"bots":
			if not lan.connected or lan.is_host:
				bot_count = (bot_count+1) % (7-lan.ids.size())
		"host":
			if not lan.connected and not lan.busy:
				lan.host()
		"join": lan.join_first()
		"leave": return_to_menu()


func _bearing(direction: Vector3, tolerance := 10.0) -> String:
	var forward := -_camera.global_basis.z * Vector3(1,0,1)
	var angle := rad_to_deg(forward.signed_angle_to(direction,Vector3.UP))
	if absf(angle) < tolerance:
		return "↑"
	return ("← " if angle > 0 else "→ ") + "%.0f°" % absf(angle)


func _towards(point: Vector3) -> String:
	var d := point - _feet()
	return " %.1f m  %s" % [d.length(),_bearing(d)]


func _range_prompt() -> String:
	var key := "X" if is_vr_active else "P"
	if stage_done:
		if practice:
			return "%d / 5   •   [%s] Next set   •   [%s] Wind: %s   •   %s for menu" % [_course.get_hits_count(),key,
				"Trigger" if is_vr_active else "Click",WINDS[practice_wind][0],"Y" if is_vr_active else "M"]
		if poles_down:
			var thief := field.thief_of(lan.local_id)
			if thief:
				return "%s has your poles! [%s] %s" % [field.names[thief],key,_towards(_own_poles())]
			return "Collect poles [%s] %s" % [key,_towards(poles)]
		var ahead := _course.track_position(minf(_course.beside(_feet().x)+2,399),1.5-SOFT_EDGE)
		return "Step onto the trail %s   •   %d penalty loop%s" % [_towards(ahead),penalties,"" if penalties == 1 else "s"]
	if not _course.on_mat(_feet(),lane):
		return "Go to mat %02d %s   •   %s" % [lane+1,_towards(_course.lane_position(lane)),"Left stick" if is_vr_active else "WASD"]
	if not poles_down:
		return "[%s] Set down poles" % key
	if practice and not _rifle.drawn:
		return _rifle.hint(is_vr_active) + "   •   [%s] Change pulse" % key
	return _rifle.hint(is_vr_active)


func _update_hud() -> void:
	if state == GameState.MENU or menu_open:
		if state == GameState.MENU:
			bot_count = mini(bot_count,6-lan.ids.size())
		# Only the host picks a race. Practice is offline.
		var locked := []
		if lan.busy or lan.connected:
			locked.append("practice")
		if lan.busy or (lan.connected and not lan.is_host):
			locked.append_array(["sprint","individual","pursuit","bots","opt_difficulty"])
		if menu_open:
			# The rivals already have their level.
			locked.append("opt_difficulty")
			if lan.connected:
				locked.append("restart")
		var bests := [best_sprint_time,best_individual_time,best_pursuit_time]
		_menu_root.update_panel({"mic": _mic_status(), "enabled": breath.enabled,"hover": _hovered,"bots": bot_count,
			"best": bests.map(func(time: float) -> String: return Logbook.clock(time) if time > 0 else "—"),
			"status": lan.status,"racers": lan.ids.size(),"connected": lan.connected,"host": lan.is_host,"busy": lan.busy,
			"locked": locked,"vr": is_vr_active,"options": GameSettings.values.duplicate(),
			"mic_level": roundi(breath.exhale * 10),
			"racing": menu_open,"stopped": paused,"finished": state == GameState.FINISHED,"clock": Logbook.clock(race_time) if menu_open else "",
			"lap": "Practice range" if practice else "Lap %d of %d" % [mini(current_lap,total_laps),total_laps]})
		return
	_hud.position.y = .68
	if state == GameState.FINISHED:
		_update_results()
		return
	var info := {"place": "TRAINING" if practice else "P%d / %d" % [field.place(),maxi(1,field.racers.size())],
		"source": _mic_status() if breath.enabled else "Auto breath"}
	if state == GameState.SKIING:
		_skiing_info(info)
	else:
		_range_info(info)
	if not practice:
		info.gaps = feedback.gaps(field)
		info.map = feedback.map(field)
	if not feedback.splash.is_empty():
		info.splash = feedback.splash
	if notice_time > 0:
		info.hint = notice
	if is_vr_active and _untracked > .8:
		info.hint = "Hold both controllers in view"
	info.alert = notice_time > 0 or penalties > 0
	_hud.update_panel(info)


func _update_results() -> void:
	_hud.position = Vector3(0,0,-2)
	var summary := "%s    •    %d / %d hits" % [Logbook.clock(race_time),total_hits,total_shots]
	if logbook.previous_best > 0:
		summary += "    •    %+.1f s vs best" % (race_time-_gap-logbook.previous_best)
	var details := "%.1f m/s peak    •    %.0f bpm peak    •    fastest shot %.1f s    •    %d hit streak" % [
		logbook.top_speed,logbook.peak_bpm,logbook.fastest_shot,logbook.best_chain]
	_hud.update_panel({"title": "PERSONAL BEST" if logbook.record else "FINISH", "caption": summary, "rows": logbook.rows,"details":details,
		"results": field.standings(), "results_rows": feedback.rows(field), "medal": feedback.medal(field),
		"prompt": "%s for menu" % ("Y" if is_vr_active else "M")})


func _skiing_info(info: Dictionary) -> void:
	info.telemetry = "%d%% energy    %+.0f%%    %.0f spm" % [ski_motion.stamina,ski_motion.grade,ski_motion.cadence]
	if _edge_depth > .3:
		info.telemetry += "   Loose snow"
	elif drafting:
		info.telemetry += "   Draft -%d%% drag" % roundi(ski_motion.DRAFT_SAVING*100*draft)
	elif tuck.amount > .5:
		info.telemetry += "   Tuck"
	elif ski_motion.rhythm > .7:
		info.telemetry += "   Sync"
	info.title = "PENALTY ×%d" % penalties if penalties else "LAP   %d / %d" % [mini(current_lap+int(leaving),total_laps),total_laps]
	info.stats = "%.0f m    %.1f m/s    %.0f bpm    %.1f s" % [ski_progress,ski_velocity,heart_rate_bpm,race_time]
	info.progress = ski_progress/CoursePath.length(on_loop())
	info.hint = field.contact_hint(is_vr_active)
	info.prompt = ""
	if held():
		var left := _until_start()
		if left <= 3:
			info.countdown = str(ceili(left))
		info.prompt = "You start in %d s" % ceili(left) if left > START_DELAY else ("Push on GO" if is_vr_active else "Tap Space on GO, then hold W")
		info.hint = _rival_to_watch()
		return
	if _go_time > 0:
		info.countdown = "GO"
	# Look a little ahead, where the skis have to point next.
	var direction := _bearing(_course.track_direction(ski_progress+ski_velocity*.4,on_loop()),20)
	if leaving and direction == "↑":
		info.prompt = "Penalty loop on the right after the arch" if penalties else ""
	elif direction != "↑":
		info.prompt = direction
	elif ski_progress < 1 and ski_velocity < 1:
		info.prompt = "Sweep both hands back together" if is_vr_active else "Hold W to ski   •   Mouse to steer"
	else:
		info.prompt = coach.skiing(is_vr_active,{"penalty": penalties > 0,"to_range": INF if current_lap == total_laps else _length()-ski_progress,
			"grade": ski_motion.grade,"follow": field.traffic.follow})


func _rival_to_watch() -> String:
	var order := field.ranking()
	order.erase(lan.local_id)
	if order.is_empty():
		return ""
	var title: String = field.names[order[0]]
	var athlete := Athletes.named(title)
	return "Watch %s: %s" % [title,athlete.trait] if athlete.name == title else ""


func _range_info(info: Dictionary) -> void:
	info.telemetry = "%.0f bpm    %s    %d hit streak" % [heart_rate_bpm,Logbook.clock(race_time),logbook.chain]
	if logbook.rhythm > 0:
		info.telemetry += "    %.1f s / shot" % logbook.rhythm
	info.settling = lungs.settling
	info.phase = "Settled" if lungs.settling else ("Exhaling" if lungs.vapor > .1 else "Inhaling")
	info.breath = lungs.chest
	info.practice = practice
	info.impacts = logbook.impacts.duplicate()
	info.rounds = logbook.shot_results.duplicate()
	info.title = "MAT   %02d" % (lane+1)
	info.stats = "%s    %d hits    %d rounds    %+.1f m/s" % ["Standing" if Rules.standing(selected_mode,current_lap) else "Prone",
		_course.get_hits_count(),_rifle.ammo_in_mag,wind_vector.x]
	info.progress = _course.get_hits_count()/5.0
	info.prompt = _range_prompt()
	info.hint = field.contact_hint(is_vr_active)
	if practice and stage_done:
		info.hint = "Set %d   •   Session %d / %d   •   %d%%" % [current_lap,logbook.shots_hit,logbook.shots_taken,
			roundi(100.0*logbook.shots_hit/maxi(1,logbook.shots_taken))]
	elif (_shot_time > 0 or practice) and not logbook.last_shot.is_empty():
		info.hint = logbook.last_shot
	elif _rifle.drawn and not is_vr_active and not _rifle.supported and info.hint.is_empty():
		info.hint = "Hold right mouse to brace"
	elif _rifle.can_fire() and info.hint.is_empty():
		info.hint = coach.aiming(lungs.settling)


func _mic_status() -> String:
	if not breath.enabled:
		return "Off"
	if breath.live and breath.rate > 0:
		return "Mic   %.0f / min" % breath.rate
	return breath.status


func _load_high_scores() -> void:
	records.load_file(score_path)
	_refresh_bests()


func _refresh_bests() -> void:
	best_sprint_time = records.best("sprint")
	best_individual_time = records.best("individual")
	best_pursuit_time = records.best("pursuit")


func _record_high_score(mode: String, total_seconds: float) -> bool:
	var checkpoints := []
	for row in logbook.rows:
		checkpoints.append(row.elapsed-_gap)
	var better := records.submit(mode,total_seconds,checkpoints)
	_refresh_bests()
	return better
