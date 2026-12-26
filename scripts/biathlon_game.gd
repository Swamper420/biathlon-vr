class_name BiathlonGame
extends XROrigin3D
## Main OpenXR / Desktop bootstrap and Biathlon VR race loop.
## Supports Windows PCVR (x86_64) and Valve Steam Frame (Linux ARM64).

enum GameState { MENU, SKIING, SHOOTING, FINISHED }

const HIGH_SCORE_PATH := "user://biathlon_highscore.cfg"
const SPRINT_LAPS := 2
const INDIVIDUAL_LAPS := 4
const LAP_DISTANCE := 250.0  # Virtual ski distance per lap (meters)
const PENALTY_SECONDS_PER_MISS := 15.0

var xr_interface: OpenXRInterface
var is_vr_active: bool = false
var foveation_level: int = 3

var state: GameState = GameState.MENU
var selected_mode: String = "sprint"  # "sprint" or "individual"
var total_laps: int = SPRINT_LAPS
var current_lap: int = 1
var ski_progress: float = 0.0
var ski_velocity: float = 0.0
var heart_rate_bpm: float = 72.0
var race_time: float = 0.0
var penalty_time: float = 0.0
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
var _menu_root: Node3D
var _hud_label: Label3D
var _buttons: Array[DiegeticButton] = []
var _desktop_yaw: float = 0.0
var _desktop_pitch: float = 0.0
var _last_trigger_pressed: bool = false
var _heartbeat_timer: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_load_high_scores()

	_camera = get_node_or_null("XRCamera3D") as XRCamera3D
	_left_hand = get_node_or_null("LeftController") as XRController3D
	_right_hand = get_node_or_null("RightController") as XRController3D

	_sfx = BiathlonSoundFX.new()
	add_child(_sfx)

	_course = BiathlonCourse.new()
	add_child(_course)

	_rifle = BiathlonRifle.new()
	_rifle.fired.connect(_on_rifle_fired)
	if _right_hand:
		_right_hand.add_child(_rifle)
		_rifle.position = Vector3(0.0, -0.02, -0.06)
	else:
		add_child(_rifle)

	_build_hud()
	_build_menu()
	_init_openxr()
	_set_state(GameState.MENU)


func _init_openxr() -> void:
	xr_interface = XRServer.find_interface("OpenXR") as OpenXRInterface
	if xr_interface and xr_interface.is_initialized():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
		get_viewport().vrs_mode = Viewport.VRS_XR
		is_vr_active = true
		_apply_foveation_level(foveation_level)
		var hz := xr_interface.get_display_refresh_rate()
		if hz > 0.0:
			Engine.physics_ticks_per_second = int(round(hz))
		if _right_hand:
			_right_hand.button_pressed.connect(_on_vr_button_pressed)
		if _left_hand:
			_left_hand.button_pressed.connect(_on_vr_button_pressed)
	else:
		is_vr_active = false
		# Position desktop camera slightly elevated looking toward 50m target bank
		if _camera:
			_camera.position = Vector3(0.0, 1.55, 0.0)
			if _rifle and _rifle.get_parent() != _camera:
				_rifle.reparent(_camera, false)
				_rifle.position = Vector3(0.20, -0.17, -0.35)


func _apply_foveation_level(level: int) -> void:
	foveation_level = posmod(level, 4)
	if xr_interface and is_vr_active:
		xr_interface.set_foveation_level(foveation_level)
		xr_interface.set_foveation_dynamic(true)


func cycle_foveation() -> int:
	_apply_foveation_level(foveation_level + 1)
	_update_hud()
	return foveation_level


func start_race(mode: String = "sprint") -> void:
	selected_mode = mode
	total_laps = SPRINT_LAPS if mode == "sprint" else INDIVIDUAL_LAPS
	current_lap = 1
	ski_progress = 0.0
	ski_velocity = 0.0
	heart_rate_bpm = 78.0
	race_time = 0.0
	penalty_time = 0.0
	total_hits = 0
	total_shots = 0
	_randomize_wind()
	_course.reset_targets(false)
	_rifle.reload_mag(5)
	_sfx.play("start_beep", -2.0)
	_set_state(GameState.SKIING)


func return_to_menu() -> void:
	_sfx.play("ui_click", -4.0)
	_set_state(GameState.MENU)


