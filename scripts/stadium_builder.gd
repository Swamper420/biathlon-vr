extends RefCounted
## Merges flat-shaded, vertex-colored parts and lettering into one mesh.
## The whole venue shares a single material, so floodlights and windows are
## vertex weights instead of extra draws.
const NAVY := Color("123452")
const BLUE := Color("1067b2")
const SNOW := Color("f5fcff")
const ORANGE := Color("ef641f")
const MINT := Color("22e6b3")

static var _shared: ShaderMaterial
static var _glyphs := {}
## Emission weights: x follows the windows and signs, y the floodlights.
var glow := Vector2.ZERO
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _glows := PackedVector2Array()


static func material() -> ShaderMaterial:
	if not _shared:
		_shared = ShaderMaterial.new()
		_shared.shader = preload("res://scripts/stadium_solid.gdshader")
	return _shared


## Corners run counter-clockwise seen from the front.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_face([a, c, b, a, d, c], (b - a).cross(c - a).normalized(), color.srgb_to_linear())


func _face(corners: PackedVector3Array, normal: Vector3, linear: Color) -> void:
	_points.append_array(corners)
	for i in corners.size():
		_normals.append(normal)
		_colors.append(linear)
		_glows.append(glow)


func box(size: Vector3, pos: Vector3, color: Color, rotation := Basis.IDENTITY) -> void:
	var linear := color.srgb_to_linear()
	var axes: Array[Vector3] = [rotation.x * size.x * .5, rotation.y * size.y * .5, rotation.z * size.z * .5]
	for i in 3:
		var n := axes[i]
		var u := axes[(i + 1) % 3]
		var v := axes[(i + 2) % 3]
		var out := n.normalized()
		_face([pos + n - u - v, pos + n + u + v, pos + n + u - v, pos + n - u - v, pos + n - u + v, pos + n + u + v], out, linear)
		_face([pos - n - u - v, pos - n + u + v, pos - n - u + v, pos - n - u - v, pos - n + u - v, pos - n + u + v], -out, linear)


## Square bar between two points. Its open ends are always inside a joint.
func beam(a: Vector3, b: Vector3, thickness: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < .9 else Vector3.RIGHT).normalized() * thickness * .5
	var v := axis.cross(u)
	var linear := color.srgb_to_linear()
	for side: Array in [[u, v], [v, -u], [-u, -v], [-v, u]]:
		var p: Vector3 = side[0] + side[1]
		var q: Vector3 = side[0] - side[1]
		_face([a + p, a + q, b + q, a + p, b + q, b + p], side[0].normalized(), linear)


## Box truss with zigzag bracing on all four faces.
func truss(a: Vector3, b: Vector3, width: float, bays: int, color: Color, thickness := .055) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < .9 else Vector3.RIGHT).normalized() * width * .5
	var v := axis.cross(u)
	var corners: Array[Vector3] = [u + v, u - v, -u - v, -u + v]
	for i in 4:
		beam(a + corners[i], b + corners[i], thickness, color)
		for bay in bays:
			var from := corners[i] if bay % 2 else corners[(i + 1) % 4]
			var to := corners[(i + 1) % 4] if bay % 2 else corners[i]
			beam(a.lerp(b, float(bay) / bays) + from, a.lerp(b, (bay + 1.0) / bays) + to, thickness * .6, color)


## Centered lettering facing +Z of the rotation. Geometry instead of Label3D
## keeps every sign in the venue inside the same draw.
func text(words: String, pos: Vector3, height: float, color: Color, rotation := Basis.IDENTITY) -> void:
	# Small lettering is only ever seen from afar and gets coarser curves.
	var coarse := height < .55
	var key := words + ("*" if coarse else "")
	if not _glyphs.has(key):
		var shape := TextMesh.new()
		shape.font = ThemeDB.fallback_font
		shape.text = words
		shape.depth = 0
		shape.font_size = 32
		shape.pixel_size = 1.0 / 32
		shape.curve_step = 9 if coarse else 2
		var arrays := shape.get_mesh_arrays()
		var outline := PackedVector3Array()
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			outline.append(arrays[Mesh.ARRAY_VERTEX][index])
		_glyphs[key] = outline
	var frame := Transform3D(rotation.scaled(Vector3.ONE * height), pos)
	_face(frame * (_glyphs[key] as PackedVector3Array), rotation.z, color.srgb_to_linear())


## A framed sign: board, border and lettering. Its face looks along +Z.
func sign_board(words: String, size: Vector2, pos: Vector3, back: Color, ink: Color, rotation := Basis.IDENTITY) -> void:
	box(Vector3(size.x, size.y, .08), pos, back, rotation)
	box(Vector3(size.x, size.y * .09, .1), pos - rotation.y * size.y * .46, ink, rotation)
	text(words, pos + rotation.z * .055, minf(size.y * .72, size.x * 1.35 / words.length()), ink, rotation)


func commit(parent: Node3D, shadows: bool, paint: Material = null) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _glows
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, paint if paint else material())
	var node := MeshInstance3D.new()
	node.mesh = mesh
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
