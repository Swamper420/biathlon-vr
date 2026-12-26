extends RefCounted
## VR-specific HUD:
## - Wrist mode (`wrist: true`): full biathlon GPS sports-watch telemetry on the left controller.
## - Glance mode (`wrist: false`): clean, low-clutter view showing ONLY countdowns,
##   brief event callouts (splash), and short action prompts — never a high-up stats wall.
const Kit = preload("res://scripts/ui_kit.gd")
const SIZE := Vector2(1180,420)
## Nearly opaque: blending happens in linear light, where snow is very strong.
const SHADE := Color("0c1e33f8")
const LEFT := Rect2(14,14,284,186)
const MIDDLE := Rect2(312,14,556,186)
const RIGHT := Rect2(882,14,284,186)
const MAP := Vector2(1086,110)
const MAP_SCALE := 70.0
## Breath phase where the chest starts to rise. The curve begins here so the
## quiet interval forms one block at its end.
const INHALE := .1
const QUIET := .7
var kit: Kit


func digest(c: Dictionary) -> Dictionary:
	var wrist: bool = c.get("wrist", false)
	if not wrist:
		# Minimal VR glance layer: only repaints when a countdown, splash, or prompt changes.
		return {"wrist": false, "countdown": c.get("countdown",""), "splash": c.get("splash",{}),
			"prompt": c.get("prompt",""), "hint": c.get("hint",""), "alert": c.get("alert",false),
			"range": c.has("breath"), "practice": c.get("practice",false)}
	var range_view := c.has("breath")
	var bpm := roundi(c.get("bpm",0))
	var view := {"wrist": true,"range": range_view,"bpm": bpm,"thump": float(c.get("beat",1))<.28,"alert": c.get("alert",false),
		"title": c.get("title",""),"prompt": c.get("prompt",""),"hint": c.get("hint",""),"place": c.get("place",""),
		"time": int(c.get("time",0)),"penalties": int(c.get("penalties",0)),"practice": c.get("practice",false),
		"countdown": c.get("countdown",""),"splash": c.get("splash",{}),"mic": _mic(c.get("source","")),"known": c.has("bpm")}
	if range_view:
		view.merge({"standing": c.get("standing",false),"rounds": c.get("rounds",[]),"impacts": c.get("impacts",[]),
			"mask": int(c.get("mask",0)),"ammo": int(c.get("ammo",0)),"wind": snappedf(c.get("wind",0),.2),
			"breath": snappedf(c.breath,.05),"phase": snappedf(c.get("breath_phase",0),.02),
			"settling": c.get("settling",false),"breathing": c.get("phase","")})
	else:
		view.merge({"speed": snappedf(c.get("speed",0),.1),"progress": snappedf(c.get("progress",0),.01),
			"togo": snappedi(ceili(c.get("togo",0)),5),"stamina": snappedi(roundi(c.get("stamina",0)),2),
			"grade": roundi(c.get("grade",0)),"cadence": roundi(c.get("cadence",0)),"rhythm": roundi(c.get("rhythm",0)*4),
			"technique": str(c.get("technique","")),"flow": roundi(float(c.get("flow",0))*10),"combo": int(c.get("flow_combo",0)),
			"loop": c.get("loop",false),"finish": c.get("finish",false),"drafting": c.get("drafting",false),"gaps": _gaps(c.get("gaps",[])),"map": _map(c.get("map",[]))})
	return view


## 0 off, 1 waiting, 2 hears breathing, 3 needs attention.
func _mic(source: String) -> int:
	if not source.begins_with("Mic"):
		return 0
	if source.contains("missing") or source.contains("silent"):
		return 3
	return 2 if source.contains("active") or source.contains("min") else 1


func _gaps(list: Array) -> Array:
	var result := []
	for gap: Dictionary in list.slice(0,2):
		var metres: bool = gap.get("unit","s") == "m"
		var size := absf(gap.get("gap",0))
		result.append([gap.get("ahead",true),str(gap.get("label","")),("%.0fm" if metres else "%.1fs") % size,gap.get("color",Kit.PALE)])
	return result


