class_name BiathlonTarget
extends StaticBody3D
## A mechanical target. The white plate has five black holes, and a hit flips a white
## paddle over its hole, which is all the feedback a shooter gets.

signal hit_registered(target_index: int)

const Builder := preload("res://scripts/stadium_builder.gd")

@export var target_index: int = 0
@export var disk_radius: float = 0.22

const OPEN_ANGLE := -PI * 0.58
## The paddle slams shut crisply in the first part, then rattles against its stop.
const FLIP_TIME := 0.30
const SLAM := 0.30
var is_hit := false
var _slot := -1
var _disks: MultiMesh
var _covers: MultiMesh
var _flip: Tween


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = disk_radius * 1.15
	cyl.height = 0.12
	col.shape = cyl
	col.rotation.x = PI * 0.5
	add_child(col)
	# Defer until the course has added every lane.
	_build_bank.call_deferred()


func _batch(mesh: Mesh, count: int, color: Color, painted := false) -> MultiMesh:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = instances
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://scripts/enamel.gdshader")
	paint.set_shader_parameter("paint", color)
	paint.set_shader_parameter("painted", painted)
	node.material_override = paint
	get_parent().add_child(node)
	return instances


## Build one modular mechanical steel biathlon target housing (beveled white faceplate,
## dark recessed cavity ring, steel enclosure box, angled rain hood + sculpted snow lip,
## and bottom mechanical hinge/reset bar).
static func _housing_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var add_box := func(size: Vector3, pos: Vector3, col: Color, rot := Basis.IDENTITY) -> void:
		var axes := [rot.x * size.x * 0.5, rot.y * size.y * 0.5, rot.z * size.z * 0.5]
		var lin := col.srgb_to_linear()
		for i in 3:
			var n: Vector3 = axes[i]
			var u: Vector3 = axes[(i + 1) % 3]
			var v: Vector3 = axes[(i + 2) % 3]
			var out := n.normalized()
			var faces := [
				[pos + n - u - v, pos + n + u + v, pos + n + u - v, pos + n - u - v, pos + n - u + v, pos + n + u + v, out],
				[pos - n - u - v, pos - n + u + v, pos - n - u + v, pos - n - u - v, pos - n + u - v, pos - n + u + v, -out],
			]
			for f in faces:
				st.set_normal(f[6])
				st.set_color(lin)
				for k in 6:
					st.add_vertex(f[k])

	var enamel := Color("d6d8d7")
	var bevel_edge := Color("a9adae")
	var steel_dark := Color("2b2d30")
	var steel_mid := Color("45484c")
	var snow := Color("f5fcff")

	# Beveled white-enamel steel front faceplate (main plate + chamfered backing collar).
	add_box.call(Vector3(0.82, 0.76, 0.04), Vector3(0, 0, -0.025), enamel)
	add_box.call(Vector3(0.85, 0.79, 0.03), Vector3(0, 0, -0.048), bevel_edge)
	# Heavy dark-steel rear mechanical housing box.
	add_box.call(Vector3(0.84, 0.74, 0.24), Vector3(0, -0.01, -0.17), steel_dark)
	# Recessed circular steel aperture bezel ring framing the target cavity.
	var segs := 20
	var r_in := 0.255
	var r_out := 0.305
	var z_front := -0.002
	var z_back := -0.024
	var bezel_col := steel_mid.srgb_to_linear()
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var c0 := Vector3(cos(a0), sin(a0), 0)
		var c1 := Vector3(cos(a1), sin(a1), 0)
		# Front chamfered rim
		var p0 := c0 * r_in + Vector3(0, 0, z_back)
		var p1 := c1 * r_in + Vector3(0, 0, z_back)
		var q0 := c0 * r_out + Vector3(0, 0, z_front)
		var q1 := c1 * r_out + Vector3(0, 0, z_front)
		var n := (q0 - p0).cross(p1 - p0).normalized()
		st.set_normal(n)
		st.set_color(bezel_col)
		for v: Vector3 in [p0, q1, p1, p0, q0, q1]:
			st.add_vertex(v)

	# Angled top steel snow/rain overhang hood + sculpted snow pillow on top.
	var hood_rot := Basis(Vector3.RIGHT, 0.14)
	add_box.call(Vector3(0.85, 0.035, 0.34), Vector3(0, 0.405, -0.11), steel_mid, hood_rot)
	add_box.call(Vector3(0.86, 0.055, 0.35), Vector3(0, 0.445, -0.11), snow, hood_rot)
	# Bottom mechanical paddle hinge bracket & steel reset bar.
	add_box.call(Vector3(0.85, 0.045, 0.06), Vector3(0, -0.395, 0.015), steel_dark)
	add_box.call(Vector3(0.14, 0.055, 0.075), Vector3(0, -0.34, 0.025), steel_mid)

	return st.commit()