func simulate_ski_push(intensity: float = 1.0) -> void:
	if state != GameState.SKIING:
		return
	ski_velocity = minf(ski_velocity + 3.8 * intensity, 11.5)
	heart_rate_bpm = minf(heart_rate_bpm + 5.5 * intensity, 186.0)
	_sfx.play("ski_push", -6.0, _rng.randf_range(0.92, 1.08))


func _set_state(new_state: GameState) -> void:
	state = new_state
	if _menu_root:
		_menu_root.visible = (state == GameState.MENU or state == GameState.FINISHED)
	if state == GameState.SHOOTING:
		var is_standing := (current_lap % 2 == 0)
		_course.reset_targets(is_standing)
		_rifle.reload_mag(5)
		_randomize_wind()
	_update_hud()


func _randomize_wind() -> void:
	var strength := _rng.randf_range(0.4, 4.8)
	var sign_x := -1.0 if _rng.randf() < 0.5 else 1.0
	wind_vector = Vector3(sign_x * strength, 0.0, _rng.randf_range(-0.6, 0.6))


func _process(delta: float) -> void:
	_course.update_wind(delta, wind_vector)
	_update_desktop_input(delta)

	if state == GameState.SKIING:
		race_time += delta
		# VR thumbstick forward or desktop W provides smooth poling boost
		if _left_hand and is_vr_active:
			var stick := _left_hand.get_vector2("primary")
			if stick.y > 0.35:
				ski_velocity = minf(ski_velocity + stick.y * 8.0 * delta, 10.5)
				heart_rate_bpm = minf(heart_rate_bpm + stick.y * 12.0 * delta, 186.0)
		ski_progress += ski_velocity * delta
		ski_velocity = maxf(ski_velocity - 2.6 * delta, 0.0)
		heart_rate_bpm = lerpf(heart_rate_bpm, 76.0, delta * 0.14)
		if ski_progress >= LAP_DISTANCE:
			ski_progress = LAP_DISTANCE
			ski_velocity = 0.0
			_sfx.play("lap_chime", -3.0)
			_set_state(GameState.SHOOTING)
	elif state == GameState.SHOOTING:
		race_time += delta
		# Heart rate slowly settles while stationary on the shooting mat
		heart_rate_bpm = lerpf(heart_rate_bpm, 72.0, delta * 0.32)
		_apply_breathing_sway(delta)
		_check_vr_trigger()
		_tick_heartbeat(delta)
	elif state == GameState.MENU or state == GameState.FINISHED:
		_update_button_hover()
		_check_vr_trigger()

	_update_hud()


func _apply_breathing_sway(_delta: float) -> void:
	if not _rifle or is_vr_active:
		return
	var t := Time.get_ticks_msec() * 0.001
	var bpm_factor := clampf((heart_rate_bpm - 70.0) / 110.0, 0.0, 1.0)
	var amp := 0.002 + bpm_factor * 0.016
	_rifle.rotation.y = sin(t * (1.2 + bpm_factor * 2.1)) * amp
	_rifle.rotation.x = cos(t * (1.9 + bpm_factor * 2.8)) * amp * 0.7


func _tick_heartbeat(delta: float) -> void:
	if heart_rate_bpm < 115.0:
		return
	var interval := 60.0 / maxf(heart_rate_bpm, 60.0)
	_heartbeat_timer += delta
	if _heartbeat_timer >= interval:
		_heartbeat_timer = 0.0
		var vol := lerpf(-18.0, -5.0, clampf((heart_rate_bpm - 115.0) / 70.0, 0.0, 1.0))
		_sfx.play("heartbeat", vol)


func _on_rifle_fired(muzzle_pos: Vector3, direction: Vector3) -> void:
	total_shots += 1
	_sfx.play("rifle_shot", -1.5, _rng.randf_range(0.96, 1.04))
	_sfx.play("bolt_cycle", -8.0)

	var bullet := BiathlonProjectile.new()
	get_tree().current_scene.add_child(bullet)
	bullet.hit_target.connect(_on_bullet_hit_target)
	bullet.missed.connect(_on_bullet_missed)
	bullet.launch(muzzle_pos, direction * BiathlonRifle.MUZZLE_SPEED, wind_vector)

	if _right_hand and is_vr_active:
		_right_hand.trigger_haptic_pulse("haptic", 120.0, 0.65, 0.07, 0.0)

	if _rifle.ammo_in_mag <= 0 and state == GameState.SHOOTING:
		get_tree().create_timer(0.8).timeout.connect(_finish_shooting_stage)


