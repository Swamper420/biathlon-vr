class_name BiathlonCourse
extends Node3D
## World-space stadium. The lap and the penalty loop share a timing arch just past
## the last mat, so a racer only ever moves forward through the range.

const RANGE_DISTANCE := 50.0
const TARGET_COUNT := 5
const TARGET_SPACING := 0.85
const LANE_COUNT := 6
const LANE_SPACING := 5.5
const LAP_DISTANCE := CoursePath.LAP
const PENALTY_DISTANCE := CoursePath.LOOP
const HALF_WIDTH := 4.5
const START := CoursePath.START
## Metres of straight left for slowing down and stepping onto the mat.
const RUN_IN := 5.0
const BLUE := Color("1067b2")
const ORANGE := Color("ef641f")
const NAVY := Color("123452")
const MINT := Color("22e6b3")
const FLAG_ROWS: Array[float] = [-16.0, -32.0, -45.0]
const LAMP_OFF := Color("23384c")
const LAMP_HIT := Color("38ff8e")
const Builder := preload("res://scripts/stadium_builder.gd")

var targets: Array[BiathlonTarget] = []
var _banks: Array[Array] = []
var _highlight: MeshInstance3D
## Upright parts near the player cast shadows. Paint, lettering and everything
## downrange would only fill the shadow map.
var _upright := Builder.new()
var _painted := Builder.new()
var _lamps: MultiMesh
var _lamp_heat := PackedFloat32Array()
var _cloth: ShaderMaterial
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
	var ahead := CoursePath.direction(progress, penalty)
	return Vector3(ahead.x, 0, ahead.y)


func track_position(progress: float, lateral: float = 0.0, penalty: bool = false) -> Vector3:
	# Keep the headset level while the world rises, with no camera roll or
	# artificial head bob.
	var middle := CoursePath.point(progress, penalty)
	var ahead := CoursePath.direction(progress, penalty)
	return Vector3(middle.x - ahead.y * lateral, CoursePath.height(progress, penalty), middle.y + ahead.x * lateral)


## Progress on the straight abreast of a place in the range.
static func beside(x: float) -> float:
	return LAP_DISTANCE - START.x + x


## Where a skier leaves the trail for the lane's mat. Lanes further along the
## range stop later and leave later, so every lap is equally long.
func stop_at(lane: int) -> float:
	return beside(lane_position(lane).x - RUN_IN)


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
	_highlight.visible = lane >= 0
	_highlight.position = lane_position(maxi(0, lane))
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
	# Accumulate the ripple so a gust changes its pace without a jump.
	_time += delta*(3 + wind.length()*1.4)
	_cloth.set_shader_parameter("wind",wind)
	_cloth.set_shader_parameter("flutter",_time)
	for lane in LANE_COUNT:
		if _lamp_heat[lane] > 0:
			_lamp_heat[lane] = maxf(0,_lamp_heat[lane] - delta*.8)
			_paint_lamp(lane)


func _on_target_hit(_index: int, lane: int) -> void:
	_lamp_heat[lane] = 1
	_paint_lamp(lane)


func _paint_lamp(lane: int) -> void:
	var lit := smoothstep(0,.55,_lamp_heat[lane])
	_lamps.set_instance_color(lane,LAMP_OFF.lerp(LAMP_HIT,lit).srgb_to_linear())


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
	# Hills are scenery. Racers and bullets only ever meet the flat stadium
	# floor, so the collision stays a plane.
	_scenery.build_land(self)
	for penalty: bool in [false, true]:
		var color := ORANGE if penalty else BLUE
		var length := PENALTY_DISTANCE if penalty else LAP_DISTANCE
		for i in range(1, 5):
			var progress := length * i / 5.0
			var pos := track_position(progress, 5.85 if penalty else -5.85, penalty)
			var yaw := Vector3.BACK.signed_angle_to(-track_direction(progress, penalty), Vector3.UP)
			_scenery.box(Vector3(0.10, 1.45, 0.1), pos + Vector3.UP * 0.725, NAVY)
			_scenery.box(Vector3(1.7, 0.68, 0.10), pos + Vector3.UP * 1.42, color, Basis(Vector3.UP, yaw))
			var face := pos + Vector3.UP * 1.42 - track_direction(progress, penalty) * 0.06
			_label("%d m" % progress, face, 0.42).rotation.y = yaw


