extends RefCounted
## Ski dynamics shared by tracked VR strokes and automated tests.
## Supports Double Poling, Diagonal Stride, Skate Skiing, Aero Tuck,
## Snowplow Braking, and a Rhythm/Flow combo system with tactile feedback signals.

enum Technique { COAST, DOUBLE_POLE, DIAGONAL_STRIDE, SKATE, TUCK, BRAKE }
const TECHNIQUE_NAMES: Array[String] = ["coast", "double_pole", "diagonal_stride", "skate", "tuck", "brake"]

const MAX_SPEED := 11.5
const SKATE_MAX_SPEED := 13.5
const DOWNHILL_MAX_SPEED := 16.5
const AUTO_INTERVAL := 0.96
const MIN_INTERVAL := 0.32
const ALT_MIN_INTERVAL := 0.22
const RHYTHM_TIMEOUT := 1.65
const DRAFT_SAVING := 0.32

## Emitted when a pole push lands. hand: 1=left, 2=right, 3=both.
signal pole_planted(hand: int, strength: float, technique: String)
## Emitted when the active skiing technique changes.
signal technique_changed(new_technique: String, old_technique: String)
## Emitted when flow/combo state updates.
signal flow_changed(flow: float, combo: int, multiplier: float)
## Emitted when tumble/fallen state changes.
signal tumble_changed(is_fallen: bool, reason: String)

var stamina := 100.0
var grade := 0.0
var rhythm := 0.0
var cadence := 0.0

var active_technique: Technique = Technique.COAST
var technique_name: String = "coast"
var flow := 0.0
var flow_combo := 0
var flow_multiplier := 1.0
var tuck_intensity := 0.0
var brake_intensity := 0.0
var carve_angle := 0.0
var drafting := false
var draft_amount := 0.0
var fallen := false
var tumble_intensity := 0.0
var last_hand := 0
var last_plant_strength := 0.0
var terrain_match := false
var current_speed := 0.0

var _elapsed := RHYTHM_TIMEOUT
var _interval := 0.0
var _last_stroke_technique: Technique = Technique.DOUBLE_POLE
var _kick_grip := 0.0
var _carve_boost := 0.0
var _technique_hold := 0.0


func reset() -> void:
	stamina = 100.0
	flow = 0.0
	flow_combo = 0
	flow_multiplier = 1.0
	tuck_intensity = 0.0
	brake_intensity = 0.0
	carve_angle = 0.0
	drafting = false
	draft_amount = 0.0
	fallen = false
	tumble_intensity = 0.0
	last_hand = 0
	last_plant_strength = 0.0
	terrain_match = false
	current_speed = 0.0
	_last_stroke_technique = Technique.DOUBLE_POLE
	_kick_grip = 0.0
	_carve_boost = 0.0
	_technique_hold = 0.0
	rest(0.0)


func rest(delta: float) -> void:
	# Leave the timing of the last stroke on the track.
	_elapsed = RHYTHM_TIMEOUT
	_interval = 0.0
	grade = 0.0
	rhythm = 0.0
	cadence = 0.0
	flow = maxf(0.0, flow - delta * 0.45)
	flow_multiplier = 1.0 + 0.28 * flow
	if flow <= 0.01:
		flow_combo = 0
	tuck_intensity = 0.0
	brake_intensity = 0.0
	carve_angle = 0.0
	drafting = false
	draft_amount = 0.0
	_kick_grip = 0.0
	_carve_boost = 0.0
	_technique_hold = 0.0
	_set_technique(Technique.COAST)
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


## Effective speed ceiling based on active technique, grade, tuck, and flow.
func max_speed_for(technique: int = -1) -> float:
	var tech: int = active_technique if technique < 0 else technique
	var base := MAX_SPEED
	if tech == Technique.SKATE or _last_stroke_technique == Technique.SKATE:
		base = lerpf(MAX_SPEED + 0.9, SKATE_MAX_SPEED, flow)
	elif tech == Technique.DOUBLE_POLE:
		base = lerpf(MAX_SPEED, MAX_SPEED + 1.0, flow)
	elif tech == Technique.DIAGONAL_STRIDE:
		base = lerpf(MAX_SPEED - 0.4, MAX_SPEED + 0.5, flow)
	if tuck_intensity > 0.15 or grade < -1.5:
		var descent := clampf((-grade - 1.0) / 6.0, 0.0, 1.0)
		var aero := maxf(tuck_intensity, descent * 0.6)
		base = maxf(base, lerpf(MAX_SPEED + 1.2, DOWNHILL_MAX_SPEED, aero))
	return base


func set_fallen(is_fallen: bool, intensity: float = 1.0, reason: String = "") -> void:
	var changed := fallen != is_fallen
	fallen = is_fallen
	tumble_intensity = clampf(intensity, 0.0, 1.0) if is_fallen else 0.0
	if is_fallen:
		flow = 0.0
		flow_combo = 0
		flow_multiplier = 1.0
		rhythm = 0.0
		cadence = 0.0
		_kick_grip = 0.0
		_carve_boost = 0.0
		_set_technique(Technique.COAST)
		flow_changed.emit(flow, flow_combo, flow_multiplier)
	if changed:
		tumble_changed.emit(fallen, reason)


