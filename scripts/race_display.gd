extends Node3D
## Cache each panel in a texture. A stereo view draws one quad per visible panel.
const NAVY := Color("0d223a")
const PALE := Color("b8d2ea")
const MINT := Color("5de6cf")
const ORANGE := Color("ff9359")
const MENU_SIZE := Vector2(840,1020)
const MENU_SCALE := .003
const BUTTONS := {
	"sprint": Rect2(46,283,748,105),
	"individual": Rect2(46,401,748,105),
	"bots": Rect2(46,519,362,89),
	"practice": Rect2(432,519,362,89),
	"mic": Rect2(46,621,748,91),
	"host": Rect2(46,788,362,94),
	"join": Rect2(432,788,362,94),
	"leave": Rect2(46,894,748,84)
}
var surface := SubViewport.new()
var canvas := Control.new()
var bold := FontVariation.new()
var regular: Font
var italic := FontVariation.new()
var content := {}
var menu := false


func build(is_menu: bool) -> void:
	menu = is_menu
	regular = ThemeDB.fallback_font
	bold.base_font = regular
	bold.variation_embolden = .75
	italic.base_font = regular
	italic.variation_embolden = 1.15
	italic.variation_transform = Transform2D(Vector2(.92,.16),Vector2(0,1),Vector2.ZERO)
	surface.size = Vector2i(MENU_SIZE) if menu else Vector2i(1280,420)
	surface.disable_3d = true
	surface.transparent_bg = true
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(surface)
	surface.add_child(canvas)
	canvas.draw.connect(_paint)
	var face := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(surface.size) * (MENU_SCALE if menu else .00164)
	face.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = surface.get_texture()
	material.no_depth_test = not menu
	material.render_priority = 12
	face.material_override = material
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(face)


func update_panel(values: Dictionary) -> void:
	if content == values:
		return
	content = values
	canvas.queue_redraw()
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE


func _text(words: String, x: float, y: float, size: int, color: Color = Color.WHITE, font: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	canvas.draw_string(font if font else regular,Vector2(x,y),words,align,width,size,color)


func _bar(x: float, y: float, w: float, h: float, color: Color) -> void:
	canvas.draw_rect(Rect2(x,y,w,h),color)


func _stripe(x: float, y: float, w: float, h: float, color: Color) -> void:
	var skew := h*.34
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(x+skew,y),Vector2(x+skew+w,y),
		Vector2(x+w,y+h),Vector2(x,y+h)]),color)


func _paint() -> void:
	if content.is_empty():
		return
	if menu:
		_menu()
	elif content.has("results"):
		_summary()
	else:
		_hud()


func _summary() -> void:
	_bar(0,0,1280,420,NAVY)
	_bar(0,0,1280,8,MINT)
	_text(content.title,30,65,41,MINT,italic)
	_text(content.caption,30,65,33,Color.WHITE,bold,HORIZONTAL_ALIGNMENT_RIGHT,1215)
	_bar(30,87,1220,2,Color("3c566d"))
	canvas.draw_multiline_string(regular,Vector2(35,137),content.results,HORIZONTAL_ALIGNMENT_LEFT,430,31)
	var columns := [500,620,778,938,1135]
	var names := ["LAP","SKI","RANGE","PENALTY","HITS"]
	for i in names.size():
		_text(names[i],columns[i],133,29,PALE,bold)
	for i in content.rows.size():
		var row: Dictionary = content.rows[i]
		var values := [str(i+1),"%.1fs"%row.ski,"%.1fs"%row.range,"%.1fs"%row.penalty,"%d / 5"%row.hits]
		for j in values.size():
			_text(values[j],columns[j],181+44*i,31,MINT if row.hits==5 else Color.WHITE)
	_bar(30,347,1220,2,Color("3c566d"))
	_text(content.details,30,394,29,PALE)
	_text(content.prompt,30,394,30,MINT,bold,HORIZONTAL_ALIGNMENT_RIGHT,1215)