func _build_range() -> void:
	_build_firing_line()
	_build_target_house(_painted)
	_build_windbreaks(_painted)
	for lane in range(LANE_COUNT):
		var board := lane_position(lane) + Vector3(0, 1.35, -RANGE_DISTANCE)
		var bank: Array[BiathlonTarget] = []
		for i in range(TARGET_COUNT):
			var target := BiathlonTarget.new()
			target.target_index = i
			target.position = board + Vector3.RIGHT * (i - 2) * TARGET_SPACING
			target.hit_registered.connect(_on_target_hit.bind(lane))
			add_child(target)
			bank.append(target)
		_banks.append(bank)
	_build_lamps()
	_build_highlight()
	_build_wind_flags()


func _build_firing_line() -> void:
	var width := LANE_COUNT * LANE_SPACING
	_painted.box(Vector3(width + 1.4, 0.012, 3.3), Vector3(0, 0.004, 0), Color("b9cde0"))
	# Dyed snow: red forbids stepping downrange, blue closes the coaches' zone.
	_painted.box(Vector3(width + 1.4, 0.012, 0.09), Vector3(0, 0.009, -1.62), Color("d8322f"))
	_painted.box(Vector3(width + 1.4, 0.012, 0.09), Vector3(0, 0.009, 1.62), BLUE)
	for lane in range(LANE_COUNT):
		var mat := lane_position(lane)
		var number := "%02d" % (lane + 1)
		_painted.box(Vector3(3.1, 0.03, 2.5), mat + Vector3.UP * 0.015, BLUE)
		_painted.box(Vector3(2.8, 0.04, 2.2), mat + Vector3.UP * 0.04, NAVY)
		for x in [-1.0, 1.0]:
			_painted.box(Vector3(0.07, 0.01, 1.9), mat + Vector3(x, 0.061, 0), Color("2d587f"))
		_painted.text(number, mat + Vector3(0, 0.07, 0.45), 0.76, Color.WHITE, Basis(Vector3.RIGHT, -PI / 2))
		# A raised sign stays legible when another racer is standing on the mat.
		var sign := mat + Vector3(2.36, 0.83, -0.75)
		_upright.box(Vector3(0.09, 0.83, 0.09), sign - Vector3.UP * 0.415, NAVY)
		_upright.box(Vector3(0.95, 0.68, 0.07), sign, NAVY)
		_painted.glow = Vector2(1, 0)
		_painted.text(number, sign + Vector3.BACK * 0.045, 0.56, Color.WHITE)
		_painted.glow = Vector2.ZERO
	for i in range(LANE_COUNT + 1):
		var x := i * LANE_SPACING - width * 0.5
		var hue := ORANGE if i in [0, LANE_COUNT] else BLUE
		# Dashes and short stakes separate the lanes all the way downrange.
		for step in 14:
			_painted.box(Vector3(0.09, 0.012, 1.7), Vector3(x, 0.006, -3.2 - step * 3.2), hue.lerp(Color("a6c9e6"), 0.45))
		for z in [-7, -23, -39]:
			_upright.box(Vector3(0.07, 0.62, 0.07), Vector3(x, 0.31, z), hue)
			_painted.box(Vector3(0.08, 0.1, 0.08), Vector3(x, 0.55, z), Color.WHITE)
		for z in FLAG_ROWS:
			_upright.box(Vector3(0.05, 2.75, 0.05), Vector3(x, 1.37, z), NAVY)
			_upright.box(Vector3(0.09, 0.09, 0.09), Vector3(x, 2.79, z), ORANGE)
			_painted.box(Vector3(0.5, 0.07, 0.5), Vector3(x, 0.03, z), Color("f5fcff"))
		if absi(i * 2 - LANE_COUNT) in [2, 4]:
			_spotting_scope(_upright, Vector3(x, 0, 2.05), 0.13 * sin(i * 2.6))


