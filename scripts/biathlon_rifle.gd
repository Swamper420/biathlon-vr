class_name BiathlonRifle
extends Node3D
## The origin is the firing hand. The bore, sights and bolt share this frame.

signal fired(muzzle_pos: Vector3, direction: Vector3)
signal cycled
## A mechanical sound: "mag_in", "mag_out", "bolt_open" or "bolt_close".
signal handled(sound: String)

const MUZZLE_SPEED := 260.0
const BOLT_TRAVEL := 0.07
const BOLT := Vector3(0.073, 0.045, -0.035)
const MAG_WELL := Vector3(0, -0.055, -0.115)
const REAR := Vector3(0, 0.094, 0.05)
# Rear is higher than the front to zero the bore at the 50 m target bank.
const FRONT := Vector3(0, 0.0908, -0.64)
## How close the left hand must be to a magazine to take it.
const MAG_REACH := 0.17
## The empty magazine leaves the well after this much travel.
const MAG_PULL := 0.042
const CLICK := 0.0004 # radians, 2 cm at the targets
const MAX_CLICKS := 20
const Model := preload("res://scripts/rifle_model.gd")
const Wobble := preload("res://scripts/wobble.gd")
const MUZZLE := Vector3(0, 0.045, -0.70)
const PORT := Vector3(0.022, 0.046, -0.055)
const RECOIL_TIME := 0.18
const CASES := 10
const CASE_LIFE := 25.0
# The game breaks the shot at 0.65. Resistance builds up to it from the first stage.
const WALL := Vector2(0.28, 0.65)
# Muzzle up beside the right hip, out of the picture. Desktop draw starts here.
const LOW_READY := Vector3(0.17, -0.42, 0.10)
const LOW_TURN := Vector3(0.95, -0.35, -0.65)
const CANT := Vector3(0.045, -0.015, -0.02)
const CANT_TURN := Vector3(0.20, -0.22, -0.95)

enum Action { EMPTY, CLOSED, OPEN, CHAMBERED, SPENT }

var drawn := false
var ammo_in_mag := 0 # Includes the chambered round.
var action := Action.EMPTY
var windage := 0
var elevation := 0
## Full magazines left in the stock.
var spares := Model.SPARES
## A magazine sits in the well. It stays there, empty, until it is taken out.
var seated := false
## Targets of the shooter's own lane. Only read while the aim assist setting is on.
var assist_targets: Array = []

var _visual_root: Node3D
var _model: Skeleton3D
var _poses: Array[Transform3D] = []
var _soft_rim: MeshInstance3D
var _flash: MeshInstance3D
var _rear := REAR
var _bolt := BOLT
var _bolt_tween: Tween
var _magazine := Transform3D(Basis.IDENTITY, MAG_WELL)
var _magazine_shown := false
var _insert := 0.0 # Desktop magazine change, one to zero.
var _remove := 0.0 # Desktop removal of the empty one.
var _carrying_mag := false # A full one, on its way from the stock.
var _pulling_mag := false # The empty one, still guided by the well.
var _pull_start := 0.0
var _carrying_empty := false
var _left_grip := false
var _loose: MeshInstance3D # The empty magazine after it was dropped.
var _loose_speed := Vector3.ZERO
var _loose_floor := 0.0
var _moving_bolt := false
var _bolt_start := 0.0
var _stick_held := false
var _swing := Wobble.new()
var supported := false
var _brace := false
var _prone := false
var _breath := 0.0
var _pulse := 0.0
var _time := 0.0
var _dt := 1.0 / 90
var _support_weight := 0.0
var _aim := Quaternion.IDENTITY
var _aim_valid := false
var _dry := 0.0
var _recoil := 0.0
var _kick := 0.0
var _climb := 10.0 # Seconds since the shot.
var _climb_side := 1.0
var _calm := 0.0
var _hold := 0.0
var _held := Quaternion.IDENTITY
var _pull := Vector2.ZERO
var _trigger := 0.0
var _trigger_step := 0
var _vr := false
var _raised := false
var _draw := 0.0
var _stow := 0.0
var _sling_t := 0.0
var _sling_from := Transform3D.IDENTITY
var _flaps := 0.0
var _aim_pose := Transform3D.IDENTITY
var _carry := Transform3D.IDENTITY
var _case: MultiMeshInstance3D
var _brass: Array[Dictionary] = []
var _next_case := 0
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_rng.seed = 2207
	_visual_root = Node3D.new()
	add_child(_visual_root)
	_model = Model.new().build(FRONT)
	_visual_root.add_child(_model)
	_poses.resize(Model.BONES.size())
	_soft_rim = Model.soft_rim()
	_visual_root.add_child(_soft_rim)
	_flash = Model.flash()
	_flash.position = MUZZLE
	_visual_root.add_child(_flash)
	_case = Model.casings(CASES)
	add_child(_case)
	_case.global_transform = Transform3D.IDENTITY
	_loose = Model.magazine()
	add_child(_loose)
	_loose.hide()
	for i in CASES:
		_brass.append({"age": CASE_LIFE, "at": Vector3.ZERO, "speed": Vector3.ZERO, "basis": Basis.IDENTITY, "spin": Vector3.ZERO})
	reset_stage(true)


