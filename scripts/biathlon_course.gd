class_name BiathlonCourse
extends Node3D
## World-space stadium. Both circuits share a timing line beside the range.

const RANGE_DISTANCE := 50.0
const TARGET_COUNT := 5
const TARGET_SPACING := 0.85
const LANE_COUNT := 6
const LANE_SPACING := 5.5
const LAP_DISTANCE := 250.0
const PENALTY_DISTANCE := 75.0
const HALF_WIDTH := 4.5
const START := Vector3(0, 0, 8)
const BLUE := Color("1067b2")
const ORANGE := Color("ef641f")
const NAVY := Color("123452")
const ICE := Color("a6c9e6")
const MINT := Color("22e6b3")

var targets: Array[BiathlonTarget] = []
var wind_flags: Array[MeshInstance3D] = []
var _pivots: Array[Vector3] = []
var _banks: Array[Array] = []
var _markers: Array[MeshInstance3D] = []
var _time := 0.0
var _scenery := preload("res://scripts/alpine_scenery.gd").new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_build_ground_and_track()
	_build_range()
	_build_arch()
	_scenery.build(self)
	select_lane(-1)


func track_direction(progress: float, penalty: bool = false) -> Vector3:
	var angle := TAU * progress / (PENALTY_DISTANCE if penalty else LAP_DISTANCE)
	return Vector3(cos(angle), 0, sin(angle))


func track_position(progress: float, lateral: float = 0.0, penalty: bool = false) -> Vector3:
	var radius := (PENALTY_DISTANCE if penalty else LAP_DISTANCE) / TAU
	var right := track_direction(progress, penalty).cross(Vector3.UP)
	# Integrate the same grade used by ski_motion. Keep the headset level
	# while the world rises, with no camera roll or artificial head bob.
	var phase := progress/radius
	var rise := .025*(1-cos(phase)) if penalty else .075*(1-cos(phase)) - .0125*(1-cos(2*phase))
	return START + Vector3.BACK * radius - right * (radius - lateral) + Vector3.UP*maxf(0,radius*rise)


func advance(progress: float, lateral: float, heading: Vector3, distance: float, penalty: bool = false) -> Vector2:
	# Measure signed centerline progress. Pointing across the trail changes
	# lanes instead of awarding distance, and turning around loses progress.
	var length := PENALTY_DISTANCE if penalty else LAP_DISTANCE
	var tangent := track_direction(progress, penalty)
	var step := Vector3(heading.x, 0, heading.z).normalized() * distance
	return Vector2(
		clampf(progress + step.dot(tangent), 0, length),
		clampf(lateral + step.dot(tangent.cross(Vector3.UP)), -HALF_WIDTH, HALF_WIDTH)
	)


func lane_position(lane: int) -> Vector3:
	return Vector3((lane - (LANE_COUNT - 1) * 0.5) * LANE_SPACING, 0, 0)


func on_mat(pos: Vector3, lane: int) -> bool:
	var offset := pos - lane_position(lane)
	return absf(offset.x) <= 1.4 and absf(offset.z) <= 1.1


func select_lane(lane: int) -> void:
	for i in range(LANE_COUNT):
		_markers[i].visible = lane == i
	targets.assign(_banks[maxi(0, lane)])


func set_lane_hits(lane: int, hits: int) -> void:
	if lane < 0 or lane >= LANE_COUNT:
		return
	for t: BiathlonTarget in _banks[lane]:
		if hits & (1 << t.target_index):
			if not t.is_hit:
				t.register_hit()
		elif t.is_hit:
			t.reset_target()


func update_wind(delta: float, wind: Vector3) -> void:
	_time += delta
	var speed := wind.length()
	var spread := clampf(wind.x / 4.0, -1.0, 1.0)
	for i in range(wind_flags.size()):
		var flag := wind_flags[i]
		var flutter := sin(_time * (3.0 + speed * 1.4) + float(i) * 1.3) * (0.06 + speed * 0.015)
		# Rotate around the pole, so gusts lift the free edge and the
		# pennant points left for a negative crosswind.
		flag.rotation.z = -PI*.5 + asin(spread)*.92 + flutter
		flag.rotation.y = flutter*2
		flag.position = _pivots[i] + flag.basis.x*.425


func reset_targets(stance_standing: bool) -> void:
	var radius := 0.28 if stance_standing else 0.19
	for t in targets:
		t.set_stance_radius(radius)
		t.reset_target()


