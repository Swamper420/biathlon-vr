extends SceneTree
## Screenshots for judging the game against docs/REALISM.md.
## godot --xr-mode off --resolution 1280x720 --script res://tests/look.gd -- OUT_DIR [presets] [views] [fov]
## presets are digits such as 02, views are names from VIEWS separated by commas.
## name: [trail distance, lateral, eye height, yaw relative to the trail, pitch] in metres and degrees.
const VIEWS := {
	"start": [2, 0, 1.6, 0, -4], "climb": [70, 0, 1.6, 0, 0], "forest": [128, 0, 1.6, 35, 6], "hairpin": [150, 0, 1.6, -10, 0],
	"summit": [208, -2, 1.6, 90, 0], "summit_out": [208, -2, 1.6, -60, 6], "descent": [262, 0, 1.6, 0, -2], "bend": [322, 0, 1.6, 0, 0],
	"snow": [120, 0, 1.6, 0, -38], "stadium": [352, 0, 1.6, 0, 2],
}
## name: [eye, target]
const FIXED := {
	"booth": [Vector3(-15, 1.7, 9), Vector3(-19, 3, 19)],
	"range": [Vector3(0, 1.6, 2), Vector3(0, 6, -50)], "targets": [Vector3(1, 1.4, -42), Vector3(0, .9, -50)],
	"stands": [Vector3(4, 1.6, 6), Vector3(-10, 3, 20)], "chalet": [Vector3(22, 1.7, 6), Vector3(34, 4, -5)],
	"air": [Vector3(-60, 45, 130), Vector3(0, 0, 20)], "start_gate": [Vector3(20, 1.6, 9.6), Vector3(27, 1.1, 7)], "crowd": [Vector3(-8, 1.8, 13), Vector3(-10, 2.2, 21)],
}
## Close views of people and guns. Offset from the subject, in its own frame.
const CLOSE := {
	"racer": [Vector3(1.3, 1.5, -2.0), Vector3(0, 1.0, 0)], "face": [Vector3(.35, 1.72, -.8), Vector3(0, 1.55, 0)], "back": [Vector3(-.7, 1.6, 1.6), Vector3(0, 1.1, 0)],
}
var game: BiathlonGame


func _initialize() -> void:
	_run.call_deferred()


func _hold() -> void:
	var gun: BiathlonRifle = game._rifle
	gun.visible = true
	gun._visual_root.show()
	game.hands.visible = true
	for i in 30:
		game.hands._hold_rifle(.05, gun, true)
		game.hands._place(0, .05, "fore", gun.visual_transform() * game.hands._fore_end(), game.hands._bend(game.hands.CRADLE, game.hands.CRADLE, 1, 1))
	game.hands._rig.show()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var presets := args[1] if args.size() > 1 else "0"
	var views := Array(args[2].split(",")) if args.size() > 2 else VIEWS.keys() + FIXED.keys()
	game = load("res://scenes/main.tscn").instantiate()
	game.score_path = ""
	root.add_child(game)
	game.bot_count = 3
	game.start_race()
	for i in 20:
		await process_frame
	game.set_process(false)
	game._hud.visible = false
	game._wrist_hud.visible = false
	game._rifle.visible = false
	game.hands.visible = false
	var camera := Camera3D.new()
	camera.far = 16000
	camera.fov = float(args[3]) if args.size() > 3 else 75.0
	root.add_child(camera)
	camera.make_current()
	for preset in presets:
		GameSettings.values["conditions"] = int(preset)
		game._apply_settings()
		for view: String in views:
			if view.begins_with("gun"):
				_hold()
				var gun := game._rifle.visual_transform()
				var side := -1.0 if view == "gun_left" else 1.0
				camera.look_at_from_position(gun * Vector3(.42 * side, .26, .34), gun * Vector3(0, -.02, -.10))
			elif view == "smg":
				var crate: Vector3 = game._smg._stand_pos
				camera.look_at_from_position(crate + Vector3(.9, 1.5, 1.0), crate + Vector3(0, .5, 0))
			elif view == "watch":
				# The left hand in front of the chest, as if to read the time.
				camera.look_at_from_position(Vector3(4, 1.65, 9), Vector3(4, 1.30, 8.7))
				var wrist := Transform3D(Basis(Vector3.UP, -PI * .45) * Basis(Vector3.BACK, -.5), Vector3(4.05, 1.36, 8.72))
				game.hands.visible = true
				game.hands._rig.global_position = wrist.origin
				game.hands._place(1, 1, "away", Transform3D(Basis.IDENTITY, Vector3(4, -5, 9)), game.hands._bend(game.hands.POLE, game.hands.POLE, 1, 1))
				for i in 30:
					game.hands._place(0, .05, "read", wrist, game.hands._bend(game.hands.POLE, game.hands.POLE, 1, 1))
				game.hands._rig.show()
				game._rifle.visible = false
				game._wrist_hud.update_panel({"wrist": true, "top": "LAP 2/3", "time": 754.0, "bpm": 168.0})
				game._wrist_hud.global_transform = game.hands.watch_face()
				game._wrist_hud.visible = true
			elif view in CLOSE:
				var rival: Node3D = game.field.views.values()[-1].body
				var frame := Transform3D(Basis(Vector3.UP, rival.global_rotation.y), rival.global_position)
				camera.look_at_from_position(frame * CLOSE[view][0], frame * CLOSE[view][1])
			elif view in FIXED:
				camera.look_at_from_position(FIXED[view][0], FIXED[view][1])
			else:
				var v: Array = VIEWS[view]
				var at := game._course.track_position(v[0], v[1])
				var ahead := game._course.track_direction(v[0])
				camera.global_position = at + Vector3.UP * v[2]
				camera.rotation = Vector3(deg_to_rad(v[4]), atan2(-ahead.x, -ahead.z) + deg_to_rad(v[3]), 0)
			if game._course._scenery.has_method("follow"):
				game._course._scenery.follow(camera.global_position, true)
			game.atmosphere.tick(.1, camera, Vector3(1, 0, 0), 0)
			for i in 5:
				await process_frame
			root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [view, preset]))
	quit()
