extends SceneTree
## Each subtree has an independent network stack. Requires free UDP 28501/28502.
## Run with godot --headless --xr-mode off --script res://tests/lan_test.gd
const LAN := preload("res://scripts/lan_session.gd")
const View := preload("res://scripts/racer_view.gd")
const Athlete := preload("res://scripts/skier_mesh.gd")

var starts := []
var contacts := []


func _initialize() -> void:
	_run.call_deferred()


func _session(branch: String) -> LAN:
	var world := Node.new()
	world.name = branch
	root.add_child(world)
	set_multiplayer(SceneMultiplayer.new(), world.get_path())
	var session := LAN.new()
	session.name = "LAN"
	world.add_child(session)
	session.race_started.connect(func(mode, bots, ids): starts.append([mode, bots, ids]))
	session.interaction.connect(func(sender, target, action, data):
		contacts.append([session.local_id, sender, target, action, data]))
	return session


func _wait_until(message: String, test: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 4000
	while not test.call():
		if Time.get_ticks_msec() > deadline:
			push_error(message)
			quit(1)
			return false
		await process_frame
	print("PASS ", message)
	return true


func _run() -> void:
	var host := _session("Host")
	var a := _session("Alice")
	var b := _session("Bob")
	host.host()
	a.join_first()
	if not a.busy:
		push_error("Discovery should mark the client busy")
		quit(1)
		return
	if not await _wait_until("UDP discovery and ENet join", func():
		return a.connected and not a.busy and a.ids == host.ids):
		return

	b.join("127.0.0.1")
	if not await _wait_until("shared grid", func():
		return host.ids.size() == 3 and host.ids == b.ids and host.ids == a.ids):
		return

	a.start_race("sprint", 1)
	host.start_race("individual", 6)
	var expected := ["individual", 3, host.ids.duplicate()]
	if not await _wait_until("host starts everyone and caps bots", func():
		return starts == [expected, expected, expected]):
		return

	var pose := {"position": Vector3(5, 0, 0)}
	a.publish(pose)
	if not await _wait_until("relayed pose", func():
		return host.states.get(a.local_id) == pose and b.states.get(a.local_id) == pose):
		return

	# Verify compact wire packing & LAN relay of real VR hands, head, fallen & posture state.
	var lhand := Transform3D(Basis.from_euler(Vector3(.35, -.4, .2)), Vector3(-.28, 1.32, -.34))
	var rhand := Transform3D(Basis.from_euler(Vector3(-.5, .25, -.15)), Vector3(.31, 1.58, -.22))
	var rich := {
		"pos": Vector3(2, 0, -4), "yaw": .5, "lhand": lhand, "rhand": rhand,
		"head": Vector3(-.18, .42, .09), "head_h": 1.28, "fall_t": 1.65, "fall_dir": -1.0,
		"tech": "diagonal_stride", "item": View.HeldItem.POLES, "carve": .45, "tuck": .3
	}
	var packed := LAN.pack_state(rich)
	var wire_bytes: PackedByteArray = packed.get(LAN.WIRE_POSE_KEY, PackedByteArray())
	if wire_bytes.is_empty() or wire_bytes.size() > 48:
		push_error("Compact pose wire buffer unexpected size: %d" % wire_bytes.size())
		quit(1)
		return
	await create_timer(.06).timeout
	a.publish(rich)
	if not await _wait_until("relayed compact VR hand & fall pose", func():
		var rx: Dictionary = b.states.get(a.local_id, {})
		if not (rx.has("lhand") and rx.has("rhand") and rx.has("head")):
			return false
		return rx.lhand.origin.distance_to(lhand.origin) < .002 \
			and rx.rhand.origin.distance_to(rhand.origin) < .002 \
			and rx.lhand.basis.get_rotation_quaternion().angle_to(lhand.basis.get_rotation_quaternion()) < .005 \
			and rx.head.distance_to(rich.head) < .005 \
			and absf(rx.head_h - 1.28) < .005 \
			and absf(rx.fall_t - 1.65) < .005 \
			and rx.tech == View.Technique.DIAGONAL_STRIDE \
			and rx.item == View.HeldItem.POLES \
			and absf(rx.carve - .45) < .02 \
			and absf(rx.tuck - .3) < .02):
		return

	# Verify 3rd-person RacerView 2-bone arm IK, fallen sprawl/recovery, and snowplow/tuck stances.
	if not _verify_avatar_poses():
		quit(1)
		return

	var bots := {}
	for i in 3:
		bots[-i - 1] = {"gun": Transform3D.IDENTITY, "pos": Vector3(i, 0, 0)}
	host.publish({"bots": bots})
	if not await _wait_until("hosted bot poses", func():
		return a.states.get(1, {}).get("bots") == bots and b.states.get(1, {}).get("bots") == bots):
		return

	a.interact(b.local_id, "tackle", {"force": 5})
	b.interact(-1, "slap")
	var tackle := [b.local_id, a.local_id, b.local_id, "tackle", {"force": 5}]
	var slap := [1, b.local_id, -1, "slap", {}]
	if not await _wait_until("peer contact and bot contact", func():
		return contacts.size() == 2 and tackle in contacts and slap in contacts):
		return

	var departed := a.local_id
	a.leave()
	if not await _wait_until("departures clean up remote state", func():
		return departed not in host.ids and departed not in b.ids \
			and host.states.is_empty() and b.states.keys() == [1]):
		return
	host.leave()
	if not await _wait_until("returns offline on host departure", func():
		return not b.connected and b.ids == [1] and b.states.is_empty()):
		return
	quit(0)


func _verify_avatar_poses() -> bool:
	var view := View.new()
	root.add_child(view)
	view.build(1, false)
	var base := {
		"pos": Vector3.ZERO, "yaw": 0.0, "ski": true, "down": false, "drawn": false,
		"prone": false, "fallen": false, "gun": Transform3D.IDENTITY, "poles": Vector3.ZERO,
		"hits": 0, "lap": 1, "time": 0.0, "sights": Vector2i.ZERO, "label": "TEST"
	}
	# 1. Real VR hand positions drive 2-bone analytical arm IK and pole pose.
	var wave := base.duplicate()
	wave.down = true
	wave.item = View.HeldItem.NONE
	wave.lhand = Transform3D(Basis.IDENTITY, Vector3(-.26, 1.56, -.22))
	wave.rhand = Transform3D(Basis.IDENTITY, Vector3(.29, 1.72, -.18))
	view.display(wave, .016)
	var rh := view.hand_pose(1)
	if rh.origin.distance_to(wave.rhand.origin) > .08:
		push_error("3rd-person right hand did not track real VR hand: %s vs %s" % [rh.origin, wave.rhand.origin])
		view.queue_free()
		return false
	var upper_pose := view.rig.get_bone_pose(Athlete.SIDE + 8 + Athlete.UPPER)
	var fore_pose := view.rig.get_bone_pose(Athlete.SIDE + 8 + Athlete.FORE)
	if not (upper_pose.is_finite() and fore_pose.is_finite()):
		push_error("2-bone arm IK produced non-finite bone poses")
		view.queue_free()
		return false
	print("PASS 3rd-person real hand IK tracking")

	# 2. Fallen/tumbled state tilts rig onto snow, splays skis, then recovers cleanly.
	var down_state := base.duplicate()
	down_state.fallen = true
	down_state.fall_t = 1.4
	for _i in 15:
		view.display(down_state, .03)
	if not view.is_fallen() or view.fall_amount() < .75 or view.rig.transform.basis.y.y > .45:
		push_error("Fallen skier did not sprawl onto snow (fall=%.2f, up.y=%.2f)" % [view.fall_amount(), view.rig.transform.basis.y.y])
		view.queue_free()
		return false
	var rec_state := base.duplicate()
	rec_state.fallen = false
	rec_state.fall_t = 0.0
	for _i in 45:
		view.display(rec_state, .03)
	if view.is_fallen() or view.rig.transform.basis.y.y < .95:
		push_error("Fallen skier did not recover upright (fall=%.2f)" % view.fall_amount())
		view.queue_free()
		return false
	print("PASS 3rd-person fallen sprawl and recovery")

	# 3. Snowplow braking wedges skis inward (left ski points +X, right ski points -X).
	var brake_state := base.duplicate()
	brake_state.tech = "brake"
	for _i in 25:
		view.display(brake_state, .04)
	var lski := view.rig.get_bone_pose(Athlete.SIDE + Athlete.SKI)
	var rski := view.rig.get_bone_pose(Athlete.SIDE + 8 + Athlete.SKI)
	if (-lski.basis.z).x <= .15 or (-rski.basis.z).x >= -.15:
		push_error("Snowplow braking skis did not wedge inward: L=%s R=%s" % [-lski.basis.z, -rski.basis.z])
		view.queue_free()
		return false
	print("PASS 3rd-person snowplow braking stance")
	view.queue_free()
	return true
