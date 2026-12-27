extends RefCounted
## Merges tinted parts with scanned materials and lettering into one mesh.
## The whole venue shares a single material, so floodlights and windows are
## vertex weights instead of extra draws.
const NAVY := Color("123452")
const BLUE := Color("1067b2")
const SNOW := Color("f5fcff")
const ORANGE := Color("ef641f")
const ICE := Color("d2eeff")

const Surfaces := preload("res://scripts/surfaces.gd")

static var _shared: ShaderMaterial
static var _glyphs := {}
## Emission weights: x follows the windows and signs, y the floodlights.
var glow := Vector2.ZERO
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _glows := PackedVector2Array()
var _layers := PackedVector2Array()
var _layer := Vector2.ZERO


static func material() -> ShaderMaterial:
	if not _shared:
		_shared = Surfaces.material(preload("res://scripts/stadium_solid.gdshader"))
	return _shared


## Remember the scanned material for this color and return its tint.
func _tint(color: Color) -> Color:
	var found := Surfaces.pick(color)
	_layer = Vector2(found[1] if glow.x < .9 else Surfaces.PAINT, 0)
	if is_equal_approx(glow.x, .8):
		_layer.x = Surfaces.GLASS # Lit rooms behind panes.
	return (found[0] if glow == Vector2.ZERO else color).srgb_to_linear()


## Corners run counter-clockwise seen from the front.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_face([a, c, b, a, d, c], (b - a).cross(c - a).normalized(), _tint(color))


## Single triangle with outward normal.
func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_face([a, c, b], (b - a).cross(c - a).normalized(), _tint(color))


func _face(corners: PackedVector3Array, normal: Vector3, linear: Color) -> void:
	_points.append_array(corners)
	for i in corners.size():
		_normals.append(normal)
		_colors.append(linear)
		_glows.append(glow)
		_layers.append(_layer)


func box(size: Vector3, pos: Vector3, color: Color, rotation := Basis.IDENTITY) -> void:
	var linear := _tint(color)
	if _layer.x == Surfaces.SNOW and size.x * size.z > 1.2 and size.y < 1 and size.y > .05:
		Surfaces.blanket(size, Transform3D(rotation, pos), _soft.bind(linear))
		return
	# Mats, lines and lettering lie where people walk, so no snow settles on them.
	_layer.y = 1.0 if size.y < .07 else 0.0
	var axes: Array[Vector3] = [rotation.x * size.x * .5, rotation.y * size.y * .5, rotation.z * size.z * .5]
	for i in 3:
		var n := axes[i]
		var u := axes[(i + 1) % 3]
		var v := axes[(i + 2) % 3]
		var out := n.normalized()
		_face([pos + n - u - v, pos + n + u + v, pos + n + u - v, pos + n - u - v, pos + n - u + v, pos + n + u + v], out, linear)
		_face([pos - n - u - v, pos - n + u + v, pos - n - u + v, pos - n - u - v, pos - n + u - v, pos - n + u + v], -out, linear)


func _soft(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, linear: Color) -> void:
	_points.append_array([a, c, b])
	_normals.append_array([na, nc, nb])
	for i in 3:
		_colors.append(linear)
		_glows.append(glow)
		_layers.append(_layer)


## Square bar between two points. Its open ends are always inside a joint.
func beam(a: Vector3, b: Vector3, thickness: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < .9 else Vector3.RIGHT).normalized() * thickness * .5
	var v := axis.cross(u)
	var linear := _tint(color)
	for side: Array in [[u, v], [v, -u], [-u, -v], [-v, u]]:
		var p: Vector3 = side[0] + side[1]
		var q: Vector3 = side[0] - side[1]
		_face([a + p, a + q, b + q, a + p, b + q, b + p], side[0].normalized(), linear)


