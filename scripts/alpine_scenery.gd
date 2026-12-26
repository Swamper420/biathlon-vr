extends RefCounted
## The valley around the course: land, forest, chalets, rocks and lamps.
## Everything static is merged into a few vertex-colored surfaces, trees share
## three meshes, and look() relights all of it for a weather preset.
const SNOW := Color("f5fcff")
const BLUE := Color("144b80")
const WOOD := Color("743d30")
const TIMBER := Color("382735")
const ROCK := Color("4a566d")
## Zero alpha: lit from inside after dark, see prop.gdshader.
const GLASS := Color(1, 0.749, 0.392, 0)
const LAMP := Color(1, 0.88, 0.66, 0)
const SECTORS := 8
const MAP_SIZE := 1024
const MAP_RECT := Rect2(-110, -70, 220, 220)
var rng := RandomNumberGenerator.new()
var surface := SurfaceTool.new()
var land := preload("res://scripts/alpine_terrain.gd").new()
var _snow := ShaderMaterial.new()
var _bark := ShaderMaterial.new()
var _prop := ShaderMaterial.new()
var _glow := ShaderMaterial.new()
var _map_marks := ShaderMaterial.new()
var _map: SubViewport
var _halos: MultiMeshInstance3D
var _groves: Array[MultiMeshInstance3D] = []
var _shades: Array[MultiMeshInstance3D] = []
var _lamps: Array[Vector3] = []
var _trees: Array[Vector4] = []
var _taken := {}


func _init() -> void:
	rng.seed = 202612
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_snow.shader = preload("res://scripts/snow.gdshader")
	_bark.shader = preload("res://scripts/tree.gdshader")
	_prop.shader = preload("res://scripts/prop.gdshader")
	_glow.shader = preload("res://scripts/halo.gdshader")
	_map_marks.shader = preload("res://scripts/land_map.gdshader")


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


func _mesh(material: Material) -> ArrayMesh:
	surface.set_material(material)
	var mesh := surface.commit()
	surface.clear()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return mesh




func _tier(sides: int, y: float, width: float, drop: float, height: float, turn: float, dark: Color, bright: Color, skirt: bool) -> void:
	# Swept, snow-laden alpine spruce whorl: long drooping primary boughs alternating
	# with tucked inner sprigs, plus subtle upturned bough tips & lush snow caps.
	var tips: Array[Vector3] = []
	var mids: Array[Vector3] = []
	var top := Vector3.UP * (y + height)
	for i in range(sides):
		var a := i * TAU / sides + turn + rng.randf_range(-0.08, 0.08)
		var is_long := (i % 2) == 1
		var r: float = width * (1.02 if is_long else 0.58) * rng.randf_range(0.86, 1.12)
		var sag := drop * (r / maxf(width, 0.001))
		# Outer tip curls slightly upward at the very end like real snow-weighted spruce.
		var tip := Vector3(cos(a) * r, y - sag + (0.012 if is_long else 0.0) + rng.randf_range(-0.01, 0.01), sin(a) * r)
		tips.append(tip)
		mids.append(tip.lerp(top, 0.36) + Vector3.UP * (0.022 if is_long else 0.010))
	for i in range(sides):
		var a := tips[i]
		var b := tips[i - 1]
		var u := mids[i]
		var v := mids[i - 1]
		# Lower swept bough needles (moderate snow load on ridges).
		_quad(a, b, v, u, Color(dark.lerp(bright, rng.randf() * 0.75), 0.22 + 0.34 * rng.randf()))
		# Upper snow-laden cushion towards the crown.
		_tri(u, v, top, Color(bright, 0.68 + 0.30 * rng.randf()))
		if skirt:
			# Sheltered dark underside keeps silhouettes grounded from below.
			_tri(b, a, Vector3.UP * (y - drop * 0.35), Color(dark * 0.52, 0))


