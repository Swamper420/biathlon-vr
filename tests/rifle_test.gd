extends SceneTree
## Run with godot --headless --xr-mode off --script res://tests/rifle_test.gd

const Rifle := preload("res://scripts/biathlon_rifle.gd")
const Hands := preload("res://scripts/player_hands.gd")
const Impacts := preload("res://scripts/impact_fx.gd")
const STEP := 1.0 / 90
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
	rifle._process(0.12)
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
	_check(rifle.ammo_in_mag == 0, "Nothing to load at the hip")
	_reload(camera, rifle, left, right, left_input)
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
	left_input.set_input("grip", 1.0)
	rifle.set_motion(0.01, 0, 0, false)
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(rifle.supported, "Fore-end braces with deliberate left grip")
	left.position.x += 0.01
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(absf(rifle.global_basis.z.x) < 0.02, "Supported aim filters small hand movements")
	left.position.x += 0.45
	rifle.update_pose(camera, left, right, true, true, 70)
	_check(not rifle.supported, "Moving the hand away releases support")
	_check(rifle.try_fire(), "Full physical stroke chambers round")
	_second_stage(camera, rifle, left, right, left_input, right_input)
	_tracked_hands(camera, rifle, left, right, left_input, right_input)
	XRServer.remove_tracker(left_input)
	XRServer.remove_tracker(right_input)
	rifle.free()
	_handling(camera)
	_aim_assist(camera)
	await _effects()
	if not failed:
		print("Rifle tests passed")
	quit(1 if failed else 0)


func _grip(rifle: Rifle, camera: Camera3D, left: XRController3D, right: XRController3D, input: XRControllerTracker, at: Vector3, grip: float) -> void:
	input.set_input("grip", grip)
	left.position = rifle.global_transform * at
	rifle.update_pose(camera, left, right, true, true, 70)


## Take the next full magazine out of the stock and push it up into the well.
func _reload(camera: Camera3D, rifle: Rifle, left: XRController3D, right: XRController3D, input: XRControllerTracker) -> void:
	var rack: Vector3 = Rifle.Model.spare(rifle.spares - 1).origin
	_grip(rifle, camera, left, right, input, rack, 0.0)
	_grip(rifle, camera, left, right, input, rack, 1.0)
	_check(rifle.manipulating() == "magazine" and rifle.ammo_in_mag == 0, "Magazine comes out of the stock")
	_grip(rifle, camera, left, right, input, Rifle.MAG_WELL + Vector3.DOWN * 0.10, 1.0)
	_check(rifle.ammo_in_mag == 0, "Not loaded until it is pushed home")
	_grip(rifle, camera, left, right, input, Rifle.MAG_WELL, 1.0)
	_check(rifle.ammo_in_mag == 5 and rifle.seated, "Magazine travels from the stock to the well")


func _second_stage(camera: Camera3D, rifle: Rifle, left: XRController3D, right: XRController3D, input: XRControllerTracker, right_input: XRControllerTracker) -> void:
	rifle.reset_stage()
	_check(rifle.seated and rifle.ammo_in_mag == 0, "The empty magazine stays in for the next stage")
	right.position = camera.position + Vector3(0.19, -0.12, 0.14)
	right_input.set_input("grip", 1.0)
	_grip(rifle, camera, left, right, input, Vector3(0, -1, 0), 0.0)
	right_input.set_input("primary", Vector2.ZERO)
	right.position = camera.position + Vector3(0, -0.12, -0.25)
	_grip(rifle, camera, left, right, input, Vector3(0, -1, 0), 0.0)
	var rack: Vector3 = Rifle.Model.spare(rifle.spares - 1).origin
	_grip(rifle, camera, left, right, input, rack, 0.0)
	_grip(rifle, camera, left, right, input, rack, 1.0)
	_grip(rifle, camera, left, right, input, Rifle.MAG_WELL, 1.0)
	_check(rifle.ammo_in_mag == 0, "A second magazine does not fit")
	_check(rifle.hint(true).contains("old magazine"), "The hint says what to do")
	var held := Rifle.MAG_WELL + Vector3.DOWN * 0.03
	_grip(rifle, camera, left, right, input, held, 0.0)
	_grip(rifle, camera, left, right, input, held, 1.0)
	_grip(rifle, camera, left, right, input, held + Vector3.DOWN * 0.02, 1.0)
	_check(rifle.seated, "A short tug leaves it in")
	_grip(rifle, camera, left, right, input, held + Vector3.DOWN * 0.08, 1.0)
	_check(not rifle.seated and rifle.manipulating() == "magazine", "The old magazine slides out")
	_grip(rifle, camera, left, right, input, held + Vector3(-0.2, -0.2, 0), 0.0)
	_check(rifle._loose.visible and rifle.manipulating() == "", "It drops when the hand opens")
	for frame in 120:
		rifle._process(STEP)
	_check(rifle._loose.global_position.y < 0.08 and not rifle._falling(), "It lands on the mat")
	_reload(camera, rifle, left, right, input)


