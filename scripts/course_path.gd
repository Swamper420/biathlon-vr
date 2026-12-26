class_name CoursePath
extends RefCounted
## The line of the lap and of the penalty loop, measured in metres from the arch.
## The lap borrows the character of the Antholz biathlon trails: along the range,
## past the penalty loop, east over a rise to a hairpin, the long back leg to the
## summit in the south-west, then twisting down and round into the stadium.
## Lateral offsets are positive to the right of travel.

const LAP := 400.0
const LOOP := 75.0
const START := Vector3(20, 0, 8)
const LOOP_CENTER := Vector2(20, 16.5)
const LOOP_RADIUS := 8.5
const STEP := 0.5
## x and z every ten metres. The last nine lie on the straight beside the mats.
const LINE: Array[Vector2] = [
	Vector2(20, 8), Vector2(30, 8), Vector2(39.53, 11.31), Vector2(46.7, 18.57), Vector2(48.49, 28.41),
	Vector2(51.36, 37.97), Vector2(57.47, 46.02), Vector2(64.28, 53.5), Vector2(67.88, 62.79), Vector2(65.88, 72.59),
	Vector2(58.77, 79.56), Vector2(48.98, 81.44), Vector2(39.76, 77.54), Vector2(30.7, 73.15), Vector2(20.69, 72.54),
	Vector2(11.84, 77.21), Vector2(4.39, 84.03), Vector2(-3.26, 90.67), Vector2(-11.36, 96.73), Vector2(-20.06, 101.86),
	Vector2(-29.85, 104.2), Vector2(-39.8, 102.92), Vector2(-47.26, 96.35), Vector2(-49.01, 86.58), Vector2(-44.37, 77.76),
	Vector2(-36.95, 70.89), Vector2(-30.13, 63.47), Vector2(-28.32, 53.71), Vector2(-33, 44.95), Vector2(-41.99, 40.52),
	Vector2(-51.21, 36.43), Vector2(-57.06, 28.41), Vector2(-56.64, 18.49), Vector2(-49.71, 10.99), Vector2(-39.99, 8.24),
	Vector2(-30, 8), Vector2(-20, 8), Vector2(-10, 8), Vector2(0, 8), Vector2(10, 8)]
## Metres from the arch and percent grade there. The stadium and the penalty
## loop are level. Descents are scaled to return to the height of the start.
const GRADES: Array[Vector2] = [
	Vector2(0, 0), Vector2(28, 0), Vector2(40, 4.2), Vector2(60, 7.2), Vector2(80, 5.4), Vector2(95, 3.4),
	Vector2(110, -1.2), Vector2(122, -4), Vector2(134, -2.4), Vector2(145, 3.6), Vector2(160, 8.4), Vector2(185, 8.4),
	Vector2(205, 3.6), Vector2(214, -1.8), Vector2(228, -6), Vector2(245, -9.8), Vector2(262, -9.4), Vector2(274, -4.2),
	Vector2(284, 1.2), Vector2(292, -1.2), Vector2(304, -7.8), Vector2(318, -8.4), Vector2(332, -3.6), Vector2(345, 0), Vector2(400, 0)]

## One sample every STEP, with the first repeated at the end.
static var _lap := _trace(_lap_line(), LAP)
static var _loop := _trace(_loop_line(), LOOP)
static var _slope := _grades()
static var _rise := _heights()


static func length(loop := false) -> float:
	return LOOP if loop else LAP


## Ground position on the centerline.
static func point(progress: float, loop := false) -> Vector2:
	return _mix(_loop[0] if loop else _lap[0], progress)


static func direction(progress: float, loop := false) -> Vector2:
	return _mix(_loop[1] if loop else _lap[1], progress).normalized()


## Turn rate in radians per metre, positive to the right.
static func curve(progress: float, loop := false) -> float:
	return _read(_loop[2] if loop else _lap[2], progress)


## Signed percent grade in the direction of travel.
static func grade(progress: float, loop := false) -> float:
	return 0.0 if loop else _read(_slope, progress)


static func height(progress: float, loop := false) -> float:
	return 0.0 if loop else _read(_rise, progress)


## Progress and lateral offset of the closest point on the lap.
static func nearest(x: float, z: float) -> Vector2:
	var line: PackedVector2Array = _lap[0]
	var at := Vector2(x, z)
	var best := INF
	var found := 0
	for i in range(0, line.size() - 1, 10):
		var d := at.distance_squared_to(line[i])
		if d < best:
			best = d
			found = i
	var count := line.size() - 1
	for i in range(found - 9, found + 10):
		var d := at.distance_squared_to(line[posmod(i, count)])
		if d < best:
			best = d
			found = posmod(i, count)
	var along: Vector2 = _lap[1][found]
	var offset := at - line[found]
	return Vector2(fposmod(found * STEP + offset.dot(along), LAP), signf(along.cross(offset)) * absf(offset.cross(along)))


