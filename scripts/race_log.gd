extends RefCounted
## Times are cumulative at each checkpoint. Split rows report durations.
var rows: Array[Dictionary] = []
var start := 0.0
var arrival := 0.0
var departure := 0.0
var top_speed := 0.0
var strokes := 0
var best_chain := 0
var chain := 0
var peak_bpm := 0.0
var impacts: Array[Vector2] = []
var shot_results: Array[bool] = []
var last_shot := ""
var record := false
var previous_best := 0.0
var ready := 0.0
var finished_shooting := 0.0
var fastest_shot := 0.0
var rhythm := 0.0
var shots_hit := 0
var shots_taken := 0
var _last_fired := 0.0


func arrive(now: float) -> void:
	arrival = now
	ready = 0.0
	finished_shooting = 0.0
	rhythm = 0.0
	_last_fired = 0.0
	impacts.clear()
	shot_results.clear()
	last_shot = ""


## Seconds between trigger pulls. The first shot has nothing to compare with.
func fired(now: float) -> void:
	if _last_fired > 0:
		rhythm = now-_last_fired
		fastest_shot = rhythm if fastest_shot <= 0 else minf(fastest_shot,rhythm)
	_last_fired = now
	finished_shooting = now


func shot(pos: Vector3, targets: Array[BiathlonTarget], hit: bool) -> void:
	var nearest := targets[0]
	for target in targets:
		if pos.distance_squared_to(target.global_position) < pos.distance_squared_to(nearest.global_position):
			nearest = target
	var offset := pos-nearest.global_position
	chain = chain+1 if hit else 0
	best_chain = maxi(best_chain,chain)
	shot_results.append(hit)
	shots_taken += 1
	shots_hit += int(hit)
	impacts.append(Vector2(offset.x,-offset.y)/nearest.disk_radius)
	if absf(offset.z) > .3 or absf(offset.x) > 2.5 or absf(offset.y) > 2.5:
		last_shot = "Outside bank"
	elif not hit and nearest.is_hit and impacts.back().length() < 1.16:
		last_shot = "Already down"
	else:
		last_shot = "%s   %d cm %s   %d cm %s" % ["Hit" if hit else "Miss",roundi(absf(offset.x)*100),
			"right" if offset.x>0 else "left",roundi(absf(offset.y)*100),"high" if offset.y>0 else "low"]


func complete(now: float) -> void:
	rows.append({"ski":arrival-start,"range":departure-arrival,"shoot":maxf(0,finished_shooting-ready),"penalty":now-departure,
		"hits":-1 if shot_results.is_empty() else shot_results.count(true),"elapsed":now})
	start = now


static func clock(seconds: float) -> String:
	var tenths := roundi(seconds*10)
	return "%d:%02d.%d" % [tenths/600,(tenths/10)%60,tenths%10]


## A live ordering key, not elapsed time. Each lap is split into skiing, five
## shots, leaving the range and penalties. One fewer loop is always ahead.
const RANGE_KEY := 400.0
const LEAVE_KEY := 460.0
const LOOP_KEY := 500.0


static func progress(lap: int, distance: float, shooting: bool, shots: int, loops: int, leaving := false) -> float:
	var base := (lap-1)*1000.0
	if shooting:
		return base + RANGE_KEY + shots*10
	if leaving:
		return base + LEAVE_KEY + (distance-360)*.75
	if loops:
		return base + LOOP_KEY + (5-loops)*75 + distance
	return base + distance


static func on_loop(key: float) -> bool:
	return fmod(key,1000) >= LOOP_KEY


## Metres from the arch along the lap, or along the penalty loop.
static func along(key: float) -> float:
	key = fmod(key,1000)
	if key >= LOOP_KEY:
		return fmod(key-LOOP_KEY,75)
	if key >= LEAVE_KEY:
		return 360 + (key-LEAVE_KEY)/.75
	return minf(key,380) if key >= RANGE_KEY else key


## Rounds fired by a racer on the mats.
static func rounds(key: float) -> int:
	return clampi(int(fmod(key,1000)-RANGE_KEY)/10,0,5)


## Course distance covered, ignoring the detours for penalties.
static func metres(key: float) -> float:
	return floorf(key/1000)*400 + (400.0 if on_loop(key) else along(key))
