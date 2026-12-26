extends RefCounted
## Simulated once on the host. Clients receive the same presentation as for a human.
enum Phase { TRACK, APPROACH, SHOOT, RECOVER, RETURN, FINISH }
var phase := Phase.TRACK
var lane: int
var lap := 1
var penalties := 0
var distance := 0.0
var speed: float
var accuracy: float
var pace := 0.0
var delay := 0.0
var shots := 0
var slap := 0.0
var lateral: float
var snapshot: Dictionary


func _init(course: BiathlonCourse, slot: int, offset: float) -> void:
	lane = slot
	lateral = offset
	speed = randf_range(6.7, 9.0)
	# Fast starters shoot sooner and pay for the extra effort in accuracy.
	accuracy = .9 - (speed-6.7)*.07
	snapshot = {"pos": course.track_position(0, lateral), "yaw": -PI/2,
		"label": "BOT %d" % (lane+1), "ski": true, "down": false,
		"poles": Vector3.ZERO, "gun": Transform3D.IDENTITY, "drawn": false,
		"sights": Vector2i.ZERO, "hits": 0, "time": 0.0, "lap": 1}


func interfere(action: String, landing: Vector3, direction: int) -> void:
	match action:
		"throw":
			snapshot.poles = landing
		"tackle":
			delay = 1.1
			pace *= .22
		"slap":
			slap = direction * .21
		"windage", "elevation":
			var axis := Vector2i.RIGHT if action == "windage" else Vector2i.UP
			snapshot.sights = (snapshot.sights + axis*direction*4).clampi(-20,20)


func _walk(point: Vector3, delta: float) -> bool:
	var pos: Vector3 = snapshot.pos
	snapshot.yaw = (point - pos).signed_angle_to(Vector3.FORWARD, Vector3.DOWN)
	snapshot.pos = pos.move_toward(point, delta * 2.6)
	return snapshot.pos == point


func tick(course: BiathlonCourse, delta: float, elapsed: float, laps: int) -> void:
	if phase == Phase.SHOOT:
		slap = move_toward(slap,0,.34*delta)
		snapshot.gun.basis = Basis(Vector3.UP,slap)
	delay -= delta
	if delay > 0 or phase == Phase.FINISH:
		return
	var mat := course.lane_position(lane)
	match phase:
		Phase.TRACK:
			var penalty := penalties > 0
			var length := course.PENALTY_DISTANCE if penalty else course.LAP_DISTANCE
			var hill: float = preload("res://scripts/ski_motion.gd").grade_at(distance,penalty)
			var surge := .85 if lap == laps and (penalty or distance > 185) else 0.0
			var target := speed + surge - hill*.12 + .45*sin(elapsed*.8+lane)
			pace = move_toward(pace,target,delta*3.65)
			distance = minf(length, distance + pace * delta)
			snapshot.pos = course.track_position(distance,lateral,penalty)
			snapshot.yaw = Vector3.FORWARD.signed_angle_to(course.track_direction(distance,penalty),Vector3.UP)
			if distance >= length:
				distance = 0
				pace = 0
				if penalty:
					penalties -= 1
					if penalties == 0:
						_advance(elapsed, laps)
				else:
					phase = Phase.APPROACH
					snapshot.ski = false
					snapshot.hits = 0
		Phase.APPROACH:
			if _walk(mat,delta):
				snapshot.down = true
				snapshot.poles = mat + Vector3.RIGHT*.7
				snapshot.yaw = 0.0
				snapshot.drawn = true
				snapshot.gun = Transform3D(Basis.IDENTITY,mat + Vector3(.17,1.31,-.34))
				phase = Phase.SHOOT
				shots = 0
				delay = 3.0
		Phase.SHOOT:
			if absf(slap) < .004 and randf() < accuracy + (.04 if lap%2==0 else -.04) - snapshot.sights.length()*.055:
				snapshot.hits |= 1 << shots
			else:
				penalties += 1
			snapshot.sights = snapshot.sights / 2
			shots += 1
			delay = randf_range(1.7,2.7)
			if shots == 5:
				snapshot.drawn = false
				phase = Phase.RECOVER
		Phase.RECOVER:
			if _walk(snapshot.poles,delta):
				snapshot.down = false
				phase = Phase.RETURN
		Phase.RETURN:
			if _walk(course.track_position(0,lateral),delta):
				if penalties:
					phase = Phase.TRACK
					snapshot.ski = true
				else:
					_advance(elapsed, laps)


func _advance(elapsed: float, laps: int) -> void:
	if lap == laps:
		phase = Phase.FINISH
		snapshot.time = elapsed
		snapshot.ski = false
	else:
		lap += 1
		snapshot.lap = lap
		snapshot.ski = true
		phase = Phase.TRACK


func progress() -> float:
	var shooting := phase != Phase.TRACK
	var rounds := 0 if phase == Phase.APPROACH else shots
	return preload("res://scripts/race_log.gd").progress(lap,distance,shooting,rounds,penalties)