func _stand(camera: Camera3D) -> Rifle:
	var rifle := Rifle.new()
	root.add_child(rifle)
	camera.transform = Transform3D(Basis.IDENTITY, Vector3(2.75, 1.55, 0))
	rifle.desktop_key(KEY_G)
	return rifle


func _hold(rifle: Rifle, camera: Camera3D, seconds: float, breath := 0.0, bpm := 70.0) -> void:
	for frame in roundi(seconds / STEP):
		rifle.set_motion(STEP, breath, 0, false)
		rifle.update_pose(camera, null, null, false, true, bpm)
		rifle._process(STEP)


func _chamber(rifle: Rifle) -> void:
	rifle.desktop_key(KEY_L)
	rifle.desktop_key(KEY_B)
	rifle.desktop_key(KEY_B)


func _handling(camera: Camera3D) -> void:
	var rifle := _stand(camera)
	_hold(rifle, camera, STEP)
	_check(rifle.drawn and rifle.visual_transform().origin.distance_to(rifle.global_position) > 0.2, "Model swings up from the hip")
	_chamber(rifle)
	_check(rifle.can_fire() and rifle.spares == 3, "Keys act during the draw and use up a spare")
	var muzzle := [Vector3.ZERO, Vector3.ZERO]
	rifle.fired.connect(func(at: Vector3, direction: Vector3): muzzle.assign([at, direction]))
	_check(rifle.try_fire(), "Fires during the draw")
	_check(muzzle[0].is_equal_approx(rifle.global_transform * Rifle.MUZZLE) and muzzle[1].is_equal_approx(-rifle.global_basis.z), "Shots follow the bore, not the animation")
	# Compare the muzzle climb with the same moments of an identical, unfired hold.
	var calm := _stand(camera)
	calm._time = rifle._time
	_hold(rifle, camera, 0.05)
	_hold(calm, camera, 0.05)
	var climb := rifle.global_basis.z.angle_to(calm.global_basis.z)
	_check(climb > 0.001 and climb < 0.02, "Shot lifts the aim")
	_hold(rifle, camera, 1.2)
	_hold(calm, camera, 1.2)
	_check(rifle.global_basis.z.angle_to(calm.global_basis.z) < climb * 0.05, "Aim settles by itself")
	calm.free()
	_check(rifle.visual_transform().is_equal_approx(rifle.global_transform), "Model rests on the bore")

	rifle.desktop_key(KEY_B)
	_check(rifle.manipulating() == "bolt", "Bolt is being worked")
	_hold(rifle, camera, 3.0)
	var brass: Dictionary = rifle._brass[0]
	_check(rifle._case.visible and brass.speed == Vector3.ZERO and absf(brass.at.y - 0.064) < 0.001, "Brass lies on the mat")
	_hold(rifle, camera, Rifle.CASE_LIFE)
	_check(not rifle._case.visible and not rifle.is_processing(), "Old brass is removed and the rifle idles")
	rifle.reset_stage()
	_check(not rifle.drawn and rifle.in_hands(), "Logical stow is immediate, the model is lowered")
	_hold(rifle, camera, 0.6)
	_check(not rifle.in_hands(), "Rifle reaches the back")
	for stage in 4:
		rifle.reset_stage()
		rifle.desktop_key(KEY_G)
		rifle.desktop_key(KEY_L)
		_check(rifle.ammo_in_mag == 0 and not rifle.seated, "The first press takes the old magazine out")
		rifle.desktop_key(KEY_L)
		_check(rifle.ammo_in_mag == 5, "Loading never runs out")
	_check(rifle.spares == 3, "Rack refills after the last magazine")

	rifle.reset_stage(true)
	rifle.desktop_key(KEY_G)
	_check(rifle.trigger_feedback(0.6, null) == 0, "No wall on an empty rifle")
	_chamber(rifle)
	var wall := [rifle.trigger_feedback(0.1, null), rifle.trigger_feedback(0.45, null), rifle.trigger_feedback(0.65, null)]
	_check(wall[0] == 0 and wall[1] > 0.2 and wall[1] < wall[2] and wall[2] == 1.0, "Trigger resistance builds to the break")

	# Identical moments, so only heart rate, settling and patience differ.
	var spread := []
	for setup: Vector2 in [Vector2(70, 0.5), Vector2(170, 0.5), Vector2(170, 0.0)]:
		var other := _stand(camera)
		other._time = 50.0
		_hold(other, camera, 1.5, setup.y, setup.x)
		var low := Vector3.ONE
		var high := -Vector3.ONE
		var last := -other.global_basis.z
		var jump := 0.0
		for frame in 270:
			_hold(other, camera, STEP, setup.y, setup.x)
			var bore := -other.global_basis.z
			low = low.min(bore)
			high = high.max(bore)
			jump = maxf(jump, bore.angle_to(last))
			last = bore
		spread.append((high - low).length())
		_check(jump < 0.0007, "Sway is continuous")
		other.free()
	_check(spread[1] > spread[0] * 1.5, "Heart rate widens the wander")
	_check(spread[2] < spread[1] * 0.95, "Settling between breaths steadies the muscles")
	rifle.free()


