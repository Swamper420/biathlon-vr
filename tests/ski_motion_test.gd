extends SceneTree
## Deterministic ski dynamics and VR multi-technique controller traces.
## Covers Double Poling, Diagonal Stride (uphill advantage), Skate Skiing,
## Aero Tuck, Snowplow Braking, Rhythm/Flow combo, and tactile signals.
const Motion := preload("res://scripts/ski_motion.gd")
const Tuck := preload("res://scripts/tuck.gd")
var failures := 0


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _initialize() -> void:
	_test_baseline()
	_test_diagonal_stride_detection_and_uphill()
	_test_skate_skiing_and_carving()
	_test_aero_tuck_descent()
	_test_snowplow_braking()
	_test_flow_and_signals()
	print("Ski motion tests finished, %d failures" % failures)
	quit(1 if failures else 0)


func _test_baseline() -> void:
	var motion := Motion.new()
	var gain := motion.stroke(1.0)
	_check(gain.x > 0.0 and gain.y > 0.0, "A push accelerates and raises pulse")
	_check(motion.stroke(1.0) == Vector2.ZERO, "Repeated inputs in one frame must not stack")
	for i in 5:
		motion.glide(7.0, 1.0, 0.0, false)
		motion.stroke(1.0)
	_check(motion.rhythm > 0.9 and is_equal_approx(motion.cadence, 60.0), "Regular pushes establish cadence")
	var steady := motion.rhythm
	motion.glide(7.0, 0.45, 0.0, false)
	motion.stroke(1.0)
	_check(motion.rhythm < steady, "Breaking stride reduces the rhythm bonus")
	var climb := motion.glide(8.0, 0.2, 172.0, false)
	var flat := motion.glide(8.0, 0.2, 0.0, false)
	var descent := motion.glide(8.0, 0.2, 252.0, false)
	_check(climb < flat and flat < descent, "Climbing costs more speed than descending")
	_check(motion.glide(8.0, 0.2, 172.0, false, -1.0) > flat, "Turning around reverses grade")
	_check(motion.glide(0.0, 0.2, 252.0, false) == 0.0, "No downhill creep at rest")
	_check(is_zero_approx(Motion.grade_at(75.0, true)), "Penalty loop ends on flat terrain")
	for i in 30:
		motion.glide(8.0, 0.5, 0.0, false)
		motion.stroke(1.0)
	_check(motion.stamina < 10, "Sprint depletes reserve")
	motion.glide(8.0, 1.0, 0.0, false)
	var tired := motion.stroke(1.0)
	_check(tired.x > 0 and tired.x < gain.x, "Fatigue limits power without immobilizing the player")
	motion.glide(8.0, 3.0, 0.0, false)
	_check(motion.stamina > 10 and motion.cadence == 0, "Coasting restores reserve and ends cadence")
	motion.rest(20)
	_check(motion.stamina == 100 and motion.auto_ready(), "Range recovery readies a fresh push")
	var hands := _skate(false)
	_check(_skate(true) > hands, "Alternating weight transfer supplements synchronized hands")
	var auto := _lap(90, 0.86, 0.0)
	var manual := _lap(90, 1.0, 0.95)
	var sprint := _lap(90, 1.0, 0.48)
	var short := _lap(90, 0.5, 0.95)
	_check(auto >= 38 and auto < 52, "Desktop pacing should preserve lap duration")
	_check(manual < auto and manual < sprint and manual < short, "Pacing should beat spam and short strokes")
	_check(absf(auto - _lap(60, 0.86, 0.0)) < 0.5, "Automatic lap time is stable across frame rates")
	print("400 m lap times • auto %.2f s, steady %.2f s, sprint %.2f s, short %.2f s" % [auto, manual, sprint, short])


