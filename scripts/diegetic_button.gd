class_name DiegeticButton
extends StaticBody3D
## Physical pointer target matching a rectangle on the race menu.
var action_id: String


func setup(id: String, rect: Rect2, panel_size: Vector2, pixel: float) -> void:
	action_id = id
	collision_layer = 2
	collision_mask = 0
	var center := (rect.get_center() - panel_size * .5) * pixel
	position = Vector3(center.x,-center.y,0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(rect.size.x*pixel,rect.size.y*pixel,.01)
	shape.shape = box
	add_child(shape)
