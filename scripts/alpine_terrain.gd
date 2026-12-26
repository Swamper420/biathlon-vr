extends RefCounted
## One height field woven around the lap carries the groomed trail, its banks,
## the infield, the foothills and the peaks, so nothing meets at a seam.
## Columns cross the trail at every metre. They start from HUB in the infield
## and end on circles around CENTER in the mountains.
## UV is (lateral, progress) of the trail, UV2 the direction across it:
## snow.gdshader grooms and paints with them. COLOR is (packed snow, penalty
## loop, rocky facets).

const SEGMENTS := 400
const CENTER := Vector3(0, 0, 47.8)
## Every part of the lap is in plain sight from here, so columns never cross.
const HUB := Vector2(24, 42)
const POND := Vector2(4, 58)
const POND_RADIUS := 9.0
const INFIELD: Array[float] = [0.01, 0.2, 0.4, 0.6, 0.78, 0.91]
const TRAIL: Array[float] = [9.3, 7.4, 6.45, 5.9, 5.4, 5.0, 4.69, -4.69, -5.0, -5.4, -5.9, -6.45, -7.4, -9.7]
const FOOTHILL := 86.0
const OUTFIELD: Array[float] = [0.18, 0.4, 0.68, 1]
const RINGS: Array[float] = [94, 102, 110, 118, 126, 135, 144, 153, 162, 171, 180, 189, 199, 211]
## Azimuth in degrees from the range, distance, height, base width, ribs.
## The gap in the west frames the golden hour sun from the top of the climb.
const PEAKS: Array[Array] = [
	[338, 203, 146, 74, 4], [352, 184, 66, 58, 5], [8, 192, 74, 60, 6], [29, 200, 124, 78, 5],
	[51, 184, 82, 62, 6], [75, 200, 138, 80, 5], [97, 186, 80, 60, 5], [121, 202, 116, 78, 6],
	[147, 188, 86, 64, 5], [172, 200, 128, 78, 5], [196, 186, 78, 60, 6], [220, 196, 96, 66, 5],
	[288, 190, 78, 58, 5], [312, 196, 104, 70, 6]]
const NOTCH := 259.0

var _posts := PackedVector3Array()
var _roll := FastNoiseLite.new()
var _peaks: Array[PackedFloat32Array] = []
var _points := PackedVector3Array()
var _uvs := PackedVector2Array()
var _sides := PackedVector2Array()
var _paint := PackedColorArray()
var _indices := PackedInt32Array()
var _last := -1


func _init() -> void:
	_roll.seed = 1926
	_roll.frequency = 0.021
	_roll.fractal_octaves = 2
	for i in range(0, 400, 8):
		var at := CoursePath.point(i)
		_posts.append(Vector3(at.x, CoursePath.height(i), at.y))
	for peak in PEAKS:
		var angle := deg_to_rad(peak[0])
		_peaks.append(PackedFloat32Array([sin(angle) * peak[1], CENTER.z - cos(angle) * peak[1], peak[2], peak[3], peak[4], peak[0]]))


## Snow surface under any point. The trail itself returns its exact height.
func height(x: float, z: float) -> float:
	var spot := CoursePath.nearest(x, z)
	return _height(x, z, spot.x, spot.y)


## Zero around the range, the stands and the penalty loop, one in open country.
static func openness(x: float, z: float) -> float:
	var far := maxf(absf(x) - 24, maxf(-59 - z, z - 8))
	far = minf(far, maxf(absf(x) - 42, maxf(-24 - z, z - 3)))
	far = minf(far, maxf(absf(x) - 35, maxf(-z, z - 25)))
	far = minf(far, maxf(absf(x - 20) - 16, maxf(-z, z - 40)))
	return smoothstep(0, 17, far)


func _height(x: float, z: float, progress: float, lateral: float) -> float:
	var rise := CoursePath.height(progress)
	var off := absf(lateral) - 5.0
	if off <= 0:
		return rise
	var open := openness(x, z)
	var roll := _roll.get_noise_2d(x, z)
	var y := _lie(x, z)
	if lateral > 0:
		var shore := smoothstep(POND_RADIUS - 1, POND_RADIUS + 9, Vector2(x, z).distance_to(POND))
		y = lerpf(0.55, y * 0.92 + roll * 1.9 + 0.15, shore)
	else:
		y = y * (1 - 0.35 * smoothstep(0, 40, off)) + (roll * 2.6 + 0.9) * smoothstep(0, 12, off)
		var r := Vector2(x, z - CENTER.z).length()
		if r > 80:
			y += _alps(fposmod(atan2(x, CENTER.z - z), TAU), r, x, z, roll)
	y = lerpf(rise, y * open, smoothstep(0, 2.2 + 5 * open, off))
	# Sculpted ploughed snowbanks start where the trail leaves the stadium,
	# with wind-carved crest roll along the outer shoulders.
	var bank := smoothstep(30, 40, progress) * (1 - smoothstep(328, 338, progress))
	if off < 4.2:
		var crest := 0.48 + 0.14 * sin(progress * 0.62) + 0.06 * cos(progress * 1.45 + lateral * 0.3)
		var shape := smoothstep(0.0, 0.85, off) * (1.0 - smoothstep(1.15, 4.2, off))
		y += bank * crest * shape
	return y


