extends Node3D
## Fixed starting grid. Positive IDs are LAN peers, negative IDs are host-owned bots.
const View = preload("res://scripts/racer_view.gd")
const Bot = preload("res://scripts/race_bot.gd")
const Network = preload("res://scripts/lan_session.gd")
const Athletes = preload("res://scripts/athletes.gd")
const Rules = preload("res://scripts/race_rules.gd")
const Traffic = preload("res://scripts/race_traffic.gd")
const Logbook = preload("res://scripts/race_log.gd")
# Send bot fields in a fixed order so four bots plus host fit in one ENet packet.
# FLAGS share one integer. Names travel once, in the reliable start message.
const BOT_FIELDS := ["pos","yaw","poles","gun","hits","time","lap","sights","progress"]
const FLAGS := ["down","drawn","ski","prone"]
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
var names := {}
var gaps := {}
var traffic := Traffic.new()
var _paces := {}
var _previous := {}
var _shots := {}
var _laps := 0
signal rival_shot(muzzle: Vector3)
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
	names.clear()
	gaps.clear()
	_paces.clear()
	_previous.clear()
	_shots.clear()
	cooldown = 0
	elapsed = 0


## race_seed makes every LAN peer draw the same start gaps. titles name the bots.
func grid(ids: Array, count: int, mode := "sprint", race_seed := 0, titles: Array = []) -> void:
	clear()
	_laps = Rules.laps(mode)
	gaps = Rules.gaps(mode,ids,count,race_seed)
	var entries := ids.duplicate()
	for i in count:
		entries.append(-i-1)
	for id: int in entries:
		var lane: int = LANES[lanes.size()]
		lanes[id] = lane
		if id == lan.local_id:
			names[id] = "YOU"
		elif id > 0:
			names[id] = "SKIER %d" % (lane+1)
		else:
			names[id] = Athletes.clean(titles[-id-1] if -id <= titles.size() else null,"BOT %d" % (lane+1))
		var view := View.new()
		add_child(view)
		view.build(lane, id == lan.local_id)
		view.hide()
		views[id] = view
		if id < 0 and lan.local_id == 1:
			bots[id] = Bot.new(course,lane,offset(id),names[id],mode,GameSettings.value("difficulty"),gaps[id],race_seed)


func offset(id: int) -> float:
	return (lanes[id] - 2.5) * 1.15


## Snapshots come from other machines. Reject anything a racer could not do.
func _valid(s: Dictionary) -> bool:
	return _near(s.get("pos"),200) and _near(s.get("poles"),200) \
		and s.get("gun") is Transform3D and s.gun.is_finite() and s.gun.origin.length() < 200 and absf(s.gun.basis.determinant()-1) < .05 \
		and s.get("yaw") is float and is_finite(s.yaw) and s.get("hits") is int and s.hits >= 0 and s.hits < 32 \
		and s.get("progress") is float and s.progress >= 0 and s.progress <= _laps*1000 \
		and s.get("time") is float and s.time >= 0 and s.time <= elapsed+5 \
		and s.get("lap") is int and s.lap >= 1 and s.lap <= _laps \
		and s.get("sights") is Vector2i and absi(s.sights.x) <= 20 and absi(s.sights.y) <= 20 \
		and s.get("down") is bool and s.get("drawn") is bool and s.get("ski") is bool and s.get("prone") is bool


func _near(point: Variant, limit: float) -> bool:
	return point is Vector3 and point.is_finite() and point.length() < limit


## clock is the part of delta after the start signal. Nothing races before it.
func tick(delta: float, own: Dictionary, left: XRController3D, right: XRController3D, clock := delta) -> void:
	cooldown -= delta
	racers = {lan.local_id: own}
	for id: int in lan.states:
		if lanes.has(id) and _valid(lan.states[id]):
			racers[id] = lan.states[id]
	if lan.local_id == 1:
		_measure(delta)
		for id: int in bots:
			racers[id] = bots[id].snapshot
		simulate(clock)
		if lan.due():
			own.bots = _packed_bots()
	else:
		elapsed += clock
	lan.publish(own)
	if lan.local_id != 1:
		var hosted: Variant = lan.states.get(1,{}).get("bots")
		for id: int in lanes:
			if id < 0 and hosted is Dictionary:
				_unpack_bot(id,hosted.get(id))
	for id: int in lanes:
		var view: View = views[id]
		view.visible = racers.has(id)
		if not view.visible:
			continue
		var s: Dictionary = racers[id]
		var local: bool = id == lan.local_id
		s.label = names[id]
		if s.time > 0 and not results.has(id):
			results[id] = s.time
		if not local:
			course.set_lane_hits(lanes[id],s.hits)
			_listen(id,s)
		view.display(s,delta,left if local else null,right if local else null)