func reset_stage(reset_sights := false) -> void:
	set_process(false)
	# The race can move on at once while the rifle is still being lowered.
	_stow = 1.0 if drawn and _raised and not _vr else 0.0
	drawn = false
	_raised = false
	action = Action.EMPTY
	ammo_in_mag = 0
	_carrying_mag = false
	_pulling_mag = false
	_carrying_empty = false
	_moving_bolt = false
	_stick_held = false
	_swing.reset()
	_recoil = 0
	_climb = 10
	_dry = 0
	supported = false
	_brace = false
	_prone = false
	_breath = 0
	_pulse = 0
	_calm = 0
	_hold = 0
	_pull = Vector2.ZERO
	_support_weight = 0
	_aim_valid = false
	_trigger = 0
	_trigger_step = 0
	_draw = 0
	_sling_t = 0.0
	_insert = 0
	_remove = 0
	_carry = Transform3D.IDENTITY
	if _bolt_tween:
		_bolt_tween.kill()
	_flash.hide()
	_visual_root.transform = Transform3D.IDENTITY
	if reset_sights:
		seated = false
		_loose.hide()
	_magazine_shown = seated
	_magazine = Transform3D(Basis.IDENTITY, MAG_WELL)
	_bolt = BOLT
	if reset_sights:
		windage = 0
		elevation = 0
		spares = Model.SPARES
		for shell in _brass:
			shell.age = CASE_LIFE
	elif spares == 0:
		spares = Model.SPARES
	_place_cases()
	set_process(_case.visible or _falling())
	_update_rear()


func _process(delta: float) -> void:
	if _recoil > 0:
		_recoil = maxf(0, _recoil - delta)
		var age := RECOIL_TIME - _recoil
		# Fast rearward kick, then a smaller counter-motion as the shoulder settles.
		var kick := _kick * minf(1, age / 0.006) * exp(-age * 15.0) * (_recoil / RECOIL_TIME)
		_flash.visible = age < 0.025
		_visual_root.transform = _carry * Transform3D(
			Basis.from_euler(Vector3(cos(age * 27.0) * 0.030, 0, _climb_side * 0.011) * kick), Vector3.BACK * kick * 0.016)
	var rolling := _case.visible
	if rolling:
		_tumble(delta)
	if _falling():
		_fall(delta)
	_dry = move_toward(_dry, 0, delta)
	_swing.step(delta)
	if not _vr:
		_trigger = move_toward(_trigger, 0, delta * 7.0)
	if _swing.resting() and not _falling() and _recoil == 0 and _dry == 0 and _trigger == 0 and not rolling:
		set_process(false)
	_sync()


func _eject() -> void:
	var shell := _brass[_next_case]
	_next_case = (_next_case + 1) % CASES
	shell.at = _visual_root.global_transform * PORT
	shell.basis = _visual_root.global_basis.orthonormalized() * Basis(Vector3.RIGHT, PI / 2)
	shell.speed = global_basis * Vector3(_rng.randf_range(1.05, 1.45), _rng.randf_range(0.9, 1.25), _rng.randf_range(0.05, 0.4))
	shell.spin = Vector3(_rng.randf_range(-9, 9), _rng.randf_range(10, 22), _rng.randf_range(-26, -14))
	shell.age = 0.0
	_place_cases()
	set_process(true)


func _place_cases() -> void:
	_case.visible = false
	for i in CASES:
		var shell := _brass[i]
		if shell.age < CASE_LIFE:
			_case.visible = true
			var fade := minf(1.0, (CASE_LIFE - shell.age) * 2.0)
			_case.multimesh.set_instance_transform(i, Transform3D(shell.basis.scaled(Vector3.ONE * fade), shell.at))
		else:
			_case.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.DOWN))


