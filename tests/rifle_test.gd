extends SceneTree
## Run with godot --headless --xr-mode off --script res://tests/rifle_test.gd

const Rifle := preload("res://scripts/biathlon_rifle.gd")
var shots := 0
var cycles := 0
var failed := false


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _run() -> void:
	var camera := Camera3D.new()
	var rifle := Rifle.new()
	root.add_child(camera)
	root.add_child(rifle)
	rifle.fired.connect(func(_muzzle: Vector3, _dir: Vector3): shots += 1)
	rifle.cycled.connect(func(): cycles += 1)
	rifle.desktop_key(KEY_L)
	rifle.desktop_key(KEY_B)
	_check(not rifle.try_fire() and rifle.ammo_in_mag == 0, "Must draw first")
	rifle.desktop_key(KEY_G)
	rifle.desktop_key(KEY_L)
	_check(not rifle.try_fire() and rifle.ammo_in_mag == 5, "Unchambered after loading")
	_check(rifle.hint(false).begins_with("Dry"), "Dry trigger explains next step")
	for shot in 5:
		rifle.desktop_key(KEY_B)
		_check(rifle._case.visible == (shot > 0), "Eject only after firing")
		_check(not rifle.try_fire(), "Cannot shoot with open bolt")
		rifle.desktop_key(KEY_B)
		_check(rifle.try_fire(), "Bolt close chambers next round")
		rifle._process(0.01)
		_check(rifle._visual_root.rotation.x > 0 and rifle._flash.visible, "Firing starts recoil")
		rifle._process(0.17)
		_check(is_zero_approx(rifle._visual_root.rotation.x) and not rifle._flash.visible, "Sight recovers")
		rifle.desktop_key(KEY_L)
		_check(not rifle.try_fire() and rifle.ammo_in_mag == 4 - shot, "No repeat fire or refill")
	rifle.desktop_key(KEY_B)
	rifle.desktop_key(KEY_B)
	_check(shots == 5 and cycles == 5 and not rifle.try_fire(), "Only five shots per stage")

	rifle.reset_stage()
	rifle.desktop_key(KEY_G)
	rifle.update_pose(camera, null, null, false, true, 70)
	var bore := -rifle.global_basis.z
	_check(bore.y > 0.003 and bore.y < 0.006, "Default zero compensates drop")
	rifle.adjust_sights(10, -10)
	rifle.update_pose(camera, null, null, false, true, 70)
	var moved := -rifle.global_basis.z - bore
	_check(absf(moved.x - 0.004) < 0.0001 and absf(moved.y + 0.004) < 0.0001, "Sight alignment")
	rifle.slap()
	rifle.update_pose(camera, null, null, false, true, 70)
	_check(absf(rifle.global_basis.z.x) > 0.1, "Slap deflects bore")
	rifle._process(1)
	rifle.update_pose(camera, null, null, false, true, 70)
	_check(absf(rifle.global_basis.z.x) < 0.01, "Slap recovers")
	rifle.reset_stage()
	_check(not rifle.drawn and rifle.windage == 10, "Stow preserves settings")
	rifle.reset_stage(true)
	_check(rifle.windage == 0 and rifle.elevation == 0, "Race reset restores zero")

	# Freeze time to isolate the breath and pulse inputs from fine tremor.
	rifle.desktop_key(KEY_G)
	rifle.set_motion(0, 0, 0, false)
	rifle.update_pose(camera, null, null, false, true, 180)
	var rest := -rifle.global_basis.z
	rifle.set_motion(0, 1, 0, false)
	rifle.update_pose(camera, null, null, false, true, 180)
	var lift := -rifle.global_basis.z.y - rest.y
	_check(lift > 0.006, "Exertion amplifies respiratory movement")
	rifle.set_motion(0, 1, 1, false)
	rifle.update_pose(camera, null, null, false, true, 180)
	_check(-rifle.global_basis.z.y > rest.y + lift, "Pulse moves the bore")
	rifle.set_motion(0, 1, 0, true)
	rifle.update_pose(camera, null, null, false, true, 180)
	_check(-rifle.global_basis.z.y < rest.y + lift * 0.7, "Prone stance reduces sway")
	rifle.set_motion(0.5, 1, 0, true, true)
	rifle.update_pose(camera, null, null, false, true, 180)
	_check(rifle.supported and -rifle.global_basis.z.y < rest.y + lift * 0.42, "Bracing steadies aim")
	rifle.reset_stage()

	# Replay controller poses through Godot's tracker API without a headset.
	var left_input := XRControllerTracker.new()
	var right_input := XRControllerTracker.new()
	left_input.name = "test_left"
	right_input.name = "test_right"
	XRServer.add_tracker(left_input)
	XRServer.add_tracker(right_input)
	var left := XRController3D.new()
	var right := XRController3D.new()
	left.tracker = left_input.name
	right.tracker = right_input.name
	root.add_child(left)
	root.add_child(right)
	camera.position = Vector3(0, 1.65, 0)
	right.position = camera.position + Vector3(0.19, -0.12, 0.14)
	right_input.set_input("grip", 1.0)
	rifle.update_pose(camera, left, right, true, false, 70)
	_check(not rifle.drawn, "Cannot draw outside shooting mat")
	right.position.z = -0.4
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(not rifle.drawn, "Cannot draw in front")
	right.position.z = 0.14
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(rifle.drawn, "Shoulder grip draws rifle")
	right_input.set_input("primary", Vector2.RIGHT)
	right.position = camera.position + Vector3(0, -0.12, -0.25)
	left_input.set_input("grip", 1.0)
	left.position = camera.position + Vector3(-0.2, -0.62, 0)
	rifle.update_pose(camera, left, right, true, true, 70)
	left.position = right.position + Rifle.MAG_WELL
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(rifle.windage == 1, "One click per stick deflection")
	_check(rifle.ammo_in_mag == 5, "Magazine travels from hip to well")
	left.position = right.position + Rifle.BOLT
	rifle.update_pose(camera, left, right, true, true, 70)
	left.position.z += 0.02
	rifle.update_pose(camera, left, right, true, true, 70)
	left_input.set_input("grip", 0.0)
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(not rifle.can_fire(), "Short stroke fails")
	left_input.set_input("grip", 1.0)
	left.position = right.position + Rifle.BOLT
	rifle.update_pose(camera, left, right, true, true, 70)
	left.position.z += Rifle.BOLT_TRAVEL
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(not rifle.can_fire(), "Return stroke required")
	left.position = right.position + Rifle.BOLT
	rifle.update_pose(camera, left, right, true, true, 70)
	left.position = right.position + Vector3(0, -0.025, -0.31)
	left_input.set_input("grip", 0.0)
	rifle.set_motion(0.01, 0, 0, false)
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(rifle.supported, "Fore-end rests in left hand")
	left.position.x += 0.01
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(absf(rifle.global_basis.z.x) < 0.02, "Supported aim filters small hand movements")
	left.position.x += 0.45
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(not rifle.supported, "Moving the hand away releases support")
	_check(rifle.try_fire(), "Full physical stroke chambers round")
	XRServer.remove_tracker(left_input)
	XRServer.remove_tracker(right_input)
	if not failed:
		print("Rifle tests passed")
	quit(1 if failed else 0)