func _map(list: Array) -> Array:
	var result := []
	for spot: Dictionary in list:
		result.append([roundi(float(spot.get("at",0))*200),spot.get("penalty",false),spot.get("range",false),
			spot.get("color",Kit.PALE),spot.get("local",false)])
	return result


func paint(v: Dictionary) -> void:
	if not v.get("wrist", false):
		# Low-clutter VR glance cues only: countdown, brief splash banner, or compact action pill.
		var space := 680.0
		if v.countdown != "":
			_countdown(v.countdown)
		elif not v.splash.is_empty():
			_splash(v.splash)
			_pill(v.prompt,354,32,Kit.WHITE,space)
		else:
			_pill(v.prompt,260,34,Kit.WHITE,space)
			_pill(v.hint,260 if v.prompt == "" else 322,30,_tone(v),space)
		return
	# Diegetic Left-Wrist VR Sports Watch: crisp full telemetry on demand when glancing at wrist.
	kit.slab(Rect2(Vector2.ZERO, Vector2(SIZE.x, 214)), Color("091626f5"), 24)
	kit.outline(Rect2(Vector2(2, 2), Vector2(SIZE.x - 4, 210)), Kit.MINT, 4.0, 22)
	_heart(v)
	if v.range:
		_breath(v)
		_bank(v)
		_wind(v)
		if v.practice and not v.impacts.is_empty():
			_group(v)
	else:
		_effort(v)
		_race(v)
		_circuit(v)


func _heart(v: Dictionary) -> void:
	kit.slab(LEFT,SHADE)
	var zone := Kit.zone(v.bpm)
	var color: Color = Kit.ZONES[zone][1]
	kit.icon("heart",54,63,26 if v.thump else 22,color)
	kit.right(str(v.bpm) if v.known else "—",212,88,68)
	kit.left("BPM",222,88,27,Kit.PALE)
	if v.mic:
		kit.icon("mic",250,42,15,[Kit.PALE,Kit.MINT,Kit.ORANGE][v.mic-1])
	for i in Kit.ZONES.size():
		kit.bar(30+51*i,104,46,8,Kit.ZONES[i][1] if i == zone else Color("41617d"))


func _effort(v: Dictionary) -> void:
	var low: bool = v.stamina < 30
	kit.icon("bolt",43,140,15,Kit.ORANGE if low else Kit.MINT)
	kit.gauge(66,131,146,18,v.stamina*.01,Kit.ORANGE if low else Kit.MINT)
	kit.right("%d%%"%v.stamina,284,150,26)
	kit.icon("poles",43,175,13,Kit.PALE)
	kit.right(str(v.cadence) if v.cadence > 0 else "—",112,184,26)
	kit.left("SPM",120,184,22,Kit.PALE)
	if v.combo >= 2:
		kit.right("FLOW ×%d" % v.combo,284,184,24,Kit.GOLD if v.combo >= 5 else Kit.MINT)
	elif v.rhythm >= 3:
		kit.right("SYNC",284,184,26,Kit.MINT)
	else:
		kit.pips(206,168,3,v.rhythm,22,14,6)


