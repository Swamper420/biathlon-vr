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


func arrive(now: float) -> void:
	arrival = now
	impacts.clear()
	shot_results.clear()
	last_shot = ""


func shot(pos: Vector3, targets: Array[BiathlonTarget], hit: bool) -> void:
	var nearest := targets[0]
	for target in targets:
		if pos.distance_squared_to(target.global_position) < pos.distance_squared_to(nearest.global_position):
			nearest = target
	var offset := pos-nearest.global_position
	chain = chain+1 if hit else 0
	best_chain = maxi(best_chain,chain)
	shot_results.append(hit)
	impacts.append(Vector2(offset.x,-offset.y)/nearest.disk_radius)
	if absf(offset.z) > .3 or absf(offset.x) > 2.5 or absf(offset.y) > 2.5:
		last_shot = "Outside bank"
	elif not hit and nearest.is_hit and impacts.back().length() < 1.16:
		last_shot = "Already down"
	else:
		last_shot = "%s   %d cm %s   %d cm %s" % ["Hit" if hit else "Miss",roundi(absf(offset.x)*100),
			"right" if offset.x>0 else "left",roundi(absf(offset.y)*100),"high" if offset.y>0 else "low"]


func complete(now: float) -> void:
	rows.append({"ski":arrival-start,"range":departure-arrival,"penalty":now-departure,
		"hits":shot_results.count(true),"elapsed":now})
	start = now


static func clock(seconds: float) -> String:
	var tenths := roundi(seconds*10)
	return "%d:%02d.%d" % [tenths/600,(tenths/10)%60,tenths%10]


# A live ordering key, not elapsed time. Each lap is split into skiing,
# five shots, recovery and penalties. One fewer loop is always ahead.
static func progress(lap: int, distance: float, shooting: bool, shots: int, loops: int) -> float:
	var base := (lap-1)*1000.0
	if shooting:
		return base + 250 + shots*10
	if loops:
		return base + 310 + (5-loops)*75 + distance
	return base + distance