# Brass rings off the shooting mat and lies there, or sinks into the snow beside it.
func _tumble(delta: float) -> void:
	for shell in _brass:
		if shell.age >= CASE_LIFE:
			continue
		shell.age += delta
		if shell.speed == Vector3.ZERO:
			continue
		var at: Vector3 = shell.at + shell.speed * delta + Vector3.DOWN * 4.905 * delta * delta
		shell.speed.y -= 9.81 * delta
		var turn: Vector3 = shell.spin * delta
		if turn.length_squared() > 0:
			shell.basis = (Basis(turn.normalized(), turn.length()) * shell.basis).orthonormalized()
		var across := absf(fposmod(at.x, BiathlonCourse.LANE_SPACING) - BiathlonCourse.LANE_SPACING * 0.5)
		var mat := across < 1.4 and absf(at.z) < 1.1
		var floor_height := 0.064 if mat else 0.0
		if at.y < floor_height:
			at.y = floor_height
			if mat and shell.speed.y < -0.35:
				shell.speed = Vector3(shell.speed.x * 0.52, -shell.speed.y * 0.38, shell.speed.z * 0.52)
				shell.spin *= Vector3(0.4, 0.8, -0.35)
			else:
				# Come to rest lying on its side.
				shell.speed = Vector3.ZERO
				var axis: Vector3 = (shell.basis.y * Vector3(1, 0, 1)).normalized()
				axis = axis if axis.length_squared() > 0 else Vector3.RIGHT
				shell.basis = Basis(axis.cross(Vector3.UP), axis, Vector3.UP).orthonormalized()
		shell.at = at
	_place_cases()


func _falling() -> bool:
	return _loose.visible and _loose_speed != Vector3.ZERO


# The empty magazine drops flat onto the mat and stays there.
func _fall(delta: float) -> void:
	_loose_speed.y -= 9.81 * delta
	var pose := _loose.global_transform
	pose.origin += _loose_speed * delta
	if pose.origin.y <= _loose_floor:
		_loose_speed = Vector3.ZERO
		pose = Transform3D(Basis(Vector3.UP, pose.basis.get_euler().y) * Basis(Vector3.BACK, PI / 2), Vector3(pose.origin.x, _loose_floor, pose.origin.z))
	else:
		pose.basis = pose.basis * Basis(Vector3.BACK, 5.0 * delta)
	_loose.global_transform = pose.orthonormalized()


func _drop_empty(speed := Vector3.ZERO) -> void:
	_carrying_empty = false
	_magazine_shown = false
	_loose.global_transform = (_visual_root.global_transform * _magazine).orthonormalized()
	_loose_speed = speed + Vector3.DOWN * 0.2
	_loose_floor = minf(0.072, _loose.global_position.y)
	_loose.show()
	set_process(true)


## Take the empty magazine out of the well. A loaded one stays put.
func _unseat() -> void:
	if drawn and seated and action == Action.EMPTY:
		seated = false
		_dry = 0
		handled.emit("mag_out")


func _load() -> void:
	if drawn and action == Action.EMPTY and not seated:
		seated = true
		_carrying_mag = false
		_magazine = Transform3D(Basis.IDENTITY, MAG_WELL)
		_magazine_shown = true
		spares = maxi(0, spares - 1)
		ammo_in_mag = 5
		action = Action.CLOSED
		_dry = 0
		handled.emit("mag_in")


func _cycle(animate := false) -> void:
	if not drawn or ammo_in_mag == 0 or action == Action.CHAMBERED:
		return
	_dry = 0
	var destination := BOLT
	if action == Action.OPEN:
		action = Action.CHAMBERED
		cycled.emit()
		handled.emit("bolt_close")
	elif action == Action.SPENT or action == Action.CLOSED:
		if action == Action.SPENT:
			_eject()
		action = Action.OPEN
		handled.emit("bolt_open")
		destination.z += BOLT_TRAVEL
	if _bolt_tween:
		_bolt_tween.kill()
	if animate:
		_bolt_tween = create_tween().set_trans(Tween.TRANS_SINE)
		_bolt_tween.tween_property(self, "_bolt", destination, 0.085)
	else:
		_bolt = destination


func can_fire() -> bool:
	return drawn and action == Action.CHAMBERED and ammo_in_mag > 0


func try_fire() -> bool:
	if drawn:
		_trigger = 1
		set_process(true)
	if not can_fire():
		if drawn:
			_dry = 0.8
		return false
	# A quick trigger can arrive before the desktop animations finish.
	if _bolt_tween and _bolt_tween.is_running():
		_bolt_tween.kill()
		_bolt = BOLT
	_draw = 0
	_sling_t = 0.0
	_insert = 0
	_carry = Transform3D.IDENTITY
	action = Action.SPENT
	ammo_in_mag -= 1
	_recoil = RECOIL_TIME
	_climb = 0
	_climb_side = _rng.randf_range(-1, 1)
	_trigger_step = 0
	_kick = (0.78 if _prone else 1.0) * (1.0 - _support_weight * 0.31)
	_flash.rotation.z = _climb_side * PI
	_flash.show()
	# The bore itself, never the animated model.
	fired.emit(global_transform * MUZZLE, -global_basis.z.normalized())
	return true


