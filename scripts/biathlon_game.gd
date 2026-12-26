class_name BiathlonGame
extends XROrigin3D
## Main OpenXR / Desktop bootstrap and Biathlon VR race loop.
## Supports Windows PCVR (x86_64) and Valve Steam Frame (Linux ARM64).

enum GameState { MENU, SKIING, SHOOTING, FINISHED }

var score_path := "user://biathlon_circuit_times.cfg"
const SPRINT_LAPS := 2
const INDIVIDUAL_LAPS := 4
const Field = preload("res://scripts/race_field.gd")
const Network = preload("res://scripts/lan_session.gd")
var lan := Network.new()
var field := Field.new()
var poling := DoublePoling.new()
const Logbook = preload("res://scripts/race_log.gd")
const Respiration = preload("res://scripts/respiration.gd")
var logbook := Logbook.new()
var lungs := Respiration.new()
var breath := preload("res://scripts/breath_sensor.gd").new()
var fog := preload("res://scripts/condensation.gd").new()
var ski_motion := preload("res://scripts/ski_motion.gd").new()
var drafting := false
var practice := false
var _wind_base := 0.0
var _normal_fov := 75.0
var _shot_time := 0.0
var records := ConfigFile.new()
var bot_count := 0
var lane := 0
var lateral := 0.0
var penalties := 0
var poles_down := false
var poles := Vector3.ZERO
var stage_done := false
var incoming := 0
var stun := 0.0
var notice := ""
var notice_time := 0.0
var _left_trigger := false
var _turned := false
var _last_hand := Vector3.ZERO
var _last_hand_valid := false
var _projectiles := Node3D.new()

var xr_interface: OpenXRInterface
var is_vr_active: bool = false
var foveation_level: int = 0

var state: GameState = GameState.MENU
var selected_mode: String = "sprint"  # "sprint" or "individual"
var total_laps: int = SPRINT_LAPS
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
	add_child(breath)
	add_child(fog)
	_sfx = BiathlonSoundFX.new()
	add_child(_sfx)

	_course = BiathlonCourse.new()
	add_child(_course)

	_rifle = BiathlonRifle.new()
	_rifle.fired.connect(_on_rifle_fired)
	_rifle.cycled.connect(func(): _sfx.play("bolt_cycle", -8.0))
	add_child(_rifle)
	add_child(_projectiles)
	_projectiles.top_level = true
	lan.name = "Session"
	add_child(lan)
	lan.race_started.connect(_begin)
	lan.disconnected.connect(_menu)
	add_child(field)
	field.setup(lan, _course)
	field.affected.connect(_affected)

	_init_openxr()
	_build_hud()
	_build_menu()
	_menu()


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
			lan.start_race(mode, bot_count)
	else:
		_begin(mode, bot_count, [1])


func _begin(mode: String, count: int, ids: Array) -> void:
	_clear_shots()
	selected_mode = mode
	practice = mode == "practice"
	ski_velocity = 0
	ski_progress = 0
	ski_motion.reset()
	logbook = Logbook.new()
	logbook.previous_best = best_sprint_time if mode == "sprint" else best_individual_time
	lungs = Respiration.new()
	fog.clear()
	_shot_time = 0
	_wind_base = 1.2
	drafting = false
	total_laps = SPRINT_LAPS if mode == "sprint" else INDIVIDUAL_LAPS
	current_lap = 1
	heart_rate_bpm = 78.0
	race_time = 0
	total_hits = 0
	total_shots = 0
	penalties = 0
	stun = 0
	notice_time = 0
	poles_down = false
	stage_done = false
	field.grid(ids,count)
	lane = field.lanes[lan.local_id]
	lateral = field.offset(lan.local_id)
	_course.select_lane(lane)
	_course.reset_targets(false)
	_rifle.reset_stage(true)
	_sfx.play("start_beep", -2.0)
	if is_vr_active:
		rotation.y = -PI/2 - _camera.rotation.y
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_camera.position.y = 1.55
		_desktop_yaw = -PI/2
		_desktop_pitch = 0
		_camera.rotation = Vector3(0,_desktop_yaw,0)
	if practice:
		_practice_stage()
	else:
		_start_loop()


func _practice_stage() -> void:
	position = _course.lane_position(lane)
	if is_vr_active:
		rotation.y = -_camera.rotation.y
	else:
		_desktop_yaw = 0
		_desktop_pitch = 0
		_camera.rotation = Vector3.ZERO
	penalties = 0
	_set_state(GameState.SHOOTING)
	_pole_action()


