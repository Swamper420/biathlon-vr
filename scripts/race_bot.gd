extends RefCounted
## Simulated once on the host. Clients receive the same presentation as for a human.
enum Phase { TRACK, APPROACH, SHOOT, RECOVER, RETURN, FINISH }
const Motion = preload("res://scripts/ski_motion.gd")
const Logbook = preload("res://scripts/race_log.gd")
const Rules = preload("res://scripts/race_rules.gd")
const Athletes = preload("res://scripts/athletes.gd")
const Traffic = preload("res://scripts/race_traffic.gd")
const Wobble = preload("res://scripts/wobble.gd")
## Easy, Normal, Hard. wait and chase bound the pace change that keeps bots
## near the humans. It is small enough that a mistake still costs places.
const LEVELS := [
	{"pace": 7.5, "aim": -.16, "tempo": 1.5, "wait": .12, "chase": .0},
	{"pace": 8.75, "aim": -.04, "tempo": 1.05, "wait": .05, "chase": .025},
	{"pace": 9.3, "aim": .03, "tempo": .9, "wait": .01, "chase": .015},
]
const STROLL := 2.7
const EDGE := 3.7
## Seconds on the snow after being shot, then seconds of mercy.
const TUMBLE := 2.6
const MERCY := 4.0

var phase := Phase.TRACK
var lane: int
var lap := 1
var penalties := 0
var leaving := false
var distance := 0.0
var speed: float
var pace := 0.0
var delay := 0.0
var shots := 0
var swing := Wobble.new()
var down_for := -MERCY
## Where the racer holding this bot's poles stands, or null.
var thief: Variant
var lateral: float
var heart := 78.0
var energy := 1.0
var snapshot: Dictionary
var traffic := Traffic.new()
var _athlete: Dictionary
var _level: Dictionary
var _mode: String
var _release: float
var _line: float
var _rng := RandomNumberGenerator.new()


func _init(course: BiathlonCourse, slot: int, offset: float, title := "", mode := "sprint", level := 1, release := 0.0, race_seed := 0) -> void:
	lane = slot
	lateral = offset
	_rng.seed = hash([race_seed,slot])
	_athlete = Athletes.named(title)
	_level = LEVELS[level]
	_mode = mode
	_release = release
	_line = _athlete.line
	speed = _level.pace * _athlete.pace * _rng.randf_range(.985,1.015)
	snapshot = {"pos": course.track_position(0, lateral), "yaw": -PI/2,
		"ski": true, "down": false, "prone": false, "fallen": false, "fall_t": 0.0,
		"tech": "idle", "tuck": 0.0, "carve": 0.0,
		"poles": Vector3.ZERO, "gun": Transform3D.IDENTITY, "drawn": false,
		"sights": Vector2i.ZERO, "hits": 0, "time": 0.0, "lap": 1, "progress": 0.0}


func interfere(action: String, what: Dictionary) -> void:
	match action:
		"throw":
			snapshot.poles = what.landing
		"tackle":
			delay = 1.1
			pace *= .22
		"slap":
			swing.knock(what.twist)
		"windage", "elevation":
			var axis := Vector2i(1,0) if action == "windage" else Vector2i(0,1)
			snapshot.sights = (snapshot.sights + axis*what.clicks).clampi(-20,20)
		"shoot":
			if down_for > -MERCY:
				return
			down_for = TUMBLE
			delay = maxf(0,delay) + TUMBLE
			pace = 0
			heart = minf(heart+12,186)
			snapshot.fallen = true


func _walk(point: Vector3, delta: float) -> bool:
	var pos: Vector3 = snapshot.pos
	if pos != point:
		snapshot.yaw = (point - pos).signed_angle_to(Vector3.FORWARD, Vector3.DOWN)
	# Glide out of the last stroke, then walk.
	pace = move_toward(pace,STROLL,delta*7)
	snapshot.pos = pos.move_toward(point, delta * maxf(pace,STROLL))
	return snapshot.pos == point


## Walk to the poles, or after whoever has them, and take them back.
func _fetch(delta: float) -> bool:
	if not thief is Vector3:
		return _walk(snapshot.poles,delta)
	var goal: Vector3 = thief*Vector3(1,0,1)
	_walk(goal,delta)
	return snapshot.pos.distance_to(goal) < 1.0