## Haptic wall of a two-stage trigger. Ticks tighten towards the break and stay
## silent unless a round is ready. Returns the resistance, zero to one.
func trigger_feedback(value: float, controller: XRController3D) -> float:
	_trigger = clampf(value, 0, 1)
	var wall := clampf(inverse_lerp(WALL.x, WALL.y, value), 0, 1) if can_fire() else 0.0
	var step := int(wall * 6.0)
	if step > _trigger_step and controller and controller.get_is_active():
		controller.trigger_haptic_pulse("haptic", 90.0 + step * 30.0, 0.05 + 0.045 * step, 0.014, 0)
	_trigger_step = step
	return wall


func adjust_sights(horizontal: int, vertical: int) -> void:
	if drawn:
		windage = clampi(windage + horizontal, -MAX_CLICKS, MAX_CLICKS)
		elevation = clampi(elevation + vertical, -MAX_CLICKS, MAX_CLICKS)
		_update_rear()


func _update_rear() -> void:
	_rear = REAR + Vector3(windage, elevation, 0) * CLICK * (REAR.z - FRONT.z)
	_soft_rim.position = _rear + Vector3.BACK * 0.0057
	_sync()


func _pose(bone: int, pose: Transform3D) -> void:
	if _poses[bone] != pose:
		_poses[bone] = pose
		_model.set_bone_pose(bone, pose)


# Bones follow the mechanical state. Unchanged parts cost nothing.
func _sync() -> void:
	var click := TAU / 32
	_pose(1, Transform3D(Basis.IDENTITY, _rear))
	_pose(2, Transform3D(Basis(Vector3.UP, elevation * click), _rear))
	_pose(3, Transform3D(Basis(Vector3.BACK, -PI / 2) * Basis(Vector3.UP, windage * click), _rear))
	# The handle first hinges back to unlock, then draws the bolt with it.
	var lean := 0.30 * smoothstep(0.0, 0.25, (_bolt.z - BOLT.z) / BOLT_TRAVEL)
	var hinge := Transform3D(Basis(Vector3.UP, -lean), Vector3.LEFT * Model.HANDLE)
	_pose(4, Transform3D(Basis.IDENTITY, _bolt) * hinge * Transform3D(Basis.IDENTITY, Vector3.RIGHT * Model.HANDLE))
	_pose(5, Transform3D(Basis(Vector3.RIGHT, -_trigger * 0.20), Model.TRIGGER))
	var open := _flaps * 1.63 # Edge-on to the shooter.
	_pose(6, Transform3D(Basis(Vector3.RIGHT, -open), FRONT + Model.FRONT_HINGE))
	_pose(7, Transform3D(Basis(Vector3.UP, open), _rear + Model.REAR_HINGE))
	var hidden := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, 0, -0.2))
	_pose(8, _magazine if _magazine_shown else hidden)
	for i in Model.SPARES:
		_pose(9 + i, Model.spare(i) if i < spares - int(_carrying_mag) else hidden)


## Somebody's hand hits the rifle. twist is a turning speed from Wobble.turn().
func slap(twist := Vector2(0, 2.6)) -> void:
	if drawn:
		set_process(true)
		_swing.knock(twist)


## Programmatic action helper for automated headless tests (no runtime keyboard binding).
func sim_action(action_name: String) -> void:
	match action_name:
		"draw": drawn = true
		"load":
			if drawn and action == Action.EMPTY:
				if seated:
					_unseat()
					_remove = 1
				else:
					if _remove > 0:
						# Reaching for the next one already.
						_remove = 0
						_drop_empty()
					_load()
					_insert = 1
		"bolt": _cycle(true)
		"windage-": adjust_sights(-1, 0)
		"windage+": adjust_sights(1, 0)
		"elevation+": adjust_sights(0, 1)
		"elevation-": adjust_sights(0, -1)


## Legacy test helper wrapper kept for external test suites (render_profile, lan_race_test).
func desktop_key(key: Key) -> void:
	match key:
		KEY_G: sim_action("draw")
		KEY_L: sim_action("load")
		KEY_B: sim_action("bolt")
		KEY_LEFT: sim_action("windage-")
		KEY_RIGHT: sim_action("windage+")
		KEY_UP: sim_action("elevation+")
		KEY_DOWN: sim_action("elevation-")