func _aim_assist(camera: Camera3D) -> void:
	var targets: Array[BiathlonTarget] = []
	for x in [2.85, 4.4]:
		var target := BiathlonTarget.new()
		target.position = Vector3(x, 1.55, -50)
		root.add_child(target)
		targets.append(target)
	var results: Array[Vector3] = []
	# Off without targets, off with targets, on, on with the closest target fallen.
	for setup in 4:
		GameSettings.values["aim_assist"] = int(setup > 1)
		targets[0].is_hit = setup == 3
		var rifle := _stand(camera)
		if setup > 0:
			rifle.assist_targets = targets
		_hold(rifle, camera, 1.0, 1.0, 160)
		results.append(-rifle.global_basis.z)
		rifle.free()
	GameSettings.values.erase("aim_assist")
	_check(results[0] == results[1], "Assist off ignores targets")
	_check(results[2].x > results[3].x + 0.0003 and results[2].x < 0.0018, "Assist leans towards the target without snapping to it")
	_check(results[2].y < results[1].y - 0.001, "Assist reduces sway")
	for target in targets:
		target.free()


func _bone(hands: Hands, hand: int, bone: int) -> Vector3:
	return hands._rig.global_transform * hands._rig.get_bone_global_pose(Hands._first(hand) + bone).origin


func _desktop_hands(camera: Camera3D) -> void:
	var rifle := Rifle.new()
	var hands := Hands.new()
	root.add_child(rifle)
	root.add_child(hands)
	hands.build(Color.TEAL)
	camera.transform = Transform3D(Basis.IDENTITY, Vector3(2.75, 1.55, 0))
	hands.tick(STEP, camera, null, null, false, rifle, true)
	_check(not hands._rig.visible, "No floating gloves without the rifle")
	rifle.desktop_key(KEY_G)
	var clear := true
	var reached := {}
	for frame in 260:
		if frame == 60:
			rifle.desktop_key(KEY_L)
		elif frame in [150, 190]:
			rifle.desktop_key(KEY_B)
			rifle._bolt_tween.custom_step(1.0)
		_hold(rifle, camera, STEP)
		hands.tick(STEP, camera, null, null, false, rifle, false)
		reached[hands._task[0]] = true
		reached[hands._task[1]] = true
		if frame > 50:
			for hand in 2:
				for bone in Hands.STRAP:
					var at := camera.to_local(_bone(hands, hand, bone))
					clear = clear and (at.z > 0 or Vector2(at.x, at.y).length() > -at.z * 0.09)
	_check(clear, "Gloves stay out of the sight picture")
	_check(reached.has("magazine") and reached.has("bolt") and reached.has("fore") and reached.has("grip"), "Gloves follow every task")
	_check(_bone(hands, 1, 0).distance_to(rifle.global_position) < 0.12, "Firing hand holds the grip")
	_check(_bone(hands, 0, 0).distance_to(rifle.global_transform * Vector3(0, -0.03, -0.3)) < 0.08, "Left hand holds the fore-end")
	hands.free()
	rifle.free()


