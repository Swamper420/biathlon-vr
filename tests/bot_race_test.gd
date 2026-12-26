extends SceneTree
## Full races on the host simulation without drawing them. A scripted human
## skis a steady 60 strokes a minute and hits 80%, which is what Normal is
## tuned against. Pass -- --races=20 for tighter statistics.
const Field := preload("res://scripts/race_field.gd")
const Network := preload("res://scripts/lan_session.gd")
const Logbook := preload("res://scripts/race_log.gd")
const Motion := preload("res://scripts/ski_motion.gd")
const Rules := preload("res://scripts/race_rules.gd")
const STEP := 1.0/20
const MODES := ["sprint","pursuit","individual"]
var failures := 0
var races := 4
var course: BiathlonCourse
var field: Field


class Human:
	## Same pole timing, terrain and penalties as the game, with a fixed range routine.
	var motion := Motion.new()
	var skill := .8
	var interval := 1.0
	var routine := 26.0
	var lap := 1
	var distance := 0.0
	var speed := 0.0
	var loops := 0
	var leaving := false
	var wait := 0.0
	var next := 0.0
	var time := 0.0
	var rng := RandomNumberGenerator.new()


	func tick(track: BiathlonCourse, now: float, gap: float, laps: int, shelter: float) -> Dictionary:
		wait -= STEP
		if now >= gap and time == 0 and wait <= 0:
			_ski(now,laps,shelter)
		var shooting := wait > 0
		var key := lap*1000.0 if time > 0 else Logbook.progress(lap,distance,shooting,3 if shooting else 0,0 if shooting else loops,leaving)
		return {"progress": key,"ski": not shooting,"time": time,
			"pos": track.track_position(distance,.6,on_loop())}


	func on_loop() -> bool:
		return loops > 0 and not leaving


	func _ski(now: float, laps: int, shelter: float) -> void:
		var shooting := lap < laps and not leaving and not on_loop()
		var length := BiathlonCourse.beside(-7.75) if shooting else CoursePath.length(on_loop())
		var easing := shooting and length-distance < 30
		if now >= next and not easing:
			next = now+interval
			speed = minf(Motion.MAX_SPEED,speed+motion.stroke(1).x)
		speed = motion.glide(speed,STEP,distance,on_loop(),1,0,0,shelter)
		distance += speed*STEP*Motion.line_gain(distance,.6,on_loop())
		if distance < length:
			return
		if not shooting:
			distance = 0
			if on_loop():
				loops -= 1
			leaving = false
			if loops == 0:
				_next(now,laps)
			return
		speed = 0
		wait = routine
		motion.rest(routine)
		for i in 5:
			loops += int(rng.randf() > skill)
		leaving = true
		distance += 7


	func _next(now: float, laps: int) -> void:
		if lap == laps:
			time = now
		else:
			lap += 1


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--races="):
			races = int(argument.trim_prefix("--races="))
	course = BiathlonCourse.new()
	root.add_child(course)
	var lan := Network.new()
	root.add_child(lan)
	field = Field.new()
	root.add_child(field)
	field.setup(lan,course)
	var wins := [0.0,0.0,0.0]
	var pace := [0.0,0.0,0.0]
	for mode: String in MODES:
		for level in 3:
			var result := _series(mode,level)
			wins[level] += result.place/MODES.size()
			pace[level] += result.median/MODES.size()
	var beginner := _series("sprint",0,{"skill": .6,"interval": 1.35,"routine": 34.0})
	var clean := _series("sprint",2,{"skill": 1.0,"routine": 24.0})
	_check(beginner.place < 3.4,"A beginner can win on Easy")
	_check(clean.place < 3.2,"Clean shooting is rewarded on Hard")
	GameSettings.values.erase("difficulty")
	_check(pace[0] > pace[1]*1.05 and pace[1] > pace[2]*1.02,"Difficulty levels have clearly different times")
	_check(wins[0] < wins[1] and wins[1] < wins[2],"A steady human places worse as rivals improve")
	_check(wins[0] < 2.2 and wins[1] > 1.8 and wins[1] < 4.6 and wins[2] > 3.0,"Easy is winnable, Normal is close and Hard demands more")
	print("Bot race simulation finished, %d failures" % failures)
	quit(1 if failures else 0)