func _on_bullet_hit_target(target: BiathlonTarget, _hit_pos: Vector3) -> void:
	if target.register_hit():
		total_hits += 1
		_sfx.play("target_hit", -1.0, _rng.randf_range(0.97, 1.05))
		if _right_hand and is_vr_active:
			_right_hand.trigger_haptic_pulse("haptic", 220.0, 0.35, 0.05, 0.0)


func _on_bullet_missed(_hit_pos: Vector3) -> void:
	_sfx.play("target_miss", -5.0)


func _finish_shooting_stage() -> void:
	if state != GameState.SHOOTING:
		return
	var hits := _course.get_hits_count()
	var misses := BiathlonCourse.TARGET_COUNT - hits
	penalty_time += float(misses) * PENALTY_SECONDS_PER_MISS

	if current_lap >= total_laps:
		var final_time := race_time + penalty_time
		_record_high_score(selected_mode, final_time)
		_sfx.play("finish_horn", -2.0)
		_set_state(GameState.FINISHED)
	else:
		current_lap += 1
		ski_progress = 0.0
		_set_state(GameState.SKIING)


func _on_vr_button_pressed(action_name: String) -> void:
	if action_name == "ax_button":
		cycle_foveation()
	elif action_name == "by_button" or action_name == "menu_button":
		return_to_menu()
	elif action_name == "grip_click" and state == GameState.SKIING:
		simulate_ski_push(1.0)


func _check_vr_trigger() -> void:
	if not is_vr_active or not _right_hand:
		return
	var pressed := _right_hand.get_float("trigger") > 0.65
	if pressed and not _last_trigger_pressed:
		_handle_primary_action()
	_last_trigger_pressed = pressed


func _handle_primary_action() -> void:
	if state == GameState.MENU or state == GameState.FINISHED:
		var btn := _raycast_button()
		if btn:
			btn.trigger()
	elif state == GameState.SHOOTING:
		if _rifle.can_fire():
			_rifle.try_fire()
		else:
			_sfx.play("dry_fire", -7.0)
	elif state == GameState.SKIING:
		simulate_ski_push(1.0)


func _update_desktop_input(delta: float) -> void:
	if is_vr_active:
		return
	if state == GameState.SKIING and Input.is_key_pressed(KEY_W):
		ski_velocity = minf(ski_velocity + 11.0 * delta, 10.5)
		heart_rate_bpm = minf(heart_rate_bpm + 14.0 * delta, 186.0)
	elif state == GameState.SKIING and Input.is_key_pressed(KEY_SPACE):
		simulate_ski_push(0.45 * delta * 10.0)


func _unhandled_input(event: InputEvent) -> void:
	if is_vr_active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _camera:
		_desktop_yaw -= event.relative.x * 0.0022
		_desktop_pitch = clampf(_desktop_pitch - event.relative.y * 0.0022, -0.65, 0.65)
		_camera.rotation = Vector3(_desktop_pitch, _desktop_yaw, 0.0)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if state == GameState.SHOOTING and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_handle_primary_action()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				start_race("sprint")
			KEY_2:
				start_race("individual")
			KEY_F:
				cycle_foveation()
			KEY_M:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				return_to_menu()
			KEY_R:
				start_race(selected_mode)
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _raycast_button() -> DiegeticButton:
	var origin := _right_hand.global_position if (is_vr_active and _right_hand) else (_camera.global_position if _camera else global_position)
	var dir := (-_right_hand.global_basis.z) if (is_vr_active and _right_hand) else (-_camera.global_basis.z if _camera else Vector3.FORWARD)
	var space_state := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 20.0)
	query.collision_mask = 2
	var res := space_state.intersect_ray(query)
	if not res.is_empty() and res["collider"] is DiegeticButton:
		return res["collider"] as DiegeticButton
	return null


func _update_button_hover() -> void:
	var hovered := _raycast_button()
	for btn in _buttons:
		btn.set_hovered(btn == hovered)


func _build_hud() -> void:
	_hud_label = Label3D.new()
	_hud_label.font_size = 34
	_hud_label.pixel_size = 0.0042
	_hud_label.outline_size = 8
	_hud_label.modulate = Color(0.95, 0.98, 1.0)
	_hud_label.position = Vector3(0.0, 2.75, -5.8)
	add_child(_hud_label)


