extends RefCounted
## Recognise a downhill tuck. In VR the head drops below the player's own
## standing height while both hands wait in front of the chest, which also works
## seated. A poling stroke lowers the head too, but its hands sweep far back.
const DROP := Vector2(.10,.24)
const REACH := Vector2(.62,.44)

var amount := 0.0
var standing := 0.0


func reset(height := 0.0) -> void:
	amount = 0.0
	standing = height


func track(head: Transform3D, left: Vector3, right: Vector3, delta: float) -> void:
	# Learn the standing height quickly, and forget it slowly for a player who sits down.
	var height := head.origin.y
	standing = lerpf(standing,height,1-exp(-delta*(6.0 if height > standing else .03)))
	var forward := Vector3(-head.basis.z.x,0,-head.basis.z.z).normalized()
	var chest := head.origin + Vector3.DOWN*.32 + forward*.26
	var reach := maxf(left.distance_to(chest),right.distance_to(chest))
	hold(smoothstep(DROP.x,DROP.y,standing-height)*smoothstep(REACH.x,REACH.y,reach),delta)


func hold(target: float, delta: float) -> void:
	amount = move_toward(amount,target,delta*3.2)