func _test_diagonal_stride_detection_and_uphill() -> void:
	# 1. Verify alternating VR hand sweeps are detected as DIAGONAL_STRIDE with L/R hands.
	var detector := DoublePoling.new()
	var head := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.65, 0.0))
	var push_dir := Vector3(0.0, -0.65, 1.0).normalized()
	var left_hits := 0
	var right_hits := 0
	var diag_hits := 0
	for i in range(360):
		var t := i / 90.0
		# Out-of-phase sinusoidal sweeps (left pushes back while right recovers forward).
		var phase_l := 0.5 - 0.5 * cos(t * TAU * 0.9)
		var phase_r := 0.5 - 0.5 * cos((t + 0.55) * TAU * 0.9)
		var left := Vector3(-0.26, 1.25, -0.25) + push_dir * (0.60 * phase_l)
		var right := Vector3(0.26, 1.25, -0.25) + push_dir * (0.60 * phase_r)
		var res := detector.sample_motion(left, right, head, 1.0 / 90.0)
		if res.impulse > 0.0:
			if res.technique == Motion.Technique.DIAGONAL_STRIDE:
				diag_hits += 1
			if res.hand == 1 and res.left_plant > 0.0 and res.right_plant == 0.0:
				left_hits += 1
			elif res.hand == 2 and res.right_plant > 0.0 and res.left_plant == 0.0:
				right_hits += 1
	_check(diag_hits >= 4 and left_hits >= 2 and right_hits >= 2,
		"Alternating hand sweeps trigger diagonal stride on both L/R hands (diag=%d L=%d R=%d)" % [diag_hits, left_hits, right_hits])

	# 2. Verify Diagonal Stride clearly beats Double Poling on steep uphill climbs (+8.4% at 172m).
	var diag_climb := _simulate_climb(Motion.Technique.DIAGONAL_STRIDE, 0.56)
	var dp_climb := _simulate_climb(Motion.Technique.DOUBLE_POLE, 0.95)
	_check(diag_climb.distance > dp_climb.distance + 4.0,
		"Diagonal stride climbs faster than double poling (%.1f m vs %.1f m)" % [diag_climb.distance, dp_climb.distance])
	_check(diag_climb.stamina > dp_climb.stamina + 8.0,
		"Diagonal stride preserves more stamina on climbs (%.1f vs %.1f)" % [diag_climb.stamina, dp_climb.stamina])
	print("Uphill 8.4%% climb (10 s) • diagonal %.1f m (%.0f%% stam) vs double-pole %.1f m (%.0f%% stam)" % [
		diag_climb.distance, diag_climb.stamina, dp_climb.distance, dp_climb.stamina])


func _test_skate_skiing_and_carving() -> void:
	# 1. Verify rhythmic side-to-side head sway + poling triggers SKATE in sample_motion.
	var detector := DoublePoling.new()
	var push_dir := Vector3(0.0, -0.65, 1.0).normalized()
	var skate_hits := 0
	var max_sway := 0.0
	for i in range(450):
		var t := i / 90.0
		var head := Transform3D(Basis.IDENTITY, Vector3(0.12 * sin(t * PI * 1.1), 1.65, 0.0))
		var sweep := 0.72 * (1.0 - absf(fmod(t, 0.95) / 0.95 * 2.0 - 1.0))
		var left := head.origin + Vector3(-0.25, -0.35, -0.25) + push_dir * sweep
		var right := head.origin + Vector3(0.25, -0.35, -0.25) + push_dir * sweep
		var res := detector.sample_motion(left, right, head, 1.0 / 90.0)
		max_sway = maxf(max_sway, res.skate_sway)
		if res.impulse > 0.0 and res.technique == Motion.Technique.SKATE:
			skate_hits += 1
	_check(skate_hits >= 2 and max_sway > 0.45,
		"Side-to-side head sway + poling triggers skate skiing (hits=%d sway=%.2f)" % [skate_hits, max_sway])

	# 2. Verify Skate Skiing achieves higher flat top speed than base double poling.
	var skate_m := Motion.new()
	var dp_m := Motion.new()
	var skate_v := 0.0
	var dp_v := 0.0
	for step in 12:
		skate_v = skate_m.glide(skate_v, 0.85, 5.0, false, 1.0, 0.0, 0.0, 0.0, 0.0, 0.6 if step % 2 == 0 else -0.6)
		skate_v = minf(skate_m.max_speed_for(Motion.Technique.SKATE), skate_v + skate_m.stroke(1.0, false, Motion.Technique.SKATE, 3).x)
		dp_v = dp_m.glide(dp_v, 0.95, 5.0, false)
		dp_v = minf(Motion.MAX_SPEED, dp_v + dp_m.stroke(1.0, false, Motion.Technique.DOUBLE_POLE, 3).x)
	_check(skate_v > dp_v and skate_v > Motion.MAX_SPEED,
		"Skate skiing reaches higher flat speed than base double poling (%.2f vs %.2f m/s)" % [skate_v, dp_v])

	# 3. Verify carving boost preserves speed better through a sweeping bend.
	var bend_progress := 85.0  # Near the east hairpin bend
	var m_carve := Motion.new()
	var m_plain := Motion.new()
	m_carve.stroke(1.0, false, Motion.Technique.SKATE, 3)
	m_plain.stroke(1.0, false, Motion.Technique.DOUBLE_POLE, 3)
	var v_carve := m_carve.glide(9.5, 0.5, bend_progress, false, 0.92, 0.0, 0.42, 0.0, 0.0, 0.7)
	var v_plain := m_plain.glide(9.5, 0.5, bend_progress, false, 0.92, 0.0, 0.42, 0.0, 0.0, 0.0)
	_check(v_carve > v_plain,
		"Skate carving preserves more speed through bends (%.2f vs %.2f m/s)" % [v_carve, v_plain])


