class_name DiegeticButton
extends StaticBody3D
## Physical pointer target matching a rectangle on one page of the race menu.
var action_id: String
var page: String
var _shape := CollisionShape3D.new()


func setup(id: String, rect: Rect2, panel_size: Vector2, pixel: float, on_page := "main") -> void:
	action_id = id
	page = on_page
	collision_mask = 0
	var center := (rect.get_center() - panel_size * .5) * pixel
	position = Vector3(center.x,-center.y,0)
	var box := BoxShape3D.new()
	box.size = Vector3(rect.size.x*pixel,rect.size.y*pixel,.01)
	_shape.shape = box
	add_child(_shape)
	set_active(false)


## Hidden pages and buttons must not catch the pointer.
func set_active(on: bool) -> void:
	collision_layer = 2 if on else 0
	_shape.disabled = not on


func is_active() -> bool:
	return collision_layer != 0