func _start_loop() -> void:
	ski_velocity = 0
	ski_progress = 0
	position = _course.track_position(0,lateral)
	poling.reset()
	_set_state(GameState.SKIING)


func return_to_menu() -> void:
	lan.leave()
	_menu()


func _menu() -> void:
	_clear_shots()
	field.clear()
	breath.set_enabled(false)
	fog.clear()
	practice = false
	rotation.y = 0
	position = _course.track_position(_course.LAP_DISTANCE*.75,.7)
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


func simulate_ski_push(intensity: float = 1.0, automatic := false) -> void:
	if state != GameState.SKIING or stun > 0 or intensity <= 0:
		return
	var gain := ski_motion.stroke(intensity,automatic)
	if gain.x <= 0:
		return
	logbook.strokes += 1
	ski_velocity = minf(ski_velocity + gain.x, ski_motion.MAX_SPEED)
	heart_rate_bpm = minf(heart_rate_bpm + gain.y, 186.0)
	if is_vr_active:
		for hand in [_left_hand,_right_hand]:
			hand.trigger_haptic_pulse("haptic",80,minf(gain.x*.08,.45),.035,0)
	_sfx.play("ski_push", -6.0, _rng.randf_range(0.92, 1.08))


func _set_state(new_state: GameState) -> void:
	state = new_state
	_sfx.glide(0,0,false)
	_menu_root.visible = state == GameState.MENU
	_hud.visible = not _menu_root.visible
	_rifle.visible = state in [GameState.SKIING,GameState.SHOOTING]
	if state == GameState.SHOOTING:
		_course.reset_targets(current_lap % 2 == 0)
		_rifle.reset_stage()
		stage_done = false
		poles_down = false
		logbook.arrive(race_time)
		_shot_time = 0
		_wind_base = [1.2,-2.8,3.7,-1.9][(current_lap-1)%4]
		wind_vector = Vector3(_wind_base,0,0)
	elif state == GameState.FINISHED:
		breath.set_enabled(false)
		fog.clear()
	_update_hud()


func _feet() -> Vector3:
	return _camera.global_position * Vector3(1,0,1) + Vector3.UP*position.y


func _ready_to_shoot() -> bool:
	return state == GameState.SHOOTING and not stage_done and poles_down and _course.on_mat(_feet(),lane)


func _process(delta: float) -> void:
	_shot_time -= delta
	if state == GameState.SHOOTING:
		wind_vector.x = _wind_base + .85*sin(race_time*.83) + .38*sin(race_time*2.35)
	_course.update_wind(delta, wind_vector)
	notice_time -= delta
	stun -= delta
	if state == GameState.MENU:
		_update_button_hover()
	else:
		if state != GameState.FINISHED:
			race_time += delta
			if state == GameState.SKIING:
				_ski(delta)
			else:
				_walk(delta)
			_update_body(delta)
		field.tick(delta,_snapshot(),total_laps,_left_hand if is_vr_active else null,_right_hand if is_vr_active else null)
	if is_vr_active:
		_controllers(delta)
	_hud_time -= delta
	if _hud_time <= 0 or state == GameState.MENU:
		_hud_time = .09
		_update_hud()


func _update_body(delta: float) -> void:
	logbook.top_speed = maxf(logbook.top_speed,ski_velocity)
	logbook.peak_bpm = maxf(logbook.peak_bpm,heart_rate_bpm)
	var last_beat := lungs.beat
	lungs.advance(delta,heart_rate_bpm,breath.live,breath.exhale)
	if lungs.beat < last_beat and heart_rate_bpm > 115:
		var volume := lerpf(-18,-5,clampf((heart_rate_bpm-115)/70,0,1))
		_sfx.play("heartbeat",volume)
	var braced := not is_vr_active and _ready_to_shoot() and _rifle.drawn and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if not is_vr_active:
		_camera.fov = lerpf(_camera.fov,42 if braced else _normal_fov,1-exp(-delta*14))
		var magnification := tan(deg_to_rad(_normal_fov)*.5) / tan(deg_to_rad(_camera.fov)*.5)
		_hud.position.z = -2*magnification
	_rifle.set_motion(delta,lungs.chest,lungs.pulse,current_lap%2==1,braced)
	_rifle.update_pose(_camera,_left_hand,_right_hand,is_vr_active,_ready_to_shoot(),heart_rate_bpm)
	if state != GameState.FINISHED:
		fog.tick(delta,_camera,lungs.vapor,ski_velocity,wind_vector.x,field.racers,lan.local_id,race_time)


