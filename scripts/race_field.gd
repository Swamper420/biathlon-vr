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
const FLAGS := ["down","drawn","ski","prone","fallen"]
const Rifle = preload("res://scripts/biathlon_rifle.gd")
const Wobble = preload("res://scripts/wobble.gd")
## Metres between two racers for anything done to a rifle by hand.
const ARM := 2.2
## How long a throw may arrive after the poles left the thief's hand.
const LOOSE := .6
## Seconds before the same racer can do the same thing again.
const PAUSES := {"throw": .3, "tackle": .95, "slap": .24, "windage": .03, "elevation": .03, "shoot": .1}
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
## Owner of stolen poles -> [thief, pose of the hand, when it was last seen].
var _stolen := {}
signal rival_shot(muzzle: Vector3)
## Something was done to the local player. what holds "landing", "twist" or "clicks".
signal affected(action: String, what: Dictionary, sender: int)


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
	_stolen.clear()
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
	if not (_near(s.get("pos"),200) and _near(s.get("poles"),200) \
		and s.get("gun") is Transform3D and s.gun.is_finite() and s.gun.origin.length() < 200 and absf(s.gun.basis.determinant()-1) < .05 \
		and s.get("yaw") is float and is_finite(s.yaw) and s.get("hits") is int and s.hits >= 0 and s.hits < 32 \
		and s.get("progress") is float and s.progress >= 0 and s.progress <= _laps*1000 \
		and s.get("time") is float and s.time >= 0 and s.time <= elapsed+5 \
		and s.get("lap") is int and s.lap >= 1 and s.lap <= _laps \
		and s.get("sights") is Vector2i and absi(s.sights.x) <= 20 and absi(s.sights.y) <= 20 \
		and s.get("down") is bool and s.get("drawn") is bool and s.get("ski") is bool and s.get("prone") is bool and s.get("fallen") is bool \
		and (not s.has("carry") or (s.carry is int and s.get("loot") is Transform3D and s.loot.is_finite()
			and absf(s.loot.basis.determinant()-1) < .05 and s.loot.origin.distance_to(s.pos) < 4))):
		return false
	for key: String in ["lhand", "rhand"]:
		if s.has(key):
			var h: Variant = s[key]
			if not (h is Transform3D and h.is_finite() and h.origin.length() < 4.0 and absf(h.basis.determinant() - 1.0) < .15):
				return false
	if s.has("head") and not (s.head is Vector3 and s.head.is_finite() and s.head.length() < 10.0):
		return false
	if s.has("head_h") and not (_num(s.head_h, 0.0, 3.0)):
		return false
	if s.has("fall_t") and not (_num(s.fall_t, 0.0, 15.0)):
		return false
	if s.has("fall_dir") and not (_num(s.fall_dir, -2.0, 2.0)):
		return false
	if s.has("tech") and not ((s.tech is int and s.tech >= 0 and s.tech <= 16) or (s.tech is String and (s.tech as String).length() <= 24)):
		return false
	if s.has("item") and not (s.item is int and s.item >= 0 and s.item <= 16):
		return false
	if s.has("carve") and not (_num(s.carve, -2.0, 2.0)):
		return false
	if s.has("tuck") and not (_num(s.tuck, 0.0, 1.5)):
		return false
	return true


func _num(value: Variant, low: float, high: float) -> bool:
	if not (value is float or value is int):
		return false
	var f := float(value)
	return is_finite(f) and f >= low and f <= high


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
		_track_loot()
		for id: int in bots:
			bots[id].thief = racers[_stolen[id][0]].pos if thief_of(id) else null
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
		_track_loot()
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
		view.loot = _stolen[id][1] if thief_of(id) else null
		view.display(s,delta,left if local else null,right if local else null)


## Poles in somebody else's hand. The thief's own snapshot is the evidence.
func _track_loot() -> void:
	for id: int in racers:
		var owner: int = racers[id].get("carry",0)
		if owner == 0 or owner == id or not racers.has(owner) or not racers[owner].down or racers[id].ski:
			continue
		var holder := thief_of(owner)
		if holder == 0 or holder == id:
			_stolen[owner] = [id,racers[id].loot,elapsed]


## Who is holding these poles right now, or zero.
func thief_of(id: int) -> int:
	if not _stolen.has(id):
		return 0
	var thief: int = _stolen[id][0]
	return thief if racers.has(thief) and racers[thief].get("carry",0) == id and racers.has(id) and racers[id].down else 0


## Where the owner has to go to get the poles back.
func poles_of(id: int) -> Vector3:
	return _stolen[id][1].origin*Vector3(1,0,1) if thief_of(id) else racers[id].poles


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


func _reachable(from: int, to: int, action: String) -> bool:
	var a: Dictionary = racers[from]
	var b: Dictionary = racers[to]
	if a.time > 0 or b.time > 0:
		return false
	if action == "shoot":
		return not a.ski and not b.fallen and a.pos.distance_to(b.pos) < 170
	if action == "tackle":
		return a.ski and b.ski and a.pos.distance_to(b.pos) <= 1.9
	if a.ski or b.ski:
		return false
	if action == "throw":
		if not b.down:
			return false
		var thief := thief_of(to)
		if thief:
			return thief == from
		if _stolen.has(to) and _stolen[to][0] == from and elapsed < _stolen[to][2]+LOOSE:
			return true
		return a.pos.distance_to(b.poles) <= 1.55
	return b.drawn and a.pos.distance_to(b.pos) <= ARM


## Nobody can be shoved off the start line.
func _started(id: int) -> bool:
	return elapsed > gaps.get(id,0.0)


func _rival(id: int) -> bool:
	return id != lan.local_id and racers.has(id) and _started(id)


