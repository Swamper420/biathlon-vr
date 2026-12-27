extends RefCounted
## The valley around the course: land, sculpted Dolomite peaks, lush alpine forest,
## Tyrolean chalets, granite outcrops, trail fences, and lamps.
## Everything static is merged into a few vertex-colored surfaces, trees share
## multi-species organic meshes, and look() relights all of it for a weather preset.
const SNOW := Color("f5fcff")
const BLUE := Color("144b80")
const WOOD := Color("7c452d")
const TIMBER := Color("3b2621")
const ROCK := Color("4b566a")
## Zero alpha: lit from inside after dark, see prop.gdshader.
const GLASS := Color(1, 0.749, 0.392, 0)
const LAMP := Color(1, 0.88, 0.66, 0)
const SECTORS := 8
## Most trees drawn as full meshes, and as shadow cards.
const NEAR := 40
const SHADES := 160
const SHADE_REACH := 58.0
## Ground the venue stands on, as x, z and radius. Nothing grows there.
const SITES: Array[Vector3] = [
	Vector3(-28, 21, 9), Vector3(-17, 21, 8), Vector3(-6, 21, 9), Vector3(13, 36, 8), Vector3(27, 36, 8),
	Vector3(22, -6, 8), Vector3(-22, -6, 8), Vector3(-66, 20, 8), Vector3(-59, 6, 8), Vector3(-21, -20, 5),
	Vector3(20, 17, 12), Vector3(18, -47, 3), Vector3(-18, -47, 3),
]
const MAP_SIZE := 1024
const MAP_RECT := Rect2(-110, -70, 220, 220)

const Surfaces := preload("res://scripts/surfaces.gd")
var rng := RandomNumberGenerator.new()
var surface := SurfaceTool.new()
var land := preload("res://scripts/alpine_terrain.gd").new()
var _snow := ShaderMaterial.new()
var _prop := ShaderMaterial.new()
var _glow := ShaderMaterial.new()
var _valley := ShaderMaterial.new()
var _map_marks := ShaderMaterial.new()
var _map: SubViewport
var _halos: MultiMeshInstance3D
var _groves: Array[MultiMeshInstance3D] = []
var _near: Array[MultiMeshInstance3D] = []
var _shade: MultiMeshInstance3D
var _views := ShaderMaterial.new()
var _casting := ShaderMaterial.new()
var _leaves := ShaderMaterial.new()
## [transform, custom data of the mesh, kind, near the course] for each tree.
var _forest_data: Array = []
var _seen := Vector3.INF
var _budget := NEAR
var _lamps: Array[Vector3] = []
var _trees: Array[Vector4] = []
var _taken := {}


func _init() -> void:
	rng.seed = 202612
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_snow.shader = preload("res://scripts/snow.gdshader")
	_prop.shader = preload("res://scripts/prop.gdshader")
	Surfaces.fill(_prop)
	_glow.shader = preload("res://scripts/halo.gdshader")
	_map_marks.shader = preload("res://scripts/land_map.gdshader")


func _dress(color: Color) -> Color:
	if color.a < .5:
		surface.set_uv(Vector2.ZERO)
		return color.srgb_to_linear()
	var found := Surfaces.pick(color)
	surface.set_uv(Vector2(found[1], 0))
	return Color(found[0].srgb_to_linear(), 1)


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a).normalized()
	surface.set_color(_dress(color))
	surface.set_normal(normal)
	surface.add_vertex(a)
	surface.add_vertex(c)
	surface.add_vertex(b)