func get_hits_count() -> int:
	var hits := 0
	for t in targets:
		if t.is_hit:
			hits += 1
	return hits


func _mesh(shape: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	node.material_override = mat
	add_child(node)
	return node


func _box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return _mesh(shape, pos, color)


func _label(words: String, pos: Vector3, size: float) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.font_size = 64
	label.pixel_size = size / label.font_size
	label.position = pos
	add_child(label)
	return label


func _build_ground_and_track() -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	ground.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(340, 1, 340)
	col.shape = shape
	col.position.y = -0.5
	ground.add_child(col)
	add_child(ground)
	_scenery.box(Vector3(340, 0.2, 340), Vector3(0, -0.1, 0), Color("e6f0fa"))

	# Batch both groomed surfaces and their painted lines in a single draw.
	var track := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	# A tiny mipmapped texture keeps the corduroy grooming sharp up close
	# without shimmering across the trail in the distance.
	var corduroy := Image.create_empty(32, 2, false, Image.FORMAT_RGB8)
	for i in range(32):
		var rib := 0.94 + 0.06 * cos(TAU * i / 32.0)
		for y in range(2):
			corduroy.set_pixel(i, y, Color(rib, rib, rib))
	corduroy.generate_mipmaps()
	material.albedo_texture = ImageTexture.create_from_image(corduroy)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	track.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	for penalty in [false, true]:
		var color := ORANGE if penalty else BLUE
		var length := PENALTY_DISTANCE if penalty else LAP_DISTANCE
		var h := 0.012 if penalty else 0.006
		for i in range(int(length)):
			var d := float(i)
			_strip(track, penalty, d, d + 1, -5, 5, h, Color("d0e3f5"))
			for side in [-1, 1]:
				_shoulder(track,penalty,d,side,h)
				_strip(track, penalty, d, d + 1, side * 4.75, side * 5.0, h + 0.014, color)
				_strip(track, penalty, d, d + 1, side * 1.7, side * 1.77, h + 0.014, ICE)
				_strip(track, penalty, d, d + 1, side * 1.95, side * 2.02, h + 0.014, ICE)
			# Stagger painted arrows where the two loops share an approach.
			var spacing_offset := 0 if penalty else 2
			if i % 5 == spacing_offset and d > 3 and d < length - 3:
				var p := track_position(d, 0, penalty) + Vector3.UP * (h + 0.025)
				var f := track_direction(d, penalty)
				track.surface_set_color(color.srgb_to_linear())
				track.surface_set_normal(Vector3.UP)
				track.surface_set_uv(Vector2.ZERO)
				for offset in [-0.48, 0.48]:
					track.surface_add_vertex(p + f * 0.65)
					track.surface_add_vertex(p + f.cross(Vector3.UP) * offset - f * 0.45)
					track.surface_add_vertex(p - f * 0.15)
		for i in range(1, 5):
			var progress := length * i / 5.0
			var pos := track_position(progress, 5.85 if penalty else -5.85, penalty)
			var yaw := Vector3.BACK.signed_angle_to(-track_direction(progress, penalty), Vector3.UP)
			_scenery.box(Vector3(0.10, 1.45, 0.1), pos + Vector3.UP * 0.725, NAVY)
			_scenery.box(Vector3(1.7, 0.68, 0.10), pos + Vector3.UP * 1.42, color, Basis(Vector3.UP, yaw))
			var face := pos + Vector3.UP * 1.42 - track_direction(progress, penalty) * 0.06
			_label("%d m" % progress, face, 0.42).rotation.y = yaw
	track.surface_end()
	var trail := MeshInstance3D.new()
	trail.mesh = track
	add_child(trail)


func _shoulder(surface: ImmediateMesh, penalty: bool, d: float, side: int, h: float) -> void:
	var a := track_position(d,5*side,penalty) + Vector3.UP*h
	var b := track_position(d+1,5*side,penalty) + Vector3.UP*h
	var c := track_position(d+1,(7 if penalty else 14)*side,penalty)
	var e := track_position(d,(7 if penalty else 14)*side,penalty)
	c.y = -.03
	e.y = -.03
	# Extend the berm to the valley floor. Its top edge is shared with the track.
	surface.surface_set_normal((e-a).cross(b-a).normalized()*side)
	surface.surface_set_color(Color("e6f0fa").srgb_to_linear())
	surface.surface_set_uv(Vector2.ZERO)
	for vertex in [a,b,c,a,c,e]:
		surface.surface_add_vertex(vertex)


func _strip(surface: ImmediateMesh, penalty: bool, a: float, b: float, left: float, right: float, height: float, color: Color) -> void:
	var p := track_position(a, left, penalty)
	var q := track_position(a, right, penalty)
	var r := track_position(b, right, penalty)
	var s := track_position(b, left, penalty)
	surface.surface_set_normal((q-p).cross(s-p).normalized())
	surface.surface_set_color(color.srgb_to_linear())
	for point: Vector3 in [p, r, q, p, s, r]:
		var lateral := left if point == p or point == s else right
		surface.surface_set_uv(Vector2(lateral * 12.0, 0))
		surface.surface_add_vertex(point + Vector3.UP * height)


func _build_range() -> void:
	var width := LANE_COUNT * LANE_SPACING
	_scenery.box(Vector3(width + 4, 4.2, 3), Vector3(0, 2, -RANGE_DISTANCE - 2.5), Color("d6e3f2"))
	for lane in range(LANE_COUNT):
		var mat := lane_position(lane)
		_scenery.box(Vector3(2.8, 0.04, 2.2), mat + Vector3.UP * 0.04, NAVY)
		_scenery.box(Vector3(3.1, 0.03, 2.5), mat + Vector3.UP * 0.015, BLUE)
		var marker := _box(Vector3(3.32, 0.01, 2.72), mat + Vector3.UP * 0.034, MINT)
		_markers.append(marker)
		var number := "%02d" % (lane + 1)
		# A raised sign stays legible when another racer is standing on the mat.
		var sign := mat + Vector3(2.36, 0.83, -0.75)
		_scenery.box(Vector3(0.09, 0.83, 0.09), sign - Vector3.UP * 0.415, NAVY)
		_scenery.box(Vector3(0.95, 0.68, 0.07), sign, NAVY)
		_label(number, sign + Vector3.BACK * 0.045, 0.56)
		var frame := _box(Vector3(1.09, 0.82, 0.04), sign, MINT)
		frame.reparent(marker)
		_label(number, mat + Vector3(0, 0.07, 0.45), 0.76).rotation.x = -PI / 2
		var board := mat + Vector3(0, 1.35, -RANGE_DISTANCE)
		_scenery.box(Vector3(4.8, 0.14, 0.18), board + Vector3(0, -0.45, -0.05), NAVY)
		_scenery.box(Vector3(1.75, 1.16, 0.15), board + Vector3(0, 1.33, 0), BLUE)
		_label(number, board + Vector3(0, 1.33, 0.09), 1.04)
		var bank: Array[BiathlonTarget] = []
		for i in range(TARGET_COUNT):
			var target := BiathlonTarget.new()
			target.target_index = i
			target.position = board + Vector3.RIGHT * (i - 2) * TARGET_SPACING
			add_child(target)
			bank.append(target)
		_banks.append(bank)
	for i in range(LANE_COUNT + 1):
		var x := i * LANE_SPACING - width * 0.5
		for z in [-16, -32, -45]:
			_scenery.box(Vector3(0.05, 2.6, 0.05), Vector3(x, 1.3, z), NAVY)
			var flag := _box(Vector3(0.85, 0.26, 0.02), Vector3(x + 0.42, 2.45, z), ORANGE)
			wind_flags.append(flag)
			_pivots.append(Vector3(x,2.45,z))


func _build_arch() -> void:
	for side in [-1, 1]:
		_scenery.box(Vector3(0.45, 4.6, 0.45), START + Vector3(0, 2.3, side * 5.4), NAVY)
	_scenery.box(Vector3(0.4, 1.0, 11.25), START + Vector3.UP * 4.35, BLUE)
	_scenery.box(Vector3(0.4, 0.12, 11.25), START + Vector3.UP * 3.8, ORANGE)
	_scenery.box(Vector3(0.28, 0.02, 10), START + Vector3.UP * 0.036, NAVY)
	_label("RANGE  ←    |    LAP  250 m", START + Vector3(-0.21, 4.35, 0), 0.62).rotation.y = -PI / 2
	_label("BIATHLON    /    STADIUM", START + Vector3(0.21, 4.35, 0), 0.62).rotation.y = PI / 2
