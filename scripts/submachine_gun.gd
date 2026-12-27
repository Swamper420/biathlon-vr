class_name SubmachineGun
extends Node3D
## Forest-pickup full-auto submachine gun with unlimited magazine and grip-to-hold VR handling.

signal fired(muzzle_pos: Vector3, direction: Vector3)
signal picked_up
signal dropped

const SmgModel := preload("res://scripts/smg_model.gd")
const MUZZLE_SPEED := 310.0
const MUZZLE := Vector3(0, 0.055, -0.38)
const PORT := Vector3(0.025, 0.058, -0.06)
const FOREGRIP := Vector3(0, -0.02, -0.22)
const FIRE_RATE := 14.0
const GRAB_RADIUS := 0.55
const SKI_GRAB_RADIUS := 0.95
const CASES := 28
const CASE_LIFE := 12.0
const RECOIL_TIME := 0.085

var held := false
var supported := false
var on_stand := true

var _stand_pos := Vector3.ZERO
var _stand_yaw := 0.0
var _drop_transform := Transform3D.IDENTITY
var _visual_root: Node3D
var _model: Node3D
var _flash: MeshInstance3D
var _stand: Node3D
var _case: MultiMeshInstance3D
var _brass: Array[Dictionary] = []
var _next_case := 0
var _fire_cooldown := 0.0
var _recoil := 0.0
var _kick := 0.0
var _kick_side := 1.0
var _trigger := 0.0
var _aim := Quaternion.IDENTITY
var _aim_valid := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 9019
	_visual_root = Node3D.new()
	add_child(_visual_root)
	_model = SmgModel.new().build()
	_visual_root.add_child(_model)
	_flash = SmgModel.flash()
	_flash.position = MUZZLE
	_flash.hide()
	_visual_root.add_child(_flash)
	_case = SmgModel.casings(CASES)
	_case.top_level = true
	add_child(_case)
	_case.global_transform = Transform3D.IDENTITY
	_stand = SmgModel.pickup_stand()
	_stand.top_level = true
	add_child(_stand)
	for i in CASES:
		_brass.append({
			"age": CASE_LIFE,
			"at": Vector3.ZERO,
			"speed": Vector3.ZERO,
			"basis": Basis.IDENTITY,
			"spin": Vector3.ZERO,
		})
	_place_cases()
	reset_pickup()


func place_in_forest(pos: Vector3, yaw := 0.0) -> void:
	_stand_pos = pos
	_stand_yaw = yaw
	if _stand:
		_stand.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
		_stand.show()
	reset_pickup()


func reset_pickup() -> void:
	held = false
	supported = false
	on_stand = true
	_aim_valid = false
	_fire_cooldown = 0.0
	_recoil = 0.0
	_trigger = 0.0
	if _flash:
		_flash.hide()
	if _visual_root:
		_visual_root.transform = Transform3D.IDENTITY
	global_transform = _resting()
	_drop_transform = global_transform


## On its left side across the lid of the crate.
func _resting() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _stand_yaw + 1.32) * Basis(Vector3.BACK, PI * .5), _stand_pos + Vector3(0.0, 0.632, 0.0))


func visual_transform() -> Transform3D:
	return _visual_root.global_transform if _visual_root else global_transform


func trigger_value() -> float:
	return _trigger


func sim_pickup() -> void:
	if held:
		return
	held = true
	on_stand = false
	_aim_valid = false
	picked_up.emit()


func sim_drop() -> void:
	if not held:
		return
	held = false
	supported = false
	_aim_valid = false
	_trigger = 0.0
	if _flash:
		_flash.hide()
	if _visual_root:
		_visual_root.transform = Transform3D.IDENTITY
	_drop_transform = global_transform
	dropped.emit()


func try_fire() -> bool:
	if not held or _fire_cooldown > 0.0:
		return false
	_fire_cooldown = 1.0 / FIRE_RATE
	_recoil = RECOIL_TIME
	_kick = 0.45 if supported else 1.0
	_kick_side = _rng.randf_range(-1.0, 1.0)
	if _flash:
		_flash.rotation.z = _rng.randf_range(-PI, PI)
		_flash.scale = Vector3.ONE * _rng.randf_range(0.85, 1.25)
		_flash.show()
	var spread := 0.0108 if supported else 0.024
	var scatter := Basis.from_euler(Vector3(
		_rng.randf_range(-spread, spread),
		_rng.randf_range(-spread, spread),
		0.0
	))
	var dir := (global_basis * scatter * Vector3.FORWARD).normalized()
	fired.emit(global_transform * MUZZLE, dir)
	_eject()
	return true


