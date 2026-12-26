class_name DoublePoling
extends RefCounted
## Convert simultaneous downward/backward hand sweeps into one impulse per stroke.
## Sample in tracking space so gliding, snap turns and tackles cannot add power.

const MIN_SWEEP := 0.16
const FULL_SWEEP := 0.74
const MIN_SPEED := 0.18
const MAX_SPEED := 9.0
const REST_TIME := 0.10
const DROPOUT := 0.25

var _previous_left: Vector3
var _previous_right: Vector3
var _tracking := false
var _sweep := 0.0
var _travel := 0.0
var _rest := 0.0
var _recovery := Vector2.ZERO
var _armed := true
var _last_plant := Vector3.ZERO
var _has_plant := false
var _side := 0.0
var _lost := 0.0


func reset() -> void:
	_lost = 0.0
	_tracking = false
	_sweep = 0.0
	_travel = 0.0
	_rest = 0.0
	_recovery = Vector2.ZERO
	_armed = true
	_has_plant = false
	_side = 0.0


## A controller left the cameras' view. Keep the unfinished sweep through a
## short dropout, but never count the jump to where the hand reappears.
func lose(delta: float) -> void:
	_tracking = false
	_lost += delta
	if _lost > DROPOUT:
		reset()


func sample(left: Vector3, right: Vector3, head: Transform3D, delta: float) -> float:
	if delta <= 0.0 or delta > 0.15 or not left.is_finite() or not right.is_finite():
		reset()
		return 0.0
	var dl := left - _previous_left
	var dr := right - _previous_right
	_previous_left = left
	_previous_right = right
	if not _tracking:
		_tracking = true
		_lost = 0.0
		return 0.0
	if maxf(dl.length(), dr.length()) > MAX_SPEED * delta:
		reset()
		return 0.0

	# Ignore head pitch while looking at the snow.
	var back := Vector3(head.basis.z.x, 0, head.basis.z.z).normalized()
	var push := (back + Vector3.DOWN * 0.65).normalized()
	var l := dl.dot(push)
	var r := dr.dot(push)
	var threshold := MIN_SPEED * delta
	if not _armed:
		_recovery = (_recovery - Vector2(l, r)).max(Vector2.ZERO)
		if minf(_recovery.x, _recovery.y) >= MIN_SWEEP * 0.75:
			_armed = true
		return 0.0

	var shared := minf(l, r)
	if shared > threshold:
		_sweep += shared
		_rest = 0.0
	elif _sweep > 0.0:
		_rest += delta
	else:
		return 0.0
	_travel += maxf(l, r) if maxf(l, r) > threshold else 0.0
	if _rest < REST_TIME and maxf(l, r) >= -threshold:
		return 0.0

	var sync := _sweep / maxf(_travel, 0.001)
	var distance := _sweep
	_sweep = 0.0
	_travel = 0.0
	_rest = 0.0
	if distance < MIN_SWEEP:
		return 0.0
	_armed = false
	_recovery = (-Vector2(l, r)).max(Vector2.ZERO)
	# More frequent complete strokes add more impulses per second.
	return clampf(distance / FULL_SWEEP, 0.0, 1.4) * sync * _skate_bonus(head)


func _skate_bonus(head: Transform3D) -> float:
	# Alternating weight transfer is optional. Compare head positions in
	# tracking space so steering with a stationary headset gives no bonus.
	var right := Vector3(head.basis.x.x, 0, head.basis.x.z).normalized()
	var shift := (head.origin - _last_plant).dot(right)
	_last_plant = head.origin
	if not _has_plant:
		_has_plant = true
		return 1.0
	var alternating := shift * _side < 0.0
	_side = signf(shift) if absf(shift) >= 0.04 and absf(shift) <= 0.45 else 0.0
	if not alternating or _side == 0.0:
		return 1.0
	return 1.0 + 0.10 * smoothstep(0.04, 0.16, absf(shift))
