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
		_check(course.track_position(progress.x, 0, penalty).distance_to(BiathlonCourse.START) < 0.05, "Lap ends at timing arch")
	_layout(course)
	_check(course.advance(0, 0, Vector3.BACK, 3).is_equal_approx(Vector2(0, 3)), "Looking sideways must only move laterally")
	_check(course.advance(0, 0, Vector3.LEFT, 5) == Vector2.ZERO, "Cannot reverse over start")
	_check(course.advance(0, 0, Vector3.RIGHT + Vector3.DOWN, 4).is_equal_approx(Vector2(4, 0)), "Ignore head pitch")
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


## The circuit itself: true to its length, skiable, clear of every building and
## laid out so that nobody turns back between the trail, the mats and the arch.
func _layout(course: BiathlonCourse) -> void:
	for loop: bool in [false, true]:
		var walked := 0.0
		var sharpest := 0.0
		for i in int(CoursePath.length(loop) * 2):
			walked += CoursePath.point(i * 0.5, loop).distance_to(CoursePath.point(i * 0.5 + 0.5, loop))
			sharpest = maxf(sharpest, absf(CoursePath.curve(i * 0.5, loop)))
		_check(absf(walked - CoursePath.length(loop)) < 0.6, "Circuit is as long as it says (%.1f m)" % walked)
		_check(1 / sharpest > (8.0 if loop else 12.0), "Tightest corner has a radius of %.1f m" % (1 / sharpest))
	var turns := Vector2.ZERO
	var steepest := 0.0
	var land: Object = course._scenery.land
	for i in int(CoursePath.LAP):
		var bend := CoursePath.curve(i)
		turns += Vector2(maxf(0, bend), maxf(0, -bend))
		var here := course.track_position(i)
		steepest = maxf(steepest, absf(course.track_position(i + 1).y - here.y))
		_check(absf(course.track_position(i + 1).y - here.y - CoursePath.grade(i + 0.5) * 0.01) < 0.003, "Slope under the skis matches the terrain at %d m" % i)
		_check(absf(land.height(here.x, here.z) - here.y) < 0.02, "Snow meets the trail at %d m" % i)
		for site: Vector3 in preload("res://scripts/alpine_scenery.gd").SITES:
			if site.x != 20:
				_check(Vector2(here.x - site.x, here.z - site.y).length() > 7, "Building beside the trail at %d m" % i)
		_check(Vector2(here.x, here.z).distance_to(land.POND) > land.POND_RADIUS + 6, "Pond on the trail at %d m" % i)
	_check(turns.x > TAU * 1.2 and turns.y > TAU * 0.2, "The lap bends both ways (%.0f° right, %.0f° left)" % [rad_to_deg(turns.x), rad_to_deg(turns.y)])
	_check(steepest > 0.07 and steepest < 0.1, "Steepest slope is %.1f%%" % (steepest * 100))
	for lane in BiathlonCourse.LANE_COUNT:
		var mat := course.lane_position(lane)
		var stop := course.track_position(course.stop_at(lane))
		_check(mat.x - stop.x > 3 and mat.x - stop.x < 7 and absf(stop.z - 8) < 0.05, "Lane %d stops just before its mat" % (lane + 1))
		_check(course.track_position(course.beside(mat.x)).x < BiathlonCourse.START.x - 5, "Lane %d leaves the range before the arch" % (lane + 1))


func _strokes(left: float, right: float, count: int = 1, hz: int = 90) -> float:
	var poling := DoublePoling.new()
	var head := Transform3D(Basis(Vector3.UP, 1.8), Vector3.UP * 1.6)
	var impulse := 0.0
	for i in range(hz * count + 1):
		var sweep := 1.0 - absf((i % hz) * 2.0 / hz - 1.0)
		var axis := head.basis * Vector3(0, -0.65, 1).normalized() * sweep
		impulse += poling.sample(axis * left, axis * right, head, 1.0 / hz)
	return impulse
