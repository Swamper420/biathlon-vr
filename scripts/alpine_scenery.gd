extends RefCounted
## Static scenery uses one vertex-colored surface per layer and a shared tree mesh.
const SNOW := Color("f5fcff")
const BLUE := Color("144b80")
const WOOD := Color("743d30")
const TIMBER := Color("382735")
const GLASS := Color("ffbf64")
const CENTER := Vector3(0, 0, 22)
var rng := RandomNumberGenerator.new()
var surface := SurfaceTool.new()


func _init() -> void:
	rng.seed = 202612
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a).normalized()
	surface.set_normal(normal)
	surface.set_color(color.srgb_to_linear())
	surface.add_vertex(a)
	surface.add_vertex(c)
	surface.add_vertex(b)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(a, b, c, color)
	_tri(a, c, d, color)


func box(size: Vector3, pos: Vector3, color: Color, rotation := Basis.IDENTITY) -> void:
	var axes := [rotation.x * size.x * 0.5, rotation.y * size.y * 0.5, rotation.z * size.z * 0.5]
	for i in range(3):
		var u: Vector3 = axes[(i + 1) % 3]
		var v: Vector3 = axes[(i + 2) % 3]
		var n: Vector3 = axes[i]
		_quad(pos + n - u - v, pos + n + u - v, pos + n + u + v, pos + n - u + v, color)
		_quad(pos - n - u - v, pos - n - u + v, pos - n + u + v, pos - n + u - v, color)


func _mesh() -> ArrayMesh:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	surface.set_material(mat)
	var mesh := surface.commit()
	surface.clear()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return mesh


func _flush(parent: Node3D, shadows: bool) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _mesh()
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func _mountains(radius: float, height: float, rock: Color) -> void:
	# Two continuous ridgelines. Each ridge follows a broken skyline and
	# meanders as it descends, creating shaded gullies and snowy shoulders.
	const STEPS := 180
	var prev: Array[Vector3] = []
	var crests: Array[float] = []
	for i in range(STEPS):
		var a := TAU * i / STEPS + radius
		crests.append(height * (0.78 + 0.14 * sin(a * 7) + 0.13 * sin(a * 13) + 0.09 * cos(a * 19) + rng.randf_range(-0.1, 0.1)))
	for row in range(8):
		var t := row / 7.0
		var points: Array[Vector3] = []
		for i in range(STEPS):
			var angle := TAU * i / STEPS + sin(i * 0.42 + t * 4) * 0.012
			var distance := radius + height * (t * 0.82 + sin(i * 0.5) * 0.065 + rng.randf_range(-0.05, 0.05))
			var y := crests[i]*t + rng.randf_range(-0.05, 0.05) * height - 5
			points.append(CENTER + Vector3(sin(angle) * distance, y, -cos(angle) * distance))
		if row > 0:
			for i in range(STEPS):
				_facet(prev[i - 1], points[i - 1], points[i], rock, t)
				_facet(prev[i - 1], points[i], prev[i], rock, t)
		prev = points


func _facet(a: Vector3, b: Vector3, c: Vector3, rock: Color, t: float) -> void:
	var n := (b - a).cross(c - a).normalized()
	var color := rock.lerp(Color("92b2cf"), t * 0.36)
	if absf(n.y) + t * 0.38 > 0.85 or t > 0.98:
		color = Color("c4d9ea").lerp(SNOW, t)
	_tri(a, c, b, color)


