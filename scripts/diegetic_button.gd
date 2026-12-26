class_name DiegeticButton
extends StaticBody3D
## 3D ray-interactive button usable with VR controller pointers or desktop mouse ray.

signal pressed(action_id: String)

var action_id: String = ""
var label_text: String = "Button"
var base_color: Color = Color(0.14, 0.38, 0.68)
var hover_color: Color = Color(0.24, 0.58, 0.92)
var size: Vector3 = Vector3(1.15, 0.30, 0.08)

var _mesh: MeshInstance3D
var _material: StandardMaterial3D
var _label: Label3D
var _hovered: bool = false


func setup(p_action_id: String, p_label: String, p_color: Color = Color(0.14, 0.38, 0.68), p_size: Vector3 = Vector3(1.15, 0.30, 0.08)) -> void:
	action_id = p_action_id
	label_text = p_label
	base_color = p_color
	hover_color = p_color.lightened(0.25)
	size = p_size
	if is_inside_tree():
		_apply_visuals()


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0

	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	add_child(shape)

	_mesh = MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	_mesh.mesh = box_mesh
	_material = StandardMaterial3D.new()
	_material.albedo_color = base_color
	_material.roughness = 0.42
	_material.emission_enabled = true
	_material.emission = base_color * 0.3
	_mesh.material_override = _material
	add_child(_mesh)

	_label = Label3D.new()
	_label.text = label_text
	_label.font_size = 44
	_label.pixel_size = 0.0022
	_label.outline_size = 6
	_label.modulate = Color(0.96, 0.98, 1.0)
	_label.position = Vector3(0.0, 0.0, size.z * 0.5 + 0.012)
	add_child(_label)


func set_hovered(hovered: bool) -> void:
	if _hovered == hovered:
		return
	_hovered = hovered
	_apply_visuals()


func trigger() -> void:
	pressed.emit(action_id)


func _apply_visuals() -> void:
	if _material:
		var c := hover_color if _hovered else base_color
		_material.albedo_color = c
		_material.emission = c * (0.55 if _hovered else 0.28)
	if _label:
		_label.text = label_text
	scale = Vector3.ONE * (1.05 if _hovered else 1.0)