func _spotting_scope(kit: Builder, foot: Vector3, yaw: float) -> void:
	var head := foot + Vector3.UP * 1.18
	for i in 3:
		var a := TAU * i / 3 + 0.5
		kit.beam(foot + Vector3(cos(a), 0, sin(a)) * 0.34, head, 0.035, NAVY)
	var aim := Basis(Vector3.UP, yaw)
	kit.box(Vector3(0.09, 0.07, 0.1), head + Vector3.UP * 0.02, ORANGE, aim)
	kit.box(Vector3(0.085, 0.085, 0.27), head + Vector3.UP * 0.1, Color("2e4c68"), aim)
	kit.box(Vector3(0.115, 0.115, 0.13), head + Vector3.UP * 0.1 - aim.z * 0.19, NAVY, aim)
	kit.box(Vector3(0.05, 0.05, 0.09), head + Vector3.UP * 0.13 + aim.z * 0.17, NAVY, aim)


func _build_target_house(kit: Builder) -> void:
	var half := LANE_COUNT * LANE_SPACING * 0.5 + 1.0
	var back := -RANGE_DISTANCE - 1.7
	# A dark interior makes the white plates and lane boards stand out.
	kit.box(Vector3(half * 2, 4.3, 0.2), Vector3(0, 2.15, back), Color("1b3a58"))
	kit.box(Vector3(half * 2, 0.5, 2.0), Vector3(0, 0.2, back + 0.95), Color("6d88a3"))
	kit.box(Vector3(half * 2, 0.08, 2.1), Vector3(0, 0.48, back + 0.95), Color("f5fcff"))
	var pitch := Basis(Vector3.RIGHT, 0.17)
	kit.box(Vector3(half * 2 + 0.8, 0.16, 3.7), Vector3(0, 4.0, back + 1.1), Color("382735"), pitch)
	kit.box(Vector3(half * 2 + 0.9, 0.24, 3.75), Vector3(0, 4.2, back + 1.1), Color("f5fcff"), pitch)
	kit.box(Vector3(half * 2 + 0.8, 0.42, 0.1), Vector3(0, 3.72, back + 2.95), BLUE)
	kit.box(Vector3(half * 2 + 0.8, 0.07, 0.12), Vector3(0, 3.5, back + 2.95), ORANGE)
	kit.glow = Vector2(1, 0)
	for x in [-11.0, 0.0, 11.0]:
		kit.text("SKARNFELL ARENA", Vector3(x, 3.73, back + 3.01), 0.36, Color.WHITE)
	kit.glow = Vector2.ZERO
	for side in [-1, 1]:
		kit.box(Vector3(0.2, 3.7, 2.9), Vector3(side * half, 1.85, back + 1.4), Color("743d30"))
	for i in range(LANE_COUNT + 1):
		var x := (i - LANE_COUNT * 0.5) * LANE_SPACING
		kit.box(Vector3(0.2, 3.7, 0.2), Vector3(x, 1.85, back + 2.4), Color("743d30"))
		for side in [-1, 1]:
			if absf(x + side) < half:
				kit.beam(Vector3(x, 2.85, back + 2.4), Vector3(x + side * 0.7, 3.62, back + 2.4), 0.12, Color("743d30"))
	for lane in range(LANE_COUNT):
		var board := lane_position(lane) + Vector3(0, 1.35, -RANGE_DISTANCE)
		var steel := Color("8199b0")
		# The housing stays behind the plates and outside every disk.
		kit.box(Vector3(4.62, 0.2, 0.34), board + Vector3(0, -0.52, -0.1), steel)
		kit.box(Vector3(4.62, 0.1, 0.44), board + Vector3(0, 0.46, -0.06), steel)
		kit.box(Vector3(4.62, 0.04, 0.46), board + Vector3(0, 0.53, -0.06), Color("f5fcff"))
		kit.box(Vector3(4.4, 0.86, 0.06), board + Vector3(0, 0, -0.12), Color("0c2238"))
		for side in [-1, 1]:
			kit.box(Vector3(0.1, 0.96, 0.36), board + Vector3(side * 2.26, -0.02, -0.08), steel)
			kit.box(Vector3(0.12, 0.72, 0.12), board + Vector3(side * 1.7, -0.9, -0.12), NAVY)
			kit.box(Vector3(0.08, 0.72, 0.08), board + Vector3(side * 0.6, 0.86, -0.1), NAVY)
		kit.box(Vector3(1.75, 1.16, 0.15), board + Vector3(0, 1.33, 0), BLUE)
		kit.glow = Vector2(1, 0)
		kit.text("%02d" % (lane + 1), board + Vector3(0, 1.33, 0.09), 1.04, Color.WHITE)
		kit.glow = Vector2.ZERO


