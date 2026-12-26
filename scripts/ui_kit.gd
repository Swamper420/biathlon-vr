extends RefCounted
## One palette, type scale and icon set for every panel. All coordinates are
## panel pixels and every text position is a baseline.

const INK := Color("0a1a2c")
const NAVY := Color("0f2740")
const TILE := Color("1a3c5c")
const LIFT := Color("245379")
const LINE := Color("3f6484")
const PALE := Color("b8d2ea")
const DIM := Color("8fb0cc")
const WHITE := Color("f7fbff")
const MINT := Color("5de6cf")
const ORANGE := Color("ff9e68")
const ICE := Color("7cc4ff")
const GOLD := Color("ffd166")
const SILVER := Color("d5e0ea")
const BRONZE := Color("e39a63")
const MEDALS := {"gold": GOLD, "silver": SILVER, "bronze": BRONZE}
## Upper limit in bpm and color of each effort zone.
const ZONES := [[100, Color("8ec9ff")], [122, Color("5de6cf")], [142, Color("c6e86a")], [162, Color("ffc24f")], [999, Color("ff8a70")]]
## Open Sans cap height, used to center words on a line.
const CAP := .357

var _shapes := {}
var _points := PackedVector2Array()
var canvas: CanvasItem
var regular: Font = ThemeDB.fallback_font
var bold := FontVariation.new()
var italic := FontVariation.new()


func _init(target: CanvasItem) -> void:
	canvas = target
	bold.base_font = regular
	bold.variation_embolden = .7
	italic.base_font = regular
	italic.variation_embolden = 1.1
	italic.variation_transform = Transform2D(Vector2(1,.17),Vector2(0,1),Vector2.ZERO)


# Type

func width(words: String, size: int, font: Font = null) -> float:
	return (font if font else bold).get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x


## Largest size up to the given one that keeps the words inside the space.
func fit(words: String, space: float, size: int, font: Font = null) -> int:
	return mini(size,int(size*space/maxf(1,width(words,size,font))))


func left(words: String, x: float, y: float, size: int, color := WHITE, font: Font = null) -> void:
	canvas.draw_string(font if font else bold,Vector2(x,y),words,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)


func right(words: String, x: float, y: float, size: int, color := WHITE, font: Font = null) -> void:
	left(words,x-width(words,size,font),y,size,color,font)


func center(words: String, x: float, y: float, size: int, color := WHITE, font: Font = null) -> void:
	# A slanted word leans right of its measured box.
	left(words,x-width(words,size,font)*.5-(size*.06 if font == italic else 0.0),y,size,color,font)


func shorten(words: String, space: float, size: int) -> String:
	if width(words,size) <= space:
		return words
	while words.length() > 1 and width(words+"…",size) > space:
		words = words.left(-1)
	return words.strip_edges()+"…"


# Shapes

func bar(x: float, y: float, w: float, h: float, color: Color) -> void:
	canvas.draw_rect(Rect2(x,y,w,h),color)


## Needs no triangulation, unlike a general polygon.
func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	canvas.draw_primitive(PackedVector2Array([a,b,c,d]),PackedColorArray([color,color,color,color]),PackedVector2Array())


## A slab with two cut corners, the shape shared by panels and buttons.
func slab(r: Rect2, color: Color, cut := 14.0) -> void:
	var a := r.position
	var b := r.end
	quad(a,Vector2(b.x-cut,a.y),Vector2(b.x,a.y+cut),b,color)
	quad(a,b,Vector2(a.x+cut,b.y),Vector2(a.x,b.y-cut),color)


func outline(r: Rect2, color: Color, thick := 3.0, cut := 14.0) -> void:
	var a := r.position+Vector2.ONE*thick*.5
	var b := r.end-Vector2.ONE*thick*.5
	canvas.draw_polyline(PackedVector2Array([Vector2(a.x,a.y),Vector2(b.x-cut,a.y),Vector2(b.x,a.y+cut),
		b,Vector2(a.x+cut,b.y),Vector2(a.x,b.y-cut),Vector2(a.x,a.y-thick*.5)]),color,thick)


func stripe(x: float, y: float, w: float, h: float, color: Color, lean := .3) -> void:
	quad(Vector2(x+h*lean,y),Vector2(x+h*lean+w,y),Vector2(x+w,y+h),Vector2(x,y+h),color)


func gauge(x: float, y: float, w: float, h: float, amount: float, color: Color) -> void:
	bar(x,y,w,h,Color("35546f"))
	bar(x,y,w*clampf(amount,0,1),h,color)


## Evenly spaced steps. The filled ones show a level without relying on color.
func pips(x: float, y: float, count: int, lit: int, w: float, h: float, gap: float, color := MINT) -> void:
	for i in count:
		bar(x+i*(w+gap),y,w,h,color if i < lit else Color("41617d"))


func key(words: String, x: float, y: float, size: int, color := WHITE) -> float:
	var w := maxf(size*1.45,width(words,size)+size*.7)
	bar(x,y-size*.72-size*.36,w,size*1.44,color)
	center(words,x+w*.5,y,size,INK)
	return w


