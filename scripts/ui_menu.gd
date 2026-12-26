extends RefCounted
## Title panel: page layout, keyboard focus and painting. The rectangles here
## are also the physical pointer targets.
const Kit = preload("res://scripts/ui_kit.gd")
const SIZE := Vector2(1120,1000)
const SCALE := .0027
const PRESS_MS := 130
const PAGES := ["main","settings","help","pause"]
const RACES := {
	"sprint": ["Sprint","3 laps  ·  10 shots","1",Kit.MINT],
	"individual": ["Individual","5 laps  ·  20 shots","2",Kit.ORANGE],
	"pursuit": ["Pursuit","4 laps  ·  chase the field","4",Kit.GOLD],
}
const MAIN := {
	"sprint": Rect2(40,186,333,248),
	"individual": Rect2(393,186,334,248),
	"pursuit": Rect2(747,186,333,248),
	"practice": Rect2(40,452,510,92),
	"mic": Rect2(570,452,510,92),
	"bots": Rect2(40,604,333,114),
	"opt_difficulty": Rect2(393,604,334,114),
	"opt_conditions": Rect2(747,604,333,114),
	"host": Rect2(40,780,510,84),
	"join": Rect2(570,780,510,84),
	"leave": Rect2(570,780,510,84),
	"settings": Rect2(40,888,510,84),
	"help": Rect2(570,888,510,84),
}
const BACK := Rect2(40,888,1040,84)
## Over a running race. Leaving is last and apart from the rest.
const PAUSE := {
	"resume": Rect2(40,300,1040,130),
	"restart": Rect2(40,450,1040,110),
	"settings": Rect2(40,580,1040,110),
	"quit": Rect2(40,830,1040,110),
}
const OPTION_ICONS := {"difficulty":"person","quality":"gear","aim_assist":"target","turning":"right",
	"vignette":"target","master":"speaker","music":"speaker","crowd":"person"}
const WEATHER := ["sun","dusk","snow","moon"]
const LEVELS := ["difficulty","quality","master","music","crowd"]
## Matches the controls table in README.md.
const HELP_VR := [
	["skis","Ski",["Sweep both hands back together","Look where you want to go, right stick turns","Crouch with hands to chest to tuck downhill"]],
	["poles","At your mat",["Left stick walks, left X sets down poles","Right grip behind shoulder draws the rifle","Left grip pulls the old magazine down and out"]],
	["target","Shoot",["Take a magazine from the stock, push it up","Gold bolt: pull, then push. Right trigger fires","Flick right stick to adjust sights"]],
	["flag","Finish",["Left X picks up poles, ski on past the arch","One orange loop per target missed","Left Y or Menu opens the race menu"]],
]
const HELP_DESKTOP := [
	["skis","Ski",["Hold [W] or tap [Space], steer with the mouse","Hold [S] to tuck on the descent","[T] tackles a skier beside you"]],
	["poles","At your mat",["[W] [A] [S] [D] walk, [P] sets down poles","[G] draws the rifle","[L] takes the old magazine out, then loads"]],
	["target","Shoot",["[B] twice cycles the bolt","Right mouse braces, left mouse fires","[←] [→] [↑] [↓] adjust the sights"]],
	["flag","Finish",["[P] picks up poles, ski on past the arch","One orange loop per target missed","[Esc] or [M] opens the race menu, [R] restarts"]],
]
var kit: Kit
var page := "main"
var focus := ""
var pressed := ""
var _release := 0
var _hover := ""


static func rects(on_page: String) -> Dictionary:
	match on_page:
		"main": return MAIN
		"help": return {"back": BACK}
		"pause": return PAUSE
	var result := {}
	var rows := ceili((GameSettings.OPTIONS.size()+1)*.5)
	var step := 688.0/rows
	var i := 0
	for id: String in GameSettings.OPTIONS:
		result["opt_"+id] = Rect2(40+530*(i%2),186+step*(i/2),510,step-14)
		i += 1
	var slot := Rect2(40+530*(i%2),186+step*(i/2),510,step-14)
	result["height_down"] = Rect2(slot.position,Vector2(92,slot.size.y))
	result["opt_height"] = Rect2(slot.position+Vector2(102,0),Vector2(306,slot.size.y))
	result["height_up"] = Rect2(slot.position+Vector2(418,0),Vector2(92,slot.size.y))
	result["back"] = BACK
	return result


## Leave replaces the lobby buttons while a session is open or being searched for.
func shows(id: String, content: Dictionary) -> bool:
	var session: bool = content.get("connected",false) or content.get("busy",false)
	if id == "leave":
		return session
	return not (session and id in ["host","join"])


func visible_buttons(content: Dictionary) -> Dictionary:
	var result := {}
	var all := rects(page)
	for id: String in all:
		if shows(id,content):
			result[id] = all[id]
	return result