## Supply signed respiratory displacement and the current beat envelope.
## Keeping the phases in the game synchronizes movement with breathing and audio.
func set_motion(delta: float, breath: float, pulse: float, prone: bool, braced := false) -> void:
	_dt = maxf(delta, 0.0)
	_time += _dt
	_climb += _dt
	var last := _breath
	_breath = clampf(breath, -1.0, 1.0)
	_pulse = clampf(pulse, 0.0, 1.0)
	_prone = prone
	_brace = braced
	if _dt > 0:
		# Empty lungs at rest: the natural pause to release the shot in.
		var still := _breath < 0.16 and absf(_breath - last) < 0.45 * _dt
		_calm = lerpf(_calm, float(still), 1.0 - exp(-5.0 * _dt))


# Muscles wander smoothly and never repeat, unlike a sum of sines.
func _wander(speed: float, axis: float) -> float:
	return _noise.get_noise_2d(_time * speed, axis)


func _sway(bpm: float, vr: bool) -> Basis:
	var effort := clampf((bpm - 70.0) / 110.0, 0.0, 1.0)
	_support_weight = lerpf(_support_weight, float(supported), 1.0 - exp(-10.0 * _dt))
	var scale_factor := (0.66 if _prone else 1.0) * (1.0 - 0.49 * _support_weight)
	if vr:
		scale_factor *= 0.65
	if _assisted():
		scale_factor *= 0.55
	# Respiratory rise, brief pulse and muscular drift move the actual bore.
	var lift := _breath * (0.0011 + 0.0065 * effort)
	var beat := _pulse * (0.00042 + 0.0017 * effort)
	var drift := (0.00060 + 0.0021 * effort) * (1.0 - 0.45 * _calm) * (1.0 - 0.25 * _hold)
	var tremor := 0.00016 + 0.00060 * effort
	var pitch := lift + beat + drift * _wander(0.75, 11.5) + tremor * _wander(11.0, 37.5)
	var yaw := -0.28 * lift + 0.35 * beat + drift * _wander(0.62, 71.5) + tremor * _wander(9.0, 93.5)
	# The shot throws the muzzle up. It drops back while the bolt is worked.
	var throw := _kick * (1.0 - exp(-70.0 * _climb)) * exp(-9.0 * _climb)
	pitch += throw * 0.0075
	yaw += throw * 0.0026 * _climb_side
	return Basis.from_euler(Vector3(pitch, yaw, 0) * scale_factor)


# Attention, not a hidden buff: only a still mouse or hand earns the small bonus.
func _track_hold(orientation: Quaternion) -> void:
	if _dt > 0:
		var steady := _held.angle_to(orientation) < 0.035 * _dt
		_hold = move_toward(_hold, float(steady), _dt * (0.7 if steady else 3.0))
		_held = orientation


func _assisted() -> bool:
	return GameSettings.value("aim_assist") > 0


# Lean the sight line part of the way to the closest standing target.
func _magnetism() -> void:
	var eye := global_transform * _rear
	var line := (FRONT - _rear).normalized()
	var nearest := 0.024
	var goal := Vector2.ZERO
	for target: Node3D in assist_targets:
		if target.get("is_hit"):
			continue
		var direction := (global_basis.inverse() * (target.global_position - eye)).normalized()
		var angle := line.angle_to(direction)
		if angle < nearest:
			nearest = angle
			goal = Vector2(direction.y - line.y, line.x - direction.x) * 0.42 * (1.0 - smoothstep(0.009, 0.024, angle))
	_pull = _pull.lerp(goal, 1.0 - exp(-9.0 * _dt))
	global_basis = global_basis * Basis.from_euler(Vector3(_pull.x, _pull.y, 0))