static func _read(values: PackedFloat32Array, progress: float) -> float:
	var at := fposmod(progress, (values.size() - 1) * STEP) / STEP
	var i := mini(int(at), values.size() - 2)
	return lerpf(values[i], values[i + 1], at - i)


static func _mix(values: PackedVector2Array, progress: float) -> Vector2:
	var at := fposmod(progress, (values.size() - 1) * STEP) / STEP
	var i := mini(int(at), values.size() - 2)
	return values[i].lerp(values[i + 1], at - i)


static func _lap_line() -> PackedVector2Array:
	var fine := PackedVector2Array()
	var count := LINE.size()
	for i in count:
		for step in 40:
			fine.append(LINE[i].cubic_interpolate(LINE[(i + 1) % count], LINE[i - 1], LINE[(i + 2) % count], step / 40.0))
	# Running averages even out the curvature between the control points.
	for _pass in 3:
		var sharp := fine.duplicate()
		var sum := Vector2.ZERO
		for i in range(-12, 12):
			sum += sharp[i]
		for i in fine.size():
			sum += sharp[(i + 12) % fine.size()]
			fine[i] = sum / 25
			sum -= sharp[i - 12]
	# Nothing lies north of the straight, which stays exactly straight.
	for i in fine.size():
		fine[i].y = maxf(fine[i].y, START.z)
	return fine


## An oval whose north side shares the straight under the arch.
static func _loop_line() -> PackedVector2Array:
	var fine := PackedVector2Array()
	var half := (LOOP - TAU * LOOP_RADIUS) / 4
	for i in 1201:
		var s := i * LOOP / 1200.0
		var bend := clampf(s - half, 0, PI * LOOP_RADIUS) + clampf(s - 3 * half - PI * LOOP_RADIUS, 0, PI * LOOP_RADIUS)
		var angle := bend / LOOP_RADIUS
		var straight := clampf(s, 0, half) - clampf(s - half - PI * LOOP_RADIUS, 0, 2 * half) + clampf(s - LOOP + half, 0, half)
		fine.append(LOOP_CENTER + Vector2(straight + sin(angle) * LOOP_RADIUS, -cos(angle) * LOOP_RADIUS))
	return fine


## Resample a closed line evenly. Returns points, directions and curvature.
static func _trace(fine: PackedVector2Array, total: float) -> Array:
	var lengths := PackedFloat32Array([0])
	for i in fine.size():
		lengths.append(lengths[i] + fine[i].distance_to(fine[(i + 1) % fine.size()]))
	var count := int(total / STEP)
	var points := PackedVector2Array()
	var j := 0
	for i in count:
		var want := lengths[-1] * i / count
		while lengths[j + 1] < want:
			j += 1
		var part := (want - lengths[j]) / maxf(0.0001, lengths[j + 1] - lengths[j])
		points.append(fine[j].lerp(fine[(j + 1) % fine.size()], part))
	var directions := PackedVector2Array()
	for i in count:
		directions.append((points[(i + 3) % count] - points[i - 3]).normalized())
	var bends := PackedFloat32Array()
	for i in count:
		bends.append(directions[i - 4].angle_to(directions[(i + 4) % count]) / (8 * STEP))
	points.append(points[0])
	directions.append(directions[0])
	bends.append(bends[0])
	return [points, directions, bends]


static func _grades() -> PackedFloat32Array:
	var values := PackedFloat32Array()
	var climb := 0.0
	var fall := 0.0
	var knot := 0
	for i in int(LAP / STEP) + 1:
		var at := i * STEP
		while knot < GRADES.size() - 2 and GRADES[knot + 1].x < at:
			knot += 1
		var a := GRADES[knot]
		var b := GRADES[knot + 1]
		values.append(lerpf(a.y, b.y, smoothstep(a.x, b.x, at)))
		climb += maxf(0, values[-1])
		fall -= minf(0, values[-1])
	for i in values.size():
		if values[i] < 0:
			values[i] *= climb / fall
	return values


static func _heights() -> PackedFloat32Array:
	var values := PackedFloat32Array([0])
	for i in int(LAP / STEP):
		values.append(maxf(0, values[i] + (_slope[i] + _slope[i + 1]) * 0.005 * STEP))
	values[-1] = 0
	return values