## Open country follows the parts of the trail around it.
func _lie(x: float, z: float) -> float:
	var sum := 0.0
	var weights := 0.0
	for post in _posts:
		var dx := x - post.x
		var dz := z - post.z
		var d := dx * dx + dz * dz + 1
		var weight := 1 / (d * d)
		sum += post.y * weight
		weights += weight
	return sum / weights


func _alps(phase: float, r: float, x: float, z: float, roll: float) -> float:
	var azimuth := rad_to_deg(phase)
	var valley := smoothstep(11, 27, absf(azimuth - NOTCH))
	var foothills := smoothstep(80, 130, r) * (14 + 15 * _roll.get_noise_2d(x * 1.3 + 400, z * 1.3) + roll * 7)
	var top := 0.0
	for peak in _peaks:
		if absf(wrapf(azimuth - peak[5], -180, 180)) > 27:
			continue
		var dx := x - peak[0]
		var dz := z - peak[1]
		var t := sqrt(dx * dx + dz * dz) / peak[3]
		if t >= 1:
			continue
		t = maxf(t, 0.045)
		# Aretes fan out from the summit and twist a little on the way down.
		var rib := absf(fposmod((atan2(dx, dz) / TAU) * peak[4] + t * 0.45 + peak[2], 1) - 0.5) * 2
		var side := (1 - t) * (1 - 0.38 * (1 - rib) * minf(1, t * 2.4))
		top = maxf(top, peak[2] * side)
	return foothills * lerpf(0.3, 1, valley) + top * valley


## The combined surface of the land and the penalty loop, in one draw.
func build(course: Node3D, material: Material) -> MeshInstance3D:
	# First in the index buffer, so it hides the trail it covers from shading.
	_penalty_loop()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var middle := PackedVector2Array()
	var across := PackedVector2Array()
	var edge := PackedVector2Array()
	var azimuth := PackedFloat32Array()
	for i in SEGMENTS:
		var ahead := CoursePath.direction(i)
		middle.append(CoursePath.point(i))
		across.append(Vector2(-ahead.y, ahead.x))
		# Continue the line of sight from the hub over the trail to the foothills.
		var from := middle[i] + across[i] * TRAIL[-1]
		var sight := (from - HUB).normalized()
		var hub := HUB - Vector2(CENTER.x, CENTER.z)
		var b := hub.dot(sight)
		var foot := hub + sight * (sqrt(b * b - hub.length_squared() + FOOTHILL * FOOTHILL) - b)
		edge.append(foot)
		var turn := fposmod(atan2(foot.x, -foot.y), TAU)
		if i > 0:
			turn = azimuth[i - 1] + wrapf(turn - azimuth[i - 1], -PI, PI)
		azimuth.append(turn)
	for t in INFIELD:
		_ring(func(i: int) -> Vector2: return HUB.lerp(middle[i] + across[i] * TRAIL[0], t))
	for lateral in TRAIL:
		var first := _points.size()
		for i in SEGMENTS + 1:
			var k := i % SEGMENTS
			var at := middle[k] + across[k] * lateral
			_vertex(Vector3(at.x, _height(at.x, at.y, k, lateral), at.y), Vector2(lateral, i), across[k], 0)
		_join(first, SEGMENTS)
	for t in OUTFIELD:
		_ring(func(i: int) -> Vector2: return (middle[i] + across[i] * TRAIL[-1]).lerp(edge[i] + Vector2(CENTER.x, CENTER.z), t))
	# The mountains get by with half the columns, in broader facets.
	for r in RINGS:
		var facets := smoothstep(92, 112, r)
		var even := smoothstep(FOOTHILL, 130, r)
		var step := 2 if r > 100 else 1
		var first := _points.size()
		for i in range(0, SEGMENTS + 1, step):
			if i == SEGMENTS:
				_repeat(first)
				continue
			var phase := lerpf(azimuth[i], azimuth[0] + TAU * i / SEGMENTS, even) + rng.randf_range(-0.7, 0.7) * facets * TAU / SEGMENTS * 1.4
			var radius := r + rng.randf_range(-3.2, 3.2) * facets
			var x := sin(phase) * radius
			var z := CENTER.z - cos(phase) * radius
			var y := _height(x, z, 0, -40)
			y += rng.randf_range(-1, 1) * facets * minf(3.4, y * 0.05)
			_vertex(Vector3(x, y, z), Vector2(-40, 0), Vector2.RIGHT, facets)
		_join(first, SEGMENTS / step)
	_backdrop(rng)
	var tool := SurfaceTool.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _sides
	arrays[Mesh.ARRAY_COLOR] = _paint
	arrays[Mesh.ARRAY_INDEX] = _indices
	tool.create_from_arrays(arrays)
	tool.generate_normals()
	tool.set_material(material)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	# Drawn after everything that stands in front of it.
	node.sorting_offset = -300
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	course.add_child(node)
	return node