func _conifer(tiers: int, sides: int, width: float, taper: float) -> ArrayMesh:
	# Unit height, scaled per instance. Tapered warm-brown trunk visible beneath lower whorls.
	_limb(Vector3.ZERO, Vector3.UP * 0.42, 0.028, 0.012, Color(Color("4a312c"), 0), 4)
	for i in range(tiers):
		var t := i / float(tiers)
		# Fuller lower skirt tapering organically to a slender alpine spire.
		var spread := width * pow(1.0 - t, taper) * (1.06 - 0.12 * sin(t * PI)) + 0.011
		_tier(sides, 0.11 + t * 0.81, spread, 0.038 + spread * 0.32, 1.55 / tiers * (1.0 - t * 0.32), i * 0.87,
			Color("0b363a").lerp(Color("194f48"), t), Color("1f6254").lerp(Color("3b7e6f"), t), i < 2)
	return _mesh(_bark)


func _birch() -> ArrayMesh:
	var bark := Color(Color("cfcbc6"), 0)
	var twig := Color(Color("5a4247"), 0.2)
	var spine: Array[Vector3] = [Vector3.ZERO, Vector3(0.02, 0.34, 0.01), Vector3(-0.012, 0.68, 0.02), Vector3(0.03, 1, 0)]
	for i in range(3):
		_limb(spine[i], spine[i + 1], 0.019 * (1 - i * 0.3), 0.019 * (0.7 - i * 0.3), bark if i < 2 else twig, 4)
	for i in range(13):
		var y := 0.3 + i * 0.05
		var base := spine[int(y * 3)].lerp(spine[mini(3, int(y * 3) + 1)], fposmod(y * 3, 1))
		var a := i * 2.4
		var reach := 0.24 * (1.12 - y) + 0.05
		var tip := base + Vector3(cos(a) * reach, 0.13 + reach * 0.3, sin(a) * reach)
		_limb(base, tip, 0.006, 0.002, twig, 3)
		for side in [-1, 1]:
			var fork := base.lerp(tip, 0.5)
			var end := tip + Vector3(cos(a + side * 1.3), -0.25, sin(a + side * 1.3)) * reach * 0.6
			_limb(fork, end, 0.0035, 0.001, twig, 3)
	return _mesh(_bark)


func _limb(from: Vector3, to: Vector3, start: float, end: float, color: Color, sides: int) -> void:
	var basis := Basis(Quaternion(Vector3.UP, (to - from).normalized()))
	for i in range(sides):
		var u := basis * Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var v := basis * Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		_quad(from + v * start, from + u * start, to + u * end, to + v * end, color)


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
	var cell := Vector2i(floori(x / 2.4), floori(z / 2.4))
	for i in range(-1, 2):
		for j in range(-1, 2):
			var other: Vector2 = _taken.get(cell + Vector2i(i, j), Vector2(INF, INF))
			if other.distance_squared_to(Vector2(x, z)) < room * room:
				return false
	_taken[cell] = Vector2(x, z)
	return true


func _forest(parent: Node3D) -> void:
	var spruce := _conifer(6, 8, 0.235, 0.85)
	var fir := _conifer(7, 6, 0.135, 0.7)
	var birch := _birch()
	var plain := _conifer(5, 6, 0.19, 0.85)
	var simple := _conifer(3, 4, 0.205, 0.9)
	var groves := {}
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
			tall = rng.randf_range(1.1, 2.6)
		elif pick < 0.55:
			kind = 1
			tall *= 1.12
		if descent > 0.3 and rng.randf() < 0.42:
			kind = 2
			tall = rng.randf_range(5, 9)
		if _place(x, z, clampf(tall * 0.24, 1, 2.35)):
			var sector := int(at * SECTORS / CoursePath.LAP) if kind < 2 else 0
			_plant(groves, Vector2i(kind, sector), x, z, tall)
	# Groves on the hillsides thin out toward the tree line.
	for i in range(1750):
		var a := rng.randf() * TAU
		var r := rng.randf_range(66, 142)
		var x := sin(a) * r
		var z: float = land.CENTER.z - cos(a) * r
		if rng.randf() > smoothstep(-0.28, 0.22, land._roll.get_noise_2d(x * 1.4, z * 1.4 + 90)) or not _place(x, z, 2.2):
			continue
		_plant(groves, Vector2i(3, int(a / TAU * 4)), x, z, rng.randf_range(4.5, 11))
	for sector in range(SECTORS):
		_casters(parent, groves.get(Vector2i(0, sector), []) + groves.get(Vector2i(1, sector), []), simple)
	for key: Vector2i in groves:
		_grove(parent, groves[key], ([spruce, fir, birch, simple] as Array[ArrayMesh])[key.x], plain if key.x < 2 else null)


