extends RefCounted
## What little the race shows as text, see docs/REALISM.md.
## - The watch: the face of the sports watch modelled on the left glove. Clock, lap and pulse.
## - The glance view: countdown, prompts and banners in front of the eyes. Only with race aids
##   or on the practice range. Otherwise it stays empty unless tracking is lost.
## Targets, wind flags, breathing and rivals are never repeated as numbers.
const Kit = preload("res://scripts/ui_kit.gd")
const SIZE := Vector2(1180,420)
const WATCH := Vector2(200,200)
const WATCH_METRES := .042
## Nearly opaque: blending happens in linear light, where snow is very strong.
const SHADE := Color("0c1e33f8")
const LCD := Color("b9c1bb")
const LCD_DIM := Color("6f7872")
var kit: Kit


func digest(c: Dictionary) -> Dictionary:
	if c.get("wrist", false):
		return {"wrist": true,"time": int(c.get("time",0)),"bpm": roundi(c.get("bpm",0)),"top": str(c.get("top",""))}
	if not c.get("aids",true):
		return {"wrist": false,"countdown": "","splash": {},"prompt": "","hint": str(c.get("urgent","")),"alert": true,"aiming": false}
	return {"wrist": false,"countdown": c.get("countdown",""),"splash": c.get("splash",{}),
		"prompt": c.get("prompt",""),"hint": c.get("hint",""),"alert": c.get("alert",false),
		"aiming": bool(c.get("aiming",false))}


func paint(v: Dictionary) -> void:
	if v.get("wrist",false):
		_watch(v)
		return
	var space := 680.0
	var aiming: bool = v.get("aiming",false)
	if v.countdown != "":
		_countdown(v.countdown)
	elif not v.splash.is_empty():
		_splash(v.splash)
		if not aiming:
			_pill(v.prompt,354,32,Kit.WHITE,space)
	elif not aiming:
		_pill(v.prompt,260,34,Kit.WHITE,space)
		_pill(v.hint,260 if v.prompt == "" else 322,30,_tone(v),space)


func _watch(v: Dictionary) -> void:
	kit.dot(100,100,99,Color("0b0d0c"))
	kit.center(v.top,100,52,25,LCD_DIM)
	kit.bar(38,62,124,2,Color("343a36"))
	kit.center(kit.clock(v.time,false),100,121,kit.fit(kit.clock(v.time,false),172,66),LCD)
	kit.bar(38,136,124,2,Color("343a36"))
	kit.icon("heart",68,160,10,LCD_DIM)
	kit.left(str(v.bpm) if v.bpm > 0 else "--",86,172,34,LCD)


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