## One tint across the triangle, set by _dress() before.
func _soft(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	surface.set_normal(na)
	surface.add_vertex(a)
	surface.set_normal(nc)
	surface.add_vertex(c)
	surface.set_normal(nb)
	surface.add_vertex(b)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(a, b, c, color)
	_tri(a, c, d, color)


func box(size: Vector3, pos: Vector3, color: Color, rotation := Basis.IDENTITY) -> void:
	if color == SNOW and size.x * size.z > .35 and size.y > .05:
		surface.set_color(_dress(color))
		Surfaces.blanket(size, Transform3D(rotation, pos), _soft)
		return
	var axes := [rotation.x * size.x * 0.5, rotation.y * size.y * 0.5, rotation.z * size.z * 0.5]
	for i in range(3):
		var u: Vector3 = axes[(i + 1) % 3]
		var v: Vector3 = axes[(i + 2) % 3]
		var n: Vector3 = axes[i]
		_quad(pos + n - u - v, pos + n + u - v, pos + n + u + v, pos + n - u + v, color)
		_quad(pos - n - u - v, pos - n - u + v, pos - n + u + v, pos - n + u - v, color)


func _mesh(material: Material) -> ArrayMesh:
	surface.set_material(material)
	var mesh := surface.commit()
	surface.clear()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return mesh


func _limb(from: Vector3, to: Vector3, start: float, end: float, color: Color, sides: int) -> void:
	var dir := (to - from).normalized()
	if dir.length_squared() < 1e-6:
		return
	sides = maxi(sides, 8)
	var basis := Basis(Quaternion(Vector3.UP, dir))
	surface.set_color(_dress(color))
	for i in range(sides):
		var u := basis * Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var v := basis * Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		_soft(from + v * start, from + u * start, to + u * end, v, u, u)
		_soft(from + v * start, to + u * end, to + v * end, v, u, v)


func _place(x: float, z: float, room: float) -> bool:
	# Trees keep clear of each other and of everything a racer has to see.
	if maxf(absf(x) - 25, maxf(-61 - z, z - 8)) < 0 or maxf(absf(x) - 49, maxf(-24 - z, z - 10)) < 0:
		return false
	if maxf(absf(x) - 37, maxf(-z, z - 27)) < 0 or maxf(absf(x - 20) - 18, maxf(-z, z - 43)) < 0:
		return false
	if absf(CoursePath.nearest(x, z).y) < 6.9 + room * 0.5:
		return false
	if Vector2(x, z).distance_to(land.POND) < land.POND_RADIUS + 2.5:
		return false
	for site in SITES:
		if Vector2(x - site.x, z - site.y).length() < site.z:
			return false
	var cell := Vector2i(floori(x / 2.4), floori(z / 2.4))
	for i in range(-1, 2):
		for j in range(-1, 2):
			var other: Vector2 = _taken.get(cell + Vector2i(i, j), Vector2(INF, INF))
			if other.distance_squared_to(Vector2(x, z)) < room * room:
				return false
	_taken[cell] = Vector2(x, z)
	return true


func _forest(parent: Node3D) -> void:
	# Both climbs run through dense forest. At the summit the trees step back
	# for the view, and the descent is open meadow with birches and saplings.
	for i in range(2900):
		var at := rng.randf() * CoursePath.LAP
		var inside := rng.randf() < 0.36
		var off := 6.9 + 27 * pow(rng.randf(), 1.5) * (0.72 if inside else 1.0)
		var climb := smoothstep(32, 48, at) * (1 - smoothstep(188, 202, at)) * (1 - 0.75 * smoothstep(84, 92, at) * (1 - smoothstep(104, 112, at)))
		var descent := smoothstep(228, 246, at) * (1 - 0.6 * smoothstep(312, 330, at))
		var density := maxf(climb, descent * (0.05 if inside else 0.34))
		if not inside:
			density = maxf(density, 0.16 * smoothstep(196, 208, at) * smoothstep(10, 20, off))
		if rng.randf() > density:
			continue
		var ahead := CoursePath.direction(at)
		var spot := CoursePath.point(at) + Vector2(-ahead.y, ahead.x) * (off if inside else -off)
		var x := spot.x
		var z := spot.y
		var pick := rng.randf()
		var tall := rng.randf_range(5.5, 13.5) * lerpf(0.72, 1, smoothstep(7, 14, off))
		var kind := 0
		if pick < 0.17:
			kind = 2
			tall = rng.randf_range(1.2, 3.4)
		elif pick < 0.62:
			kind = 1
			tall *= 1.12
		if descent > 0.3 and rng.randf() < 0.34:
			kind = 3
			tall = rng.randf_range(7.0, 12.0)
		if _place(x, z, clampf(tall * 0.24, 1, 2.35)):
			_plant(kind, x, z, land.height(x, z), tall)
	# Beyond the course every tree is a real one, measured by LiDAR.
	var survey: Image = preload("res://assets/valley/trees.res")
	var data := survey.get_data().to_float32_array()
	for i in range(0, data.size(), 4):
		var x := data[i]
		var z := data[i + 1]
		var tall := data[i + 2]
		if tall <= 0:
			break
		var r := Vector2(x, z - land.CENTER.z).length()
		if r < 70 or (r < 150 and not _place(x, z, 2.0)):
			continue
		var pick := rng.randf()
		var kind := 2 if tall < 7 else (0 if pick < .4 else (1 if pick < .93 else 3))
		_plant(kind, x, z, land.height(x, z) if r < 206 else data[i + 3], minf(tall * 1.05, 31))
	_build_forest(parent)


func _plant(kind: int, x: float, z: float, y: float, tall: float) -> void:
	var girth := tall * rng.randf_range(0.86, 1.24)
	var lamp := 0.0
	var near := Vector2(x, z - land.CENTER.z).length() < 170
	if near:
		for post in _lamps:
			lamp = maxf(lamp, 1 - Vector2(x - post.x, z - post.z).length() / 13)
		_trees.append(Vector4(x, z, tall, girth * ([0.18, 0.15, 0.22, 0.07] as Array[float])[kind]))
	var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(girth, tall, girth))
	# Trees by the trail lost part of their snow to wind and passing skiers.
	_forest_data.append([Transform3D(basis, Vector3(x, y - 0.1, z)), Color(rng.randf_range(0.30, 0.72), rng.randf(), tall, lamp), kind, near])


