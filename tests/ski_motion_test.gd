extends SceneTree
## Deterministic ski dynamics and controller traces. No input devices required.
const Motion := preload("res://scripts/ski_motion.gd")
var failures := 0


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _initialize() -> void:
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
	var climb := motion.glide(8.0, 0.2, 62.5, false)
	var flat := motion.glide(8.0, 0.2, 0.0, false)
	var descent := motion.glide(8.0, 0.2, 187.5, false)
	_check(climb < flat and flat < descent, "Climbing costs more speed than descending")
	_check(motion.glide(8.0, 0.2, 62.5, false, -1.0) == descent, "Turning around reverses grade")
	_check(motion.glide(0.0, 0.2, 187.5, false) == 0.0, "No downhill creep at rest")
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
	_check(auto >= 23 and auto < 32, "Desktop pacing should preserve lap duration")
	_check(manual < auto and manual < sprint and manual < short, "Pacing should beat spam and short strokes")
	_check(absf(auto - _lap(60, 0.86, 0.0)) < 0.5, "Automatic lap time is stable across frame rates")
	print("250 m lap times • auto %.2f s, steady %.2f s, sprint %.2f s, short %.2f s" % [auto, manual, sprint, short])
	print("Ski motion tests finished, %d failures" % failures)
	quit(1 if failures else 0)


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
