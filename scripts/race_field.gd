extends Node3D
## Fixed starting grid. Positive IDs are LAN peers, negative IDs are host-owned bots.
const View = preload("res://scripts/racer_view.gd")
const Bot = preload("res://scripts/race_bot.gd")
const Network = preload("res://scripts/lan_session.gd")
# Send bot fields in a fixed order so four bots plus host fit in one ENet packet.
const BOT_FIELDS := ["pos","yaw","poles","gun","hits","time","down","drawn","ski","lap","sights","progress"]
const LANES := [2,3,1,4,0,5]
var lan: Network
var course: BiathlonCourse
var lanes := {}
var views := {}
var bots := {}
var racers := {}
var results := {}
var elapsed := 0.0
var cooldown := 0.0
var received := {}
signal affected(action: String, landing: Vector3, sign_value: int)


func setup(session: Network, stadium: BiathlonCourse) -> void:
	top_level = true
	lan = session
	course = stadium
	lan.interaction.connect(_receive)


func clear() -> void:
	for view in views.values():
		view.queue_free()
	for lane in lanes.values():
		course.set_lane_hits(lane, 0)
	lanes.clear()
	views.clear()
	bots.clear()
	racers.clear()
	results.clear()
	received.clear()
	cooldown = 0
	elapsed = 0


func grid(ids: Array, count: int) -> void:
	clear()
	var entries := ids.duplicate()
	for i in count:
		entries.append(-i-1)
	for id in entries:
		var lane: int = LANES[lanes.size()]
		lanes[id] = lane
		var view := View.new()
		add_child(view)
		view.build(lane, id == lan.local_id)
		view.hide()
		views[id] = view
		if id < 0 and lan.local_id == 1:
			bots[id] = Bot.new(course, lane, offset(id))


func offset(id: int) -> float:
	return (lanes[id] - 2.5) * 1.15


func _valid(s: Dictionary) -> bool:
	return s.get("pos") is Vector3 and s.pos.is_finite() and s.get("poles") is Vector3 \
		and s.poles.is_finite() and s.get("gun") is Transform3D and s.gun.is_finite() \
		and s.get("yaw") is float and is_finite(s.yaw) and s.get("hits") is int \
		and s.get("progress") is float and is_finite(s.progress) and s.get("time") is float and s.get("down") is bool and s.get("drawn") is bool \
		and s.get("sights") is Vector2i and s.get("ski") is bool and s.get("lap") is int


func tick(delta: float, own: Dictionary, laps: int, left: XRController3D, right: XRController3D) -> void:
	elapsed += delta
	cooldown -= delta
	racers = lan.states.duplicate()
	racers[lan.local_id] = own
	if lan.local_id == 1:
		own.bots = {}
		for id in bots:
			bots[id].tick(course,delta,elapsed,laps)
			var bot: Dictionary = bots[id].snapshot
			bot.progress = bots[id].progress()
			racers[id] = bot
			if lan.connected:
				var values := []
				for key in BOT_FIELDS:
					values.append(bot[key])
				own.bots[id] = values
	lan.publish(own)
	var hosted: Variant = racers.get(1,{}).get("bots",{})
	for id in lanes:
		if id < 0 and lan.local_id != 1 and hosted is Dictionary:
			var values: Variant = hosted.get(id)
			if values is Array and values.size() == BOT_FIELDS.size():
				var bot := {}
				for i in BOT_FIELDS.size():
					bot[BOT_FIELDS[i]] = values[i]
				racers[id] = bot
		var view: View = views[id]
		view.visible = racers.has(id) and _valid(racers[id])
		if not view.visible:
			racers.erase(id)
			continue
		var s: Dictionary = racers[id]
		var local: bool = id == lan.local_id
		s.label = ("BOT " if id < 0 else "SKIER ") + str(lanes[id]+1)
		if s.time > 0:
			results["YOU" if local else s.label] = s.time
		if not local:
			course.set_lane_hits(lanes[id],s.hits)
		view.display(s,delta,left if local else null,right if local else null)