## Three layers share one list of trees: distant cards for all, shadow cards and
## meshes only around the player. follow() keeps the last two filled.
func _build_forest(parent: Node3D) -> void:
	_leaves.shader = preload("res://scripts/tree.gdshader")
	_leaves.set_shader_parameter("branch_color", preload("res://assets/trees/branch_color.png"))
	_leaves.set_shader_parameter("branch_shape", preload("res://assets/trees/branch_shape.png"))
	for paint: ShaderMaterial in [_views, _casting]:
		paint.shader = preload("res://scripts/tree_far.gdshader")
		paint.set_shader_parameter("views_color", preload("res://assets/trees/views_color.png"))
		paint.set_shader_parameter("views_shape", preload("res://assets/trees/views_shape.png"))
		paint.set_shader_parameter("sunlight", preload("res://assets/valley/sun.png"))
	_casting.set_shader_parameter("cast", true)
	var card := _card(2, 0)
	var far_card := _card(1, 1)
	var sectors := {}
	for tree: Array in _forest_data:
		var at: Vector3 = tree[0].origin
		var out := Vector2(at.x, at.z - land.CENTER.z)
		var ring := 0 if tree[3] else (1 if out.length() < 700 else 2)
		var key := Vector2i(int(fposmod(out.angle() / TAU, 1) * SECTORS), ring)
		if not sectors.has(key):
			sectors[key] = []
		sectors[key].append(tree)
	for key: Vector2i in sectors:
		# Nearest first, so that the ones behind are mostly rejected before they are shaded.
		sectors[key].sort_custom(func(a: Array, b: Array) -> bool:
			return Vector2(a[0].origin.x, a[0].origin.z - land.CENTER.z).length_squared() < Vector2(b[0].origin.x, b[0].origin.z - land.CENTER.z).length_squared())
		var node := _batch(parent, far_card if key.y == 2 else card, _views, sectors[key].size())
		for i in sectors[key].size():
			var tree: Array = sectors[key][i]
			node.multimesh.set_instance_transform(i, tree[0])
			node.multimesh.set_instance_custom_data(i, Color(tree[1].r, tree[1].g, tree[2], tree[1].a))
		node.extra_cull_margin = 8
		if key.y == 2:
			_groves.append(node)
	for kind in 4:
		_near.append(_batch(parent, load("res://assets/trees/tree_%d.res" % kind), _leaves, NEAR))
	_shade = _batch(parent, card, _casting, SHADES)
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_forest_data = _forest_data.filter(func(tree: Array) -> bool: return tree[3])


## A strip as wide as a baked cell. The shader narrows each row to the outline of the tree.
static func _card(rows: int, far: float) -> ArrayMesh:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rows + 1:
		var v := row / float(rows)
		for u in 2:
			strip.set_normal(Vector3.BACK)
			strip.set_uv(Vector2(u, v))
			strip.add_vertex(Vector3((u - .5) * .52, 1.025 - v * 1.04, far))
	for row in rows:
		for k: int in [0, 1, 2, 1, 3, 2]:
			strip.add_index(row * 2 + k)
	return strip.commit()


func _batch(parent: Node3D, mesh: Mesh, material: Material, count: int) -> MultiMeshInstance3D:
	var forest := MultiMesh.new()
	forest.transform_format = MultiMesh.TRANSFORM_3D
	forest.use_custom_data = true
	forest.mesh = mesh
	forest.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = forest
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


## Give the nearest trees their full meshes. Cheap enough to call every frame: it only works
## after a few metres of movement.
func follow(eye: Vector3, force := false) -> void:
	if not force and Vector2(eye.x - _seen.x, eye.z - _seen.z).length_squared() < 4:
		return
	_seen = eye
	var close := []
	for tree: Array in _forest_data:
		var at: Vector3 = tree[0].origin
		var d := Vector2(at.x - eye.x, at.z - eye.z).length_squared()
		if d < SHADE_REACH * SHADE_REACH:
			close.append([d, tree])
	close.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var budget := _budget
	# Whatever does not fit in the budget has to stay a card.
	var reach := 34.0 if _budget == NEAR else 20.0
	if close.size() > budget:
		reach = minf(reach, sqrt(close[budget][0]) - 2.2)
	_views.set_shader_parameter("near_end", maxf(reach - 2, 6))
	var filled := [0, 0, 0, 0]
	var shades := 0
	for entry: Array in close:
		var tree: Array = entry[1]
		if entry[0] < (reach + 2) * (reach + 2) and budget > 0:
			budget -= 1
			var batch := _near[tree[2]].multimesh
			batch.set_instance_transform(filled[tree[2]], tree[0])
			batch.set_instance_custom_data(filled[tree[2]], tree[1])
			filled[tree[2]] += 1
		if shades < SHADES:
			_shade.multimesh.set_instance_transform(shades, tree[0])
			_shade.multimesh.set_instance_custom_data(shades, Color(0, 0, tree[2], 0))
			shades += 1
	for kind in 4:
		_near[kind].multimesh.visible_instance_count = filled[kind]
	_shade.multimesh.visible_instance_count = shades


## The real valley from 200 m out, in eight sectors so that the ones behind the player are culled.
func _build_valley(parent: Node3D) -> void:
	_valley.shader = preload("res://scripts/valley.gdshader")
	_valley.set_shader_parameter("relief", preload("res://assets/valley/relief.png"))
	_valley.set_shader_parameter("cover", preload("res://assets/valley/cover.png"))
	_valley.set_shader_parameter("sunlight", preload("res://assets/valley/sun.png"))
	_valley.set_shader_parameter("rock", preload("res://assets/valley/rock.jpg"))
	for i in 8:
		var node := MeshInstance3D.new()
		node.mesh = load("res://assets/valley/far_%d.res" % i)
		node.material_override = _valley
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Drawn last, behind everything else.
		node.sorting_offset = -9000
		parent.add_child(node)