func open(next: String) -> void:
	page = next
	focus = ""


func press(id: String) -> void:
	pressed = id
	_release = Time.get_ticks_msec()+PRESS_MS


## The pointer takes over the highlight only when it moves to another button,
## so arrow keys work while the mouse rests on the panel.
func digest(content: Dictionary) -> Dictionary:
	var hover: String = content.get("hover","")
	if hover != _hover:
		_hover = hover
		focus = hover
	if pressed != "" and Time.get_ticks_msec() > _release:
		pressed = ""
	var view := content.duplicate()
	view.erase("hover")
	view.merge({"page": page,"focus": focus,"pressed": pressed})
	return view


func navigate(keycode: int, content: Dictionary) -> void:
	var step: Vector2 = {KEY_UP: Vector2.UP,KEY_DOWN: Vector2.DOWN,KEY_LEFT: Vector2.LEFT,KEY_RIGHT: Vector2.RIGHT}.get(keycode,Vector2.ZERO)
	var choices := visible_buttons(content)
	if step == Vector2.ZERO or not choices.has(focus):
		focus = choices.keys()[0]
		return
	var from: Rect2 = choices[focus]
	var best := INF
	for id: String in choices:
		var to: Rect2 = choices[id]
		var travel := (to.get_center()-from.get_center()).dot(step)
		if id == focus or travel < 30:
			continue
		# Prefer the button straight ahead: distance across the axis counts triple.
		var aside := absf((to.get_center()-from.get_center()).dot(step.orthogonal()))
		if travel+aside*3 < best:
			best = travel+aside*3
			focus = id


func paint(c: Dictionary) -> void:
	_backdrop(c)
	match c.page:
		"settings": _settings(c)
		"help": _help(c)
		"pause": _pause(c)
		_: _main(c)


func _backdrop(c: Dictionary) -> void:
	kit.slab(Rect2(Vector2.ZERO,SIZE),Kit.NAVY,34)
	for i in 6:
		kit.stripe(772+45*i,0,26,150,Color("16405f").lerp(Color("20688a"),i/6.0))
	kit.bar(0,0,SIZE.x-34,8,Kit.MINT)
	kit.left("BIATHLON",40,122,104,Kit.WHITE,kit.italic)
	kit.left("VR",40+kit.width("BIATHLON",104,kit.italic)+30,122,104,Kit.MINT,kit.italic)
	var title: String = {"settings":"SETTINGS","help":"HOW TO PLAY","pause":"PAUSED" if c.get("stopped",false) else "RACE MENU"}.get(c.page,"")
	if title != "":
		var w := kit.width(title,33,kit.italic)
		kit.stripe(1024-w,76,w+40,56,Kit.MINT)
		kit.right(title,1051,116,33,Kit.INK,kit.italic)
	kit.bar(40,150,1040,3,Kit.LINE)


func _section(words: String, y: float, note := "") -> void:
	kit.left(words,40,y,27,Kit.MINT)
	if note != "":
		kit.right(note,1080,y,27,Kit.PALE,kit.regular)


## Returns the text color after drawing the state of a button.
func _button(c: Dictionary, id: String, r: Rect2, accent := Kit.MINT) -> Color:
	if id in c.get("locked",[]):
		kit.slab(r,Color("132e49"))
		if c.focus == id:
			kit.outline(r,Kit.LINE)
		return Kit.DIM
	var down: bool = c.pressed == id
	kit.slab(r,Color("33809c") if down else (Kit.LIFT if c.focus == id else Kit.TILE))
	kit.bar(r.position.x,r.position.y,7,r.size.y-14,accent)
	if c.focus == id or down:
		kit.outline(r,Kit.WHITE if down else accent,5)
	return Kit.WHITE


func _hint(c: Dictionary, words: String, x: float, y: float) -> void:
	if not c.get("vr",false):
		var w := maxf(36,kit.width(words,24)+16)
		kit.outline(Rect2(x-w,y-18,w,36),Kit.LINE,2,0)
		kit.center(words,x-w*.5,y+24*Kit.CAP,24,Kit.PALE)