## human is the leading player's progress. racers and paces describe the trail.
func tick(course: BiathlonCourse, delta: float, elapsed: float, laps: int, id := 0, racers := {}, paces := {}, human := 0.0) -> void:
	if elapsed < _release:
		return
	down_for -= delta
	snapshot.fallen = down_for > .7
	snapshot.fall_t = maxf(0.0, down_for)
	if phase == Phase.SHOOT:
		snapshot.tech = "prone_shoot" if snapshot.prone else "stand_shoot"
		snapshot.tuck = 0.0
		snapshot.carve = 0.0
		swing.step(delta)
		_aim(course,elapsed)
	elif phase in [Phase.APPROACH, Phase.RECOVER, Phase.RETURN]:
		snapshot.tech = "walk"
		snapshot.tuck = 0.0
		snapshot.carve = 0.0
	if phase != Phase.TRACK:
		heart = lerpf(heart,82,1-exp(-delta*.05))
	delay -= delta
	if delay > 0:
		return
	match phase:
		Phase.TRACK:
			var penalty := _on_loop()
			traffic.scan(id,racers,paces,snapshot.pos,course.track_direction(distance,penalty),penalty)
			_ski(course,delta,elapsed,laps,human)
		Phase.APPROACH:
			if _walk(course.lane_position(lane),delta):
				snapshot.down = true
				snapshot.poles = course.lane_position(lane) + Vector3.RIGHT*.7
				snapshot.yaw = 0.0
				snapshot.drawn = true
				snapshot.prone = not Rules.standing(_mode,lap)
				phase = Phase.SHOOT
				shots = 0
				delay = 2.2 + _shot_interval()
				_aim(course,elapsed)
		Phase.SHOOT:
			_shoot()
		Phase.RECOVER:
			if _fetch(delta):
				snapshot.down = false
				phase = Phase.RETURN
		Phase.RETURN:
			if _walk(course.track_position(_rejoin(course),lateral),delta):
				distance = _rejoin(course)
				leaving = true
				phase = Phase.TRACK
				snapshot.ski = true
		Phase.FINISH:
			# Clear the line for whoever is still sprinting behind.
			pace = move_toward(pace,0,delta*3)
			distance += pace*delta
			lateral = move_toward(lateral,-4.2 + lane*.35,delta*minf(1,pace))
			snapshot.ski = pace > .3
			snapshot.pos = course.track_position(distance,lateral)
			snapshot.yaw = Vector3.FORWARD.signed_angle_to(course.track_direction(distance),Vector3.UP)


func _ski(course: BiathlonCourse, delta: float, elapsed: float, laps: int, human: float) -> void:
	var penalty := _on_loop()
	var shooting := lap < laps and not leaving and not penalty
	var length := course.stop_at(lane) if shooting else CoursePath.length(penalty)
	var hill := Motion.grade_at(distance,penalty)
	var effort := lerpf(_athlete.start,_athlete.finish,(lap-1+(1.0 if penalty else distance/CoursePath.LAP))/laps)
	# Exciting pack battle & final sprint kick on the home stretch.
	if lap == laps and distance > 265:
		var kick := smoothstep(265.0, 360.0, distance)
		effort += (0.045 + 0.065 * maxf(0.0, _athlete.finish - 0.95) * energy) * kick
	var easing := shooting and length-distance < 55
	if easing:
		effort -= .13*_athlete.patience
	# Climbs and a hard pace drain the reserve. Descents give some back.
	energy = clampf(energy - (effort-.94+hill*.012)*delta*.055,0,1)
	var strain := 152 + (effort-1)*210 + hill*2.2 + (1-energy)*16 - traffic.shelter*7
	heart = lerpf(heart,strain-(30*_athlete.patience if easing else 0.0),1-exp(-delta*.10))
	var lead := clampf((Logbook.metres(progress())-Logbook.metres(human))/70,-1,1)
	var target: float = speed*effort*(1-hill*.013*_athlete.climb)*(.93+.07*energy)
	target *= 1 - (_level.wait*lead if lead > 0 else _level.chase*lead)
	target *= 1 + .045*traffic.shelter
	target += .28*sin(elapsed*.8+lane)
	var prev_lat := lateral
	target = _steer(target,delta)
	pace = move_toward(pace,target,delta*(3.65 if target > pace else 7.0))
	distance = minf(length,distance + pace*Motion.line_gain(distance,lateral,penalty)*delta)
	snapshot.pos = course.track_position(distance,lateral,penalty)
	snapshot.yaw = Vector3.FORWARD.signed_angle_to(course.track_direction(distance,penalty),Vector3.UP)
	# Expose expressive skiing posture for 3rd-person avatar animations.
	var lat_vel := (lateral - prev_lat) / maxf(delta, 0.001)
	snapshot.carve = clampf(lat_vel * 0.65, -1.0, 1.0)
	if hill < -2.8 and pace > 6.0:
		snapshot.tech = "tuck"
		snapshot.tuck = clampf((-hill - 2.0) / 5.0, 0.4, 1.0)
	elif hill > 2.2:
		snapshot.tech = "diagonal_stride"
		snapshot.tuck = 0.0
	elif pace > 8.6 and absf(hill) <= 2.2:
		snapshot.tech = "skate"
		snapshot.tuck = 0.0
	elif pace > 1.0:
		snapshot.tech = "double_pole"
		snapshot.tuck = 0.0
	else:
		snapshot.tech = "idle"
		snapshot.tuck = 0.0
	if distance < length:
		return
	if shooting:
		phase = Phase.APPROACH
		snapshot.ski = false
		snapshot.hits = 0
		return
	distance = 0
	leaving = false
	if penalty:
		penalties -= 1
	if penalties == 0:
		_advance(elapsed, laps)