## A boulder: a lumpy ball with broken faces, sunk a little into the snow.
func _rock(at: Vector3, size: float) -> void:
	var grain := FastNoiseLite.new()
	grain.seed = hash(at)
	grain.frequency = 1.1
	grain.fractal_octaves = 3
	var turn := Basis(Vector3.UP, fposmod(at.x * 7.3 + at.z, TAU))
	var stretch := Vector3(1.12, .78, .92)
	var point := func(i: int, j: int) -> Vector3:
		var tilt := PI * clampf(j / 8.0, .02, .98)
		var spin := TAU * (i % 12) / 12
		var out := Vector3(sin(tilt) * cos(spin), cos(tilt), sin(tilt) * sin(spin))
		# Rounding the distance to a few planes breaks the ball into faces.
		var cut := 1.0
		for k in 7:
			var face := Vector3(sin(k * 2.4 + grain.seed % 7), sin(k * 1.7 + 1.0) * .8, cos(k * 2.4)).normalized()
			cut = minf(cut, .74 / maxf(out.dot(face), .01))
		return at + turn * (out * stretch * size * (cut + .22 * grain.get_noise_3dv(out * 1.4)))
	surface.set_color(_dress(ROCK))
	for j in 8:
		for i in 12:
			var corners: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for k: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
				corners.append(point.call(k.x, k.y))
				var along: Vector3 = point.call(k.x + 1, k.y) - point.call(k.x + 11, k.y)
				var down: Vector3 = point.call(k.x, mini(k.y + 1, 8)) - point.call(k.x, maxi(k.y - 1, 0))
				normals.append(along.cross(down).normalized())
			_soft(corners[0], corners[1], corners[2], normals[0], normals[1], normals[2])
			_soft(corners[0], corners[2], corners[3], normals[0], normals[2], normals[3])


func _log(from: Vector3, to: Vector3, radius: float) -> void:
	_limb(from, to, radius, radius * 0.72, Color("4d3a38"), 7)
	var across := (to - from).cross(Vector3.UP).normalized()
	var lift := Vector3.UP * radius
	_quad(from - across * radius * 0.7 + lift * 0.75, to - across * radius * 0.5 + lift * 0.55,
		to + lift * 1.05, from + lift * 1.35, SNOW)
	_quad(from + lift * 1.35, to + lift * 1.05, to + across * radius * 0.5 + lift * 0.55,
		from + across * radius * 0.7 + lift * 0.75, SNOW)
	for i in range(7):
		var ring := Basis(Quaternion(Vector3.UP, (to - from).normalized()))
		var u := ring * Vector3(cos(TAU * i / 7), 0, sin(TAU * i / 7)) * radius
		var v := ring * Vector3(cos(TAU * (i + 1) / 7), 0, sin(TAU * (i + 1) / 7)) * radius
		_tri(from, from + v, from + u, Color("c69a6b"))


## Rustic Tyrolean split-rail wooden alpine trail fence with snow-capped top rails.
func _fence(course: BiathlonCourse, start_at: float, end_at: float, lateral: float) -> void:
	var step := 2.8
	var count := int((end_at - start_at) / step)
	var prev_post := Vector3.ZERO
	for i in range(count + 1):
		var at := start_at + i * step
		var foot := _on_land(course, at, lateral)
		var post_top := foot + Vector3.UP * 1.06
		_limb(foot - Vector3.UP * 0.15, post_top, 0.068, 0.056, TIMBER, 5)
		# Small snow cap atop each fence post.
		box(Vector3(0.14, 0.06, 0.14), post_top + Vector3.UP * 0.03, SNOW)
		if i > 0:
			for h: float in [0.46, 0.86]:
				var a := prev_post + Vector3.UP * h
				var b := foot + Vector3.UP * h
				_limb(a, b, 0.044, 0.042, WOOD, 5)
				if h > 0.7:
					_limb(a + Vector3.UP * 0.045, b + Vector3.UP * 0.045, 0.034, 0.034, SNOW, 4)
		prev_post = foot


func _on_land(course: BiathlonCourse, at: float, lateral: float) -> Vector3:
	var p := course.track_position(at, lateral)
	p.y = land.height(p.x, p.z)
	return p