func _race(v: Dictionary) -> void:
	kit.slab(MIDDLE,SHADE)
	var penalty: bool = v.penalties > 0
	var accent := Kit.ORANGE if penalty else Kit.MINT
	_place(v,accent)
	var whole := "%d" % int(v.speed)
	var tenth := ".%d" % (roundi(v.speed*10)%10)
	kit.right(whole,574,111,98)
	kit.left(tenth,576,111,58,Kit.PALE)
	kit.left("M/S",579,57,24,Kit.PALE)
	kit.bar(650,34,2,86,Kit.LINE)
	var title: String = v.title.replace("   "," ")
	kit.right(title,848,56,kit.fit(title,182,30),accent)
	kit.right(kit.clock(v.time,false),848,114,60)
	# Lower strip: lap progress above slope, slipstream and penalties.
	kit.gauge(312,140,556,6,v.progress,accent)
	_grade(v.grade)
	if v.drafting:
		kit.stripe(466,154,120,38,Kit.MINT)
		kit.center("DRAFT",532,183,26,Kit.INK)
	else:
		var badge := _technique_badge(v.technique)
		if badge != "":
			var bcol := Kit.ORANGE if v.technique == "brake" else (Kit.GOLD if v.technique in ["skate","tuck"] else Kit.MINT)
			kit.stripe(466,154,154,38,bcol)
			kit.center(badge,548,183,22,Kit.INK)
		else:
			kit.left("CLIMB" if v.grade > 1 else ("DOWN" if v.grade < -1 else "FLAT"),470,184,24,Kit.PALE)
	if penalty:
		for i in v.penalties:
			kit.ring(842-i*29,173,9,Kit.ORANGE,5)
	elif v.togo > 0:
		kit.right("%d m" % v.togo,848,183,28,Kit.PALE)
		kit.icon("flag" if v.finish else "target",848-kit.width("%d m" % v.togo,28)-24,173,12,Kit.PALE)


func _technique_badge(tech: String) -> String:
	match tech:
		"double_pole": return "DBL POLE"
		"diagonal_stride": return "DIAGONAL"
		"skate": return "SKATE"
		"tuck": return "AERO TUCK"
		"brake": return "BRAKE"
	return ""


func _place(v: Dictionary, accent: Color) -> void:
	kit.quad(Vector2(312,14),Vector2(464,14),Vector2(426,140),Vector2(312,140),accent)
	var words: PackedStringArray = v.place.trim_prefix("P").split(" / ")
	if words.size() == 2:
		kit.right(words[0],382,111,96,Kit.INK,kit.italic)
		kit.left("/"+words[1],388,111,38,Kit.INK)
	else:
		kit.icon("target",372,76,34,Kit.INK)


func _grade(percent: int) -> void:
	# The wedge leans the way the track does.
	var rise := clampf(percent*2.6,-26,26)
	var base := 184.0
	kit.quad(Vector2(330,base+1),Vector2(376,base+1),
		Vector2(376,base-3-maxf(0,rise)),Vector2(330,base-3+minf(0,rise)),Kit.ORANGE if percent > 2 else Kit.MINT)
	kit.left("%+d%%" % percent if percent else "0%",390,184,30)


func _spot(at: float, loop: bool) -> Vector2:
	return MAP+Kit.on_map(at*CoursePath.length(loop),loop)*MAP_SCALE


func _circuit(v: Dictionary) -> void:
	kit.slab(RIGHT,SHADE)
	kit.icon("lap",MAP.x,MAP.y,MAP_SCALE,Color("5f86a8"))
	kit.icon("loop",MAP.x,MAP.y,MAP_SCALE,Kit.ORANGE if v.penalties else Color("8a6a58"))
	var arch := _spot(0,false)
	kit.bar(arch.x-3,arch.y-10,6,20,Kit.WHITE)
	# The firing line faces north from the straight.
	kit.bar(_spot(.916,false).x,arch.y-15,31,5,Kit.PALE)
	var drawn := false
	# Local dot last, so it is never hidden in a pack.
	for own: bool in [false,true]:
		for spot: Array in v.map:
			if spot[4] != own:
				continue
			drawn = drawn or own
			_marker(_spot(spot[0]/200.0,spot[1]),spot[3],own)
	if not drawn:
		_marker(_spot(v.progress,v.loop),Kit.MINT,true)
	if v.gaps.is_empty():
		kit.left("LAP",900,88,24,Kit.PALE)
		kit.left("%d%%" % roundi(v.progress*100),900,130,38)
	for i in v.gaps.size():
		var gap: Array = v.gaps[i]
		var y := 26.0 if gap[0] else 124.0
		if v.gaps.size() == 2 and v.gaps[0][0] == v.gaps[1][0]:
			y = 26.0+98*i
		kit.bar(895,y,5,62,gap[3])
		kit.left(kit.shorten(gap[1],100,23),908,y+18,23,Kit.PALE)
		kit.icon("up" if gap[0] else "down",918,y+45,10,Kit.PALE)
		kit.left(gap[2],934,y+57,kit.fit(gap[2],78,32),Kit.ORANGE if gap[0] else Kit.MINT)


