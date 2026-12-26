class_name BiathlonTarget
extends StaticBody3D
## Steel knock-down biathlon target at 50m.
## Black 11.5cm (standing) or 4.5cm (prone) bullseye flips to white plate when hit.

signal hit_registered(target_index: int)

@export var target_index: int = 0
@export var disk_radius: float = 0.22  ## Scaled slightly generous for VR readability at 50m

var is_hit: bool = false
var _paddle_pivot: Node3D
var _black_disk: MeshInstance3D
var _white_flap: MeshInstance3D
var _target_angle: float = 0.0
var _current_angle: float = 0.0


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

	# Outer steel frame ring
	var backing := MeshInstance3D.new()
	var back_mesh := BoxMesh.new()
	back_mesh.size = Vector3(disk_radius * 2.7, disk_radius * 2.7, 0.04)
	backing.mesh = back_mesh
	var back_mat := StandardMaterial3D.new()
	back_mat.albedo_color = Color(0.88, 0.90, 0.93)
	back_mat.roughness = 0.55
	backing.material_override = back_mat
	backing.position = Vector3(0.0, 0.0, -0.025)
	add_child(backing)

	# Black aiming bullseye disk
	_black_disk = MeshInstance3D.new()
	var disk_mesh := CylinderMesh.new()
	disk_mesh.top_radius = disk_radius
	disk_mesh.bottom_radius = disk_radius
	disk_mesh.height = 0.02
	disk_mesh.radial_segments = 24
	_black_disk.mesh = disk_mesh
	_black_disk.rotation.x = PI * 0.5
	var black_mat := StandardMaterial3D.new()
	black_mat.albedo_color = Color(0.04, 0.04, 0.05)
	black_mat.roughness = 0.75
	_black_disk.material_override = black_mat
	_black_disk.position = Vector3(0.0, 0.0, 0.005)
	add_child(_black_disk)

	# Hinged white cover plate that flips down/up over the black disk when struck
	_paddle_pivot = Node3D.new()
	_paddle_pivot.position = Vector3(0.0, -disk_radius * 1.1, 0.025)
	add_child(_paddle_pivot)

	_white_flap = MeshInstance3D.new()
	var flap_mesh := CylinderMesh.new()
	flap_mesh.top_radius = disk_radius * 1.06
	flap_mesh.bottom_radius = disk_radius * 1.06
	flap_mesh.height = 0.018
	flap_mesh.radial_segments = 24
	_white_flap.mesh = flap_mesh
	_white_flap.rotation.x = PI * 0.5
	_white_flap.position = Vector3(0.0, disk_radius * 1.1, 0.0)
	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.95, 0.97, 1.0)
	white_mat.emission_enabled = true
	white_mat.emission = Color(0.75, 0.88, 1.0) * 0.18
	white_mat.roughness = 0.35
	_white_flap.material_override = white_mat
	_paddle_pivot.add_child(_white_flap)

	# Start retracted flat (hidden behind bottom hinge)
	_current_angle = -PI * 0.58
	_target_angle = -PI * 0.58
	_paddle_pivot.rotation.x = _current_angle


func _process(delta: float) -> void:
	if absf(_current_angle - _target_angle) > 0.005:
		_current_angle = lerpf(_current_angle, _target_angle, minf(delta * 18.0, 1.0))
		_paddle_pivot.rotation.x = _current_angle


func set_stance_radius(new_radius: float) -> void:
	disk_radius = new_radius
	scale = Vector3.ONE * clampf(new_radius / 0.22, 0.55, 1.25)


func register_hit() -> bool:
	if is_hit:
		return false
	is_hit = true
	_target_angle = 0.0  # Flip white cover upright over black disk
	hit_registered.emit(target_index)
	return true


func reset_target() -> void:
	is_hit = false
	_target_angle = -PI * 0.58
	_current_angle = -PI * 0.58
	if _paddle_pivot:
		_paddle_pivot.rotation.x = _current_angle