func _trailside(course: BiathlonCourse) -> void:
	# Alpine granite boulders & rock outcrops in the forest, more rock near the summit.
	for spot: Vector3 in [
		Vector3(43, -9.2, 0.95), Vector3(45, -10.4, 0.60), Vector3(62, 9.4, 0.85), Vector3(83, -9.0, 1.30),
		Vector3(85, -10.8, 0.75), Vector3(96, 8.6, 1.15), Vector3(99, 9.4, 0.72), Vector3(118, -10.2, 1.55),
		Vector3(121, -8.9, 0.75), Vector3(143, 9.6, 1.35), Vector3(166, -9.4, 0.95), Vector3(187, -9.8, 1.25),
		Vector3(200, -11.0, 1.95), Vector3(224, -9.8, 1.65), Vector3(227, -11.6, 2.35), Vector3(230, -9.0, 0.65),
		Vector3(251, 9.4, 1.45), Vector3(254, 11.2, 0.85), Vector3(276, -10.5, 1.15), Vector3(296, 10.5, 0.95),
		Vector3(322, -9.6, 0.85), Vector3(198, 9.8, 1.45), Vector3(218, 10.2, 1.20)
	]:
		_rock(_on_land(course, spot.x, spot.y), spot.z)
	for spot: Vector4 in [
		Vector4(52, -8.4, 56, -9.6), Vector4(72, 8.6, 74, 11.6), Vector4(125, -8.6, 130, -8.9),
		Vector4(152, 8.8, 155, 10.2), Vector4(175, -8.6, 180, -8.9), Vector4(283, -9.0, 286, -11.0)
	]:
		_log(_on_land(course, spot.x, spot.y) + Vector3.UP * 0.22, _on_land(course, spot.z, spot.w) + Vector3.UP * 0.3, 0.27)

	# Scenic wooden alpine split-rail fences along open meadow & summit curves (well clear of track).
	_fence(course, 196.0, 224.0, -7.8)
	_fence(course, 240.0, 272.0, -7.8)
	_fence(course, 288.0, 310.0, 7.8)

	# The high point: a stone cairn, an alpine timber bench facing the valley and a wooden trail signpost.
	var cairn := _on_land(course, 211, -8.6)
	for i in range(5):
		_rock(cairn + Vector3(0.05 * (i % 2), 0.28 + i * 0.42, 0), 0.62 - i * 0.1)
	var tangent := course.track_direction(206)
	var facing := Basis(tangent, Vector3.UP, tangent.cross(Vector3.UP))
	var bench := _on_land(course, 206, -7.6)
	box(Vector3(2.2, 0.09, 0.45), bench + Vector3.UP * 0.5, WOOD, facing)
	box(Vector3(2.2, 0.08, 0.40), bench + Vector3.UP * 0.58, SNOW, facing)
	for side in [-0.85, 0.85]:
		box(Vector3(0.12, 0.6, 0.4), bench + tangent * side + Vector3.UP * 0.2, TIMBER, facing)
	var sign := _on_land(course, 215, -7.2)
	_limb(sign - Vector3.UP * 0.1, sign + Vector3.UP * 2.75, 0.08, 0.065, TIMBER, 6)
	for i in range(3):
		var turn := Basis(Vector3.UP, 0.5 + i * 1.15)
		box(Vector3(1.08, 0.20, 0.05), sign + Vector3.UP * (2.45 - i * 0.29) + turn.x * 0.36, ([BLUE, Color("ef5724"), WOOD] as Array[Color])[i], turn)
		box(Vector3(1.10, 0.04, 0.07), sign + Vector3.UP * (2.57 - i * 0.29) + turn.x * 0.36, SNOW, turn)

	# A rustic Tyrolean fisherman's hut on the shore of the frozen pond.
	var hut := Vector3(land.POND.x + 11.8, 0, land.POND.y + 3)
	hut.y = land.height(hut.x, hut.z) - 0.2
	var yaw := Basis(Vector3.UP, 0.4)
	box(Vector3(3.55, 0.55, 2.95), hut + Vector3.UP * 0.25, Color("5a6578"), yaw)
	box(Vector3(3.4, 2.4, 2.8), hut + Vector3.UP * 1.35, WOOD, yaw)
	for side in [-1, 1]:
		var pitch := yaw * Basis(Vector3.RIGHT, side * 0.62)
		box(Vector3(4.3, 0.16, 2.45), hut + yaw * Vector3(0, 2.95, side * 0.88), TIMBER, pitch)
		box(Vector3(4.4, 0.28, 2.52), hut + yaw * Vector3(0, 3.16, side * 0.88), SNOW, pitch)
	box(Vector3(0.12, 0.95, 0.95), hut + yaw * Vector3(-1.72, 1.50, 0.4), TIMBER, yaw)
	box(Vector3(0.14, 0.78, 0.78), hut + yaw * Vector3(-1.74, 1.50, 0.4), GLASS, yaw)
	for i in range(5):
		_log(hut + yaw * Vector3(-1.1 + 0.02 * i, 0.4 + 0.3 * (i / 3), -1.75 - 0.32 * (i % 3)), hut + yaw * Vector3(1.1, 0.4 + 0.3 * (i / 3), -1.75 - 0.32 * (i % 3)), 0.17)