func update_pose(delta: float, camera: Camera3D, left: XRController3D, right: XRController3D, vr: bool, enabled: bool, rifle_drawn: bool) -> void:
	var dt := maxf(delta, 0.0)
	_fire_cooldown = maxf(0.0, _fire_cooldown - dt)
	_step_recoil(dt)
	if _case and _case.visible:
		_tumble(dt)

	if not held:
		if on_stand:
			global_transform = _resting()
		if vr and enabled and not rifle_drawn and _grip(right):
			var reach := SKI_GRAB_RADIUS if on_stand else maxf(GRAB_RADIUS, 0.85)
			if right.global_position.distance_to(global_position) <= reach:
				sim_pickup()
				if right.get_is_active():
					right.trigger_haptic_pulse("haptic", 160.0, 0.62, 0.065, 0)
			else:
				return
		else:
			return

	if vr:
		if not enabled or rifle_drawn or not _holding_grip(right):
			var drop_y := global_position.y
			if camera != null:
				drop_y = minf(drop_y, camera.global_position.y - 1.42)
			var rest_basis := Basis(Vector3.UP, global_rotation.y) * Basis(Vector3.RIGHT, 0.24) * Basis(Vector3.FORWARD, 0.18)
			global_transform = Transform3D(rest_basis.orthonormalized(), Vector3(global_position.x, drop_y, global_position.z))
			if right and right.get_is_active():
				right.trigger_haptic_pulse("haptic", 95.0, 0.20, 0.03, 0)
			sim_drop()
			return

		global_transform = right.global_transform
		supported = false
		if _holding_grip(left):
			var local_left := to_local(left.global_position)
			if local_left.distance_to(FOREGRIP) < 0.15:
				var forward := left.global_position - global_position + global_basis.y * 0.02
				if forward.length_squared() > 0.0004 and absf(forward.normalized().dot(Vector3.UP)) < 0.98:
					supported = true
					global_basis = Basis.looking_at(forward)

		var orientation := global_basis.get_rotation_quaternion()
		if _aim_valid and supported:
			orientation = _aim.slerp(orientation, 1.0 - exp(-22.0 * dt)).normalized()
		_aim = orientation
		_aim_valid = true
		global_basis = Basis(_aim)

		_trigger = clampf(right.get_float("trigger"), 0.0, 1.0)
		if _trigger > 0.45 and try_fire():
			if right.get_is_active():
				right.trigger_haptic_pulse("haptic", 210.0, 0.42 if supported else 0.62, 0.032, 0)
			if supported and left and left.get_is_active():
				left.trigger_haptic_pulse("haptic", 185.0, 0.30, 0.028, 0)
	elif camera != null:
		global_transform = camera.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.16, -0.14, -0.35))


func _step_recoil(delta: float) -> void:
	if _recoil > 0.0:
		_recoil = maxf(0.0, _recoil - delta)
		var age := RECOIL_TIME - _recoil
		var kick := _kick * minf(1.0, age / 0.005) * exp(-age * 24.0) * (_recoil / RECOIL_TIME)
		if _flash:
			_flash.visible = age < 0.022
		if _visual_root:
			_visual_root.transform = Transform3D(
				Basis.from_euler(Vector3(0.055 * kick, _kick_side * 0.016 * kick, _kick_side * 0.022 * kick)),
				Vector3.BACK * kick * 0.022
			)
	elif _visual_root and _visual_root.transform != Transform3D.IDENTITY:
		_visual_root.transform = Transform3D.IDENTITY
		if _flash:
			_flash.hide()


func _eject() -> void:
	if not _case:
		return
	var shell := _brass[_next_case]
	_next_case = (_next_case + 1) % CASES
	shell.at = visual_transform() * PORT
	shell.basis = visual_transform().basis.orthonormalized() * Basis(Vector3.RIGHT, PI / 2)
	shell.speed = global_basis * Vector3(
		_rng.randf_range(1.6, 2.35),
		_rng.randf_range(1.0, 1.55),
		_rng.randf_range(-0.15, 0.35)
	)
	shell.spin = Vector3(
		_rng.randf_range(-14.0, 14.0),
		_rng.randf_range(14.0, 28.0),
		_rng.randf_range(-34.0, -18.0)
	)
	shell.age = 0.0
	_place_cases()


func _place_cases() -> void:
	if not _case:
		return
	_case.visible = false
	for i in CASES:
		var shell := _brass[i]
		if shell.age < CASE_LIFE:
			_case.visible = true
			var fade := minf(1.0, (CASE_LIFE - shell.age) * 2.5)
			_case.multimesh.set_instance_transform(i, Transform3D(shell.basis.scaled(Vector3.ONE * fade), shell.at))
		else:
			_case.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.DOWN))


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
		if turn.length_squared() > 0.0:
			shell.basis = (Basis(turn.normalized(), turn.length()) * shell.basis).orthonormalized()
		var floor_y := _stand_pos.y
		if at.y < floor_y:
			at.y = floor_y
			shell.speed = Vector3.ZERO
			var axis: Vector3 = (shell.basis.y * Vector3(1, 0, 1)).normalized()
			axis = axis if axis.length_squared() > 0.0 else Vector3.RIGHT
			shell.basis = Basis(axis.cross(Vector3.UP), axis, Vector3.UP).orthonormalized()
		shell.at = at
	_place_cases()


func _grip(controller: XRController3D) -> bool:
	return controller != null and (controller.get_float("grip") > 0.55 or controller.is_button_pressed("grip_click"))


func _holding_grip(controller: XRController3D) -> bool:
	return controller != null and (controller.get_float("grip") > 0.35 or controller.is_button_pressed("grip_click"))