func _marker(p: Vector2, color: Color, own: bool) -> void:
	kit.dot(p.x,p.y,13 if own else 9,Kit.WHITE if own else Kit.INK)
	kit.dot(p.x,p.y,9 if own else 7,color.lightened(.25))


static func _wave(phase: float) -> float:
	return smoothstep(.02,.38,phase)-smoothstep(.38,.84,phase)


func _breath(v: Dictionary) -> void:
	var box := Rect2(30,120,252,42)
	kit.bar(box.position.x+box.size.x*QUIET,box.position.y,box.size.x*(1-QUIET),box.size.y+3,Color("2b8a7f") if v.settling else Color("1f5260"))
	var points := PackedVector2Array()
	for i in 22:
		var t := i/21.0
		points.append(Vector2(box.position.x+t*box.size.x,box.end.y-2-_wave(fposmod(t+INHALE,1))*(box.size.y-4)))
	kit.canvas.draw_polyline(points,Kit.PALE,4)
	var at := fposmod(v.phase-INHALE,1)
	kit.dot(box.position.x+at*box.size.x,box.end.y-2-v.breath*(box.size.y-4),10,Kit.WHITE)
	kit.dot(box.position.x+at*box.size.x,box.end.y-2-v.breath*(box.size.y-4),7,Kit.MINT if v.settling else Kit.ICE)
	var words: String = v.breathing.to_upper()
	kit.left(words,30,190,26,Kit.MINT if v.settling else Kit.PALE)
	if v.settling:
		kit.icon("check",30+kit.width(words,26)+24,181,12,Kit.MINT)


func _bank(v: Dictionary) -> void:
	kit.slab(MIDDLE,SHADE)
	kit.left("STANDING" if v.standing else "PRONE",332,49,30,Kit.MINT,kit.italic)
	kit.center(v.title.replace("   "," "),590,49,30,Kit.PALE)
	kit.right(kit.clock(v.time,false),848,49,32)
	# The five black targets turn white as their covers flip, as on the range.
	kit.bar(328,62,524,82,Color("dfeaf3"))
	for i in 5:
		var x := 380.0+105*i
		if v.mask & (1 << i):
			kit.dot(x,103,33,Kit.WHITE)
			kit.ring(x,103,31,Color("13806f"),5)
			kit.icon("check",x,103,16,Color("13806f"))
		else:
			kit.dot(x,103,33,Kit.INK)
	for i in 5:
		var x := 345.0+38*i
		if i < v.rounds.size():
			if v.rounds[i]:
				kit.dot(x,172,11,Kit.MINT)
			else:
				kit.icon("cross",x,172,13,Kit.ORANGE)
		elif i < v.rounds.size()+v.ammo:
			kit.icon("round",x,172,16,Kit.GOLD)
		else:
			kit.ring(x,172,9,Color("6489a8"),3)
	var words := "%d / 5 HIT" % v.rounds.count(true)
	if v.rounds.is_empty():
		words = "%d ROUNDS" % v.ammo if v.ammo else "NOT LOADED"
	kit.right(words,848,183,28,Kit.WHITE if v.ammo or v.rounds.size() else Kit.ORANGE)