func _main(c: Dictionary) -> void:
	var locked: Array = c.get("locked",[])
	var bests: Array = c.get("best",[])
	var n := 0
	for id: String in RACES:
		var r: Rect2 = MAIN[id]
		var x := r.position.x+28
		var y := r.position.y
		var color := _button(c,id,r,RACES[id][3])
		var off := id in locked
		var accent: Color = Kit.DIM if off else (Kit.WHITE if c.pressed == id else RACES[id][3])
		kit.left(RACES[id][0],x,y+64,46,color,kit.italic)
		if off:
			kit.icon("lock",r.end.x-42,y+46,15,Kit.DIM)
		else:
			_hint(c,RACES[id][2],r.end.x-20,y+46)
		kit.left(RACES[id][1],x,y+112,kit.fit(RACES[id][1],r.size.x-52,26),accent)
		kit.bar(x,y+142,r.size.x-52,2,Kit.LINE)
		kit.left("BEST",x,y+212,25,Kit.DIM if off else Kit.PALE)
		kit.right(str(bests[n]) if n < bests.size() else "—",r.end.x-24,y+212,52,color)
		n += 1
	_wide(c,"practice","target","Practice range","","3")
	# The status replaces the caption while the microphone listens.
	var listening: bool = c.get("enabled",false)
	_wide(c,"mic","mic",str(c.get("mic","")) if listening else "Breath mic","" if listening else str(c.get("mic","Off")),"N")
	if listening:
		var r: Rect2 = MAIN.mic
		kit.pips(r.position.x+84,r.end.y-20,20,int(c.get("mic_level",0))*2,16,8,4)
	_section("RACE SETUP",588)
	var bots := int(c.get("bots",0))
	var place := _tile(c,"bots","Bots","Host picks" if "bots" in locked else str(bots),"person")
	if "bots" not in locked:
		kit.pips(place.x+66,place.y+88,5,bots,30,8,6)
	for key: String in ["difficulty","conditions"]:
		_option_tile(c,key)
	_section("LOCAL NETWORK",764)
	var x := 1068.0
	for i in 6:
		kit.icon("person",x-34*(5-i),752,13,Kit.MINT if i < int(c.get("racers",1)) else Color("4a6c8a"))
	kit.right(str(c.get("status","Offline")),876,764,27,Kit.WHITE)
	if shows("host",c):
		_wide(c,"host","link","Host race","","H")
		_wide(c,"join","right","Join race","","J")
	else:
		var r: Rect2 = MAIN.host
		var role := "Looking for a host"
		if c.get("connected",false):
			role = "You start the race" if c.get("host",false) else "The host starts the race"
		kit.outline(r,Kit.LINE,2)
		kit.icon("link",r.position.x+46,r.get_center().y,18,Kit.MINT)
		kit.left(role,r.position.x+84,r.get_center().y+32*Kit.CAP,32,Kit.WHITE)
		_wide(c,"leave","cross","Leave" if c.get("connected",false) else "Cancel","","M")
	_wide(c,"settings","gear","Settings")
	_wide(c,"help","flag","How to play")


func _wide(c: Dictionary, id: String, symbol: String, words: String, value := "", shortcut := "") -> void:
	var r: Rect2 = MAIN[id]
	var color := _button(c,id,r)
	var raised := 9 if id == "mic" and c.get("enabled",false) else 0
	var y := r.get_center().y-raised
	var off: bool = id in c.get("locked",[])
	kit.icon("lock" if off else symbol,r.position.x+46,y,19,Kit.DIM if off else Kit.MINT)
	var size := kit.fit(words,r.size.x-170,38)
	kit.left(words,r.position.x+84,y+size*Kit.CAP,size,color)
	var edge := r.end.x-22
	if shortcut != "" and not off:
		_hint(c,shortcut,edge,y)
		edge -= 0 if c.get("vr",false) else 54
	if value != "":
		var space := edge-r.position.x-96-kit.width(words,38)
		kit.right(value,edge,y+10,kit.fit(value,space,30),Kit.PALE)


func _tile(c: Dictionary, id: String, caption: String, value: String, symbol: String) -> Vector2:
	var r: Rect2 = MAIN[id]
	var color := _button(c,id,r)
	var off: bool = id in c.get("locked",[])
	var p := r.position
	kit.icon("lock" if off else symbol,p.x+38,p.y+58,18,Kit.DIM if off else Kit.MINT)
	kit.left(caption,p.x+72,p.y+34,25,Kit.DIM if off else Kit.PALE)
	kit.left(value,p.x+72,p.y+76,kit.fit(value,r.size.x-100,38),color)
	if id == "bots" and not off:
		_hint(c,"B",r.end.x-20,p.y+34)
	return p+Vector2(6,0)


func _option_tile(c: Dictionary, key: String) -> void:
	var id := "opt_"+key
	var p := _tile(c,id,GameSettings.OPTIONS[key][0],GameSettings.label(key),_symbol(key))
	if id not in c.get("locked",[]):
		_steps(key,p.x+66,p.y+88,30)


func _symbol(key: String) -> String:
	return WEATHER[GameSettings.value(key)%WEATHER.size()] if key == "conditions" else OPTION_ICONS.get(key,"gear")


