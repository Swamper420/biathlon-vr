extends RefCounted
## Notices a pole planted between the player's own skis. Only a tip that comes
## down through the snow counts, so a pole dragged across the skis is harmless.
const LENGTH := 1.42
## A tip has to rise this far above the snow before it can be planted again.
const LIFT := .05
## Clear of the ski's own half width.
const INSIDE := .028
const NOSE := -.85
const TAIL := .75

var _raised: Array[bool] = [false, false]


func reset() -> void:
	_raised = [false, false]


## World poses of the grips, with the shaft along -Y, and of both skis.
func tick(grips: Array[Transform3D], skis: Array[Transform3D]) -> bool:
	var struck := false
	for i in 2:
		var tip := grips[i].orthonormalized() * Vector3(0, -LENGTH, 0)
		var left := skis[0].affine_inverse() * tip
		var right := skis[1].affine_inverse() * tip
		var height := (left.y + right.y) * .5
		if height > LIFT:
			_raised[i] = true
		elif height <= 0 and _raised[i]:
			_raised[i] = false
			if left.x > INSIDE and right.x < -INSIDE and minf(left.z, right.z) > NOSE and maxf(left.z, right.z) < TAIL:
				struck = true
	return struck