func _wind(v: Dictionary) -> void:
	kit.slab(RIGHT,SHADE)
	var force := absf(v.wind)
	var color := Kit.MINT if force < 1.5 else (Kit.GOLD if force < 3 else Kit.ORANGE)
	kit.icon("wind",922,62,24,Kit.PALE)
	kit.right("%.1f" % force,1078,90,72)
	kit.left("M/S",1088,90,27,Kit.PALE)
	# Arrow length and direction match the drift. Each tick is 1 m/s.
	var x := RIGHT.get_center().x
	for i in range(-5,6):
		kit.bar(x+i*24-1,137 if i else 126,2 if i else 4,14 if i else 36,Kit.LINE if i else Kit.PALE)
	var reach := clampf(v.wind*24,-122,122)
	if force >= .3:
		var side := signf(reach)
		var neck := reach-side*minf(20,absf(reach))
		kit.canvas.draw_rect(Rect2(x+minf(0,neck),138,absf(neck),12),color)
		kit.canvas.draw_colored_polygon(PackedVector2Array([Vector2(x+reach,144),Vector2(x+neck,128),Vector2(x+neck,160)]),color)
	var words := "CALM"
	if force >= .3:
		words = "TO THE RIGHT" if v.wind > 0 else "TO THE LEFT"
	kit.center(words,x,190,24,Kit.PALE)


func _group(v: Dictionary) -> void:
	kit.slab(Rect2(882,214,284,196),SHADE)
	var middle := Vector2(1066,312)
	for r: float in [30.0,56.0,82.0]:
		kit.ring(middle.x,middle.y,r,Kit.PALE if r == 56 else Color("47688a"),3 if r == 56 else 2)
	var mean := Vector2.ZERO
	for i in v.impacts.size():
		var offset: Vector2 = v.impacts[i]
		mean += offset/v.impacts.size()
		var p := middle+(56*offset).limit_length(82)
		if i == v.impacts.size()-1:
			kit.dot(p.x,p.y,13,Kit.WHITE)
		var hit: bool = i < v.rounds.size() and v.rounds[i]
		kit.dot(p.x,p.y,9,Kit.INK)
		kit.dot(p.x,p.y,7,Kit.MINT if hit else Kit.ORANGE)
	kit.left("GROUP",896,244,22,Kit.PALE)
	kit.left("%d/%d" % [v.rounds.count(true),v.impacts.size()],896,284,36)
	# Average drift of the set, in target radii.
	if mean.length() > .2:
		kit.icon("right" if mean.x > 0 else "left",908,322,11,Kit.PALE)
		kit.left("%.1f" % absf(mean.x),924,331,24)
		kit.icon("down" if mean.y > 0 else "up",908,358,11,Kit.PALE)
		kit.left("%.1f" % absf(mean.y),924,367,24)
	else:
		kit.icon("check",912,326,14,Kit.MINT)


## A shot result keeps its own color while the rest follows the alert.
func _tone(v: Dictionary) -> Color:
	var bad: bool = v.alert or v.hint.left(4) in ["Miss","Outs","Alre"]
	return Kit.ORANGE if bad and not v.hint.begins_with("Hit ") else Kit.MINT


func _pill(words: String, y: float, size: int, color: Color, space: float) -> void:
	if words == "":
		return
	var need := kit.line(words,0,0,size,color,false)
	size = mini(size,int(size*space/need))
	need = kit.line(words,0,0,size,color,false)
	kit.slab(Rect2(590-need*.5-24,y-28,need+48,56),SHADE,10)
	kit.line(words,590-need*.5,y+size*Kit.CAP,size,color)


func _splash(splash: Dictionary) -> void:
	var good: bool = splash.get("good",true)
	var color := Kit.MINT if good else Kit.ORANGE
	var title := str(splash.get("title",""))
	var sub := str(splash.get("sub",""))
	var w := clampf(maxf(kit.width(title,58,kit.italic),kit.width(sub,32))+120,380,640)
	kit.stripe(590-w*.5-17,212,w,112 if sub != "" else 78,color,.15)
	kit.center(title,590,270,kit.fit(title,w-70,58,kit.italic),Kit.INK,kit.italic)
	kit.center(sub,590,309,kit.fit(sub,w-70,32),Kit.INK)


func _countdown(words: String) -> void:
	var go := not words.is_valid_int()
	kit.dot(590,312,100,SHADE)
	kit.ring(590,312,94,Kit.MINT if go else Kit.ORANGE,9)
	var size := kit.fit(words,150,124,kit.italic)
	kit.center(words,590,312+size*Kit.CAP,size,Kit.MINT if go else Kit.WHITE,kit.italic)