## Advance the clock and the bots. Independent of anything drawn.
func simulate(delta: float) -> void:
	elapsed += delta
	if delta <= 0:
		return
	var human := 0.0
	for id: int in racers:
		if id > 0:
			human = maxf(human,racers[id].progress)
	for id: int in bots:
		var bot: Bot = bots[id]
		bot.tick(course,delta,elapsed,_laps,id,racers,_paces,human)
		bot.snapshot.progress = bot.progress()
		_paces[id] = bot.pace
		racers[id] = bot.snapshot


## Remote skiers report positions, not speed. Bots need it to judge a pass.
func _measure(delta: float) -> void:
	for id: int in racers:
		if id < 0 or delta <= 0:
			continue
		var pos: Vector3 = racers[id].pos
		var speed: float = (pos-_previous.get(id,pos)).length()/delta
		_paces[id] = lerpf(_paces.get(id,0.0),minf(speed,14),1-exp(-delta*5))
		_previous[id] = pos


func _packed_bots() -> Dictionary:
	var packed := {}
	for id: int in bots:
		var bot: Dictionary = bots[id].snapshot
		var values := []
		for key: String in BOT_FIELDS:
			values.append(bot[key])
		var flags := 0
		for i in FLAGS.size():
			flags |= int(bot[FLAGS[i]]) << i
		values.append(flags)
		packed[id] = values
	return packed


func _unpack_bot(id: int, values: Variant) -> void:
	if not values is Array or values.size() != BOT_FIELDS.size()+1 or not values.back() is int:
		return
	var bot := {}
	for i in BOT_FIELDS.size():
		bot[BOT_FIELDS[i]] = values[i]
	for i in FLAGS.size():
		bot[FLAGS[i]] = bool(values.back() & (1 << i))
	if _valid(bot):
		racers[id] = bot


## Rounds fired are part of the ordering key, so every peer hears its rivals.
func _listen(id: int, s: Dictionary) -> void:
	var rounds := 0 if s.ski else Logbook.rounds(s.progress)
	if rounds > _shots.get(id,0) and s.time == 0:
		rival_shot.emit(s.gun.origin)
	_shots[id] = rounds


## Finished racers by time, then the others by how far they have come.
func ranking() -> Array:
	var order := results.keys()
	order.sort_custom(func(a: int,b: int) -> bool: return results[a] < results[b])
	var racing := []
	for id: int in racers:
		if not results.has(id):
			racing.append(id)
	racing.sort_custom(func(a: int,b: int) -> bool: return racers[a].progress > racers[b].progress)
	return order + racing


func standings() -> String:
	var lines := PackedStringArray()
	for id: int in ranking():
		if results.has(id):
			lines.append("%d   %s   %.1f s" % [lines.size()+1,names[id],results[id]])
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


## Nobody can be shoved off the start line.
func _started(id: int) -> bool:
	return elapsed > gaps.get(id,0.0)


func contact_hint(vr: bool) -> String:
	if cooldown > 0 or not racers.has(lan.local_id) or not _started(lan.local_id):
		return ""
	var own: Dictionary = racers[lan.local_id]
	var prompts := PackedStringArray()
	for id in racers:
		if id == lan.local_id or not _started(id):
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
	if cooldown > 0 or not racers.has(lan.local_id) or not _started(lan.local_id):
		return false
	var own: Dictionary = racers[lan.local_id]
	var nearest := INF
	var target := 0
	for id in racers:
		var other: Dictionary = racers[id]
		if id == lan.local_id or not _started(id) or not _reachable(own,other,action):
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
	if not racers.has(sender) or not racers.has(target) or sender == target or not _started(sender) or not _started(target):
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


## Look at the trail around the local player. Returns the strength of the
## slipstream, 0 to 1. traffic keeps the rest of what was found.
func drafting(pos: Vector3, tangent: Vector3, penalty: bool) -> float:
	traffic.scan(lan.local_id,racers,_paces,pos,tangent,penalty)
	return traffic.shelter
