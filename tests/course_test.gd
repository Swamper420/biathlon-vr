extends SceneTree
## Exercise steering, lane isolation and synthetic controller traces without an HMD.

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var origin := Node3D.new()
	root.add_child(origin)
	var course := BiathlonCourse.new()
	origin.add_child(course)
	origin.position.x = 40
	_check(course.global_position.is_zero_approx(), "Course moved with the skier")
	for penalty in [false, true]:
		var length := BiathlonCourse.PENALTY_DISTANCE if penalty else BiathlonCourse.LAP_DISTANCE
		var progress := Vector2.ZERO
		for i in range(int(length)):
			var heading := course.track_direction(progress.x, penalty)
			progress = course.advance(progress.x, progress.y, heading, 1, penalty)
		_check(progress.is_equal_approx(Vector2(length, 0)), "Following the trail must complete the lap")
		_check(course.track_position(progress.x, 0, penalty).distance_to(BiathlonCourse.START) < 0.001, "Lap ends at timing arch")
	_check(course.advance(0, 0, Vector3.BACK, 3) == Vector2(0, 3), "Looking sideways must only move laterally")
	_check(course.advance(0, 0, Vector3.LEFT, 5) == Vector2.ZERO, "Cannot reverse over start")
	_check(course.advance(0, 0, Vector3.RIGHT + Vector3.DOWN, 4) == Vector2(4, 0), "Ignore head pitch")
	for lane in range(BiathlonCourse.LANE_COUNT):
		course.select_lane(lane)
		var pos := course.lane_position(lane)
		_check(course.on_mat(pos, lane), "Lane center outside mat")
		_check(not course.on_mat(pos + Vector3.RIGHT * 1.5, lane), "Can shoot from outside mat")
		_check(is_equal_approx(course.targets[2].global_position.x, pos.x), "Targets misaligned")
		course.set_lane_hits(lane, 0b10001)
		course.set_lane_hits((lane + 1) % BiathlonCourse.LANE_COUNT, 0)
		_check(course.get_hits_count() == 2 and course.targets[4].is_hit, "Incorrect target mask")
		course.reset_targets(false)
		_check(course.get_hits_count() == 0, "Targets failed to reset")

	var full := _strokes(0.75, 0.75)
	_check(full > 0.95 and full < 1.05, "One full push gives one impulse")
	_check(_strokes(0.75, 0) == 0, "One hand generated power")
	_check(_strokes(0.75, -0.75) == 0, "Opposed hands generated power")
	_check(_strokes(0.05, 0.05) == 0, "Tracking jitter generated power")
	_check(_strokes(0.75, 0.4) < _strokes(0.4, 0.4), "Unequal movement gave full power")
	_check(_strokes(0.4, 0.4) < full, "Short sweep gave full power")
	_check(is_equal_approx(_strokes(0.75, 0.75, 3), 3 * full), "Recovery did not rearm the stroke")
	_check(is_equal_approx(_strokes(0.75, 0.75, 1, 120), full), "Frame rate changed power")
	print("Course and poling tests finished, %d failures" % failures)
	quit(1 if failures else 0)


func _strokes(left: float, right: float, count: int = 1, hz: int = 90) -> float:
	var poling := DoublePoling.new()
	var head := Transform3D(Basis(Vector3.UP, 1.8), Vector3.UP * 1.6)
	var impulse := 0.0
	for i in range(hz * count + 1):
		var sweep := 1.0 - absf((i % hz) * 2.0 / hz - 1.0)
		var axis := head.basis * Vector3(0, -0.65, 1).normalized() * sweep
		impulse += poling.sample(axis * left, axis * right, head, 1.0 / hz)
	return impulse