func _tree(branches: int) -> ArrayMesh:
	box(Vector3(0.046, 0.42, 0.046), Vector3.UP * 0.21, Color("422b29"))
	for layer in range(5):
		var y := 0.13 + layer * 0.155
		var width := 0.21 - layer * 0.028
		var leaves: Array[Vector3] = []
		for i in range(branches):
			var a := i * TAU / branches + layer * 0.49
			var r: float = width * (1 if i % 2 else 0.56) * rng.randf_range(0.88, 1.08)
			leaves.append(Vector3(cos(a) * r, y - 0.34 * r + rng.randf_range(-0.02, 0.02), sin(a) * r))
		var tip := Vector3.UP * (y + 0.29)
		for i in range(branches):
			var a := leaves[i]
			var b := leaves[i - 1]
			var snow := 0.09 + 0.012 * layer
			var u := a.lerp(tip, snow) + Vector3.UP * 0.026
			var v := b.lerp(tip, snow) + Vector3.UP * 0.026
			_quad(a, b, v, u, Color("09403f").lerp(Color("287067"), layer * 0.15))
			_tri(u, v, tip, Color("bfd8e8").lerp(SNOW, layer * 0.23))
			if layer == 0:
				_tri(b, a, Vector3.UP * y, Color("103747"))
	return _mesh()


func _forest(parent: Node3D) -> void:
	# Keep separate groves so frustum and cascade culling can reject whole
	# sectors. Trees beyond the stadium also use a lighter crown mesh.
	var groves := {}
	var near := _tree(10)
	var far := _tree(6)
	for i in range(380):
		var pos := Vector3(rng.randf_range(-85, 85), 0, rng.randf_range(-81, 123))
		if absf(pos.x)<23 and pos.z >= -56 and pos.z < 41:
			continue
		if pos.z > -22 and pos.z < 10 and absf(pos.x)<49:
			continue
		if absf(pos.distance_to(Vector3(0, 0, 47.79)) - 39.79)<9:
			continue
		var h := rng.randf_range(3.2, 13)
		var w := h * rng.randf_range(0.72, 1.25)
		var cell := Vector2i(floori(pos.x / 44), floori((pos.z - 22) / 51))
		if not groves.has(cell):
			groves[cell] = []
		groves[cell].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w)), pos))
	for cell: Vector2i in groves:
		var outer := cell.x < -1 or cell.x > 0 or cell.y < -1
		_grove(parent, groves[cell], far if outer else near, outer)