func _menu() -> void:
	_bar(0,0,840,1020,NAVY)
	_bar(0,0,840,9,MINT)
	for i in 6:
		_stripe(565+32*i,9,16,197,Color("193852"))
	_text("N O R D I C     /     R A C I N G",48,73,28,MINT,bold)
	_text("BIATHLON",50,183,112,Color.WHITE,italic)
	_text("VR",668,183,94,MINT,italic)
	_bar(46,208,748,2,Color("446484"))
	_text("RACE FORMAT",46,259,32,PALE,bold)
	_text("PERSONAL BEST",46,259,25,PALE,regular,HORIZONTAL_ALIGNMENT_RIGHT,748)
	_text(content.status,46,765,32,MINT,bold)
	var shortcuts := ["1","2","B","3","N","H","J","M"]
	var captions := ["Sprint","Individual","Bots","Practice","Breath mic","Host LAN","Join LAN","Leave LAN"]
	for i in BUTTONS.size():
		var id: String = BUTTONS.keys()[i]
		var rect: Rect2 = BUTTONS[id]
		var active: bool = content.hover == id
		var bg := Color("1a3956") if id != "leave" else NAVY
		if i == 0:
			bg = Color("176794")
		if active:
			bg = Color("2a819e")
		canvas.draw_rect(rect,bg)
		var x := rect.position.x
		var y := rect.get_center().y
		var accent := ORANGE if i == 1 else MINT
		if i < 2 or active:
			_bar(x,rect.position.y,8,rect.size.y,accent)
		_bar(x+26,y-25,50,50,Color("102c46"))
		_text(shortcuts[i],x+26,y+12,34,accent,bold,HORIZONTAL_ALIGNMENT_CENTER,50)
		_text(captions[i],x+101,y+14,43 if i < 2 else 37,Color.WHITE,bold)
		if i < 2:
			_text("2 LAPS" if i == 0 else "4 LAPS",x+369,y+11,31,accent,bold)
			_text(content.best[i],x,y+12,33,Color.WHITE,regular,HORIZONTAL_ALIGNMENT_RIGHT,rect.size.x-26)
		elif id == "mic":
			if content.enabled:
				for bar in 10:
					_bar(x+340+bar*10,y-13,6,26,MINT if bar<content.mic_level else Color("467085"))
			_text(content.mic,x,y+11,31,MINT if content.enabled else PALE,bold,HORIZONTAL_ALIGNMENT_RIGHT,rect.size.x-26)
		elif i == 2:
			_text(content.bots,x,y+12,34,MINT,bold,HORIZONTAL_ALIGNMENT_RIGHT,rect.size.x-26)


func _hud() -> void:
	var accent := ORANGE if content.alert else MINT
	_bar(68,16,1144,72,Color("112b42"))
	_text(content.place,90,64,32,MINT,bold)
	_text(content.telemetry,265,64,31,PALE)
	_text(content.source,760,64,30,Color.WHITE,bold,HORIZONTAL_ALIGNMENT_RIGHT,430)
	_bar(68,92,1144,87,NAVY)
	_bar(68,16,1144,72,Color("112b42"))
	_text(content.place,90,64,32,MINT,bold)
	_text(content.telemetry,265,64,31,PALE)
	_text(content.source,760,64,30,Color.WHITE,bold,HORIZONTAL_ALIGNMENT_RIGHT,430)
	_bar(68,92,302,87,Color("184660"))
	_text(content.title,68,150,41,accent,italic,HORIZONTAL_ALIGNMENT_CENTER,302)
	_text(content.stats,385,149,37,Color.WHITE,bold,HORIZONTAL_ALIGNMENT_CENTER,805)
	_bar(68,179,1144,7,Color("39617b"))
	_bar(68,179,1144*content.progress,7,accent)
	if content.has("breath"):
		_bar(68,190,1144,54,NAVY)
		_text(content.phase,90,228,30,MINT if content.settling else PALE,bold)
		_bar(330,211,400,12,Color("3b536d"))
		_bar(330,211,400*content.breath,12,MINT)
		for index in 5:
			var dot := Vector2(837+index*73,217)
			canvas.draw_circle(dot,17,PALE,false,3,true)
			if index < content.rounds.size():
				canvas.draw_circle(dot,11,MINT if content.rounds[index] else ORANGE,true,-1,true)
		if content.practice and not content.impacts.is_empty():
			_group_chart()
	for i in 2:
		var words: String = content.prompt if i == 0 else content.hint
		if words.is_empty():
			continue
		var y := (253 if content.has("breath") else 202)+i*70
		var available := 904 if content.has("practice") and content.practice and not content.impacts.is_empty() else 1270
		var required := regular.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,35).x
		var size := mini(35,int(35*(available-48)/maxf(1,required)))
		var w := minf(available,required + 60)
		_bar(640-w/2,y,w,62,NAVY)
		_text(words,640-w/2,y+44,size,Color.WHITE if i==0 else accent,regular,HORIZONTAL_ALIGNMENT_CENTER,w)


func _group_chart() -> void:
	var center := Vector2(1178,330)
	canvas.draw_circle(center,86,NAVY,true,-1,true)
	for r in [27,54,78]:
		canvas.draw_arc(center,r,0,TAU,48,PALE if r == 54 else Color("47627f"),2,true)
	for i in content.impacts.size():
		var offset: Vector2 = content.impacts[i]
		var color := MINT if content.rounds[i] else ORANGE
		var point := center + (54*offset).limit_length(77)
		canvas.draw_circle(point,8,color,true,-1,true)
		if i == content.impacts.size()-1:
			canvas.draw_circle(point,12,Color.WHITE,false,2,true)