func telemetry() -> Dictionary:
	return {
		"technique": active_technique,
		"technique_name": technique_name,
		"stamina": stamina,
		"grade": grade,
		"rhythm": rhythm,
		"cadence": cadence,
		"flow": flow,
		"flow_combo": flow_combo,
		"flow_multiplier": flow_multiplier,
		"tuck": tuck_intensity,
		"brake": brake_intensity,
		"carve": carve_angle,
		"drafting": drafting,
		"draft": draft_amount,
		"fallen": fallen,
		"tumble": tumble_intensity,
		"last_hand": last_hand,
		"plant_strength": last_plant_strength,
		"terrain_match": terrain_match,
		"speed": current_speed,
	}


func stroke(intensity: float, automatic: bool = false, technique: int = Technique.DOUBLE_POLE, hand: int = 3) -> Vector2:
	# Return speed and heart rate increments. Partial recovery limits fast
	# flicks. Technique choice and steady cadence reward athletic skiing.
	var is_diag := technique == Technique.DIAGONAL_STRIDE
	var is_skate := technique == Technique.SKATE
	var min_int := ALT_MIN_INTERVAL if is_diag else MIN_INTERVAL
	if intensity <= 0.0 or _elapsed < min_int or fallen:
		return Vector2.ZERO

	var effort := minf(intensity, 1.5)
	var full_reach_time := 0.50 if is_diag else 0.75
	var reach := lerpf(0.26, 1.0, smoothstep(min_int, full_reach_time, _elapsed))
	var ideal_interval := 0.55 if is_diag else (0.85 if is_skate else 0.95)
	if _elapsed < RHYTHM_TIMEOUT:
		var timing := 1.0 - smoothstep(0.15, 0.50, absf(_elapsed - ideal_interval))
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
	var climb := clampf((grade - 0.5) / 7.5, 0.0, 1.0)
	var flat_band := 1.0 - smoothstep(1.5, 5.0, absf(grade))

	# Terrain-technique matching & power/stamina multipliers.
	var power_mult := 1.0
	var cost_mult := 1.0
	var hr_mult := 1.0
	if is_diag:
		# Alternating poling excels on climbs: superior torque, lower fatigue, grip-wax kick.
		terrain_match = grade > 1.5
		power_mult = lerpf(0.74, 1.38, climb)
		cost_mult = lerpf(0.68, 0.58, climb)
		hr_mult = lerpf(0.76, 0.72, climb)
		_kick_grip = lerpf(0.45, 1.0, climb)
	elif is_skate:
		# V-skate shines on flats, gentle rollers, and sweeping curves.
		terrain_match = grade >= -2.5 and grade <= 4.0
		power_mult = lerpf(1.06, 1.24, flat_band) * (1.0 - 0.14 * climb)
		cost_mult = lerpf(0.95, 1.12, climb)
		hr_mult = 1.04
		_carve_boost = 0.85
	else:
		# Double poling delivers crisp flat/sprint punch, but works harder on steep climbs.
		terrain_match = grade >= -2.0 and grade <= 2.5
		power_mult = lerpf(1.0, 0.84, climb)
		cost_mult = lerpf(1.0, 1.28, climb)
		hr_mult = lerpf(1.0, 1.15, climb)

	# Update rhythm/flow combo (manual VR strokes build rewarding flow).
	if not automatic:
		var clean_stroke := reach >= 0.65 and (rhythm >= 0.35 or flow_combo == 0)
		if clean_stroke:
			flow_combo += 1
			var step_gain := (0.14 if terrain_match else 0.09) * lerpf(0.7, 1.25, rhythm)
			flow = minf(1.0, flow + step_gain)
		else:
			flow_combo = maxi(0, flow_combo - 1)
			flow = maxf(0.0, flow - 0.12)
		flow_multiplier = 1.0 + 0.28 * flow
		flow_changed.emit(flow, flow_combo, flow_multiplier)

	var rhythm_bonus := 1.0 if automatic else (1.0 + rhythm * 0.16) * lerpf(1.0, flow_multiplier, 0.55)
	var impulse := 3.55 * effort * reach * reserve * rhythm_bonus * power_mult
	var flow_saving := 0.0 if automatic else 0.12 * flow
	var cost := (1.0 + 4.0 * effort * effort) * (1.0 - 0.21 * rhythm - flow_saving) * cost_mult
	stamina = maxf(0.0, stamina - maxf(0.25, cost))

	var stroke_tech: Technique = technique as Technique if technique in [Technique.DOUBLE_POLE, Technique.DIAGONAL_STRIDE, Technique.SKATE] else Technique.DOUBLE_POLE
	_last_stroke_technique = stroke_tech
	_technique_hold = 0.95
	last_hand = hand
	last_plant_strength = clampf(impulse / 3.8, 0.1, 1.5)
	_set_technique(stroke_tech)
	pole_planted.emit(hand, last_plant_strength, TECHNIQUE_NAMES[stroke_tech])

	var hr_gain := (7.5 * effort + 2.0 * (1.0 - reserve)) * hr_mult
	return Vector2(impulse, hr_gain)


