extends RefCounted
## What one skier notices about the others: contact, shelter and passing room.
## Offsets are measured along and across the trail in world space.
const Logbook = preload("res://scripts/race_log.gd")
const BODY := 1.7
const WIDTH := .85
const LOOK_AHEAD := 9.0

var push := 0.0 # sideways speed that separates overlapping skiers, m/s
var shelter := 0.0 # 0 to 1 behind another racer
var gap := INF # metres to the nearest racer on this line
var side := 0.0
var pace := 0.0
var follow := INF # metres to a racer close enough to chase
var crowded_right := false
var crowded_left := false


func scan(id: int, racers: Dictionary, paces: Dictionary, pos: Vector3, tangent: Vector3, penalty: bool) -> void:
	push = 0.0
	shelter = 0.0
	gap = INF
	follow = INF
	crowded_right = false
	crowded_left = false
	var right := tangent.cross(Vector3.UP)
	for other: int in racers:
		if other == id:
			continue
		var s: Dictionary = racers[other]
		if not s.ski or s.time > 0:
			continue
		var offset: Vector3 = s.pos-pos
		var along := offset.dot(tangent)
		var across := offset.dot(right)
		if absf(along) > LOOK_AHEAD*1.6 or absf(across) > 6:
			continue
		var reach := absf(across)
		if absf(along) < BODY and reach < WIDTH:
			var away := -signf(across) if reach > .01 else (1.0 if id > other else -1.0)
			push += away*(WIDTH-reach)*3.5*(1-absf(along)/BODY*.5)
		# The loop only shares the snow under the arch.
		if Logbook.on_loop(s.progress) != penalty:
			continue
		if along > 1.15 and along < 6.5:
			shelter = maxf(shelter,(1-smoothstep(3.6,6.5,along))*(1-smoothstep(.5,1.25,reach)))
		if along > 0 and reach < 2.5:
			follow = minf(follow,along)
		if along > 0 and along < LOOK_AHEAD and reach < WIDTH+.15 and along < gap:
			gap = along
			side = across
			pace = paces.get(other,0.0)
		if along > -2.2 and along < 5.5:
			crowded_right = crowded_right or (across > .3 and across < 2.1)
			crowded_left = crowded_left or (across < -.3 and across > -2.1)
	push = clampf(push,-1.6,1.6)