func _plant(groves: Dictionary, key: Vector2i, x: float, z: float, tall: float) -> void:
	var y := land.height(x, z)
	if y > 46:
		return
	var girth := tall * rng.randf_range(0.85, 1.25)
	var lamp := 0.0
	for post in _lamps:
		lamp = maxf(lamp, 1 - Vector2(x - post.x, z - post.z).length() / 13)
	var load := rng.randf_range(0.30, 0.72) if key.x != 1 else rng.randf_range(0.16, 0.6)
	var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(girth, tall, girth))
	if not groves.has(key):
		groves[key] = []
	groves[key].append([Transform3D(basis, Vector3(x, y - 0.12, z)), Color(load, rng.randf(), tall, lamp), 0.52 if key.x == 1 else 0.86])
	_trees.append(Vector4(x, z, tall, girth * ([0.21, 0.13, 0.07, 0.19] as Array[float])[key.x]))


func _grove(parent: Node3D, trees: Array, tree: Mesh, light: Mesh) -> void:
	var forest := MultiMesh.new()
	forest.transform_format = MultiMesh.TRANSFORM_3D
	forest.use_custom_data = true
	forest.mesh = tree
	forest.instance_count = trees.size()
	for i in range(trees.size()):
		forest.set_instance_transform(i, trees[i][0])
		forest.set_instance_custom_data(i, trees[i][1])
	var node := MultiMeshInstance3D.new()
	node.multimesh = forest
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("meshes", [light if light else tree, tree])
	_groves.append(node)
	parent.add_child(node)


func _casters(parent: Node3D, trees: Array, tree: Mesh) -> void:
	# One plain slim tree stands in for every conifer in the shadow map. Slim,
	# so that its coarse facets don't stripe the boughs of the real one.
	var shades := MultiMesh.new()
	shades.transform_format = MultiMesh.TRANSFORM_3D
	shades.use_custom_data = true
	shades.mesh = tree
	shades.instance_count = trees.size()
	for i in range(trees.size()):
		shades.set_instance_transform(i, trees[i][0].scaled_local(Vector3(trees[i][2], 1, trees[i][2])))
		shades.set_instance_custom_data(i, trees[i][1])
	var node := MultiMeshInstance3D.new()
	node.multimesh = shades
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	node.visibility_range_end = 52.0
	_shades.append(node)
	parent.add_child(node)


func _rock(at: Vector3, size: float) -> void:
	# Sculpted multi-tiered alpine granite boulder with craggy bevels and snow-draped cap.
	var lower: Array[Vector3] = []
	var mid: Array[Vector3] = []
	var upper: Array[Vector3] = []
	var turn := rng.randf() * TAU
	var sides := 7
	for i in range(sides):
		var a := turn + i * TAU / sides + rng.randf_range(-0.14, 0.14)
		var out := Vector3(cos(a), 0, sin(a))
		var r_base := size * rng.randf_range(0.82, 1.18)
		var r_mid := r_base * rng.randf_range(0.76, 0.94)
		var r_top := r_mid * rng.randf_range(0.42, 0.66)
		lower.append(at + out * r_base - Vector3.UP * size * 0.45)
		mid.append(at + out * r_mid + Vector3.UP * size * rng.randf_range(0.18, 0.44))
		upper.append(at + out * r_top + Vector3.UP * size * rng.randf_range(0.58, 0.82))
	var top := at + Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(0.76, 0.96), rng.randf_range(-0.14, 0.14)) * size
	for i in range(sides):
		var stone := ROCK.lerp(Color("6e7482"), rng.randf() * 0.55).darkened(rng.randf() * 0.24)
		_quad(lower[i], mid[i], mid[i - 1], lower[i - 1], stone)
		_quad(mid[i], upper[i], upper[i - 1], mid[i - 1], stone.lightened(0.08))
		_tri(upper[i], top, upper[i - 1], SNOW)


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


func _on_land(course: BiathlonCourse, at: float, lateral: float) -> Vector3:
	var p := course.track_position(at, lateral)
	p.y = land.height(p.x, p.z)
	return p


