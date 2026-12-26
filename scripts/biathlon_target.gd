class_name BiathlonTarget
extends StaticBody3D
## Static collisions with shared visuals for all the lanes in a stadium.

signal hit_registered(target_index: int)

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


func _batch(mesh: Mesh, count: int, color: Color) -> MultiMesh:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = instances
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Maintain contrast when targets are only a few pixels wide.
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.disable_fog = true
	node.material_override = paint
	get_parent().add_child(node)
	return instances


func _build_bank() -> void:
	if _slot >= 0 or not is_inside_tree():
		return
	var targets: Array[BiathlonTarget] = []
	for child in get_parent().get_children():
		if child is BiathlonTarget and child._slot < 0:
			targets.append(child)
	var face := BoxMesh.new()
	face.size = Vector3(0.815, 0.76, 0.04)
	# A shade darker than the paddles, so a closed target still reads up close.
	var boards := _batch(face, targets.size(), Color("dde8f1"))
	var circle := CylinderMesh.new()
	circle.radial_segments = 22
	circle.rings = 0
	circle.top_radius = 1
	circle.bottom_radius = 1
	circle.height = 0.08
	var disks := _batch(circle, targets.size(), Color("02040a"))
	var covers := _batch(circle, targets.size(), Color.WHITE)
	for i in targets.size():
		var target := targets[i]
		target._slot = i
		target._disks = disks
		target._covers = covers
		boards.set_instance_transform(i, Transform3D(Basis.IDENTITY, target.position + Vector3.FORWARD * 0.03))
		target._place_disk()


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