## Mechanical white flip-paddle with a subtle steel lever tab at the bottom.
static func _paddle_mesh() -> Mesh:
	var cyl := CylinderMesh.new()
	cyl.radial_segments = 24
	cyl.rings = 0
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.08
	return cyl


func _build_bank() -> void:
	if _slot >= 0 or not is_inside_tree():
		return
	var targets: Array[BiathlonTarget] = []
	for child in get_parent().get_children():
		if child is BiathlonTarget and child._slot < 0:
			targets.append(child)
	var housings := _batch(_housing_mesh(), targets.size(), Color.WHITE, true)
	var circle := CylinderMesh.new()
	circle.radial_segments = 24
	circle.rings = 0
	circle.top_radius = 1.0
	circle.bottom_radius = 1.0
	circle.height = 0.06
	var disks := _batch(circle, targets.size(), Color("0d0e0f"))
	var covers := _batch(_paddle_mesh(), targets.size(), Color("dcdedd"))

	# Collect center targets (target_index == 2) to build heavy steel mounting posts
	# and crisp high-contrast lane number plaques for each 5-target bank.
	var centers: Array[BiathlonTarget] = []
	for i in targets.size():
		var target := targets[i]
		target._slot = i
		target._disks = disks
		target._covers = covers
		housings.set_instance_transform(i, Transform3D(Basis.IDENTITY, target.position))
		target._place_disk()
		if target.target_index == 2:
			centers.append(target)

	if not centers.is_empty():
		centers.sort_custom(func(a: BiathlonTarget, b: BiathlonTarget) -> bool: return a.position.x < b.position.x)
		_build_bank_frames(centers)


## Heavy steel mounting posts, horizontal tie-beams, and high-contrast lane number plaques
## anchored cleanly to the range floor for every 5-target bank.
func _build_bank_frames(centers: Array[BiathlonTarget]) -> void:
	var kit := Builder.new()
	var steel_dark := Color("243446")
	var steel_post := Color("4b5f75")
	for lane_idx in centers.size():
		var center := centers[lane_idx].position
		# Two heavy steel mounting posts supporting the 5-target bank down to y=0.
		for side: float in [-1.55, 1.55]:
			var px := center.x + side
			var pz := center.z - 0.17
			kit.cylinder(Vector3(px, 0.0, pz), Vector3(px, center.y - 0.36, pz), 0.068, 0.058, steel_post, 6)
			kit.beveled_box(Vector3(0.32, 0.08, 0.32), Vector3(px, 0.04, pz), steel_dark, Basis.IDENTITY, 0.04)
		# Horizontal structural cross-beam & mechanical reset tie rod.
		kit.box(Vector3(4.25, 0.08, 0.09), Vector3(center.x, center.y - 0.42, center.z - 0.17), steel_dark)
		kit.cylinder(Vector3(center.x - 2.05, center.y - 0.56, center.z - 0.10), Vector3(center.x + 2.05, center.y - 0.56, center.z - 0.10), 0.022, 0.022, steel_dark, 5)
	kit.commit(get_parent(), false)


func _place_disk() -> void:
	if _slot < 0:
		return
	var basis := Basis(Vector3.RIGHT, PI / 2).scaled(Vector3.ONE * disk_radius)
	_disks.set_instance_transform(_slot, Transform3D(basis, position + Vector3.BACK * 0.01))
	_set_cover(0.0 if is_hit else OPEN_ANGLE)


func _set_cover(angle: float) -> void:
	var hinge := position + Vector3(0, -disk_radius * 1.1, 0.04)
	var pivot := Basis(Vector3.RIGHT, angle)
	var center := hinge + pivot.y * disk_radius * 1.1
	var basis := Basis(Vector3.RIGHT, angle + PI / 2).scaled(Vector3.ONE * disk_radius * 1.07)
	_covers.set_instance_transform(_slot, Transform3D(basis, center))


func set_stance_radius(new_radius: float) -> void:
	disk_radius = new_radius
	scale = Vector3.ONE * clampf(new_radius / 0.22, 0.55, 1.25)
	_place_disk()


func register_hit() -> bool:
	if is_hit:
		return false
	is_hit = true
	if _slot >= 0:
		_animate(_slam, FLIP_TIME)
	hit_registered.emit(target_index)
	return true


func reset_target() -> void:
	if _slot >= 0 and is_hit:
		_animate(_drop, 0.3)
	is_hit = false


func _animate(step: Callable, duration: float) -> void:
	if _flip:
		_flip.kill()
	_flip = create_tween()
	_flip.tween_method(step, 0.0, 1.0, duration)


func _slam(t: float) -> void:
	if t < SLAM:
		_set_cover(OPEN_ANGLE * (1.0 - pow(t / SLAM, 1.15)))
		return
	# Swing slightly past upright, spring back, settle.
	var rest := (t - SLAM) / (1.0 - SLAM)
	_set_cover(sin(rest * TAU * 1.5) * 0.2 * pow(1.0 - rest, 2.0))


func _drop(t: float) -> void:
	_set_cover(OPEN_ANGLE * t * t)