func _lamp_posts(course: BiathlonCourse) -> void:
	for i in range(20):
		var at := 36 + i * 15.4
		var inward := course.track_direction(at).cross(Vector3.UP)
		var foot := _on_land(course, at, -7.0) - Vector3.UP * 0.2
		var facing := Basis(inward.cross(Vector3.UP), Vector3.UP, -inward)
		# Tapered hexagonal steel mast with base collar and angled Nordic luminaire arm.
		_limb(foot, foot + Vector3.UP * 0.55, 0.13, 0.095, TIMBER, 6)
		_limb(foot + Vector3.UP * 0.5, foot + Vector3.UP * 5.25, 0.082, 0.052, BLUE, 6)
		var elbow := foot + Vector3.UP * 5.15
		var head := foot + Vector3.UP * 5.28 + inward * 1.75
		_limb(elbow, head + Vector3.UP * 0.08, 0.048, 0.036, BLUE, 5)
		_limb(foot + Vector3.UP * 4.55, elbow + inward * 0.75 + Vector3.UP * 0.05, 0.028, 0.024, Color("8da1b8"), 4)
		box(Vector3(0.38, 0.12, 0.64), head + Vector3.UP * 0.08, BLUE, facing)
		box(Vector3(0.30, 0.06, 0.54), head, LAMP, facing)
		box(Vector3(0.42, 0.07, 0.68), head + Vector3.UP * 0.17, SNOW, facing)
		_lamps.append(head)
	var glow := MultiMesh.new()
	glow.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 4.4
	quad.material = _glow
	glow.mesh = quad
	glow.instance_count = _lamps.size()
	for i in range(_lamps.size()):
		glow.set_instance_transform(i, Transform3D(Basis.IDENTITY, _lamps[i] - Vector3.UP * 0.1))
	_halos = MultiMeshInstance3D.new()
	_halos.multimesh = glow
	_halos.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	course.add_child(_halos)


func _map_mark(marks: MultiMesh, i: int, at: Vector2, data: Color) -> void:
	marks.set_instance_transform_2d(i, Transform2D(0, (at - MAP_RECT.position) * MAP_SIZE / MAP_RECT.size.x))
	marks.set_instance_custom_data(i, data)


func _build_map(course: BiathlonCourse) -> void:
	var scale := MAP_SIZE / MAP_RECT.size.x
	_map = SubViewport.new()
	_map.size = Vector2i(MAP_SIZE, MAP_SIZE)
	_map.disable_3d = true
	_map.render_target_update_mode = SubViewport.UPDATE_ONCE
	course.add_child(_map)
	var floor_color := ColorRect.new()
	floor_color.color = Color.BLACK
	floor_color.size = _map.size
	_map.add_child(floor_color)
	var quad := QuadMesh.new()
	var marks := MultiMesh.new()
	marks.use_custom_data = true
	marks.mesh = quad
	marks.instance_count = _trees.size() + _lamps.size() + 5
	var n := 0
	for tree in _trees:
		_map_mark(marks, n, Vector2(tree.x, tree.y), Color(tree.z, tree.w * scale, 0, 1))
		n += 1
	for lamp in _lamps:
		_map_mark(marks, n, Vector2(lamp.x, lamp.z), Color(0, 11.5 * scale, 1, 0.8))
		n += 1
	# Floodlights of the stadium, the firing line and the target banks.
	for pool: Vector4 in [Vector4(-24, 8, 22, 0.36), Vector4(-6, 5, 24, 0.4), Vector4(13, 6, 24, 0.4), Vector4(21, 21, 20, 0.36), Vector4(0, -47, 26, 0.6)]:
		_map_mark(marks, n, Vector2(pool.x, pool.y), Color(0, pool.z * scale, 1, pool.w))
		n += 1
	var node := MultiMeshInstance2D.new()
	node.multimesh = marks
	node.material = _map_marks
	_map.add_child(node)
	_traces(scale)
	_snow.set_shader_parameter("land_map", _map.get_texture())
	RenderingServer.global_shader_parameter_set("lamp_map", _map.get_texture())
	_snow.set_shader_parameter("land_rect", Vector4(MAP_RECT.position.x, MAP_RECT.position.y, MAP_RECT.size.x, MAP_RECT.size.y))


func _traces(scale: float) -> void:
	var routes: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	for i in range(60):
		var t := i / 59.0
		routes[0].append(Vector2(-3 + 8 * t + sin(t * 21) * 1.9 * (1 - t * 0.4), 80.5 - 11 * t))
		routes[1].append(Vector2(-17 + 14 * t + sin(t * 17 + 1) * 2.3, 78 - 28 * t))
		routes[2].append(Vector2(-31 - 34 * t + sin(t * 4) * 5, -13 - 24 * t + sin(t * 9) * 2.5))
		routes[3].append(Vector2(-4 + sin(t * 8) * 9 - 26 * t, 107 + 34 * t))
		routes[4].append(Vector2(41 + 30 * t, -7 - 30 * t + sin(t * 7) * 4))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for route in routes:
		for i in range(1, route.size() - 2):
			var a := (route[i + 1] - route[i - 1]).orthogonal().normalized()
			var b := (route[i + 2] - route[i]).orthogonal().normalized()
			for out: float in [-1.0, 1.0]:
				for corner: Vector3 in [Vector3(route[i].x, route[i].y, 1), Vector3(route[i + 1].x, route[i + 1].y, 1), Vector3(route[i + 1].x + b.x * out, route[i + 1].y + b.y * out, 0),
						Vector3(route[i].x, route[i].y, 1), Vector3(route[i + 1].x + b.x * out, route[i + 1].y + b.y * out, 0), Vector3(route[i].x + a.x * out, route[i].y + a.y * out, 0)]:
					tool.set_color(Color(0, 0, corner.z))
					var p := (Vector2(corner.x, corner.y) - MAP_RECT.position) * scale
					tool.add_vertex(Vector3(p.x, p.y, 0))
	var node := MeshInstance2D.new()
	node.mesh = tool.commit()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	node.material = add
	_map.add_child(node)