func update_pose(camera: Camera3D, left: XRController3D, right: XRController3D, vr: bool, enabled: bool, bpm: float) -> void:
	_vr = vr
	# Use head yaw alone for body anchors so looking down doesn't move the hip.
	var body := Transform3D(Basis(Vector3.UP, camera.global_rotation.y), camera.global_position)
	if not drawn:
		global_transform = body * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.14, -0.39, 0.24))
		if enabled and vr and _grip(right):
			var hand := body.affine_inverse() * right.global_position
			if hand.z > -0.06 and hand.distance_to(Vector3(0.19, -0.12, 0.14)) < 0.38:
				drawn = true
				handled.emit("draw")
		if not drawn:
			_lower(camera)
			return
	if not _raised:
		_raised = true
		_visual_root.show()
		_visual_root.transform = Transform3D.IDENTITY
		_stow = 0
		_sling_t = 0.0
		_draw = 0.0 if vr else 1.0

	if vr:
		if not _holding_grip(right):
			_sling_from = _visual_root.global_transform
			_sling_t = 0.22
			drawn = false
			_raised = false
			supported = false
			_moving_bolt = false
			_stick_held = false
			_aim_valid = false
			_trigger = 0.0
			_trigger_step = 0
			_bolt = BOLT + Vector3.BACK * (BOLT_TRAVEL if action == Action.OPEN else 0.0)
			if _carrying_empty:
				_drop_empty()
			elif _carrying_mag:
				_carrying_mag = false
				_magazine_shown = seated
				_magazine = Transform3D(Basis.IDENTITY, MAG_WELL)
			elif _pulling_mag:
				_pulling_mag = false
				_magazine = Transform3D(Basis.IDENTITY, MAG_WELL)
			_left_grip = false
			if right and right.get_is_active():
				right.trigger_haptic_pulse("haptic", 95.0, 0.18, 0.03, 0)
			handled.emit("stow")
			global_transform = body * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.14, -0.39, 0.24))
			_lower(camera)
			return
		global_transform = right.global_transform
		if not enabled:
			supported = false
			_aim_valid = false
		if enabled:
			trigger_feedback(right.get_float("trigger"), right)
			var previous := action
			var had_mag := seated
			_handle_left(left.global_position, _grip(left), body)
			if previous != action and left.get_is_active():
				var strength := 0.45 if action == Action.CHAMBERED else 0.28
				left.trigger_haptic_pulse("haptic", 155 if action == Action.CHAMBERED else 120, strength, 0.045, 0)
				if right.get_is_active():
					right.trigger_haptic_pulse("haptic", 140, strength * 0.55, 0.035, 0)
			elif had_mag != seated and left.get_is_active():
				left.trigger_haptic_pulse("haptic", 140 if seated else 95, 0.44 if seated else 0.30, 0.045, 0)
				if right.get_is_active():
					right.trigger_haptic_pulse("haptic", 120, 0.22, 0.03, 0)
			var stick := right.get_vector2("primary")
			if stick.length() > 0.7 and not _stick_held:
				_stick_held = true
				var previous_clicks := Vector2i(windage, elevation)
				if absf(stick.x) > absf(stick.y):
					adjust_sights(signi(roundi(stick.x)), 0)
				else:
					adjust_sights(0, signi(roundi(stick.y)))
				if previous_clicks != Vector2i(windage, elevation) and right.get_is_active():
					right.trigger_haptic_pulse("haptic", 190, 0.16, 0.02, 0)
			elif stick.length() < 0.35:
				_stick_held = false
		# Filter only the aiming orientation. Magazine and bolt use tracked hands directly.
		var orientation := global_basis.get_rotation_quaternion()
		if _aim_valid and action == Action.CHAMBERED:
			var rate := (14.0 if supported else 34.0) + 140.0 * _aim.angle_to(orientation)
			orientation = _aim.slerp(orientation, 1.0 - exp(-rate * _dt)).normalized()
		_aim = orientation
		_aim_valid = enabled and action == Action.CHAMBERED
		_track_hold(_aim)
		global_basis = Basis(_aim) * _sway(bpm, true)
	else:
		supported = _brace and enabled
		_track_hold(camera.global_basis.get_rotation_quaternion())
		# Desktop cheek weld aligns the eye with the actual movable aperture.
		var alignment := Basis.looking_at(FRONT - _rear).inverse()
		var offset := Vector3.FORWARD * 0.22 - alignment * _rear
		var sight := Transform3D(alignment, offset)
		global_transform = camera.global_transform * Transform3D(_sway(bpm, false), Vector3.ZERO) * sight
	if enabled and _assisted():
		_magnetism()
	global_basis = global_basis * _swing.basis()
	_aim_pose = camera.global_transform.affine_inverse() * global_transform
	_animate()