## Smooth-normal tapered cylinder between two points (poles, steel columns, rails).
func cylinder(a: Vector3, b: Vector3, r_a: float, r_b: float, color: Color, sides := 6) -> void:
	var axis := (b - a).normalized()
	if axis.length_squared() < 1e-6:
		return
	var u := axis.cross(Vector3.UP if absf(axis.y) < .9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var linear := _tint(color)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var n0 := (u * cos(a0) + v * sin(a0)).normalized()
		var n1 := (u * cos(a1) + v * sin(a1)).normalized()
		var p0 := a + n0 * r_a
		var p1 := a + n1 * r_a
		var q0 := b + n0 * r_b
		var q1 := b + n1 * r_b
		_points.append_array([p0, p1, q1, p0, q1, q0])
		_normals.append_array([n0, n1, n1, n0, n1, n0])
		for _k in 6:
			_colors.append(linear)
			_glows.append(glow)
			_layers.append(_layer)


## Box with chamfered vertical corners so focal architecture catches light cleanly.
func beveled_box(size: Vector3, pos: Vector3, color: Color, rotation := Basis.IDENTITY, bevel := 0.08) -> void:
	var b := minf(bevel, minf(size.x, minf(size.y, size.z)) * 0.25)
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var linear := _tint(color)
	var pts: Array[Vector2] = [
		Vector2(hx, hz - b), Vector2(hx - b, hz), Vector2(-hx + b, hz), Vector2(-hx, hz - b),
		Vector2(-hx, -hz + b), Vector2(-hx + b, -hz), Vector2(hx - b, -hz), Vector2(hx, -hz + b),
	]
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	for p in pts:
		bot.append(pos + rotation * Vector3(p.x, -hy, p.y))
		top.append(pos + rotation * Vector3(p.x, hy, p.y))
	for i in 8:
		var j := (i + 1) % 8
		var edge_n := (top[i] - bot[i]).cross(bot[j] - bot[i]).normalized()
		_face([bot[i], bot[j], top[j], bot[i], top[j], top[i]], edge_n, linear)
	var up := rotation.y
	for i in range(1, 7):
		_face([top[0], top[i], top[i + 1]], up, linear)
		_face([bot[0], bot[i + 1], bot[i]], -up, linear)


## Sculpted parabolic Nordic arch rib spanning along local X, rising along +Y.
func arch(center: Vector3, span: float, height: float, thickness: float, color: Color, rotation := Basis.IDENTITY, segments := 10) -> void:
	var prev := Vector3.ZERO
	for i in segments + 1:
		var t := float(i) / segments
		var x := (t - 0.5) * span
		var y := height * (1.0 - pow(2.0 * t - 1.0, 2.0))
		var cur := center + rotation * Vector3(x, y, 0.0)
		if i > 0:
			cylinder(prev, cur, thickness * 0.5, thickness * 0.5, color, 6)
		prev = cur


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


## Crystalline hanging icicles along an eave line from a to b.
func icicle_row(a: Vector3, b: Vector3, count: int, max_len := 0.36) -> void:
	if count <= 0:
		return
	for i in count:
		var t := (i + 0.5) / float(count)
		var top := a.lerp(b, t)
		var length := max_len * (0.45 + 0.55 * absf(sin(i * 1.9 + top.x * 0.7 + top.z * 0.5)))
		cylinder(top, top - Vector3.UP * length, 0.036, 0.004, ICE, 4)


## Carved wooden or steel railing from a to b with evenly spaced balusters and optional snow cap.
func railing(a: Vector3, b: Vector3, height: float, posts: int, rail_col: Color, post_col: Color, snow_cap := true) -> void:
	var top_a := a + Vector3.UP * height
	var top_b := b + Vector3.UP * height
	beam(top_a, top_b, 0.09, rail_col)
	beam(a + Vector3.UP * 0.14, b + Vector3.UP * 0.14, 0.06, rail_col)
	if snow_cap:
		beam(top_a + Vector3.UP * 0.06, top_b + Vector3.UP * 0.06, 0.07, SNOW)
	for i in range(posts + 1):
		var t := float(i) / float(maxi(posts, 1))
		var base := a.lerp(b, t)
		beam(base, base + Vector3.UP * height, 0.065 if (i == 0 or i == posts) else 0.048, post_col)


## Recessed warm-glowing alpine mullioned window with frame, mullions, snow sill, and optional shutters.
## Faces +Z of rotation.
func mullioned_window(pos: Vector3, size: Vector2, frame_col: Color, glass_col: Color, shutter_col: Color, rotation := Basis.IDENTITY, with_shutters := true) -> void:
	var w := size.x
	var h := size.y
	# Outer timber frame
	box(Vector3(w + 0.16, h + 0.16, 0.14), pos, frame_col, rotation)
	# Glowing warm glass pane
	var prev_glow := glow
	glow = Vector2(.8, 0)
	box(Vector3(w - 0.06, h - 0.06, 0.16), pos + rotation.z * 0.01, glass_col, rotation)
	glow = prev_glow
	# Cross mullions
	box(Vector3(0.06, h, 0.20), pos + rotation.z * 0.02, frame_col, rotation)
	box(Vector3(w, 0.06, 0.20), pos + rotation.z * 0.02 + rotation.y * (h * 0.1), frame_col, rotation)
	# Snow-laden sill
	box(Vector3(w + 0.28, 0.11, 0.28), pos - rotation.y * (h * 0.5 + 0.06) + rotation.z * 0.08, SNOW, rotation)
	if with_shutters:
		for side in [-1, 1]:
			box(Vector3(w * 0.28, h + 0.04, 0.07), pos + rotation.x * (side * (w * 0.64 + 0.08)) + rotation.z * 0.06, shutter_col, rotation)


## Tyrolean overhanging pitched gable roof (ridge along local X, slopes along +/-Z)
## with exposed rafter tails, thick sculpted snow blanket, and hanging icicles.
func pitched_roof(eave_center: Vector3, span_x: float, half_z: float, rise: float, timber_col: Color, roof_col: Color, rotation := Basis.IDENTITY, with_icicles := true) -> void:
	var slope_len := sqrt(half_z * half_z + rise * rise)
	var pitch := atan2(rise, half_z)
	# Ridge beam & snow crest
	box(Vector3(span_x + 0.3, 0.26, 0.30), eave_center + rotation * Vector3(0, rise, 0), timber_col, rotation)
	box(Vector3(span_x + 0.35, 0.22, 0.44), eave_center + rotation * Vector3(0, rise + 0.22, 0), SNOW, rotation)
	for side in [-1, 1]:
		var slope_rot := rotation * Basis(Vector3.RIGHT, side * pitch)
		var mid := eave_center + rotation * Vector3(0, rise * 0.5, side * half_z * 0.5)
		# Timber soffit + dark roof decking + thick snow blanket
		box(Vector3(span_x, 0.14, slope_len), mid - slope_rot.y * 0.08, timber_col, slope_rot)
		box(Vector3(span_x + 0.08, 0.16, slope_len + 0.08), mid + slope_rot.y * 0.05, roof_col, slope_rot)
		box(Vector3(span_x + 0.22, 0.30, slope_len + 0.22), mid + slope_rot.y * 0.28, SNOW, slope_rot)
		# Exposed rafter tails along the eaves
		var rafters := maxi(4, int(span_x / 1.15))
		for r in range(rafters + 1):
			var rx := lerpf(-span_x * 0.46, span_x * 0.46, float(r) / float(rafters))
			box(Vector3(0.12, 0.16, 0.40), eave_center + rotation * Vector3(rx, -0.06, side * (half_z - 0.12)), timber_col, slope_rot)
		if with_icicles:
			var ea := eave_center + rotation * Vector3(-span_x * 0.48, -0.08, side * half_z)
			var eb := eave_center + rotation * Vector3(span_x * 0.48, -0.08, side * half_z)
			icicle_row(ea, eb, maxi(6, int(span_x * 1.3)), 0.34)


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
	_face(frame * (_glyphs[key] as PackedVector3Array), rotation.z, _tint(color))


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
	arrays[Mesh.ARRAY_TEX_UV2] = _layers
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, paint if paint else material())
	var node := MeshInstance3D.new()
	node.mesh = mesh
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