## Gorgeous multi-story Tyrolean alpine chalet: stone-masonry plinth with quoins,
## warm timber-framed upper walls with horizontal log trim, deep overhanging pitched roof
## with exposed rafters, sculpted snow blanket & hanging icicles, carved wooden balcony,
## recessed warm-glowing mullioned windows with painted shutters, and alpine stone chimney.
func _chalet(p: Vector3) -> void:
	var plaster := Color("e6ded1")
	var stone := Color("596579")
	var shutter := Color("20594b")
	var ice := Color("d4eeff")

	# Heavy stone-masonry foundation plinth + corner stone quoins.
	box(Vector3(11.4, 1.45, 9.4), p + Vector3.UP * 0.72, stone)
	box(Vector3(11.6, 0.16, 9.6), p + Vector3.UP * 1.46, Color("728096"))
	# Lower Tyrolean lime-plaster ground floor & upper warm timber-framed log story.
	box(Vector3(11.0, 1.75, 9.0), p + Vector3.UP * 2.30, plaster)
	box(Vector3(11.15, 2.70, 9.15), p + Vector3.UP * 4.50, WOOD)
	# Horizontal log/plank belt trim & corner timber pilasters.
	for y_band: float in [3.22, 3.85, 4.48, 5.12, 5.75]:
		box(Vector3(11.30, 0.10, 9.30), p + Vector3.UP * y_band, TIMBER)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			box(Vector3(0.32, 5.85, 0.32), p + Vector3(sx * 5.56, 2.95, sz * 4.56), TIMBER)

	# Gable ends, carved wraparound balconies with balusters, and diagonal eaves brackets.
	for side in [-1, 1]:
		var apex := p + Vector3(5.58 * side, 8.25, 0)
		var a := p + Vector3(5.58 * side, 5.82, 4.58 * side)
		var b := p + Vector3(5.58 * side, 5.82, -4.58 * side)
		_tri(a, b, apex, WOOD)
		for j in range(-2, 3):
			var h := 2.48 - absf(j) * 0.68
			box(Vector3(0.16, h, 0.14), p + Vector3(5.62 * side, 5.72 + h * 0.5, j * 1.18), TIMBER)
		# Balcony deck & carved wooden railing with balusters + snow-dusted top rail.
		box(Vector3(1.15, 0.18, 9.2), p + Vector3(6.05 * side, 3.24, 0), TIMBER)
		for j in range(-6, 7):
			box(Vector3(0.09, 0.86, 0.12), p + Vector3(6.48 * side, 3.74, j * 0.72), WOOD)
		box(Vector3(0.18, 0.14, 9.2), p + Vector3(6.48 * side, 4.20, 0), TIMBER)
		box(Vector3(0.20, 0.10, 9.22), p + Vector3(6.48 * side, 4.30, 0), SNOW)
		for sz in [-3.5, 0.0, 3.5]:
			_limb(p + Vector3(5.55 * side, 4.95, sz), p + Vector3(6.72 * side, 5.88, sz), 0.10, 0.09, TIMBER, 4)

	# Deep overhanging pitched Tyrolean roof with exposed rafter tails, sculpted snow blanket & icicles.
	box(Vector3(14.6, 0.30, 0.36), p + Vector3.UP * 8.32, TIMBER)
	box(Vector3(14.7, 0.24, 0.52), p + Vector3.UP * 8.58, SNOW)
	for side in [-1, 1]:
		var rot := Basis(Vector3.RIGHT, side * 0.52)
		var edge := p + Vector3(0, 6.72, side * 2.75)
		box(Vector3(14.4, 0.32, 6.65), edge, TIMBER, rot)
		box(Vector3(14.65, 0.44, 6.78), edge + Vector3.UP * 0.38, SNOW, rot)
		# Exposed rafter tails & hanging crystal icicles along the lower eaves.
		for k in range(-6, 7):
			var eave_x := k * 1.12
			var eave_pt := p + Vector3(eave_x, 5.10, side * 5.52)
			box(Vector3(0.14, 0.18, 0.42), eave_pt, TIMBER, rot)
			var ic_len := 0.28 + 0.18 * absf(sin(k * 1.7 + side))
			_limb(eave_pt - Vector3.UP * 0.06, eave_pt - Vector3.UP * (0.06 + ic_len), 0.045, 0.006, ice, 4)

		# Recessed warm-glowing mullioned windows with alpine shutters & snow sills.
		for i in range(-2, 3):
			for y in [2.18, 4.55]:
				for face in [0, 1]:
					var basis := Basis(Vector3.UP, side * PI / 2 if face else (PI if side < 0 else 0.0))
					var center := p + basis * Vector3(i * 1.78, y, 5.60 if face else 4.60)
					box(Vector3(1.38, 1.56, 0.16), center, TIMBER, basis)
					box(Vector3(1.12, 1.28, 0.18), center, GLASS, basis)
					# Cross mullions
					box(Vector3(0.08, 1.34, 0.22), center, TIMBER, basis)
					box(Vector3(1.18, 0.07, 0.22), center + Vector3.UP * 0.12, TIMBER, basis)
					# Decorative alpine green wooden shutters flanking each window
					for sh in [-1, 1]:
						box(Vector3(0.32, 1.40, 0.08), center + basis * Vector3(sh * 0.84, 0.0, 0.06), shutter, basis)
					# Snow-laden timber sill
					box(Vector3(1.54, 0.14, 0.32), center - Vector3.UP * 0.78, SNOW, basis)

	# Alpine stone-clad chimney with cap & snow drift.
	box(Vector3(1.15, 4.0, 1.15), p + Vector3(3.1, 6.8, -1.7), stone)
	box(Vector3(1.38, 0.20, 1.38), p + Vector3(3.1, 8.82, -1.7), TIMBER)
	box(Vector3(1.34, 0.28, 1.34), p + Vector3(3.1, 9.04, -1.7), SNOW)