func _build_menu() -> void:
	_menu_root = Node3D.new()
	_menu_root.position = Vector3(0.0, 1.65, -3.8)
	add_child(_menu_root)

	var sprint_btn := DiegeticButton.new()
	sprint_btn.setup("sprint", "SPRINT (2 LAPS)", Color(0.12, 0.45, 0.78))
	sprint_btn.position = Vector3(0.0, 0.34, 0.0)
	sprint_btn.pressed.connect(_on_menu_action)
	_menu_root.add_child(sprint_btn)
	_buttons.append(sprint_btn)

	var indiv_btn := DiegeticButton.new()
	indiv_btn.setup("individual", "INDIVIDUAL (4 LAPS)", Color(0.14, 0.56, 0.40))
	indiv_btn.position = Vector3(0.0, -0.04, 0.0)
	indiv_btn.pressed.connect(_on_menu_action)
	_menu_root.add_child(indiv_btn)
	_buttons.append(indiv_btn)

	var fov_btn := DiegeticButton.new()
	fov_btn.setup("foveation", "CYCLE FOVEATION", Color(0.38, 0.34, 0.62))
	fov_btn.position = Vector3(0.0, -0.42, 0.0)
	fov_btn.pressed.connect(_on_menu_action)
	_menu_root.add_child(fov_btn)
	_buttons.append(fov_btn)


func _on_menu_action(action_id: String) -> void:
	_sfx.play("ui_click", -3.0)
	match action_id:
		"sprint":
			start_race("sprint")
		"individual":
			start_race("individual")
		"foveation":
			cycle_foveation()


func _update_hud() -> void:
	if not _hud_label:
		return
	var wind_dir := "→" if wind_vector.x >= 0.0 else "←"
	var wind_str := "%.1f m/s %s" % [absf(wind_vector.x), wind_dir]
	match state:
		GameState.MENU:
			var best_s := "--" if best_sprint_time <= 0.0 else ("%.1fs" % best_sprint_time)
			var best_i := "--" if best_individual_time <= 0.0 else ("%.1fs" % best_individual_time)
			_hud_label.text = "BIATHLON VR  |  Fov: %d\nBest Sprint: %s   Best Indiv: %s\n[1] Sprint  [2] Individual  [F] Foveation" % [foveation_level, best_s, best_i]
		GameState.SKIING:
			_hud_label.text = "LAP %d/%d  SKIING: %.0f / %.0f m  |  %.1f s\nHR: %.0f BPM  |  HOLD W / POLING (Trigger)" % [current_lap, total_laps, ski_progress, LAP_DISTANCE, race_time + penalty_time, heart_rate_bpm]
		GameState.SHOOTING:
			var stance := "STANDING" if (current_lap % 2 == 0) else "PRONE"
			_hud_label.text = "LAP %d/%d  %s RANGE  |  AMMO: %d/5  |  HITS: %d\nHR: %.0f BPM  |  WIND: %s  |  TIME: %.1f s" % [current_lap, total_laps, stance, _rifle.ammo_in_mag, _course.get_hits_count(), heart_rate_bpm, wind_str, race_time + penalty_time]
		GameState.FINISHED:
			var total := race_time + penalty_time
			_hud_label.text = "FINISH!  TOTAL: %.1f s  (Penalty: +%.0f s)\nAccuracy: %d / %d  |  Click Sprint/Indiv to replay" % [total, penalty_time, total_hits, total_shots]


func _load_high_scores() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(HIGH_SCORE_PATH) == OK:
		best_sprint_time = float(cfg.get_value("best", "sprint", 0.0))
		best_individual_time = float(cfg.get_value("best", "individual", 0.0))


func _record_high_score(mode: String, total_seconds: float) -> void:
	if mode == "sprint":
		if best_sprint_time <= 0.0 or total_seconds < best_sprint_time:
			best_sprint_time = total_seconds
	else:
		if best_individual_time <= 0.0 or total_seconds < best_individual_time:
			best_individual_time = total_seconds
	var cfg := ConfigFile.new()
	cfg.set_value("best", "sprint", best_sprint_time)
	cfg.set_value("best", "individual", best_individual_time)
	cfg.save(HIGH_SCORE_PATH)
