extends SceneTree

const Smg := preload("res://scripts/submachine_gun.gd")
var _failed := 0

func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		printerr("FAIL: ", label)
		_failed += 1


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	var game: BiathlonGame = scene.instantiate()
	game.score_path = ""
	root.add_child(game)
	await process_frame
	await process_frame

	# 1. SMG exists and is placed in the forest along the course
	var smg: Smg = game._smg
	_check(smg != null, "SubmachineGun node instantiated in BiathlonGame")
	_check(smg._stand_pos.length() > 10.0, "SMG placed in forest away from origin")
	_check(not smg.held, "SMG starts on forest pickup stand (not held)")

	# 2. SMG unlimited magazine: fire 25 consecutive rounds without reloading
	game.start_race("sprint")
	await process_frame
	smg.sim_pickup()
	_check(smg.held, "SMG sim_pickup holds SMG")
	var fired_count := 0
	for i in 25:
		if smg.try_fire():
			fired_count += 1
		smg._fire_cooldown = 0.0
	_check(fired_count == 25, "SMG fires 25 consecutive rounds with unlimited magazine")
	smg.sim_drop()
	_check(not smg.held, "SMG sim_drop releases SMG")
	smg.reset_pickup()
	_check(not smg.held, "SMG reset_pickup restores forest stand state")

	# 3. Wrist HUD depth test & hidden when shooting/aiming
	var wrist_mesh: MeshInstance3D = null
	for child in game._wrist_hud.get_children():
		if child is MeshInstance3D and child.material_override is StandardMaterial3D:
			var m: StandardMaterial3D = child.material_override
			if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				wrist_mesh = child
				break
	_check(wrist_mesh != null, "Wrist HUD display quad found")
	if wrist_mesh:
		var mat: StandardMaterial3D = wrist_mesh.material_override
		_check(not mat.no_depth_test, "Wrist HUD uses depth testing (never draws over rifle/hands)")
	game._rifle.sim_action("draw")
	game._update_wrist_hud_visibility()
	_check(not game._wrist_hud.visible, "Wrist HUD is hidden when rifle is drawn")

	# 4. Rifle reload never hijacked by fore-end without grip / during empty action
	var rifle: BiathlonRifle = game._rifle
	rifle.reset_stage(true)
	rifle.drawn = true
	rifle.global_transform = Transform3D.IDENTITY
	# Move left hand near fore-end WITHOUT grip -> must NOT attach
	rifle._handle_left(Vector3(0, -0.025, -0.34), false, Transform3D.IDENTITY)
	_check(not rifle.supported, "Left hand near fore-end without grip does not attach")
	# Move left hand near fore-end WITH grip while EMPTY -> must NOT attach (reloading priority)
	rifle._handle_left(Vector3(0, -0.025, -0.34), true, Transform3D.IDENTITY)
	_check(not rifle.supported, "Fore-end does not hijack left hand while rifle is empty/reloading")
	rifle._handle_left(Vector3(0, -0.025, -0.34), false, Transform3D.IDENTITY)

	# Grab spare magazine and push into mag well
	var spare_pos: Vector3 = BiathlonRifle.Model.spare(rifle.spares - 1).origin
	rifle._handle_left(spare_pos, true, Transform3D.IDENTITY)
	_check(rifle._carrying_mag, "Left grip on spare magazine picks it up cleanly")
	rifle._handle_left(BiathlonRifle.MAG_WELL + Vector3(0, -0.01, 0), true, Transform3D.IDENTITY)
	_check(rifle.seated and rifle.ammo_in_mag == 5, "Pushing magazine into well seats 5 rounds cleanly")
	rifle._handle_left(BiathlonRifle.MAG_WELL, false, Transform3D.IDENTITY)

	# Chamber round, then deliberately grip fore-end -> attaches; release -> detaches
	rifle.sim_action("bolt")
	rifle.sim_action("bolt")
	_check(rifle.action == BiathlonRifle.Action.CHAMBERED, "Bolt cycles cleanly to chambered")
	rifle._handle_left(Vector3(0, -0.025, -0.34), true, Transform3D.IDENTITY)
	_check(rifle.supported, "Deliberate left grip on fore-end attaches cleanly when chambered")
	rifle._handle_left(Vector3(0, -0.025, -0.34), false, Transform3D.IDENTITY)
	_check(not rifle.supported, "Releasing left grip detaches fore-end cleanly")

	# 5. Rifle VR grip-to-hold: releasing right grip stows rifle while preserving ammo & sights
	var cam := Camera3D.new()
	var left_xr := XRController3D.new()
	var right_xr := XRController3D.new()
	root.add_child(cam)
	root.add_child(left_xr)
	root.add_child(right_xr)
	rifle.adjust_sights(2, -1)
	rifle.update_pose(cam, left_xr, right_xr, true, true, 80.0)
	_check(not rifle.drawn, "Releasing right grip in VR stows rifle (no autoholding)")
	_check(rifle.ammo_in_mag == 5 and rifle.seated and rifle.action == BiathlonRifle.Action.CHAMBERED, "Stowing rifle preserves loaded magazine and chambered round")
	_check(rifle.windage == 2 and rifle.elevation == -1, "Stowing rifle preserves sight adjustments")

	game.queue_free()
	cam.queue_free()
	left_xr.queue_free()
	right_xr.queue_free()
	if _failed == 0:
		print("ALL SMG & VR UX TESTS PASSED")
	quit(0 if _failed == 0 else 1)