func _build_windbreaks(kit: Builder) -> void:
	for side in [-1, 1]:
		var x: float = side * 17.7
		for i in 7:
			var z := -16.5 - i * 5.0
			var h := 2.3 + 0.12 * sin(i * 2.1)
			kit.box(Vector3(0.12, h, 4.86), Vector3(x, h * 0.5, z), Color("a9c3da"))
			kit.box(Vector3(0.16, 0.5, 4.86), Vector3(x, 0.55, z), BLUE if i % 2 else NAVY)
			kit.box(Vector3(0.3, 0.12, 4.9), Vector3(x, h + 0.05, z), Color("f5fcff"))
			kit.box(Vector3(0.22, h + 0.35, 0.18), Vector3(x, (h + 0.35) * 0.5, z + 2.5), NAVY)
			kit.beam(Vector3(x + side * 0.1, h * 0.8, z + 2.5), Vector3(x + side * 1.3, 0, z + 2.5), 0.12, NAVY)


func _build_lamps() -> void:
	_lamp_heat.resize(LANE_COUNT)
	var bar := BoxMesh.new()
	bar.size = Vector3(1.0, 0.13, 0.1)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.disable_fog = true
	bar.material = paint
	_lamps = _instances(bar, LANE_COUNT, false)
	for lane in LANE_COUNT:
		_lamps.set_instance_transform(lane, Transform3D(Basis.IDENTITY, lane_position(lane) + Vector3(0, 2.0, -RANGE_DISTANCE + 0.02)))
		_paint_lamp(lane)


## One mint outline follows the local lane: mat, raised sign and target bank.
func _build_highlight() -> void:
	var kit := Builder.new()
	_outline(kit, Vector2(3.32, 2.72), 0.11, Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.UP * 0.03))
	_outline(kit, Vector2(1.09, 0.82), 0.075, Transform3D(Basis.IDENTITY, Vector3(2.36, 0.83, -0.72)))
	_outline(kit, Vector2(1.99, 1.4), 0.12, Transform3D(Basis.IDENTITY, Vector3(0, 2.68, -RANGE_DISTANCE + 0.04)))
	kit.box(Vector3(4.62, 0.07, 0.05), Vector3(0, 0.83, -RANGE_DISTANCE + 0.1), MINT)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	_highlight = kit.commit(self, false, paint)


func _outline(kit: Builder, size: Vector2, line: float, frame: Transform3D) -> void:
	for side in [-1, 1]:
		kit.box(Vector3(size.x, line, 0.02), frame * Vector3(0, side * (size.y - line) * 0.5, 0), MINT, frame.basis)
		kit.box(Vector3(line, size.y, 0.02), frame * Vector3(side * (size.x - line) * 0.5, 0, 0), MINT, frame.basis)


func _instances(mesh: Mesh, count: int, custom: bool) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = custom
	batch.mesh = mesh
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return batch


## Flat sheet for stadium_cloth.gdshader, in the unit square below its origin.
static func cloth_mesh(columns: int, rows: int) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.BACK)
	for row in rows + 1:
		for column in columns + 1:
			var uv := Vector2(float(column) / columns, float(row) / rows)
			surface.set_uv(uv)
			surface.add_vertex(Vector3(uv.x, -uv.y, 0))
	for row in rows:
		for column in columns:
			var i := row * (columns + 1) + column
			for corner in [i, i + 1, i + columns + 1, i + 1, i + columns + 2, i + columns + 1]:
				surface.add_index(corner)
	return surface.commit()