func _test_aero_tuck_descent() -> void:
	# 1. Verify tuck.gd detects crouch + hands tucked near chest.
	var tuck := Tuck.new()
	tuck.reset(1.70)
	var crouched := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.42, 0.0))
	var chest_l := Vector3(-0.14, 1.12, -0.26)
	var chest_r := Vector3(0.14, 1.12, -0.26)
	for i in 45:
		tuck.track(crouched, chest_l, chest_r, 1.0 / 90.0)
	_check(tuck.is_tucking and tuck.amount > 0.85 and tuck.crouch_ratio > 0.9 and tuck.arms_tucked > 0.9,
		"Aero tuck detects crouch + chest-tucked hands (amount=%.2f)" % tuck.amount)

	# 2. Verify aero tuck slashes drag and builds thrilling downhill speed (> 11.5 m/s).
	var m_tuck := Motion.new()
	var m_upright := Motion.new()
	var v_tuck := 9.0
	var v_up := 9.0
	for i in 180:
		var dt := 1.0 / 30.0
		v_tuck = m_tuck.glide(v_tuck, dt, 252.0, false, 1.0, 1.0, 0.0, 0.0)
		v_up = m_upright.glide(v_up, dt, 252.0, false, 1.0, 0.0, 0.0, 0.0)
	_check(v_tuck > v_up + 3.0 and v_tuck > 12.0,
		"Aero tuck builds thrilling downhill speed (tuck=%.2f m/s vs upright=%.2f m/s)" % [v_tuck, v_up])
	_check(m_tuck.active_technique == Motion.Technique.TUCK and m_tuck.technique_name == "tuck",
		"Aero tuck reports active technique 'tuck'")
	_check(m_tuck.flow > 0.3, "Holding aero tuck on a descent builds flow (%.2f)" % m_tuck.flow)
	print("Downhill -9.8%% descent (6 s) • aero tuck %.2f m/s vs upright %.2f m/s" % [v_tuck, v_up])


func _test_snowplow_braking() -> void:
	# 1. Verify wide flared hands trigger snowplow braking in sample_motion.
	var detector := DoublePoling.new()
	var head := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.65, 0.0))
	var wide_l := Vector3(-0.72, 1.15, -0.35)
	var wide_r := Vector3(0.72, 1.15, -0.35)
	var res := {}
	for i in 30:
		res = detector.sample_motion(wide_l, wide_r, head, 1.0 / 90.0)
	_check(res.brake > 0.75 and res.technique == Motion.Technique.BRAKE and res.impulse == 0.0,
		"Flaring hands wide triggers snowplow brake without false strokes (brake=%.2f)" % res.brake)

	# 2. Verify snowplow braking scrubs speed smoothly and rapidly before hairpins/range.
	var m_brake := Motion.new()
	var m_coast := Motion.new()
	var v_brake := 10.0
	var v_coast := 10.0
	var saw_brake_tech := false
	for i in 45:
		var dt := 1.0 / 30.0
		v_brake = m_brake.glide(v_brake, dt, 0.0, false, 1.0, 0.0, 0.0, 0.0, 1.0)
		v_coast = m_coast.glide(v_coast, dt, 0.0, false, 1.0, 0.0, 0.0, 0.0, 0.0)
		if m_brake.active_technique == Motion.Technique.BRAKE and m_brake.technique_name == "brake":
			saw_brake_tech = true
	_check(v_brake < 2.0 and v_brake < v_coast - 5.0 and v_brake >= 0.0,
		"Snowplow braking scrubs speed smoothly (brake=%.2f m/s vs coast=%.2f m/s)" % [v_brake, v_coast])
	_check(saw_brake_tech, "Active technique switches to 'brake' while braking")