func _snapshot() -> Dictionary:
	var mask := 0
	for target in _course.targets:
		if target.is_hit:
			mask |= 1 << target.target_index
	var order := Logbook.progress(current_lap,ski_progress,state == GameState.SHOOTING,logbook.shot_results.size(),penalties)
	return {"progress": order,"pos": _feet(), "yaw": _camera.global_rotation.y, "ski": state == GameState.SKIING,
		"sights": Vector2i(_rifle.windage,_rifle.elevation),
		"gun": _rifle.global_transform, "drawn": _rifle.drawn, "hits": mask, "lap": current_lap,
		"down": poles_down, "poles": poles, "time": race_time if state == GameState.FINISHED else 0.0}


func _ski(delta: float) -> void:
	if is_vr_active:
		if _left_hand.get_has_tracking_data() and _right_hand.get_has_tracking_data():
			simulate_ski_push(poling.sample(_left_hand.position,_right_hand.position,_camera.transform,delta))
		else:
			poling.reset()
	elif Input.is_key_pressed(KEY_W) and ski_motion.auto_ready():
		simulate_ski_push(.86,true)
	var tangent := _course.track_direction(ski_progress,penalties>0)
	var heading := (-_camera.global_basis.z * Vector3(1,0,1)).normalized()
	drafting = ski_velocity > 3 and heading.dot(tangent) > .85 and field.drafting(_feet(),tangent,penalties>0)
	var step := _course.advance(ski_progress,lateral,-_camera.global_basis.z,ski_velocity*delta,penalties>0)
	ski_progress = step.x
	lateral = step.y
	position = _course.track_position(ski_progress,lateral,penalties>0)
	ski_velocity = ski_motion.glide(ski_velocity,delta,ski_progress,penalties>0,heading.dot(tangent))
	if drafting:
		ski_velocity = minf(ski_motion.MAX_SPEED,ski_velocity+.005*ski_velocity*ski_velocity*delta)
	heart_rate_bpm = lerpf(heart_rate_bpm,76,1-exp(-delta*.10))
	_sfx.glide(ski_velocity,absf(heading.dot(tangent.cross(Vector3.UP))),drafting)
	if ski_progress >= _length():
		ski_velocity = 0
		_sfx.play("lap_chime", -3.0)
		if penalties > 0:
			penalties -= 1
			_depart()
		else:
			_set_state(GameState.SHOOTING)


func _length() -> float:
	return _course.PENALTY_DISTANCE if penalties else _course.LAP_DISTANCE


func _walk(delta: float) -> void:
	ski_motion.rest(delta)
	heart_rate_bpm = lerpf(heart_rate_bpm,72,1-exp(-delta*.15))
	var stick := Vector2.ZERO
	if is_vr_active:
		stick = _left_hand.get_vector2("primary")
		if stick.length() < .2:
			stick = Vector2.ZERO
	else:
		stick.x = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		stick.y = float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	stick = stick.limit_length()
	var motion := Vector3(stick.x,0,-stick.y).rotated(Vector3.UP,_camera.global_rotation.y)
	position = (position + motion*delta*3.1).clamp(Vector3(-17,0,-1),Vector3(17,0,13))
	if stage_done and not poles_down and absf(_feet().x) < 1 and absf(_feet().z - _course.START.z) <= 4.5:
		logbook.departure = race_time
		lateral = _feet().z - _course.START.z
		_depart()


func _pole_action() -> void:
	if state != GameState.SHOOTING:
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
	if stage_done and poles_down and _feet().distance_to(poles) < 1.6:
		poles_down = false
	elif not stage_done and not poles_down and _course.on_mat(_feet(),lane):
		poles_down = true
		poles = _course.lane_position(lane) + Vector3.LEFT*.75
	else:
		return
	_sfx.play("ui_click",-3)


func _depart() -> void:
	if penalties > 0:
		_start_loop()
		return
	logbook.complete(race_time)
	var prior: Array = records.get_value("splits",selected_mode,[])
	if current_lap < total_laps:
		notice = "Lap %d    %s" % [current_lap,Logbook.clock(race_time)]
		if prior.size() >= current_lap:
			notice += "    %+.1f s vs best" % (race_time-prior[current_lap-1])
		notice_time = 3.2
	if current_lap >= total_laps:
		logbook.record = logbook.previous_best <= 0 or race_time < logbook.previous_best
		_record_high_score(selected_mode, race_time)
		_sfx.play("finish_horn", -2.0)
		_set_state(GameState.FINISHED)
	else:
		current_lap += 1
		_start_loop()