func can_reach(id: int, action: String) -> bool:
	return racers.has(lan.local_id) and _started(lan.local_id) and _rival(id) and _reachable(lan.local_id,id,action)


func contact_hint(vr: bool) -> String:
	if cooldown > 0:
		return ""
	var prompts := PackedStringArray()
	for id: int in racers:
		if can_reach(id,"tackle"):
			return "Left trigger to tackle" if vr else "[T] Tackle"
		if can_reach(id,"throw"):
			prompts.append("Grip the poles, swing and let go" if vr else "[X] Throw poles")
		if can_reach(id,"slap"):
			prompts.append("Slap the rifle • grip a sight knob and twist" if vr else "[T] Slap   [C/V] Change sights")
		if not prompts.is_empty():
			break
	return "   ".join(prompts)


## The button version: act on the nearest rival within reach.
func contact(action: String, direction: int = 1) -> bool:
	if cooldown > 0:
		return false
	var nearest := INF
	var target := 0
	for id: int in racers:
		if not can_reach(id,action):
			continue
		var point: Vector3 = racers[id].poles if action == "throw" else racers[id].pos
		var d: float = racers[lan.local_id].pos.distance_to(point)
		if d < nearest:
			nearest = d
			target = id
	return target != 0 and act(target,action,{"direction": direction})


## Do something to one rival. The victim's machine decides what comes of it.
func act(target: int, action: String, data: Dictionary) -> bool:
	if not can_reach(target,action) or (action == "slap" and cooldown > 0):
		return false
	if action in ["throw","tackle"]:
		cooldown = 1.2
	elif action != "shoot":
		cooldown = maxf(cooldown,.35)
	if lan.connected:
		lan.interact(target,action,data)
	else:
		_receive(lan.local_id,target,action,data)
	return true


func _receive(sender: int, target: int, action: String, data: Dictionary) -> void:
	if not racers.has(sender) or not racers.has(target) or sender == target or not _started(sender) or not _started(target):
		return
	var key := [sender,action]
	if elapsed < received.get(key,0.0) or not _reachable(sender,target,action):
		return
	received[key] = elapsed + PAUSES.get(action,.24)
	var what := _outcome(racers[sender],racers[target],action,data)
	if action == "throw":
		_stolen.erase(target)
	if target < 0:
		bots[target].interfere(action,what)
	else:
		affected.emit(action,what,sender)


## Reduce whatever arrived to something within a racer's power.
func _outcome(sender: Dictionary, victim: Dictionary, action: String, data: Dictionary) -> Dictionary:
	var direction := -1 if data.get("direction") is int and data.direction < 0 else 1
	match action:
		"throw":
			var landing: Vector3 = victim.poles + Vector3(direction*3.2,0,3.8)
			if _near(data.get("landing"),400):
				landing = sender.pos + ((data.landing-sender.pos)*Vector3(1,0,1)).limit_length(16)
			return {"landing": landing.clamp(Vector3(-16,0,0),Vector3(16,0,9))}
		"slap":
			var push: Vector3 = victim.gun.basis.x*direction*3.4
			var along := -.45
			if _near(data.get("push"),20) and data.get("at") is float and is_finite(data.at):
				push = data.push
				along = data.at
			return {"twist": Wobble.turn(victim.gun,push,along)}
		"windage", "elevation":
			return {"clicks": clampi(data.clicks,-5,5) if data.get("clicks") is int else direction*4}
	return {}


## The rival whose rear sight is within reach of a hand, or zero.
func sight_near(at: Vector3, reach: float) -> int:
	var found := 0
	for id: int in racers:
		if can_reach(id,"windage"):
			var d := at.distance_to(racers[id].gun*Rifle.REAR)
			if d < reach:
				reach = d
				found = id
	return found


## The rifle a hand is touching: its owner's id and where along it, or nothing.
func rifle_near(at: Vector3, reach: float) -> Dictionary:
	var found := {}
	for id: int in racers:
		if can_reach(id,"slap"):
			var local: Vector3 = racers[id].gun.affine_inverse()*at
			var along := clampf(local.z,Rifle.MUZZLE.z,.37)
			var d := local.distance_to(Vector3(0,.02,along))
			if d < reach:
				reach = d
				found = {"id": id,"along": along}
	return found


## Whose poles lie within reach of a hand, or zero. They lie along Z.
func poles_near(at: Vector3, reach: float) -> int:
	var found := 0
	for id: int in racers:
		if can_reach(id,"throw") and not thief_of(id):
			var middle: Vector3 = racers[id].poles
			var d := at.distance_to(Vector3(middle.x,middle.y+.05,clampf(at.z,middle.z-.68,middle.z+.68)))
			if d < reach:
				reach = d
				found = id
	return found


## The first rival in the way of a bullet, where the shooter sees them.
func struck(from: Vector3, to: Vector3) -> Dictionary:
	var found := {}
	var nearest := INF
	for id: int in racers:
		if not can_reach(id,"shoot") or not views[id].visible:
			continue
		var s: Dictionary = racers[id]
		var low: Vector3 = views[id].body.position + Vector3.UP*.3
		var high := low + Vector3.UP*1.25
		if s.prone:
			# Flat on the mat behind the rifle.
			low = Vector3(s.gun.origin.x,.24,s.gun.origin.z) + s.gun.basis.z*.2
			high = low + (s.gun.basis.z*Vector3(1,0,1)).normalized()*1.35
		var points := Geometry3D.get_closest_points_between_segments(from,to,low,high)
		if points[0].distance_to(points[1]) < .27 and from.distance_to(points[0]) < nearest:
			nearest = from.distance_to(points[0])
			found = {"id": id,"at": points[0]}
	return found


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
