extends RefCounted
## Turns the state of the field into what the HUD tells the player: banners,
## time gaps, a loop map, places won and lost, and the final classification.
const Logbook = preload("res://scripts/race_log.gd")
const Field = preload("res://scripts/race_field.gd")
const SAMPLE := .5
const PLACE_HOLD := .7 # seconds a place must last before it is news

var splash := {}
var _splash_time := 0.0
var _trails := {} # id -> PackedVector2Array of (time, progress)
var _next_sample := 0.0
var _place := 0
var _pending := 0
var _pending_time := 0.0
var _neighbour := {}


func reset() -> void:
	splash = {}
	_splash_time = 0.0
	_trails.clear()
	_next_sample = 0.0
	_place = 0
	_neighbour.clear()


func banner(title: String, sub: String, good: bool, seconds := 2.4) -> void:
	splash = {"title": title, "sub": sub, "good": good}
	_splash_time = seconds


signal overtaken(rival: String)


## Returns a short notice when the player passes somebody or is passed.
func tick(delta: float, field: Field, racing: bool) -> String:
	_splash_time -= delta
	if _splash_time <= 0 and not splash.is_empty():
		splash = {}
	if not racing:
		return ""
	if field.elapsed >= _next_sample:
		_next_sample = field.elapsed + SAMPLE
		for id: int in field.racers:
			if not _trails.has(id):
				_trails[id] = PackedVector2Array()
			_trails[id].append(Vector2(field.elapsed,field.racers[id].progress))
	return _watch_place(delta,field)


func _watch_place(delta: float, field: Field) -> String:
	var place := field.place()
	# The order right after the start is noise.
	if _place == 0 or field.elapsed < 7:
		_place = place
		return ""
	if place == _place:
		_pending = place
		_remember(field,place)
		return ""
	if place != _pending:
		_pending = place
		_pending_time = PLACE_HOLD
	_pending_time -= delta
	if _pending_time > 0:
		return ""
	var gained := place < _place
	var rival: String = _neighbour.get("ahead" if gained else "behind","")
	_place = place
	_remember(field,place)
	overtaken.emit(rival)
	if place == 1:
		banner("INTO THE LEAD","Passed %s — hold the line!" % rival if rival else "Leading the pack!",true)
		return ""
	if gained:
		return "Passed %s   •   P%d" % [rival,place] if rival else "Up to P%d" % place
	return "%s passed you   •   P%d" % [rival,place] if rival else "Down to P%d" % place


func _remember(field: Field, place: int) -> void:
	var order := field.ranking()
	_neighbour.ahead = field.names[order[place-2]] if place > 1 and place-2 < order.size() else ""
	_neighbour.behind = field.names[order[place]] if place < order.size() else ""


## Seconds since the racer in front was where the one behind is now.
func _seconds(field: Field, front: int, back: int) -> float:
	var progress: float = field.racers[back].progress
	var trail: PackedVector2Array = _trails.get(front,PackedVector2Array())
	for i in range(trail.size()-1,-1,-1):
		if trail[i].y <= progress:
			var next := trail[i+1] if i+1 < trail.size() else Vector2(field.elapsed,field.racers[front].progress)
			var part := clampf((progress-trail[i].y)/maxf(.001,next.y-trail[i].y),0,1)
			return maxf(0,field.elapsed-lerpf(trail[i].x,next.x,part))
	return 0.0


func gaps(field: Field) -> Array:
	var result := []
	var me := field.lan.local_id
	var order := field.ranking()
	var at := order.find(me)
	for step: int in [-1,1]:
		var i := at+step
		if at < 0 or i < 0 or i >= order.size():
			continue
		var other: int = order[i]
		var seconds := 0.0
		if field.results.has(other):
			seconds = field.elapsed-field.results[other]
		else:
			seconds = _seconds(field,other,me) if step < 0 else _seconds(field,me,other)
		result.append({"label": field.names[other], "gap": snappedf(seconds,.1), "unit": "s",
			"ahead": step < 0, "color": field.View.COLORS[field.lanes[other]]})
	return result


func map(field: Field) -> Array:
	var result := []
	for id: int in field.racers:
		var s: Dictionary = field.racers[id]
		if s.time > 0:
			continue
		var penalty := Logbook.on_loop(s.progress)
		var along := Logbook.along(s.progress) if s.ski else BiathlonCourse.beside(s.pos.x)
		var at := along/CoursePath.length(penalty)
		result.append({"at": snappedf(at,.005), "penalty": penalty, "range": not s.ski,
			"color": field.View.COLORS[field.lanes[id]], "local": id == field.lan.local_id})
	return result


func rows(field: Field) -> Array:
	var result := []
	var order := field.ranking()
	for i in order.size():
		var id: int = order[i]
		var time: float = field.results.get(id,0.0)
		result.append({"rank": i+1, "name": field.names[id], "time": time,
			"gap": time-field.results[order[0]] if time > 0 else 0.0,
			"color": field.View.COLORS[field.lanes[id]], "local": id == field.lan.local_id})
	return result


## Nobody still racing can beat a finished time, so the place is final.
## The last racer never gets a medal just for being there.
func medal(field: Field) -> String:
	var place := field.place()
	if place > 3 or place >= field.lanes.size():
		return ""
	return ["gold","silver","bronze"][place-1]