func _vertex(at: Vector3, uv: Vector2, side: Vector2, facets: float) -> void:
	_points.append(at)
	_uvs.append(uv)
	_sides.append(side)
	_paint.append(Color(1 - openness(at.x, at.z), 0, facets))


func _repeat(i: int) -> void:
	_points.append(_points[i])
	_uvs.append(_uvs[i])
	_sides.append(_sides[i])
	_paint.append(_paint[i])


## One closed line of open country, given its ground position by column.
func _ring(at: Callable) -> void:
	var first := _points.size()
	for i in SEGMENTS:
		var p: Vector2 = at.call(i)
		var spot := CoursePath.nearest(p.x, p.y)
		_vertex(Vector3(p.x, _height(p.x, p.y, spot.x, spot.y), p.y), Vector2(spot.y, i), Vector2.RIGHT, 0)
	_repeat(first)
	_join(first, SEGMENTS)


## Connect a finished ring of columns with the one before it.
func _join(first: int, count: int) -> void:
	var before := _last
	_last = first
	if before < 0:
		return
	if first - before == count + 1:
		_stitch(before, first, count)
		return
	for i in count:
		var a := before + i * 2
		var b := first + i
		_indices.append_array([a, b, a + 1, a + 1, b, b + 1, a + 1, b + 1, a + 2])


func _stitch(inner: int, outer: int, count: int) -> void:
	for i in range(count):
		_indices.append_array([inner + i, outer + i, outer + i + 1, inner + i, outer + i + 1, inner + i + 1])


func _backdrop(rng: RandomNumberGenerator) -> void:
	# A last range close to the far plane. The haze turns it into silhouettes.
	const COUNT := 72
	var crest := PackedFloat32Array()
	for i in range(COUNT):
		var azimuth := 360.0 * i / COUNT
		var valley := smoothstep(5, 32, absf(azimuth - NOTCH))
		var ridge := 98 + 34 * sin(i * 0.61) + 22 * sin(i * 1.37 + 2) + rng.randf_range(-15, 15)
		crest.append(ridge * lerpf(0.3, 1, valley))
	for row in range(5):
		var first := _points.size()
		for i in range(COUNT + 1):
			var column := i % COUNT
			var a := TAU * (column + (0.5 if row % 2 else 0.0) * 0.8) / COUNT
			var t := row / 4.0
			var r := 252 + 52 * t + rng.randf_range(-6, 6)
			var p := Vector3(sin(a) * r, crest[column] * t * lerpf(1, rng.randf_range(0.82, 1.12), sin(t * PI)), CENTER.z - cos(a) * r)
			_points.append(_points[first] if i == COUNT else p)
			_uvs.append(Vector2(-200, 0))
			_sides.append(Vector2.RIGHT)
			_paint.append(Color(0, 0, 1))
		if row > 0:
			_stitch(first - COUNT - 1, first, COUNT)


func _penalty_loop() -> void:
	# The short circuit lies on the snow. Its shoulders sink into whatever is
	# below them. The shader leaves the straight it shares to the main trail.
	const COUNT := 150
	for lateral: float in [7.0, 5.0, 4.7, -4.7, -5.0, -7.0]:
		var first := _points.size()
		for i in range(COUNT + 1):
			var at := CoursePath.point(i * 0.5, true)
			var ahead := CoursePath.direction(i * 0.5, true)
			var side := Vector2(-ahead.y, ahead.x)
			at += side * lateral
			_points.append(Vector3(at.x, 0.012 if absf(lateral) <= 5 else height(at.x, at.y) - 0.03, at.y))
			_uvs.append(Vector2(lateral, i * 0.5))
			_sides.append(side)
			_paint.append(Color(1, 1, 0))
		if lateral < 7:
			_stitch(first - COUNT - 1, first, COUNT)