func _affected(action: String, landing: Vector3, direction: int) -> void:
	match action:
		"throw":
			poles = landing
			notice = "Poles thrown!"
		"slap":
			_rifle.slap(direction)
			notice = "Rifle slapped!"
		"tackle":
			ski_velocity *= .15
			stun = 1.25
			notice = "Tackled!"
		"windage", "elevation":
			_rifle.adjust_sights(direction*4 if action == "windage" else 0,direction*4 if action == "elevation" else 0)
			notice = "Sights changed!"
	notice_time = 1.5
	_sfx.play("target_miss",-5)


func _on_rifle_fired(muzzle_pos: Vector3, direction: Vector3) -> void:
	breath.suppress(.35)
	total_shots += 1
	incoming += 1
	_sfx.play("rifle_shot",-1.5)
	var bullet := BiathlonProjectile.new()
	_projectiles.add_child(bullet)
	bullet.hit_target.connect(_on_bullet_hit_target)
	bullet.missed.connect(_on_bullet_missed)
	bullet.launch(muzzle_pos, direction * BiathlonRifle.MUZZLE_SPEED, wind_vector)
	if is_vr_active:
		_right_hand.trigger_haptic_pulse("haptic",120,.65,.07,0)


func _on_bullet_hit_target(target: BiathlonTarget, _hit_pos: Vector3) -> void:
	if target in _course.targets and target.register_hit():
		total_hits += 1
		logbook.shot(_hit_pos,_course.targets,true)
		_sfx.play("target_hit",-1)
		if is_vr_active:
			_right_hand.trigger_haptic_pulse("haptic",220,.35,.05,0)
		_resolved()
	else:
		_on_bullet_missed(_hit_pos)


func _on_bullet_missed(_hit_pos: Vector3) -> void:
	logbook.shot(_hit_pos,_course.targets,false)
	_sfx.play("target_miss",-5)
	_resolved()


func _resolved() -> void:
	_shot_time = 1.5
	incoming -= 1
	if incoming == 0 and _rifle.ammo_in_mag == 0:
		penalties = BiathlonCourse.TARGET_COUNT - _course.get_hits_count()
		stage_done = true
		if penalties == 0:
			_sfx.play("lap_chime",-3)
		_rifle.reset_stage()


func _on_vr_button_pressed(action_name: String, left: bool) -> void:
	if action_name == "menu_button" or (left and action_name == "by_button"):
		return_to_menu()
	elif action_name == "ax_button":
		if left:
			_pole_action()
		else:
			cycle_foveation()
	elif action_name == "by_button":
		field.contact("throw")
	elif action_name == "primary_click" and left and breath.enabled:
		_toggle_mic()


func _toggle_mic() -> void:
	if state != GameState.FINISHED:
		breath.set_enabled(not breath.enabled)
		notice = breath.status
		notice_time = 1.2


func _controllers(delta: float) -> void:
	# A snap turn rotates the tracking space. Strokes still use local hand deltas.
	if state == GameState.SKIING:
		var turn := _right_hand.get_vector2("primary").x
		if absf(turn) > .75 and not _turned:
			rotate_y(-signf(turn)*PI/6)
			_turned = true
		elif absf(turn) < .35:
			_turned = false
	var pressed := _right_hand.get_float("trigger") > .65
	if pressed and not _last_trigger_pressed:
		_primary()
	_last_trigger_pressed = pressed
	var contact := _left_hand.get_float("trigger") > .65
	if contact and not _left_trigger:
		var stick := _right_hand.get_vector2("primary")
		if state == GameState.SKIING:
			field.contact("tackle")
		elif state == GameState.SHOOTING:
			if stick.length() < .5:
				field.contact("slap")
			elif absf(stick.x) > absf(stick.y):
				field.contact("windage",int(signf(stick.x)))
			else:
				field.contact("elevation",int(signf(stick.y)))
	_left_trigger = contact
	if state == GameState.SHOOTING and _left_hand.get_is_active():
		var sweep := _left_hand.position - _last_hand
		if _last_hand_valid and sweep.length() > 1.7*delta:
			field.contact("slap",-1 if sweep.x < 0 else 1,_left_hand.global_position)
		_last_hand = _left_hand.position
		_last_hand_valid = true
	else:
		_last_hand_valid = false