func _trailside(course: BiathlonCourse) -> void:
	# Boulders and windfall in the forest, more rock where the trail tops out.
	for spot: Vector3 in [Vector3(43, -9.2, 0.9), Vector3(45, -10.4, 0.55), Vector3(62, 9.4, 0.8), Vector3(83, -9.0, 1.25),
			Vector3(85, -10.8, 0.7), Vector3(96, 8.6, 1.1), Vector3(99, 9.4, 0.7), Vector3(118, -10.2, 1.5), Vector3(121, -8.9, 0.7),
			Vector3(143, 9.6, 1.3), Vector3(166, -9.4, 0.9), Vector3(187, -9.8, 1.2), Vector3(200, -11, 1.9), Vector3(224, -9.8, 1.6),
			Vector3(227, -11.6, 2.3), Vector3(230, -9.0, 0.6), Vector3(251, 9.4, 1.4), Vector3(254, 11.2, 0.8), Vector3(276, -10.5, 1.1), Vector3(296, 10.5, 0.9), Vector3(322, -9.6, 0.8)]:
		_rock(_on_land(course, spot.x, spot.y), spot.z)
	for spot: Vector4 in [Vector4(52, -8.4, 56, -9.6), Vector4(72, 8.6, 74, 11.6), Vector4(125, -8.6, 130, -8.9), Vector4(152, 8.8, 155, 10.2), Vector4(175, -8.6, 180, -8.9), Vector4(283, -9, 286, -11)]:
		_log(_on_land(course, spot.x, spot.y) + Vector3.UP * 0.22, _on_land(course, spot.z, spot.w) + Vector3.UP * 0.3, 0.27)
	# The high point: a cairn, a bench facing the valley and a signpost.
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
	box(Vector3(0.12, 2.7, 0.12), sign + Vector3.UP * 1.3, TIMBER)
	for i in range(3):
		var turn := Basis(Vector3.UP, 0.5 + i * 1.15)
		box(Vector3(1.05, 0.2, 0.05), sign + Vector3.UP * (2.45 - i * 0.29) + turn.x * 0.36, ([BLUE, Color("ef5724"), WOOD] as Array[Color])[i], turn)
	# A fisherman's hut on the shore of the pond.
	var hut := Vector3(land.POND.x + 11.8, 0, land.POND.y + 3)
	hut.y = land.height(hut.x, hut.z) - 0.2
	var yaw := Basis(Vector3.UP, 0.4)
	box(Vector3(3.4, 2.5, 2.8), hut + Vector3.UP * 1.25, WOOD, yaw)
	for side in [-1, 1]:
		var pitch := yaw * Basis(Vector3.RIGHT, side * 0.62)
		box(Vector3(4.1, 0.16, 2.3), hut + yaw * Vector3(0, 2.92, side * 0.86), TIMBER, pitch)
		box(Vector3(4.2, 0.24, 2.35), hut + yaw * Vector3(0, 3.1, side * 0.86), SNOW, pitch)
	box(Vector3(0.1, 0.9, 0.9), hut + yaw * Vector3(-1.7, 1.45, 0.4), GLASS, yaw)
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
	_snow.set_shader_parameter("land_rect", Vector4(MAP_RECT.position.x, MAP_RECT.position.y, MAP_RECT.size.x, MAP_RECT.size.y))


func _traces(scale: float) -> void:
	# Someone has skied linked turns from the top down to the pond, others
	# have walked between the chalets and toured up into the hills.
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