func _grove(parent: Node3D, trees: Array, tree: Mesh, distant: bool) -> void:
	var forest := MultiMesh.new()
	forest.transform_format = MultiMesh.TRANSFORM_3D
	forest.mesh = tree
	forest.instance_count = trees.size()
	for i in range(trees.size()):
		forest.set_instance_transform(i, trees[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = forest
	if distant:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func _chalet(p: Vector3) -> void:
	box(Vector3(11, 5.6, 9), p + Vector3.UP * 2.8, WOOD)
	box(Vector3(11.25, 1.1, 9.25), p + Vector3.UP * 0.55, Color("55627a"))
	for side in [-1, 1]:
		var apex := p + Vector3(5.5 * side, 7.92, 0)
		var a := p + Vector3(5.5 * side, 5.60, 4.5 * side)
		var b := p + Vector3(5.5 * side, 5.60, -4.5 * side)
		_tri(a, b, apex, WOOD)
		for j in range(-2, 3):
			var h := 2.45 - absf(j) * 0.66
			box(Vector3(0.13, h, 0.12), p + Vector3(5.52 * side, 5.48 + h / 2, j * 1.16), TIMBER)
		for j in range(-6, 7):
			box(Vector3(0.09, 0.79, 0.09), p + Vector3(5.83 * side, 3.54, j * 0.69), WOOD)
		box(Vector3(0.19, 0.14, 8.58), p + Vector3(5.83 * side, 3.95, 0), TIMBER)
		box(Vector3(0.19, 0.09, 8.58), p + Vector3(5.83 * side, 4.05, 0), SNOW)
	box(Vector3(11.8, 0.24, 10.6), p + Vector3.UP * 3.13, TIMBER)
	for side in [-1, 1]:
		var rot := Basis(Vector3.RIGHT, side * 0.51)
		var edge := p + Vector3(0, 6.45, side * 2.6)
		box(Vector3(13.4, 0.38, 6.2), edge, TIMBER, rot)
		box(Vector3(13.6, 0.38, 6.25), edge + Vector3.UP * 0.36, SNOW, rot)
		for i in range(-2, 3):
			for y in [1.9, 4.4]:
				for face in [0, 1]:
					var basis := Basis(Vector3.UP, side * PI / 2 if face else (PI if side < 0 else 0.0))
					var center := p + basis * Vector3(i * 1.72, y, 5.53 if face else 4.53)
					box(Vector3(1.34, 1.51, 0.12), center, TIMBER, basis)
					box(Vector3(1.13, 1.28, 0.14), center, GLASS, basis)
					box(Vector3(0.08, 1.35, 0.18), center, TIMBER, basis)
					box(Vector3(1.46, 0.13, 0.28), center - Vector3.UP * 0.72, SNOW, basis)
	box(Vector3(1, 3.8, 1), p + Vector3(3, 6.5, -1.7), WOOD)
	box(Vector3(1.2, 0.3, 1.2), p + Vector3(3, 8.43, -1.7), SNOW)


func _pennant(origin: Vector3, tangent: Vector3, accent: Color) -> void:
	var basis := Basis(tangent, Vector3.UP, tangent.cross(Vector3.UP))
	box(Vector3(0.065, 3.94, 0.065), origin + Vector3.UP * 1.97, TIMBER)
	var p := origin + Vector3.UP * 3.91
	var outer := p + basis * Vector3(0.0, -0.13, -0.84)
	var bottom := p - Vector3.UP * 2.43
	var tip := outer - Vector3.UP * 2.04
	_quad(bottom, tip, outer, p, accent)
	_quad(p, outer, tip, bottom, accent)
	for i in range(3):
		var a := p - Vector3.UP * (0.39 + i * 0.27)
		var b := outer - Vector3.UP * (0.65 + i * 0.27)
		var dy := Vector3.UP * 0.12
		var forward := tangent * 0.01
		_quad(a + forward, b + forward, b + dy + forward, a + dy + forward, SNOW)
		_quad(a - forward, a + dy - forward, b + dy - forward, b - forward, SNOW)


func _banks(course: Node3D) -> void:
	for i in [19, 26, 33, 40, 47, 54, 196, 203, 210, 217, 224, 231]:
		_pennant(course.track_position(i, -6.7), course.track_direction(i), BLUE if i % 2 else Color("ef5724"))
	for i in range(25, 226):
		for side in [-1, 1]:
			var p: Vector3 = course.track_position(i, 5.05 * side)
			var q: Vector3 = course.track_position(i + 1, 5.05 * side)
			var u: Vector3 = course.track_position(i, 5.9 * side) + Vector3.UP * (0.39 + 0.12 * sin(i * 0.62))
			var v: Vector3 = course.track_position(i + 1, 5.9 * side) + Vector3.UP * (0.39 + 0.12 * sin((i + 1) * 0.62))
			var a: Vector3 = course.track_position(i, 7.8 * side)
			var b: Vector3 = course.track_position(i + 1, 7.8 * side)
			a.y *= .68
			b.y *= .68
			if side == 1:
				_quad(p, u, v, q, Color("c2d6e8"))
				_quad(u, a, b, v, SNOW)
			else:
				_quad(p, q, v, u, SNOW)
				_quad(u, v, b, a, Color("dae9fa"))
			if i % 4 == 0:
				box(Vector3(0.085, 1.26, 0.085), u + Vector3.UP * 0.25, BLUE)
				box(Vector3(0.09, 0.23, 0.09), u + Vector3.UP * 0.83, Color("fc5228"))
			if side == -1 and (i < 59 or i > 190):
				var t := (q - p).normalized()
				box(Vector3(1.05, 0.67, 0.09), u + t * 0.5 + Vector3.UP * 0.27, BLUE if i % 8<6 else Color("11b4c6"), Basis(t, Vector3.UP, t.cross(Vector3.UP)))


func build(course: Node3D) -> void:
	_chalet(Vector3(34, 0, -5))
	_chalet(Vector3(-33, 0, -9))
	_banks(course)
	_flush(course, true)
	_mountains(123, 115, Color("536585"))
	_mountains(91, 44, Color("274664"))
	_flush(course, false)
	_forest(course)