# Prompts arrive as plain text. The built-in font has no arrows, so those are
# drawn, and [K] becomes a key cap. A run without drawing measures the line.
func line(words: String, x: float, y: float, size: int, color := WHITE, show := true) -> float:
	var start := x
	for word: String in words.split(" "):
		# Extra spaces separate groups of words.
		if word == "":
			x += size*.22
			continue
		if word in ["←","→","↑","↓"]:
			if show:
				icon({"←":"left","→":"right","↑":"up","↓":"down"}[word],x+size*.42,y-size*CAP,size*.5,color)
			x += size*.84
		elif word.length() > 2 and word.begins_with("[") and word.ends_with("]"):
			var cap := word.substr(1,word.length()-2)
			x += key(cap,x,y,int(size*.86),color) if show else maxf(int(size*.86)*1.45,width(cap,int(size*.86))+int(size*.86)*.7)
		elif word == "•":
			if show:
				dot(x+size*.12,y-size*CAP,size*.12,color)
			x += size*.24
		else:
			if show:
				left(word,x,y,size,color)
			x += width(word,size)
		x += size*.34
	return x-start-size*.34


## Differences read best as seconds until they reach a minute.
func gap(seconds: float) -> String:
	return "%.1f s" % seconds if seconds < 60 else clock(seconds)


func clock(seconds: float, tenths := true) -> String:
	if tenths:
		var t := roundi(seconds*10)
		return "%d:%02d.%d" % [t/600,(t/10)%60,t%10]
	return "%d:%02d" % [int(seconds)/60,int(seconds)%60]


# Icons live in a unit box. Each is triangulated once and then costs a single
# call, like the discs and rings.
func icon(id: String, x: float, y: float, r: float, color := WHITE) -> void:
	if not _shapes.has(id):
		_begin()
		_sketch(id)
		_shapes[id] = _commit()
	canvas.draw_mesh(_shapes[id],null,Transform2D(0,Vector2(r,r),0,Vector2(x,y)),color)


func dot(x: float, y: float, r: float, color: Color) -> void:
	icon("disc",x,y,r,color)


func ring(x: float, y: float, r: float, color: Color, thick := 3.0) -> void:
	var weight := snappedf(thick/r,.02)
	if not _shapes.has(weight):
		_begin()
		_arc(0,0,1,0,TAU,weight,48)
		_shapes[weight] = _commit()
	canvas.draw_mesh(_shapes[weight],null,Transform2D(0,Vector2(r,r),0,Vector2(x,y)),color)


func _begin() -> void:
	_points.clear()


func _commit() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points.duplicate()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh


func _sketch(id: String) -> void:
	match id:
		"disc": _disc(0,0,1)
		"lap": _trail(false,.115)
		"loop": _trail(true,.07)
		"heart":
			var curve := PackedVector2Array()
			for i in 40:
				var t := TAU*i/40
				curve.append(Vector2(16*pow(sin(t),3),-13*cos(t)+5*cos(2*t)+2*cos(3*t)+cos(4*t))/16)
			_fill(curve)
		"bolt": _poly([.25,-1,-.62,.15,-.06,.15,-.25,1,.62,-.2,.08,-.2])
		"left": _arrow(PI)
		"right": _arrow(0)
		"up": _arrow(-PI*.5)
		"down": _arrow(PI*.5)
		"flag":
			_path([-.6,-1,-.6,1],.18)
			_poly([-.5,-.95,.85,-.55,-.5,-.05])
		"target":
			_arc(0,0,.88,0,TAU,.2)
			_disc(0,0,.38)
		"wind":
			_path([-.95,-.3,.35,-.3],.17)
			_arc(.35,-.6,.3,-PI,PI*.5,.17)
			_path([-.95,.05,.7,.05],.17)
			_path([-.6,.4,.2,.4],.17)
			_arc(.2,.68,.28,-PI*.5,PI*.8,.17)
		"snow":
			for i in 6:
				var arm := Vector2.UP.rotated(PI*i/3)
				_line(Vector2.ZERO,arm,.15)
				for side: float in [-.9,.9]:
					_line(arm*.55,arm*.55+arm.rotated(side)*.36,.13)
		"sun":
			_disc(0,0,.45)
			for i in 8:
				var ray := Vector2.UP.rotated(TAU*i/8)
				_line(ray*.65,ray,.17)
		"dusk":
			_arc(0,.35,.5,-PI,0,.2)
			_path([-1,.5,1,.5],.17)
			_path([-.55,.85,.55,.85],.17)
			for i in 3:
				var ray := Vector2.UP.rotated((i-1)*.9)
				_line(Vector2(0,.35)+ray*.78,Vector2(0,.35)+ray*1.2,.17)
		"moon":
			# Outer edge, then back along the edge of an overlapping circle.
			var crescent := PackedVector2Array()
			for i in 25:
				crescent.append(Vector2.from_angle(-.62+lerpf(.926,TAU-.926,i/24.0))*.9)
			for i in range(1,18):
				crescent.append(Vector2(.42,-.3)+Vector2.from_angle(-.62+lerpf(TAU-1.537,1.537,i/18.0))*.72)
			_fill(crescent)
		"mic":
			_line(Vector2(0,-.6),Vector2(0,.05),.62)
			_disc(0,-.6,.31)
			_disc(0,.05,.31)
			_arc(0,.05,.58,0,PI,.15)
			_path([0,.6,0,.92],.15)
			_path([-.42,.95,.42,.95],.15)
		"gear":
			for i in 8:
				var tooth := Vector2.UP.rotated(TAU*i/8)
				_line(tooth*.6,tooth,.3)
			_arc(0,0,.58,0,TAU,.36)
		"person":
			_disc(0,-.5,.4)
			_poly([-.75,1,-.62,.3,-.3,.05,.3,.05,.62,.3,.75,1])
		"round":
			_poly([-.3,1,-.3,-.35,-.12,-.95,.12,-.95,.3,-.35,.3,1])
			_path([-.42,.95,.42,.95],.16)
		"skis":
			_path([-.75,.95,.35,-.75,.65,-.95],.18)
			_path([-.2,1,.75,-.5,.98,-.65],.18)
		"poles":
			for side: float in [-1.0,1.0]:
				_line(Vector2(.62*side,-1),Vector2(-.5*side,.9),.15)
				_line(Vector2(-.5*side-.24,.62),Vector2(-.5*side+.24,.62),.13)
		"link":
			_disc(0,-.6,.33)
			for side: float in [-1.0,1.0]:
				_disc(.66*side,.6,.33)
				_line(Vector2(0,-.6),Vector2(.66*side,.6),.15)
		"medal":
			_poly([-.62,-1,-.2,-1,.2,-.25,-.2,-.25])
			_poly([.62,-1,.2,-1,-.2,-.25,.2,-.25])
			_arc(0,.38,.52,0,TAU,.17)
			_disc(0,.38,.28)
		"check": _path([-.75,.05,-.2,.6,.8,-.6],.3)
		"cross":
			_path([-.6,-.6,.6,.6],.28)
			_path([-.6,.6,.6,-.6],.28)
		"lock":
			_poly([-.6,-.1,.6,-.1,.6,.9,-.6,.9])
			_arc(0,-.1,.42,-PI,0,.2)
		"speaker":
			_poly([-.9,-.35,-.45,-.35,.05,-.85,.05,.85,-.45,.35,-.9,.35])
			_arc(.05,0,.45,-.9,.9,.16)
			_arc(.05,0,.85,-.9,.9,.16)