# Model-only motion. Aiming and handling never wait for it.
func _animate() -> void:
	_draw = move_toward(_draw, 0, _dt / 0.40)
	_flaps = move_toward(_flaps, 1, _dt / 0.26)
	_insert = move_toward(_insert, 0, _dt * (1.75 if action == Action.CLOSED else 7.0))
	var removing := _remove > 0
	_remove = move_toward(_remove, 0, _dt * 2.6)
	_carry = _low(LOW_READY, LOW_TURN, _draw * _draw * _draw)
	if removing:
		# Straight down out of the well, then let go of.
		var t := 1.0 - _remove
		_magazine = Transform3D(Basis(Vector3.RIGHT, 0.2 * t), MAG_WELL + Vector3(-0.03 * t, -0.13 * smoothstep(0.15, 1.0, t), 0.02 * t))
		_carry = _carry * _low(CANT, CANT_TURN, smoothstep(0.0, 0.35, t) - smoothstep(0.75, 1.0, t))
		if _remove == 0:
			_drop_empty(global_basis * Vector3(-0.5, -0.3, 0.1))
	elif _insert > 0:
		# Out of the rack, under the receiver, then pressed home.
		var t := 1.0 - _insert
		var rest := Model.spare(spares)
		var below := Transform3D(Basis(Vector3.RIGHT, 0.14), MAG_WELL + Vector3(0, -0.068, 0.004))
		var clear := Transform3D(rest.basis, rest.origin + rest.basis * Vector3(0, -0.075, 0) + Vector3.RIGHT * 0.012)
		_magazine = rest.interpolate_with(clear, smoothstep(0.05, 0.28, t)).interpolate_with(below, smoothstep(0.22, 0.58, t))
		_magazine = _magazine.interpolate_with(Transform3D(Basis.IDENTITY, MAG_WELL), smoothstep(0.62, 0.80, t))
		# Roll the well into view, then settle back behind the sights.
		_carry = _carry * _low(CANT, CANT_TURN, smoothstep(0.0, 0.30, t) - smoothstep(0.78, 1.0, t))
	elif not _vr:
		_magazine = Transform3D(Basis.IDENTITY, MAG_WELL)
	if _recoil == 0:
		_visual_root.transform = _carry
	_sync()


func _low(place: Vector3, turn: Vector3, amount: float) -> Transform3D:
	return Transform3D(Basis.from_euler(turn * amount), place * amount)


func _lower(camera: Camera3D) -> void:
	_flaps = move_toward(_flaps, 0, _dt / 0.26)
	if _stow > 0:
		_stow = move_toward(_stow, 0, _dt / 0.36)
		var t := 1.0 - _stow
		_visual_root.global_transform = camera.global_transform * _aim_pose * _low(LOW_READY, LOW_TURN, t * t)
		if _stow == 0:
			_visual_root.transform = Transform3D.IDENTITY
	elif _sling_t > 0.0:
		_sling_t = maxf(0.0, _sling_t - _dt)
		var t := smoothstep(0.0, 1.0, 1.0 - _sling_t / 0.22)
		_visual_root.global_transform = _sling_from.interpolate_with(global_transform, t)
		if _sling_t == 0.0:
			_visual_root.transform = Transform3D.IDENTITY
	# Only a headset can look back at its own shoulder.
	_visual_root.visible = _vr or _stow > 0
	_sync()


## Where the model is drawn, including recoil and the desktop draw.
func visual_transform() -> Transform3D:
	return _visual_root.global_transform


func knob_position() -> Vector3:
	return _poses[4].origin


func magazine_transform() -> Transform3D:
	return _magazine


func trigger_value() -> float:
	return _trigger


## What the hands are busy with: "magazine", "bolt" or nothing.
func manipulating() -> String:
	if _carrying_mag or _pulling_mag or _carrying_empty or _insert > 0 or _remove > 0:
		return "magazine"
	if _moving_bolt or (not _vr and (action == Action.OPEN or (_bolt_tween and _bolt_tween.is_running()))):
		return "bolt"
	return ""


## True while the model is in front of the player.
func in_hands() -> bool:
	return drawn or _stow > 0


func _grip(controller: XRController3D) -> bool:
	return controller != null and (controller.get_float("grip") > 0.55 or controller.is_button_pressed("grip_click"))


func _holding_grip(controller: XRController3D) -> bool:
	return controller != null and (controller.get_float("grip") > 0.35 or controller.is_button_pressed("grip_click"))


func _near_mechanism(local: Vector3) -> bool:
	if action == Action.EMPTY:
		if local.distance_to(MAG_WELL) < 0.15:
			return true
		for i in spares:
			if local.distance_to(Model.spare(i).origin) < 0.15:
				return true
	elif action != Action.CHAMBERED and local.distance_to(_bolt) < 0.15:
		return true
	return false