func standings() -> String:
	var names := results.keys()
	names.sort_custom(func(a,b): return results[a] < results[b])
	var lines := PackedStringArray()
	for i in names.size():
		lines.append("%d   %s   %.1f s" % [i+1,names[i],results[names[i]]])
	return "\n".join(lines)


func _reachable(a: Dictionary, b: Dictionary, action: String) -> bool:
	if a.time > 0 or b.time > 0:
		return false
	if action == "tackle":
		return a.ski and b.ski and a.pos.distance_to(b.pos) <= 1.9
	if a.ski or b.ski:
		return false
	if action == "throw":
		return b.down and a.pos.distance_to(b.poles) <= 1.55
	return b.drawn and a.pos.distance_to(b.pos) <= 1.65


func contact_hint(vr: bool) -> String:
	if cooldown > 0 or not racers.has(lan.local_id):
		return ""
	var own: Dictionary = racers[lan.local_id]
	var prompts := PackedStringArray()
	for id in racers:
		if id == lan.local_id:
			continue
		var other: Dictionary = racers[id]
		if _reachable(own,other,"tackle"):
			return "Left trigger to tackle" if vr else "[T] Tackle"
		if _reachable(own,other,"throw"):
			prompts.append("[B] Throw poles" if vr else "[X] Throw poles")
		if _reachable(own,other,"slap"):
			prompts.append("Left trigger to slap • add right stick for sights" if vr else "[T] Slap   [C/V] Change sights")
		if not prompts.is_empty():
			break
	return "   ".join(prompts)


func contact(action: String, direction: int = 1, hand: Variant = null) -> bool:
	if cooldown > 0 or not racers.has(lan.local_id):
		return false
	var own: Dictionary = racers[lan.local_id]
	var nearest := INF
	var target := 0
	for id in racers:
		var other: Dictionary = racers[id]
		if id == lan.local_id or not _reachable(own,other,action):
			continue
		var point: Vector3 = other.poles if action == "throw" else other.pos
		var d: float = own.pos.distance_to(point)
		if hand is Vector3:
			d = hand.distance_to(other.gun.origin)
			if d > .42:
				continue
		if d < nearest:
			nearest = d
			target = id
	if not target:
		return false
	cooldown = 1.2 if action in ["throw","tackle"] else .35
	var data := {"direction": direction}
	if lan.connected:
		lan.interact(target,action,data)
	else:
		_receive(lan.local_id,target,action,data)
	return true


func _receive(sender: int, target: int, action: String, data: Dictionary) -> void:
	if not racers.has(sender) or not racers.has(target) or sender == target:
		return
	var victim: Dictionary = racers[target]
	if elapsed < received.get(sender,0.0) or not _reachable(racers[sender],victim,action):
		return
	received[sender] = elapsed + (.95 if action in ["throw","tackle"] else .24)
	var direction := -1 if data.get("direction") == -1 else 1
	var landing: Vector3 = victim.poles + Vector3(direction * 3.2,0,3.8)
	landing = landing.clamp(Vector3(-16,0,0),Vector3(16,0,9))
	if target < 0:
		bots[target].interfere(action,landing,direction)
	else:
		affected.emit(action,landing,direction)


func place() -> int:
	if not racers.has(lan.local_id):
		return 1
	var me: Dictionary = racers[lan.local_id]
	var ahead := 0
	for id in racers:
		if id == lan.local_id:
			continue
		var other: Dictionary = racers[id]
		if other.time > 0:
			if me.time == 0 or other.time < me.time:
				ahead += 1
		elif me.time == 0 and other.progress > me.progress:
			ahead += 1
	return ahead+1


func drafting(pos: Vector3, tangent: Vector3, penalty: bool) -> bool:
	for id in racers:
		var s: Dictionary = racers[id]
		if id == lan.local_id or not s.ski or (fmod(s.progress,1000.0) >= 310) != penalty:
			continue
		var offset: Vector3 = s.pos-pos
		var gap := offset.dot(tangent)
		if gap > 1.15 and gap < 5.2 and absf(offset.dot(tangent.cross(Vector3.UP))) < .92:
			return true
	return false
