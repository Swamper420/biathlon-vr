class_name DoublePoling
extends RefCounted
## Convert VR hand & head tracking into skiing techniques:
## - Double Poling: synchronized both-hand downward/backward sweep
## - Diagonal Stride: alternating left/right hand sweeps (uphill specialist)
## - Skate Skiing (V-Skate): rhythmic side-to-side head sway + pole sweeps
## - Snowplow / Hockey-Stop Braking: flaring both hands/poles wide or forward-wide
## Sample in tracking space so gliding, snap turns and tackles cannot add power.

const Motion := preload("res://scripts/ski_motion.gd")

const MIN_SWEEP := 0.16
const FULL_SWEEP := 0.74
const ALT_MIN_SWEEP := 0.16
const ALT_FULL_SWEEP := 0.62
const MIN_SPEED := 0.18
const MAX_SPEED := 9.0
const REST_TIME := 0.10
const DROPOUT := 0.25
const ALT_WINDOW := 1.45

## Readable per-frame technique state for haptics, HUD, audio, and avatar.
var brake_amount := 0.0
var carve_angle := 0.0
var skate_sway := 0.0
var last_technique: int = Motion.Technique.COAST
var last_hand := 0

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

## Independent per-arm tracking for Diagonal Stride (left=0, right=1).
var _alt_sweep := Vector2.ZERO
var _alt_rest := Vector2.ZERO
var _alt_armed := [true, true]
var _alt_recovery := Vector2.ZERO
var _last_alt_hand := 0
var _alt_timer := ALT_WINDOW

## Continuous head sway tracking for Skate Skiing.
var _sway_anchor := Vector3.ZERO
var _has_sway := false
var _sway_side := 0.0
var _sway_peak := 0.0
var _sway_decay := 0.0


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
	_alt_sweep = Vector2.ZERO
	_alt_rest = Vector2.ZERO
	_alt_armed = [true, true]
	_alt_recovery = Vector2.ZERO
	_last_alt_hand = 0
	_alt_timer = ALT_WINDOW
	_sway_anchor = Vector3.ZERO
	_has_sway = false
	_sway_side = 0.0
	_sway_peak = 0.0
	_sway_decay = 0.0
	brake_amount = 0.0
	carve_angle = 0.0
	skate_sway = 0.0
	last_technique = Motion.Technique.COAST
	last_hand = 0


## A controller left the cameras' view. Keep the unfinished sweep through a
## short dropout, but never count the jump to where the hand reappears.
func lose(delta: float) -> void:
	_tracking = false
	_lost += delta
	brake_amount = move_toward(brake_amount, 0.0, delta * 5.0)
	if _lost > DROPOUT:
		reset()


## Backward-compatible double-poling sampler (strictly synchronized both-hand pushes).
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