func _tracked_hands(camera: Camera3D, rifle: Rifle, left: XRController3D, right: XRController3D, left_input: XRControllerTracker, right_input: XRControllerTracker) -> void:
	var hands := Hands.new()
	root.add_child(hands)
	hands.build(Color.TEAL)
	for tracker: XRControllerTracker in [left_input, right_input]:
		tracker.set_pose("default", Transform3D(Basis.IDENTITY, Vector3(-0.3, 1.2, -0.4)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	rifle.reset_stage()
	var reach := []
	for grip: float in [0.0, 1.0]:
		left_input.set_input("grip", grip)
		for frame in 40:
			hands.tick(STEP, camera, left, right, true, rifle, false)
		_check(_bone(hands, 0, 0).distance_to(left.global_position) < 0.08, "Glove stays on its controller")
		reach.append(_bone(hands, 0, 6).distance_to(_bone(hands, 0, 0)))
	_check(reach[1] < reach[0] * 0.75, "Fingers close with the grip")
	rifle.drawn = true
	rifle.supported = true
	for frame in 40:
		hands.tick(STEP, camera, left, right, true, rifle, false)
	_check(_bone(hands, 0, 0).distance_to(rifle.global_transform * Vector3(0, -0.03, -0.3)) < 0.08, "Supporting hand snaps to the fore-end")
	hands.tick(STEP, camera, null, null, false, rifle, false)
	_check(not hands._rig.visible, "VR-only hands stay hidden without active VR trackers")
	hands.free()


func _effects() -> void:
	var impacts := Impacts.new()
	root.add_child(impacts)
	_check(not impacts._pool.visible and not impacts.is_processing(), "Effects idle for free")
	for shot in 40:
		impacts.impact(Vector3(0, 1.3, -50), shot % 2 == 0)
		impacts.muzzle(Vector3.UP, Vector3.FORWARD, Vector3.RIGHT)
	_check(impacts.get_child_count() == 1 and impacts._pool.visible, "All effects share one pool")
	for frame in 40:
		impacts._process(0.1)
	_check(not impacts._pool.visible and not impacts.is_processing(), "Effects end by themselves")
	impacts.impact(Vector3(0, 9, -50), false)
	_check(not impacts._pool.visible, "Shots over the bank leave no puff")
	impacts.free()

	var bullets: Array[BiathlonProjectile] = []
	for i in 2:
		var bullet := BiathlonProjectile.new()
		root.add_child(bullet)
		bullet.set_physics_process(false)
		bullet.launch(Vector3(0, 60, 0), Vector3(0, 0, -260), Vector3(2, 0, 0))
		bullets.append(bullet)
	_check(bullets[0].tracer.mesh == bullets[1].tracer.mesh, "Bullets share one trace")
	await physics_frame
	var at := Vector3(0, 60, 0)
	var velocity := Vector3(0, 0, -260)
	for i in 12:
		bullets[0]._physics_process(STEP)
		velocity.y -= 9.81 * STEP
		velocity += Vector3(2, 0, 0) * 1.3 * STEP
		at += velocity * STEP
	_check(bullets[0].global_position.is_equal_approx(at) and bullets[0].velocity.is_equal_approx(velocity), "Ballistics are unchanged")
	for bullet in bullets:
		bullet.free()