func _primary() -> void:
	if state == GameState.MENU:
		var button := _raycast_button()
		if button:
			_on_menu_action(button.action_id)
	elif _ready_to_shoot() and not _rifle.try_fire():
		_sfx.play("dry_fire",-7)


func _unhandled_input(event: InputEvent) -> void:
	if is_vr_active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sensitivity := (.00026 if _rifle.supported else .00055) if _rifle.drawn and _ready_to_shoot() else .0022
		_desktop_yaw -= event.relative.x * sensitivity
		_desktop_pitch = clampf(_desktop_pitch - event.relative.y * sensitivity, -1.3, 1.3)
		_camera.rotation = Vector3(_desktop_pitch,_desktop_yaw,0)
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
			KEY_M: return_to_menu()
			KEY_R:
				if not lan.connected and state != GameState.MENU:
					start_race(selected_mode)
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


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
	var hovered := _raycast_button()
	_hovered = hovered.action_id if hovered else ""


func _build_hud() -> void:
	_camera.add_child(_hud)
	_hud.build(false)
	_hud.position.z = -2


func _build_menu() -> void:
	add_child(_menu_root)
	_menu_root.position = Vector3(-1.22,1.68,-3.1)
	_menu_root.build(true)
	# A stationary skier beside the menu gives a sense of controller/body scale.
	var skier := Field.View.new()
	_menu_root.add_child(skier)
	skier.build(1,false)
	skier.display({"pos": Vector3(2.46,.025-_menu_root.position.y,.22), "yaw": 2.45,
		"drawn": false, "ski": false, "down": false, "label": ""},0)
	skier.tag.hide()
	for id in Display.BUTTONS:
		var btn := DiegeticButton.new()
		btn.setup(id,Display.BUTTONS[id],Display.MENU_SIZE,Display.MENU_SCALE)
		_menu_root.add_child(btn)


func _on_menu_action(id: String) -> void:
	_sfx.play("ui_click",-3)
	match id:
		"sprint","individual","practice": start_race(id)
		"mic": _toggle_mic()
		"bots":
			if not lan.connected or lan.is_host:
				bot_count = (bot_count+1) % (7-lan.ids.size())
		"host":
			if not lan.connected and not lan.busy:
				lan.host()
		"join": lan.join_first()
		"leave": return_to_menu()


func _bearing(direction: Vector3) -> String:
	var forward := -_camera.global_basis.z * Vector3(1,0,1)
	var angle := rad_to_deg(forward.signed_angle_to(direction,Vector3.UP))
	if absf(angle) < 10:
		return "↑"
	return ("← " if angle > 0 else "→ ") + "%.0f°" % absf(angle)


func _towards(point: Vector3) -> String:
	var d := point - _feet()
	return " %.1f m  %s" % [d.length(),_bearing(d)]


func _range_prompt() -> String:
	var key := "X" if is_vr_active else "P"
	if stage_done:
		if practice:
			return "%d / 5   •   [%s] Next set   •   %s to exit" % [_course.get_hits_count(),key,"Y" if is_vr_active else "M"]
		if poles_down:
			return "Collect poles [%s] %s" % [key,_towards(poles)]
		var gate := _course.START + Vector3.BACK*clampf(_feet().z-_course.START.z,-4,4)
		return "Return to arch %s   •   %d penalty loops" % [_towards(gate),penalties]
	if not _course.on_mat(_feet(),lane):
		return "Go to mat %02d %s   •   %s" % [lane+1,_towards(_course.lane_position(lane)),"Left stick" if is_vr_active else "WASD"]
	if not poles_down:
		return "[%s] Set down poles" % key
	if practice and not _rifle.drawn:
		return _rifle.hint(is_vr_active) + "   •   [%s] Change pulse" % key
	return _rifle.hint(is_vr_active)


