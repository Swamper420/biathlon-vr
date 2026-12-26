extends RefCounted
## Notices a pole planted between the player's own skis. Only a tip that comes
## down through the snow counts, so a pole dragged across the skis is harmless.
const LENGTH := 1.42
## A tip has to rise this far above the snow before it can be planted again.
const LIFT := 0.05
## Clear of the ski's own half width (forgiving enough for aggressive poling).
const INSIDE := 0.04
const NOSE := -0.85
const TAIL := 0.75

## Which hand tripped (0=left, 1=right, -1=none) and world position of the tip.
var last_hand := -1
var last_tip_pos := Vector3.ZERO
var _raised: Array[bool] = [false, false]


func reset() -> void:
	_raised = [false, false]
	last_hand = -1
	last_tip_pos = Vector3.ZERO


## World poses of the grips, with the shaft along -Y, and of both skis.
func tick(grips: Array[Transform3D], skis: Array[Transform3D]) -> bool:
	var struck := false
	for i in 2:
		var tip := grips[i].orthonormalized() * Vector3(0, -LENGTH, 0)
		var left := skis[0].affine_inverse() * tip
		var right := skis[1].affine_inverse() * tip
		var height := (left.y + right.y) * 0.5
		if height > LIFT:
			_raised[i] = true
		elif height <= 0.0 and _raised[i]:
			_raised[i] = false
			if left.x > INSIDE and right.x < -INSIDE and minf(left.z, right.z) > NOSE and maxf(left.z, right.z) < TAIL:
				struck = true
				last_hand = i
				last_tip_pos = tip
	return struck
