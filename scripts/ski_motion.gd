extends RefCounted
## Ski dynamics shared by desktop and tracked strokes. The game owns velocity
## and heart rate so a tackle or a stop at the range takes effect immediately.

const MAX_SPEED := 11.5
const AUTO_INTERVAL := 0.96
const MIN_INTERVAL := 0.32
const RHYTHM_TIMEOUT := 1.65
const DRAFT_SAVING := 0.32

var stamina := 100.0
var grade := 0.0
var rhythm := 0.0
var cadence := 0.0
var _elapsed := RHYTHM_TIMEOUT
var _interval := 0.0


func reset() -> void:
	stamina = 100.0
	rest(0.0)


func rest(delta: float) -> void:
	# Leave the timing of the last stroke on the track.
	_elapsed = RHYTHM_TIMEOUT
	_interval = 0.0
	grade = 0.0
	rhythm = 0.0
	cadence = 0.0
	stamina = minf(100.0, stamina + 5.0 * delta)


static func grade_at(progress: float, penalty: bool = false) -> float:
	return CoursePath.grade(progress, penalty)


## The inside of a bend is shorter. Centerline metres gained per metre skied.
static func line_gain(progress: float, lateral: float, penalty: bool = false) -> float:
	return clampf(1 / (1 - CoursePath.curve(progress, penalty) * lateral), 0.85, 1.2)


## Seconds since the last stroke landed.
func coasting() -> float:
	return _elapsed


func auto_ready() -> bool:
	return _elapsed >= AUTO_INTERVAL - 0.00001


func stroke(intensity: float, automatic: bool = false) -> Vector2:
	# Return speed and heart rate increments. Partial recovery limits fast
	# flicks. A steadier cadence makes a complete stroke more efficient.
	if intensity <= 0.0 or _elapsed < MIN_INTERVAL:
		return Vector2.ZERO
	var effort := minf(intensity, 1.5)
	var reach := lerpf(0.26, 1.0, smoothstep(MIN_INTERVAL, 0.75, _elapsed))
	if _elapsed < RHYTHM_TIMEOUT:
		var timing := 1.0 - smoothstep(0.15, 0.5, absf(_elapsed - 0.95))
		var regularity := 1.0 if _interval == 0.0 else 1.0 - smoothstep(0.10, 0.42, absf(_elapsed - _interval))
		rhythm = lerpf(rhythm, timing * regularity, 0.55)
		_interval = _elapsed
		cadence = 60.0 / _interval
	else:
		rhythm = 0.0
		cadence = 0.0
		_interval = 0.0
	_elapsed = 0.0
	var reserve := lerpf(0.48, 1.0, smoothstep(0.0, 38.0, stamina))
	var technique := 1.0 if automatic else 1.0 + rhythm * 0.16
	var impulse := 3.55 * effort * reach * reserve * technique
	var cost := (1.0 + 4.0 * effort * effort) * (1.0 - 0.21 * rhythm)
	stamina = maxf(0.0, stamina - cost)
	return Vector2(impulse, 7.5 * effort + 2.0 * (1.0 - reserve))


## tuck, edging and shelter run from 0 to 1. A low tuck keeps most of the speed
## of a descent while the arms rest. Pointing the skis across the direction of
## travel scrubs speed, and another skier's slipstream cuts air resistance.
func glide(speed: float, delta: float, progress: float, penalty: bool, forward: float = 1.0,
		tuck: float = 0.0, edging: float = 0.0, shelter: float = 0.0) -> float:
	grade = grade_at(progress, penalty) * clampf(forward, -1.0, 1.0)
	var coast := maxf(0.0, _elapsed + delta - maxf(_elapsed, 0.85))
	stamina = minf(100.0, stamina + (1.9 + shelter) * delta + (3.3 + 2.5 * tuck) * coast)
	_elapsed += delta
	if _elapsed >= RHYTHM_TIMEOUT:
		cadence = 0.0
		rhythm = 0.0

	# Quadratic air resistance and nearly constant ski friction. Ease the
	# slope force in from standstill so a resting skier stays put.
	var air := 0.024 * (1.0 - 0.75 * tuck) * (1.0 - DRAFT_SAVING * shelter)
	var carve := 2.6 * smoothstep(0.24, 0.95, edging) * minf(1.0, speed * 0.4)
	var drag := 0.39 * (1.0 - 0.35 * tuck) + air * speed * speed + carve
	var gravity := 9.81 * grade * 0.01 * minf(1.0, speed)
	return clampf(speed - (drag + gravity) * delta, 0.0, MAX_SPEED)