func _pennant(origin: Vector3, tangent: Vector3, accent: Color) -> void:
	var basis := Basis(tangent, Vector3.UP, tangent.cross(Vector3.UP))
	_limb(origin, origin + Vector3.UP * 3.96, 0.042, 0.026, TIMBER, 6)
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


func _markers(course: BiathlonCourse) -> void:
	for i: int in [23, 30, 37, 44, 51, 58, 302, 309, 316, 323, 330, 337]:
		_pennant(course.track_position(i, -6.7), course.track_direction(i), BLUE if i % 2 else Color("ef5724"))
	for i in range(34, 336):
		for side: int in [-1, 1]:
			var u := _on_land(course, i, 5.9 * side)
			if i % 4 == 0:
				_limb(u - Vector3.UP * 0.15, u + Vector3.UP * 0.14, 0.11, 0.055, SNOW, 6)
				_limb(u + Vector3.UP * 0.10, u + Vector3.UP * 0.72, 0.044, 0.036, BLUE, 6)
				_limb(u + Vector3.UP * 0.72, u + Vector3.UP * 1.02, 0.042, 0.034, Color("fc5228"), 6)
			if side == -1 and (i < 68 or i > 290):
				var t := (_on_land(course, i + 1, -5.9) - u).normalized()
				var rot := Basis(t, Vector3.UP, t.cross(Vector3.UP))
				box(Vector3(1.05, 0.64, 0.08), u + t * 0.5 + Vector3.UP * 0.27, BLUE if i % 8 < 6 else Color("11b4c6"), rot)
				box(Vector3(1.06, 0.08, 0.10), u + t * 0.5 + Vector3.UP * 0.60, SNOW, rot)


## Called first: the trail, its signs and the props all stand on the land.
func build_land(course: BiathlonCourse) -> void:
	land.build(course, _snow)


func build(course: BiathlonCourse) -> void:
	_chalet(Vector3(34, 0, -5))
	_chalet(Vector3(-33, 0, -9))
	_markers(course)
	_trailside(course)
	_lamp_posts(course)
	var props := MeshInstance3D.new()
	props.mesh = _mesh(_prop)
	course.add_child(props)
	_build_valley(course)
	_forest(course)
	_build_map(course)
	_taken.clear()
	_snow.set_shader_parameter("grain", noise(false))
	_snow.set_shader_parameter("groomed_snow", preload("res://assets/snow/groomed.png"))
	_snow.set_shader_parameter("wild_snow", preload("res://assets/snow/wild.png"))
	_snow.set_shader_parameter("sunlight", preload("res://assets/valley/sun.png"))


func noise(normals: bool) -> NoiseTexture2D:
	# Generated on a worker thread, so it costs the loading time nothing.
	var noise := FastNoiseLite.new()
	noise.seed = 31
	noise.frequency = 0.018
	noise.fractal_octaves = 4
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.as_normal_map = normals
	texture.bump_strength = 5
	texture.noise = noise
	return texture


## Relight for a preset from atmosphere.gd. shared holds uniforms by name; each
## shader picks up the ones it declares. sun points from the ground to the sun.
func look(shared: Dictionary, sun: Vector3, quality: int) -> void:
	for material: ShaderMaterial in [_snow, _leaves, _views, _casting, _prop, _glow]:
		for key: String in shared:
			material.set_shader_parameter(key, shared[key])
	_valley.set_shader_parameter("preset", shared.shadow_map)
	_halos.visible = shared.lamps > 0
	RenderingServer.global_shader_parameter_set("lamp_power", shared.lamps)
	# Performance keeps real shadows for racers only. Trees use the baked ones.
	_snow.set_shader_parameter("shadow_range", Vector2(24, 32) if quality else Vector2(-1, 0))
	_snow.set_shader_parameter("fine", quality > 0)
	for grove in _groves:
		grove.visible = quality > 0
	_shade.visible = quality > 0
	_budget = NEAR if quality else 14
	_seen = Vector3.INF
	var slope := maxf(0.17, sun.y)
	_map_marks.set_shader_parameter("shade", Vector2(-sun.x, -sun.z) / slope * MAP_SIZE / MAP_RECT.size.x)
	_map.render_target_update_mode = SubViewport.UPDATE_ONCE


func breeze(strength: float) -> void:
	_leaves.set_shader_parameter("wind", strength)
