extends RefCounted
## Recognise a downhill aero tuck. In VR the head drops below the player's own
## standing height while both hands wait tucked near the chest, which also works
## seated. A poling stroke lowers the head too, but its hands sweep far back.
const DROP := Vector2(0.10, 0.24)
const REACH := Vector2(0.62, 0.44)

var amount := 0.0
var standing := 0.0
var crouch_ratio := 0.0
var arms_tucked := 0.0
var is_tucking := false


func reset(height := 0.0) -> void:
	amount = 0.0
	standing = height
	crouch_ratio = 0.0
	arms_tucked = 0.0
	is_tucking = false


func track(head: Transform3D, left: Vector3, right: Vector3, delta: float) -> void:
	# Learn the standing height quickly, and forget it slowly for a player who sits down.
	var height := head.origin.y
	standing = lerpf(standing, height, 1.0 - exp(-delta * (6.0 if height > standing else 0.03)))
	var forward := Vector3(-head.basis.z.x, 0, -head.basis.z.z).normalized()
	var chest := head.origin + Vector3.DOWN * 0.32 + forward * 0.26
	var reach := maxf(left.distance_to(chest), right.distance_to(chest))
	crouch_ratio = smoothstep(DROP.x, DROP.y, standing - height)
	arms_tucked = smoothstep(REACH.x, REACH.y, reach)
	hold(crouch_ratio * arms_tucked, delta)


func hold(target: float, delta: float) -> void:
	var rate := 4.2 if target > amount else 3.6
	amount = move_toward(amount, clampf(target, 0.0, 1.0), delta * rate)
	is_tucking = amount > 0.35