func _update_hud() -> void:
	if state == GameState.MENU:
		bot_count = mini(bot_count,6-lan.ids.size())
		var option := "—" if lan.connected and not lan.is_host else "%d    +" % bot_count
		var sprint := "—" if best_sprint_time <= 0 else "%.1f s" % best_sprint_time
		var individual := "—" if best_individual_time <= 0 else "%.1f s" % best_individual_time
		_menu_root.update_panel({"mic": _mic_status(), "enabled": breath.enabled,"hover": _hovered,"bots": option,"best": [sprint,individual],
			"status": "%s    /    %d of 6 racers" % [lan.status,lan.ids.size()],
			"mic_level": roundi(breath.exhale * 10)})
		return
	_hud.position.y = .68
	if state == GameState.FINISHED:
		_hud.position = Vector3(0,0,-2)
		var title := "PERSONAL BEST" if logbook.record else "FINISH"
		var summary := "%s    •    %d / %d hits" % [Logbook.clock(race_time),total_hits,total_shots]
		var details := "%.1f m/s peak    •    %d strokes    •    %.0f bpm peak    •    %d hit streak" % [logbook.top_speed,logbook.strokes,logbook.peak_bpm,logbook.best_chain]
		_hud.update_panel({"title": title, "caption": summary, "rows": logbook.rows,"details":details,
			"results": field.standings(), "prompt": "%s to menu" % ("Y" if is_vr_active else "M")})
		return
	var title: String
	var stats: String
	var prompt: String
	var progress: float
	var place := "P%d / %d" % [field.place(),maxi(1,field.racers.size())]
	var info := {"place": "TRAINING" if practice else place,"source": _mic_status() if breath.enabled else "Auto breath"}
	if state == GameState.SKIING:
		info.telemetry = "%d%% energy    %+.0f%%    %.0f spm" % [ski_motion.stamina,ski_motion.grade,ski_motion.cadence]
		if drafting:
			info.telemetry += "   Draft"
		elif ski_motion.rhythm > .7:
			info.telemetry += "   Sync"
		title = "PENALTY ×%d" % penalties if penalties else "LAP   %d / %d" % [current_lap,total_laps]
		stats = "%.0f m    %.1f m/s    %.0f bpm    %.1f s" % [ski_progress,ski_velocity,heart_rate_bpm,race_time]
		var direction := _bearing(_course.track_direction(ski_progress,penalties>0))
		if direction != "↑":
			prompt = direction
		elif ski_progress < 1 and ski_velocity < 1:
			prompt = "Sweep both hands back together" if is_vr_active else "Hold W to ski   •   Mouse to steer"
		progress = ski_progress/_length()
	else:
		info.telemetry = "%.0f bpm    %s    %d hit streak" % [heart_rate_bpm,Logbook.clock(race_time),logbook.chain]
		info.settling = lungs.settling
		info.phase = "Settled" if lungs.settling else ("Exhaling" if lungs.vapor > .1 else "Inhaling")
		info.breath = lungs.chest
		info.practice = practice
		info.impacts = logbook.impacts.duplicate()
		info.rounds = logbook.shot_results.duplicate()
		title = "MAT   %02d" % (lane+1)
		stats = "%s    %d hits    %d rounds    %+.1f m/s" % ["Standing" if current_lap%2==0 else "Prone",_course.get_hits_count(),_rifle.ammo_in_mag,wind_vector.x]
		progress = _course.get_hits_count()/5.0
		prompt = _range_prompt()
	info.title = title
	info.stats = stats
	info.progress = progress
	info.prompt = prompt
	info.hint = field.contact_hint(is_vr_active)
	if state == GameState.SHOOTING and (_shot_time > 0 or practice) and not logbook.last_shot.is_empty():
		info.hint = logbook.last_shot
	elif _rifle.drawn and not is_vr_active and not _rifle.supported and info.hint.is_empty():
		info.hint = "Hold right mouse to brace"
	if notice_time > 0:
		info.hint = notice
	info.alert = notice_time > 0 or penalties > 0
	_hud.update_panel(info)


func _mic_status() -> String:
	if not breath.enabled:
		return "Off"
	if breath.live and breath.rate > 0:
		return "Mic   %.0f / min" % breath.rate
	return breath.status


func _load_high_scores() -> void:
	if score_path.is_empty():
		return
	if records.load(score_path) == OK:
		best_sprint_time = float(records.get_value("best", "sprint", 0.0))
		best_individual_time = float(records.get_value("best", "individual", 0.0))


func _record_high_score(mode: String, total_seconds: float) -> void:
	if mode == "sprint":
		if best_sprint_time <= 0.0 or total_seconds < best_sprint_time:
			best_sprint_time = total_seconds
	else:
		if best_individual_time <= 0.0 or total_seconds < best_individual_time:
			best_individual_time = total_seconds
	if not logbook.record:
		return
	var checkpoints := []
	for row in logbook.rows:
		checkpoints.append(row.elapsed)
	records.set_value("splits",mode,checkpoints)
	records.set_value("best", "sprint", best_sprint_time)
	records.set_value("best", "individual", best_individual_time)
	if not score_path.is_empty():
		records.save(score_path)
