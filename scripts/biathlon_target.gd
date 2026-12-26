class_name BiathlonTarget
extends StaticBody3D
## Static collisions with shared visuals for all the lanes in a stadium.

signal hit_registered(target_index: int)

@export var target_index: int = 0
@export var disk_radius: float = 0.22

const OPEN_ANGLE := -PI * 0.58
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
	face.size = Vector3(0.82, 0.76, 0.04)
	var boards := _batch(face, targets.size(), Color("faffff"))
	var circle := CylinderMesh.new()
	circle.radial_segments = 16
	circle.rings = 0
	circle.top_radius = 1
	circle.bottom_radius = 1
	circle.height = 0.08
	var disks := _batch(circle, targets.size(), Color("050815"))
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
		_flip = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_flip.tween_method(_set_cover, OPEN_ANGLE, 0.0, 0.21)
	hit_registered.emit(target_index)
	return true


func reset_target() -> void:
	is_hit = false
	if _flip:
		_flip.kill()
		_flip = null
	if _slot >= 0:
		_set_cover(OPEN_ANGLE)