func _chalet(p: Vector3) -> void:
	# Modern Nordic timber-and-steel alpine chalet with stone plinth, eaves brackets & ridge beam.
	box(Vector3(11.0, 5.6, 9.0), p + Vector3.UP * 2.8, WOOD)
	box(Vector3(11.35, 1.15, 9.35), p + Vector3.UP * 0.55, Color("56647c"))
	# Corner steel/timber pilasters break up boxy wall corners.
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			box(Vector3(0.26, 5.7, 0.26), p + Vector3(sx * 5.52, 2.85, sz * 4.52), TIMBER)
	for side in [-1, 1]:
		var apex := p + Vector3(5.5 * side, 7.92, 0)
		var a := p + Vector3(5.5 * side, 5.60, 4.5 * side)
		var b := p + Vector3(5.5 * side, 5.60, -4.5 * side)
		_tri(a, b, apex, WOOD)
		for j in range(-2, 3):
			var h := 2.45 - absf(j) * 0.66
			box(Vector3(0.14, h, 0.13), p + Vector3(5.54 * side, 5.48 + h / 2, j * 1.16), TIMBER)
		# Balcony balusters, timber rail & eaves knee-braces.
		for j in range(-6, 7):
			box(Vector3(0.08, 0.79, 0.08), p + Vector3(5.85 * side, 3.54, j * 0.69), WOOD)
		box(Vector3(0.20, 0.14, 8.64), p + Vector3(5.85 * side, 3.95, 0), TIMBER)
		box(Vector3(0.21, 0.09, 8.66), p + Vector3(5.85 * side, 4.05, 0), SNOW)
		for sz in [-3.4, 3.4]:
			_limb(p + Vector3(5.5 * side, 4.9, sz), p + Vector3(6.45 * side, 5.75, sz), 0.09, 0.08, TIMBER, 4)
	# Mid-floor deck trim & ridge beam.
	box(Vector3(11.9, 0.26, 10.7), p + Vector3.UP * 3.13, TIMBER)
	box(Vector3(13.8, 0.28, 0.32), p + Vector3.UP * 7.98, TIMBER)
	box(Vector3(13.9, 0.20, 0.44), p + Vector3.UP * 8.20, SNOW)
	for side in [-1, 1]:
		var rot := Basis(Vector3.RIGHT, side * 0.51)
		var edge := p + Vector3(0, 6.45, side * 2.6)
		box(Vector3(13.6, 0.36, 6.25), edge, TIMBER, rot)
		box(Vector3(13.8, 0.38, 6.32), edge + Vector3.UP * 0.36, SNOW, rot)
		for i in range(-2, 3):
			for y in [1.9, 4.4]:
				for face in [0, 1]:
					var basis := Basis(Vector3.UP, side * PI / 2 if face else (PI if side < 0 else 0.0))
					var center := p + basis * Vector3(i * 1.72, y, 5.53 if face else 4.53)
					box(Vector3(1.36, 1.54, 0.14), center, TIMBER, basis)
					box(Vector3(1.13, 1.28, 0.16), center, GLASS, basis)
					box(Vector3(0.08, 1.35, 0.20), center, TIMBER, basis)
					box(Vector3(1.22, 0.07, 0.20), center + Vector3.UP * 0.12, TIMBER, basis)
					box(Vector3(1.48, 0.14, 0.30), center - Vector3.UP * 0.74, SNOW, basis)
	# Stone-clad chimney with cap and snow drift.
	box(Vector3(1.05, 3.85, 1.05), p + Vector3(3, 6.5, -1.7), Color("525e73"))
	box(Vector3(1.24, 0.18, 1.24), p + Vector3(3, 8.42, -1.7), TIMBER)
	box(Vector3(1.22, 0.26, 1.22), p + Vector3(3, 8.60, -1.7), SNOW)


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
				# Crisp tapered round slalom/course marker pole with snow collar & hi-vis sleeve.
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
	_forest(course)
	_build_map(course)
	_taken.clear()
	_snow.set_shader_parameter("grain", _noise(false))
	_snow.set_shader_parameter("relief", _noise(true))


func _noise(normals: bool) -> NoiseTexture2D:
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
	for material: ShaderMaterial in [_snow, _bark, _prop, _glow]:
		for key: String in shared:
			material.set_shader_parameter(key, shared[key])
	_halos.visible = shared.lamps > 0
	# Performance keeps real shadows for racers only. Trees use the baked ones.
	_snow.set_shader_parameter("shadow_range", Vector2(24, 32) if quality else Vector2(-1, 0))
	_snow.set_shader_parameter("fine", quality > 0)
	for grove in _groves:
		grove.multimesh.mesh = grove.get_meta("meshes")[quality]
		grove.multimesh.visible_instance_count = -1 if quality else int(grove.multimesh.instance_count * 0.6)
	for shade in _shades:
		shade.visible = quality > 0
	var slope := maxf(0.17, sun.y)
	_map_marks.set_shader_parameter("shade", Vector2(-sun.x, -sun.z) / slope * MAP_SIZE / MAP_RECT.size.x)
	_map.render_target_update_mode = SubViewport.UPDATE_ONCE


func breeze(strength: float) -> void:
	_bark.set_shader_parameter("wind", strength)