## Full multi-technique VR tracker: detects Double Poling, Diagonal Stride,
## Skate Skiing (V-Skate), and Snowplow / Hockey-Stop Braking in one pass.
func sample_motion(left: Vector3, right: Vector3, head: Transform3D, delta: float) -> Dictionary:
	var empty := _result(0.0, Motion.Technique.COAST, 0, 0.0, 0.0)
	if delta <= 0.0 or delta > 0.15 or not left.is_finite() or not right.is_finite():
		reset()
		return empty
	var dl := left - _previous_left
	var dr := right - _previous_right
	_previous_left = left
	_previous_right = right
	if not _tracking:
		_tracking = true
		_lost = 0.0
		_sway_anchor = head.origin
		_has_sway = true
		return empty
	if maxf(dl.length(), dr.length()) > MAX_SPEED * delta:
		reset()
		return empty

	var back := Vector3(head.basis.z.x, 0, head.basis.z.z).normalized()
	if back.length_squared() < 0.01:
		back = Vector3.BACK
	var right_axis := Vector3(head.basis.x.x, 0, head.basis.x.z).normalized()
	if right_axis.length_squared() < 0.01:
		right_axis = Vector3.RIGHT
	var forward := -back
	var push := (back + Vector3.DOWN * 0.65).normalized()

	var l := dl.dot(push)
	var r := dr.dot(push)
	var threshold := MIN_SPEED * delta
	_alt_timer = minf(ALT_WINDOW + 1.0, _alt_timer + delta)

	# 1. Update continuous side-to-side head sway for Skate Skiing & carving.
	_update_sway(head, right_axis, delta)

	# 2. Update Snowplow / Hockey-Stop braking detection.
	var pushing_back := l > threshold or r > threshold
	_update_brake(left, right, head.origin, right_axis, forward, pushing_back, delta)

	# If actively braking hard, suppress accidental poling triggers.
	if brake_amount > 0.45:
		_sweep = 0.0
		_travel = 0.0
		_rest = 0.0
		_alt_sweep = Vector2.ZERO
		_alt_rest = Vector2.ZERO
		last_technique = Motion.Technique.BRAKE
		last_hand = 0
		return _result(0.0, Motion.Technique.BRAKE, 0, 0.0, 0.0)

	# 3. Check synchronized Double Poling (or V-Skate if rhythmic head sway is active).
	var sync_impulse := _step_double_pole(l, r, threshold, head, delta)
	if sync_impulse > 0.0:
		# Clear alternating accumulators so a double pole never double-fires as diagonal stride.
		_alt_sweep = Vector2.ZERO
		_alt_rest = Vector2.ZERO
		var is_skate := skate_sway > 0.35
		var tech := Motion.Technique.SKATE if is_skate else Motion.Technique.DOUBLE_POLE
		last_technique = tech
		last_hand = 3
		return _result(sync_impulse, tech, 3, sync_impulse, sync_impulse)

	# 4. Check Diagonal Stride (alternating left/right arm pushes).
	var alt := _step_diagonal_stride(l, r, threshold, delta)
	if alt.x > 0.0:
		var hand_id := int(alt.y)
		var is_skate_alt := skate_sway > 0.55 and absf(carve_angle) > 0.30
		var tech := Motion.Technique.SKATE if is_skate_alt else Motion.Technique.DIAGONAL_STRIDE
		last_technique = tech
		last_hand = hand_id
		var lp := alt.x if hand_id == 1 else 0.0
		var rp := alt.x if hand_id == 2 else 0.0
		return _result(alt.x, tech, hand_id, lp, rp)

	var idle_tech := Motion.Technique.BRAKE if brake_amount > 0.25 else Motion.Technique.COAST
	return _result(0.0, idle_tech, 0, 0.0, 0.0)


func _step_double_pole(l: float, r: float, threshold: float, head: Transform3D, delta: float) -> float:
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
	return clampf(distance / FULL_SWEEP, 0.0, 1.4) * sync * _skate_bonus(head)


## Returns Vector2(impulse, hand_id) where hand_id is 1 (left) or 2 (right).
func _step_diagonal_stride(l: float, r: float, threshold: float, delta: float) -> Vector2:
	# If both arms are actively sweeping together, let double poling own it.
	if _sweep > MIN_SWEEP * 0.45:
		return Vector2.ZERO

	var pushes := [l, r]
	for i in 2:
		var p: float = pushes[i]
		if not _alt_armed[i]:
			var rec: float = maxf(0.0, (_alt_recovery.x if i == 0 else _alt_recovery.y) - p)
			if i == 0:
				_alt_recovery.x = rec
			else:
				_alt_recovery.y = rec
			if rec >= ALT_MIN_SWEEP * 0.65:
				_alt_armed[i] = true
			continue

		var other: float = pushes[1 - i]
		var cur_sweep: float = _alt_sweep.x if i == 0 else _alt_sweep.y
		var cur_rest: float = _alt_rest.x if i == 0 else _alt_rest.y
		# Count single-arm push when this arm pushes noticeably faster than the other.
		if p > threshold and other < p * 0.55:
			cur_sweep += p
			cur_rest = 0.0
		elif cur_sweep > 0.0:
			cur_rest += delta
		if i == 0:
			_alt_sweep.x = cur_sweep
			_alt_rest.x = cur_rest
		else:
			_alt_sweep.y = cur_sweep
			_alt_rest.y = cur_rest

		if cur_sweep > 0.0 and (cur_rest >= REST_TIME or p < -threshold):
			if i == 0:
				_alt_sweep.x = 0.0
				_alt_rest.x = 0.0
			else:
				_alt_sweep.y = 0.0
				_alt_rest.y = 0.0
			if cur_sweep >= ALT_MIN_SWEEP:
				_alt_armed[i] = false
				if i == 0:
					_alt_recovery.x = maxf(0.0, -p)
				else:
					_alt_recovery.y = maxf(0.0, -p)
				var hand_id := i + 1
				var alternating := _last_alt_hand != 0 and _last_alt_hand != hand_id and _alt_timer <= ALT_WINDOW
				_last_alt_hand = hand_id
				_alt_timer = 0.0
				var alt_mult := 1.12 if alternating else 0.85
				var imp := clampf(cur_sweep / ALT_FULL_SWEEP, 0.0, 1.35) * alt_mult
				return Vector2(imp, float(hand_id))
	return Vector2.ZERO