func _handle_left(hand: Vector3, grip: bool, _body := Transform3D.IDENTITY) -> void:
	var local := to_local(hand)
	var was_supported := supported
	var closed := grip and not _left_grip
	_left_grip = grip
	supported = false
	if not grip:
		_moving_bolt = false
		_bolt = BOLT + Vector3.BACK * (BOLT_TRAVEL if action == Action.OPEN else 0.0)
		if _carrying_empty:
			_drop_empty()
		elif _carrying_mag:
			# A full one goes back to its slot. There are none to waste.
			_carrying_mag = false
			_magazine_shown = seated
		elif _pulling_mag:
			_magazine = Transform3D(Basis.IDENTITY, MAG_WELL)
		_pulling_mag = false
		return
	if action == Action.EMPTY:
		if closed:
			_take_magazine(local)
			if _carrying_mag or _carrying_empty:
				_magazine = Transform3D(Basis.IDENTITY, local)
		else:
			_move_magazine(local)
		return
	if ammo_in_mag > 0 and action != Action.CHAMBERED:
		if not _moving_bolt and local.distance_to(_bolt) < 0.165:
			_moving_bolt = true
			_bolt_start = local.z - (_bolt.z - BOLT.z)
		if _moving_bolt:
			var travel := clampf(local.z - _bolt_start, 0, BOLT_TRAVEL)
			_bolt.z = BOLT.z + travel
			if action != Action.OPEN and travel >= BOLT_TRAVEL - 0.008:
				_cycle()
				_bolt_start = local.z - BOLT_TRAVEL
			elif action == Action.OPEN and travel < 0.008:
				_cycle()
				_moving_bolt = false
			return

	if _carrying_mag or _pulling_mag or _carrying_empty or _moving_bolt:
		return
	if _near_mechanism(local):
		return
	# Deliberate left-hand grip on the fore-end steadies pitch and yaw along the two-hand sight line.
	var reach := 0.17 if was_supported else 0.12
	if local.z < -0.22 and local.distance_to(Vector3(0, -0.025, -0.34)) < reach:
		var forward := hand - global_position + global_basis.y * 0.025
		if absf(forward.normalized().dot(Vector3.UP)) < 0.98:
			supported = true
			global_basis = Basis.looking_at(forward)


## Whichever magazine the closing hand is nearest to: prioritize the old one in the well,
## otherwise pick the nearest available spare magazine in the stock rack.
func _take_magazine(local: Vector3) -> void:
	var well := local.distance_to(MAG_WELL + Vector3.DOWN * 0.03) if seated else INF
	if seated and well <= MAG_REACH:
		_pulling_mag = true
		_pull_start = local.y
		return
	var rack := INF
	for i in spares:
		rack = minf(rack, local.distance_to(Model.spare(i).origin))
	if rack <= MAG_REACH and not seated:
		_carrying_mag = true
		_magazine_shown = true


func _move_magazine(local: Vector3) -> void:
	if _pulling_mag:
		# The well only lets it slide straight down.
		var drop := maxf(0, _pull_start - local.y)
		_magazine = Transform3D(Basis.IDENTITY, MAG_WELL + Vector3.DOWN * drop)
		if drop > MAG_PULL:
			_pulling_mag = false
			_carrying_empty = true
			_unseat()
	elif _carrying_empty:
		_magazine = Transform3D(Basis.IDENTITY, local)
	elif _carrying_mag:
		_magazine = Transform3D(Basis.IDENTITY, local)
		var off := local - MAG_WELL
		if Vector2(off.x, off.z).length() < 0.11 and off.y > -0.20 and off.y < 0.08:
			# Lined up below the well. Push it home.
			_magazine.origin = Vector3(MAG_WELL.x, minf(local.y, MAG_WELL.y), MAG_WELL.z)
			if off.y > -0.038:
				_load()


func hint(_vr := true) -> String:
	if not drawn:
		return "Hold right grip behind shoulder to draw rifle"
	var warning := "Dry • " if _dry > 0 else ""
	if action == Action.EMPTY:
		if _carrying_mag:
			return warning + "Push magazine up into the well"
		if _carrying_empty:
			return warning + "Release grip to drop empty magazine"
		if seated:
			return warning + "Left grip on old magazine • pull down"
		return warning + "Left grip on spare magazine in stock"
	var prompt := ""
	if ammo_in_mag == 0:
		prompt = "Empty"
	elif action == Action.CHAMBERED:
		prompt = "Right trigger to fire • stick sights"
		if supported:
			prompt += " • braced"
		else:
			prompt += " • left grip fore-end to brace"
	elif action == Action.OPEN:
		prompt = "Push bolt forward to chamber"
	else:
		prompt = "Left grip on bolt • pull back"
	return warning + "%s   W %+d  E %+d" % [prompt, windage, elevation]