## tuck, edging, shelter and brake run from 0 to 1. carve runs from -1 to 1.
## A low aero tuck slashes air drag on descents. Snowplow braking scrubs speed
## smoothly before hairpins and the shooting range.
func glide(speed: float, delta: float, progress: float, penalty: bool, forward: float = 1.0,
		tuck: float = 0.0, edging: float = 0.0, shelter: float = 0.0,
		brake: float = 0.0, carve: float = 0.0) -> float:
	grade = grade_at(progress, penalty) * clampf(forward, -1.0, 1.0)
	tuck_intensity = clampf(tuck, 0.0, 1.0)
	brake_intensity = clampf(brake, 0.0, 1.0)
	carve_angle = clampf(carve, -1.0, 1.0)
	draft_amount = clampf(shelter, 0.0, 1.0)
	drafting = draft_amount > 0.2 and speed >= 3.0 and forward >= 0.85

	var coast := maxf(0.0, _elapsed + delta - maxf(_elapsed, 0.85))
	stamina = minf(100.0, stamina + (1.9 + draft_amount) * delta + (3.3 + 2.8 * tuck_intensity) * coast)
	_elapsed += delta
	_kick_grip = maxf(0.0, _kick_grip - delta * 1.4)
	_carve_boost = maxf(0.0, _carve_boost - delta * 1.1)
	_technique_hold = maxf(0.0, _technique_hold - delta)

	if _elapsed >= RHYTHM_TIMEOUT:
		cadence = 0.0
		rhythm = 0.0
		# Keep flow alive during a fast downhill aero tuck!
		if tuck_intensity > 0.45 and grade < -2.0 and speed > 6.0:
			flow = minf(1.0, flow + delta * 0.14)
			terrain_match = true
		else:
			flow = maxf(0.0, flow - delta * 0.28)
			if flow <= 0.01:
				flow_combo = 0
		flow_multiplier = 1.0 + 0.28 * flow

	if brake_intensity > 0.35:
		flow = maxf(0.0, flow - delta * 0.5 * brake_intensity)
		if flow <= 0.01:
			flow_combo = 0
		flow_multiplier = 1.0 + 0.28 * flow

	# Resolve active technique for HUD, audio, and 3rd-person avatar animation.
	if brake_intensity > 0.25 and speed > 0.35:
		_set_technique(Technique.BRAKE)
	elif tuck_intensity > 0.35 and _elapsed > 0.35:
		_set_technique(Technique.TUCK)
	elif _technique_hold > 0.0 and speed > 0.2:
		_set_technique(_last_stroke_technique)
	else:
		_set_technique(Technique.COAST)

	# Quadratic air resistance and ski friction. Aero tuck cuts both dramatically.
	var air := 0.024 * (1.0 - 0.84 * tuck_intensity) * (1.0 - DRAFT_SAVING * draft_amount)
	# Sweeping curves reward skate carving instead of punishing edging.
	var curve_rate := absf(CoursePath.curve(progress, penalty))
	var carving_turn := _carve_boost > 0.1 and curve_rate > 0.012 and absf(carve_angle) > 0.15
	var edging_relief := 0.55 if carving_turn else 1.0
	var carve_drag := 2.6 * smoothstep(0.24, 0.95, edging) * minf(1.0, speed * 0.4) * edging_relief
	var snowplow := 6.8 * smoothstep(0.08, 0.95, brake_intensity) * minf(1.0, speed * 0.65)
	var friction := 0.39 * (1.0 - 0.48 * tuck_intensity)
	var drag := friction + air * speed * speed + carve_drag + snowplow

	# Gravity along slope. Diagonal stride kick-wax briefly eases uphill pull.
	var slope_factor := 1.0
	if grade > 0.0 and _kick_grip > 0.0:
		slope_factor = 1.0 - 0.26 * _kick_grip
	elif grade < 0.0 and tuck_intensity > 0.2:
		# Thrilling downhill glide acceleration in a deep aero tuck.
		slope_factor = 1.0 + 0.35 * tuck_intensity
	var gravity := 9.81 * grade * 0.01 * minf(1.0, speed) * slope_factor

	# Subtle carving push when skate-carving cleanly through a bend.
	var curve_push := (0.45 * _carve_boost * minf(1.0, curve_rate * 25.0)) if carving_turn else 0.0

	var top_speed := max_speed_for()
	current_speed = clampf(speed - (drag + gravity - curve_push) * delta, 0.0, top_speed)
	return current_speed


func _set_technique(next: Technique) -> void:
	if active_technique == next:
		return
	var prev := TECHNIQUE_NAMES[active_technique]
	active_technique = next
	technique_name = TECHNIQUE_NAMES[next]
	technique_changed.emit(technique_name, prev)