func _build_wind_flags() -> void:
	_cloth = ShaderMaterial.new()
	_cloth.shader = preload("res://scripts/stadium_cloth.gdshader")
	var sheet := cloth_mesh(9, 1)
	sheet.surface_set_material(0, _cloth)
	var flags := _instances(sheet, (LANE_COUNT + 1) * FLAG_ROWS.size(), true)
	for i in flags.instance_count:
		var row := i % FLAG_ROWS.size()
		var column := i / FLAG_ROWS.size()
		var pole := Vector3((column - LANE_COUNT * 0.5) * LANE_SPACING, 2.62, FLAG_ROWS[row])
		flags.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.0, 0.34, 1)), pole))
		flags.set_instance_color(i, Color("ff5a1c").srgb_to_linear())
		var tip := Color("ffe14d").srgb_to_linear()
		flags.set_instance_custom_data(i, Color(tip.r, tip.g, tip.b, fmod(i * 0.37, 0.95)))
	# Ribbons can blow to either side of the poles the bounds are made from.
	flags.custom_aabb = AABB(Vector3(-19, 1, FLAG_ROWS[-1] - 1), Vector3(38, 3, FLAG_ROWS[0] - FLAG_ROWS[-1] + 2))


## Matches the ribbons to the light of the weather preset.
func set_daylight(tint: Vector3) -> void:
	_cloth.set_shader_parameter("daylight", tint)


func _build_arch() -> void:
	var steel := Color("c3d3e2")
	for side in [-1, 1]:
		var foot := START + Vector3(0, 0, side * 5.5)
		_upright.truss(foot, foot + Vector3.UP * 5.3, 0.46, 7, steel)
		_upright.box(Vector3(1.0, 0.34, 0.8), foot + Vector3(0, 0.14, side * 0.12), NAVY)
		_upright.box(Vector3(1.06, 0.1, 0.86), foot + Vector3(0, 0.34, side * 0.12), Color("f5fcff"))
	_upright.truss(START + Vector3(0, 5.25, -5.73), START + Vector3(0, 5.25, 5.73), 0.5, 14, steel)
	_upright.box(Vector3(0.6, 0.1, 11.6), START + Vector3.UP * 5.55, Color("f5fcff"))
	_upright.box(Vector3(0.3, 1.0, 10.6), START + Vector3.UP * 4.4, BLUE)
	_upright.box(Vector3(0.32, 0.12, 10.6), START + Vector3.UP * 3.85, ORANGE)
	_upright.box(Vector3(0.36, 1.06, 3.7), START + Vector3.UP * 6.2, NAVY)
	_upright.box(Vector3(0.4, 0.08, 3.8), START + Vector3.UP * 6.76, Color("f5fcff"))
	for face in [-1, 1]:
		var turn := Basis(Vector3.UP, face * PI / 2)
		var front := START + Vector3(face * 0.16, 4.44, 0)
		_painted.glow = Vector2(1, 0)
		_painted.text("LAP  ↑    |    PENALTY LOOP  →" if face < 0 else "BIATHLON    /    STADIUM", front, 0.62, Color.WHITE, turn)
		_painted.glow = Vector2(0.4, 0)
		for side in [-1, 1]:
			_painted.sign_board("ISKAVLE" if side * face > 0 else "TUNDREL", Vector2(2.7, 0.62), START + Vector3(face * 0.2, 6.02, side * 3.5), Color("f5fcff"), NAVY, turn)
		_painted.glow = Vector2.ZERO
	# Checkered dye with a red timing line, pressed into the groomed snow.
	for row in 20:
		for column in 3:
			_painted.box(Vector3(0.25, 0.01, 0.5), START + Vector3((column - 1) * 0.25, 0.034, row * 0.5 - 4.75),
				NAVY if (row + column) % 2 else Color("f5fcff"))
	for side in [-1, 1]:
		_painted.box(Vector3(0.07, 0.01, 10), START + Vector3(side * 0.42, 0.034, 0), Color("d8322f"))
	_upright.commit(self, true)
	_painted.commit(self, false)