func _on_loop() -> bool:
	return penalties > 0 and not leaving


## Step back onto the trail a stride further along than the poles.
func _rejoin(course: BiathlonCourse) -> float:
	return course.beside(course.lane_position(lane).x + 2)


## Pick a line, then swing out around a slower skier or sit in the slipstream.
## Returns the target pace after leaving room for the skier in front.
func _steer(target: float, delta: float) -> float:
	var goal := _line
	if traffic.gap < INF:
		if traffic.pace < target-.15:
			var outside := lateral + traffic.side - 1.25
			var inside := lateral + traffic.side + 1.25
			var take_inside := inside < EDGE and not traffic.crowded_right
			if not take_inside and (outside < -EDGE or (traffic.crowded_left and inside < EDGE)):
				take_inside = true
			goal = inside if take_inside else outside
		else:
			goal = lateral + traffic.side
		if traffic.gap < traffic.BODY and absf(traffic.side) < .7:
			target = minf(target,maxf(1.0,traffic.pace*.96))
	goal = clampf(goal,-EDGE,EDGE)
	lateral = move_toward(lateral,goal,delta*clampf(absf(goal-lateral)*1.4,.15,1.1)*minf(1,pace*.3))
	lateral = clampf(lateral + traffic.push*delta,-EDGE,EDGE)
	return target


func _shot_interval() -> float:
	# A pounding pulse takes longer to settle between shots.
	return _athlete.tempo*_level.tempo*(1+maxf(0,heart-105)*.006)*_rng.randf_range(.85,1.25)


func _shoot() -> void:
	var chance: float = (_athlete.prone if snapshot.prone else _athlete.standing) + _level.aim
	chance -= maxf(0,heart-128)*.0035 + snapshot.sights.length()*.055
	if shots == 4 and snapshot.hits == 15:
		chance -= .22*(1-_athlete.nerve)
	if swing.angle.length() < .004 and _rng.randf() < chance:
		snapshot.hits |= 1 << shots
	else:
		penalties += 1
	snapshot.sights = snapshot.sights / 2
	shots += 1
	delay = _shot_interval()
	if shots == 5:
		delay = .7
		snapshot.drawn = false
		snapshot.prone = false
		phase = Phase.RECOVER


## Hold the bore on the next target. Prone rests the muzzle about 0.35 m high.
func _aim(course: BiathlonCourse, elapsed: float) -> void:
	var grip := Vector3(.12,.36,-.5) if snapshot.prone else Vector3(.17,1.45,-.34)
	var at := course.lane_position(lane) + grip
	var bank := course.lane_position(lane) + Vector3((mini(shots,4)-2)*course.TARGET_SPACING,1.35,-course.RANGE_DISTANCE)
	var sway := .0002*maxf(0,heart-80)*(.6 if snapshot.prone else 1.0)
	var wander := Basis.from_euler(Vector3(swing.angle.x+sway*sin(elapsed*3.1+lane),swing.angle.y+sway*sin(elapsed*2.2+lane*2),0))
	snapshot.gun = Transform3D(Basis.looking_at(bank-at)*wander,at)


func _advance(elapsed: float, laps: int) -> void:
	if lap == laps:
		phase = Phase.FINISH
		snapshot.time = elapsed
	else:
		lap += 1
		snapshot.lap = lap
		snapshot.ski = true
		phase = Phase.TRACK


func progress() -> float:
	if phase == Phase.FINISH:
		return lap*1000.0
	var rounds := 0 if phase == Phase.APPROACH else shots
	return Logbook.progress(lap,distance,phase != Phase.TRACK,rounds,penalties,leaving)