func _fill(outline_points: PackedVector2Array) -> void:
	for index in Geometry2D.triangulate_polygon(outline_points):
		_points.append(outline_points[index])


func _disc(x: float, y: float, r: float) -> void:
	for i in 40:
		_points.append(Vector2(x,y))
		_points.append(Vector2(x,y)+Vector2.from_angle(TAU*i/40)*r)
		_points.append(Vector2(x,y)+Vector2.from_angle(TAU*(i+1)/40)*r)


func _arc(x: float, y: float, r: float, from: float, to: float, thick: float, steps := 28) -> void:
	for i in steps:
		var a := Vector2.from_angle(lerpf(from,to,i/float(steps)))
		var b := Vector2.from_angle(lerpf(from,to,(i+1)/float(steps)))
		_quad(Vector2(x,y)+a*(r-thick*.5),Vector2(x,y)+a*(r+thick*.5),Vector2(x,y)+b*(r+thick*.5),Vector2(x,y)+b*(r-thick*.5))


func _line(a: Vector2, b: Vector2, thick: float) -> void:
	var side := (b-a).normalized().orthogonal()*thick*.5
	_quad(a-side,a+side,b+side,b-side)


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	_points.append_array([a,b,c,a,c,d])


func _path(flat: Array, thick: float) -> void:
	for i in range(0,flat.size()-2,2):
		_line(Vector2(flat[i],flat[i+1]),Vector2(flat[i+2],flat[i+3]),thick)
		if i:
			_disc(flat[i],flat[i+1],thick*.5)


func _poly(flat: Array) -> void:
	var corners := PackedVector2Array()
	for i in range(0,flat.size(),2):
		corners.append(Vector2(flat[i],flat[i+1]))
	_fill(corners)


## Where a point of the course lies in the unit box, north up.
static func on_map(progress: float, loop: bool) -> Vector2:
	return (CoursePath.point(progress,loop)-Vector2(5.5,56))/64


func _trail(loop: bool, thick: float) -> void:
	var step := 2.5
	for i in int(CoursePath.length(loop)/step):
		_line(on_map(i*step,loop),on_map((i+1)*step,loop),thick)
		_disc(on_map(i*step,loop).x,on_map(i*step,loop).y,thick*.5)


func _arrow(angle: float) -> void:
	_fill(Transform2D(angle,Vector2.ZERO)*PackedVector2Array([Vector2(1,0),Vector2(.1,-.8),Vector2(.1,-.27),
		Vector2(-.95,-.27),Vector2(-.95,.27),Vector2(.1,.27),Vector2(.1,.8)]))


static func zone(bpm: float) -> int:
	for i in ZONES.size():
		if bpm < ZONES[i][0]:
			return i
	return ZONES.size()-1