func _series(mode: String, level: int, profile: Dictionary = {}) -> Dictionary:
	GameSettings.values.difficulty = level
	var times: Array[float] = []
	var places := 0.0
	var human_time := 0.0
	var margin := 0.0
	var hits := {false: 0, true: 0}
	var stages := {false: 0, true: 0}
	var contact := 0.0
	for index in races:
		var stats := _race(mode,9000+index*37,profile)
		times.append_array(stats.times)
		places += stats.place/float(races)
		human_time += stats.human/races
		margin += absf(stats.margin)/races
		contact = maxf(contact,stats.contact)
		for standing: bool in [false,true]:
			hits[standing] += stats.hits[standing]
			stages[standing] += stats.stages[standing]
	times.sort()
	var accuracy := {}
	for standing: bool in [false,true]:
		accuracy[standing] = 20.0*hits[standing]/maxi(1,stages[standing])
	_check(accuracy[false] > 55 and accuracy[false] < 99 and accuracy[true] > 45 and accuracy[true] < 99,"%s %d: believable shooting" % [mode,level])
	_check(contact < 1.2,"%s %d: skiers do not overlap for long" % [mode,level])
	print("%-10s %-6s  human %5.1f s, place %.1f, %4.1f s from best bot   bots %5.1f / %5.1f / %5.1f s   prone %2.0f%% standing %2.0f%%   overlap %.1f s" % [
		mode,GameSettings.OPTIONS.difficulty[1][level],human_time,places,margin,times[0],times[times.size()/2],times.back(),accuracy[false],accuracy[true],contact])
	return {"place": places,"median": times[times.size()/2]}


func _race(mode: String, race_seed: int, profile: Dictionary) -> Dictionary:
	var laps := Rules.laps(mode)
	var human := Human.new()
	for key: String in profile:
		human.set(key,profile[key])
	human.rng.seed = race_seed
	field.grid([1],5,mode,race_seed,field.Athletes.pick(race_seed,5))
	var progress := {}
	var moved := {}
	var overlap := {}
	var contact := 0.0
	var hits := {false: 0, true: 0}
	var stages := {false: 0, true: 0}
	var shooting := {}
	var limit := laps*170.0
	while field.elapsed < limit:
		var shelter := field.drafting(course.track_position(human.distance,.6,human.on_loop()),
			course.track_direction(human.distance,human.on_loop()),human.on_loop())
		field.racers[1] = human.tick(course,field.elapsed,field.gaps[1],laps,shelter)
		field._measure(STEP)
		field.simulate(STEP)
		var done := human.time > 0
		for id: int in field.bots:
			var bot: Field.Bot = field.bots[id]
			var s := bot.snapshot
			if s.progress < progress.get(id,0.0):
				_check(false,"%s: %s lost progress" % [mode,field.names[id]])
			if s.progress > progress.get(id,-1.0):
				moved[id] = field.elapsed
			progress[id] = s.progress
			if s.time == 0:
				done = false
				if field.elapsed > field.gaps[id]+1 and field.elapsed-moved[id] > 25:
					_check(false,"%s: %s is stuck at %.0f" % [mode,field.names[id],s.progress])
					return {"times": [field.elapsed],"place": 6,"human": 0.0,"margin": 0.0,"contact": 0.0,"hits": hits,"stages": stages}
			if s.drawn and not shooting.get(id,false):
				stages[not s.prone] += 1
				shooting[id] = true
				_check(s.prone != Rules.standing(mode,s.lap),"Stance follows the race format")
				_check(not s.prone or absf((s.gun*Vector3(0,.045,-.7)).y-.35) < .08,"Prone muzzle rests low")
				shooting["standing%d" % id] = not s.prone
			elif not s.drawn and shooting.get(id,false):
				shooting[id] = false
				for i in 5:
					hits[shooting["standing%d" % id]] += int(s.hits & (1 << i) != 0)
		contact = maxf(contact,_overlap(overlap))
		if done:
			break
	var finish: Array[float] = []
	for id: int in field.bots:
		if field.racers[id].time > 0:
			finish.append(field.racers[id].time)
	_check(finish.size() == 5 and human.time > 0,"%s: everyone finishes" % mode)
	finish.sort()
	_check(finish[0] > laps*38 and finish.back() < laps*115,"%s: sensible finish times %.0f to %.0f" % [mode,finish[0],finish.back()])
	var place := 1
	for time in finish:
		place += int(time < human.time)
	return {"times": finish,"place": place,"human": human.time,"margin": human.time-finish[0],"contact": contact,"hits": hits,"stages": stages}


## Longest time any two racing bots spent inside each other.
func _overlap(since: Dictionary) -> float:
	var worst := 0.0
	var ids := field.bots.keys()
	for i in ids.size():
		for j in i:
			var a: Dictionary = field.racers[ids[i]]
			var b: Dictionary = field.racers[ids[j]]
			var pair := i*10+j
			var close: bool = a.ski and b.ski and a.time == 0 and b.time == 0 and a.pos.distance_to(b.pos) < .4
			since[pair] = since.get(pair,0.0)+STEP if close else 0.0
			worst = maxf(worst,since[pair])
	return worst