## Levels fill up. Choices light only the current one.
func _steps(key: String, x: float, y: float, w: float) -> void:
	var count: int = GameSettings.OPTIONS[key][1].size()
	var now := GameSettings.value(key)
	if key in LEVELS:
		var from_zero: bool = GameSettings.OPTIONS[key][1][0] == "0%"
		kit.pips(x,y,count-int(from_zero),now+int(not from_zero),w,8,6)
	else:
		kit.pips(x,y,count,0,w,8,6)
		kit.bar(x+now*(w+6),y,w,8,Kit.MINT)


func _settings(c: Dictionary) -> void:
	var all := rects("settings")
	for key: String in GameSettings.OPTIONS:
		var id := "opt_"+key
		var r: Rect2 = all[id]
		var color := _button(c,id,r)
		var off: bool = id in c.get("locked",[])
		var y := r.get_center().y
		kit.icon("lock" if off else _symbol(key),r.position.x+48,y,21,Kit.DIM if off else Kit.MINT)
		kit.left(GameSettings.OPTIONS[key][0],r.position.x+92,y-6,31,Kit.DIM if off else Kit.PALE)
		if key in ["turning","vignette"]:
			kit.right("VR",r.end.x-24,y-6,25,Kit.PALE)
		kit.left(GameSettings.label(key),r.position.x+92,y+35,37,color)
		var steps: int = GameSettings.OPTIONS[key][1].size() - int(GameSettings.OPTIONS[key][1][0] == "0%")
		_steps(key,r.end.x-24-steps*36+6,y+17,30)
	_height(c,all)
	_back(c)


func _height(c: Dictionary, all: Dictionary) -> void:
	for id: String in ["height_down","height_up"]:
		var r: Rect2 = all[id]
		var color := _button(c,id,r)
		var middle := r.get_center()
		kit.bar(middle.x-14,middle.y-3,34,7,color)
		if id == "height_up":
			kit.bar(middle.x-.5,middle.y-16.5,7,34,color)
	var r: Rect2 = all.opt_height
	var color := _button(c,"opt_height",r)
	var y := r.get_center().y
	var tall := GameSettings.height()
	kit.icon("person",r.position.x+42,y,21,Kit.MINT)
	kit.left("Your height",r.position.x+80,y-6,31,Kit.PALE)
	kit.left("%d cm" % tall if tall > 0 else "Automatic",r.position.x+80,y+35,37,color)


func _pause(c: Dictionary) -> void:
	var stopped: bool = c.get("stopped",false)
	kit.left(str(c.get("lap","")),40,212,44,Kit.WHITE,kit.italic)
	kit.right(str(c.get("clock","")),1080,212,52,Kit.WHITE)
	var note := "The clock is stopped"
	if c.get("finished",false):
		note = "Your race is finished"
	elif not stopped:
		note = "The others are still racing"
	kit.left(note,40,262,29,Kit.PALE,kit.regular)
	_row(c,"resume","skis","Back to results" if c.get("finished",false) else "Continue","Esc")
	_row(c,"restart","right","Restart race","R")
	_row(c,"settings","gear","Settings","")
	kit.left("This disconnects everyone" if c.get("connected",false) and c.get("host",false) else "This ends your race",40,806,27,Kit.PALE,kit.regular)
	_row(c,"quit","cross","Leave to main menu","",Kit.ORANGE)


func _row(c: Dictionary, id: String, symbol: String, words: String, shortcut: String, accent := Kit.MINT) -> void:
	var r: Rect2 = PAUSE[id]
	var color := _button(c,id,r,accent)
	var off: bool = id in c.get("locked",[])
	var y := r.get_center().y
	kit.icon("lock" if off else symbol,r.position.x+58,y,24,Kit.DIM if off else accent)
	kit.left(words,r.position.x+112,y+44*Kit.CAP,44,color)
	if shortcut != "" and not off:
		_hint(c,shortcut,r.end.x-28,y)


func _back(c: Dictionary) -> void:
	var color := _button(c,"back",BACK)
	var y := BACK.get_center().y
	kit.icon("left",BACK.position.x+46,y,19,Kit.MINT)
	kit.left("Back",BACK.position.x+84,y+38*Kit.CAP,38,color)
	_hint(c,"Esc",BACK.end.x-22,y)


func _help(c: Dictionary) -> void:
	var steps: Array = HELP_VR if c.get("vr",false) else HELP_DESKTOP
	for i in steps.size():
		var y := 184.0+172*i
		kit.slab(Rect2(40,y,1040,158),Color("16344f"))
		kit.bar(40,y,7,144,Kit.MINT)
		kit.icon(steps[i][0],100,y+79,30,Kit.MINT)
		kit.left("%d" % (i+1),160,y+62,34,Kit.PALE,kit.italic)
		kit.left(steps[i][1],160,y+104,38,Kit.WHITE,kit.italic)
		for j in steps[i][2].size():
			kit.line(steps[i][2][j],430,y+46+44*j,29)
	_back(c)