func _update_sway(head: Transform3D, right_axis: Vector3, delta: float) -> void:
	if not _has_sway:
		_sway_anchor = head.origin
		_has_sway = true
		return
	var offset := (head.origin - _sway_anchor).dot(right_axis)
	# Gently re-center the sway anchor so standing slightly off-center never sticks.
	_sway_anchor = _sway_anchor.lerp(head.origin, 1.0 - exp(-delta * 1.4))
	var target_carve := clampf(offset / 0.14, -1.0, 1.0)
	carve_angle = lerpf(carve_angle, target_carve, 1.0 - exp(-delta * 10.0))

	if absf(offset) >= 0.04 and absf(offset) <= 0.45:
		var new_side := signf(offset)
		if _sway_side == new_side:
			_sway_peak = maxf(_sway_peak, absf(offset))
		else:
			if _sway_side != 0.0:
				var amp := smoothstep(0.04, 0.12, maxf(_sway_peak, absf(offset)))
				skate_sway = minf(1.0, skate_sway + 0.48 * amp)
				_sway_decay = 0.0
			_sway_side = new_side
			_sway_peak = absf(offset)
	_sway_decay += delta
	if _sway_decay > 1.35:
		skate_sway = maxf(0.0, skate_sway - delta * 0.65)


func _update_brake(left: Vector3, right: Vector3, head_pos: Vector3, right_axis: Vector3,
		forward: Vector3, pushing_back: bool, delta: float) -> void:
	var target := 0.0
	if not pushing_back:
		var left_out := -(left - head_pos).dot(right_axis)
		var right_out := (right - head_pos).dot(right_axis)
		var both_wide := minf(left_out, right_out)
		var left_fwd := (left - head_pos).dot(forward)
		var right_fwd := (right - head_pos).dot(forward)
		var both_fwd := minf(left_fwd, right_fwd)
		# Snowplow flare: both hands held wide to the sides (~0.84m+ wingspan).
		var wide_brake := smoothstep(0.42, 0.72, both_wide)
		# Hockey-stop brace: both hands pushed forward and moderately wide.
		var brace_brake := smoothstep(0.38, 0.56, both_fwd) * smoothstep(0.28, 0.50, both_wide)
		target = maxf(wide_brake, brace_brake)
	var rate := 8.5 if target > brake_amount else 6.0
	brake_amount = move_toward(brake_amount, target, delta * rate)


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


func _result(impulse: float, technique: int, hand: int, left_plant: float, right_plant: float) -> Dictionary:
	return {
		"impulse": impulse,
		"technique": technique,
		"technique_name": Motion.TECHNIQUE_NAMES[technique],
		"hand": hand,
		"left_plant": left_plant,
		"right_plant": right_plant,
		"brake": brake_amount,
		"carve": carve_angle,
		"skate_sway": skate_sway,
	}