func _test_flow_and_signals() -> void:
	var motion := Motion.new()
	var plants: Array = []
	var tech_changes: Array = []
	var flow_events: Array = []
	var tumble_events: Array = []
	motion.pole_planted.connect(func(hand: int, strength: float, tech: String) -> void:
		plants.append([hand, strength, tech]))
	motion.technique_changed.connect(func(new_t: String, old_t: String) -> void:
		tech_changes.append([new_t, old_t]))
	motion.flow_changed.connect(func(f: float, combo: int, mult: float) -> void:
		flow_events.append([f, combo, mult]))
	motion.tumble_changed.connect(func(is_f: bool, reason: String) -> void:
		tumble_events.append([is_f, reason]))

	for i in 6:
		motion.glide(7.0, 0.95, 0.0, false)
		motion.stroke(1.0, false, Motion.Technique.DOUBLE_POLE, 3)
	_check(plants.size() == 6 and plants[0][0] == 3 and plants[0][2] == "double_pole",
		"pole_planted emits hand, strength, and technique")
	_check(motion.flow > 0.5 and motion.flow_combo >= 5 and motion.flow_multiplier > 1.14,
		"Clean rhythmic strokes build flow combo & multiplier (flow=%.2f combo=%d mult=%.2f)" % [
			motion.flow, motion.flow_combo, motion.flow_multiplier])
	_check(not tech_changes.is_empty() and not flow_events.is_empty(),
		"technique_changed and flow_changed signals fire")

	# Tumble resets flow/combo and blocks strokes until recovered.
	motion.set_fallen(true, 1.0, "pole_trip")
	_check(motion.fallen and motion.flow == 0.0 and motion.flow_combo == 0 and motion.stroke(1.0) == Vector2.ZERO,
		"Falling resets flow/combo and prevents pushing while down")
	motion.set_fallen(false)
	_check(not motion.fallen and tumble_events.size() == 2,
		"tumble_changed emits on fall and recovery")

	var snap := motion.telemetry()
	_check(snap.has("technique_name") and snap.has("flow_multiplier") and snap.has("tuck") and snap.has("brake"),
		"telemetry() exposes complete per-frame state")


func _simulate_climb(technique: int, interval: float) -> Dictionary:
	var motion := Motion.new()
	var dt := 1.0 / 60.0
	var speed := 4.0
	var dist := 0.0
	var next := 0.0
	var hand := 1
	for frame in range(60 * 10):
		var t := frame * dt
		speed = motion.glide(speed, dt, 172.0, false)
		if t >= next:
			var h := hand if technique == Motion.Technique.DIAGONAL_STRIDE else 3
			var gain := motion.stroke(1.0, false, technique, h)
			speed = minf(motion.max_speed_for(technique), speed + gain.x)
			hand = 2 if hand == 1 else 1
			next += interval
		dist += speed * dt
	return {"distance": dist, "stamina": motion.stamina, "speed": speed}


func _lap(hz: int, effort: float, interval: float) -> float:
	var motion := Motion.new()
	var dt := 1.0 / hz
	var speed := 0.0
	var distance := 0.0
	var next := 0.0
	for frame in range(hz * 90):
		var time := frame * dt
		if distance >= BiathlonCourse.LAP_DISTANCE:
			return time
		speed = motion.glide(speed, dt, distance, false)
		var automatic := interval == 0
		var ready := motion.auto_ready() if automatic else time >= next
		if ready:
			speed = minf(Motion.MAX_SPEED, speed + motion.stroke(effort, automatic).x)
			next += interval
		distance += speed * dt
	return INF


func _skate(shift: bool) -> float:
	var detector := DoublePoling.new()
	var total := 0.0
	for i in range(361):
		var t := i / 90.0
		var head := Transform3D.IDENTITY
		head.origin.x = 0.09 * sin(t * PI) if shift else 0.0
		var move := Vector3(0, -0.65, 1).normalized() * 0.75 * (1.0 - absf(fmod(t, 1.0) * 2 - 1))
		total += detector.sample(move, move, head, 1.0 / 90.0)
	return total
