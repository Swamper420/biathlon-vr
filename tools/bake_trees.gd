extends SceneTree
## godot --xr-mode off --script res://tools/bake_trees.gd   (needs a window, it renders)
## Builds the near trees out of the branches of tools/bake_branches.py, one unit tall, and
## photographs each from eight sides for tree_far.gdshader.
const LEAF := 448.0 / 2048
const BARK := 256.0 / 2048
const FRAME := Vector2(.52, 1.04)
const CELL := Vector2i(256, 512)
const SCALE := 2
var rng := RandomNumberGenerator.new()
var tool: SurfaceTool


func _initialize() -> void:
	_run.call_deferred()


func _card(root: Vector3, yaw: float, pitch: float, length: float, sag: float, fold: float, roll: float, leaf: int, light: float, halves := 2, broad := 1.08) -> void:
	const PARTS := 3
	var out := Vector3(cos(yaw), 0, sin(yaw))
	var side := Vector3(-out.z, 0, out.x)
	var width := length * 448 / 1024.0 * broad
	var rows: Array = []
	for i in PARTS + 1:
		var t := i / float(PARTS)
		var spine := root + out * length * t * cos(pitch) + Vector3.UP * length * (t * sin(pitch) - sag * t * t + sag * .55 * t * t * t)
		var lift := Basis(out, roll)
		var left := spine + lift * (-side * width * .5 - Vector3.UP * fold * width * sin(PI * minf(1, t * .8 + .15)))
		var right := spine + lift * (side * width * .5 - Vector3.UP * fold * width * sin(PI * minf(1, t * .8 + .15)))
		rows.append([left, spine, right])
	for i in PARTS:
		for half in halves:
			var a: Vector3 = rows[i][half]
			var b: Vector3 = rows[i][half + 1]
			var c: Vector3 = rows[i + 1][half + 1]
			var d: Vector3 = rows[i + 1][half]
			var u0 := (leaf + half * .5) * LEAF + (.002 if half == 0 else 0.0)
			var u1 := (leaf + half * .5 + .5) * LEAF - (.002 if half == 1 else 0.0)
			var v0 := 1 - i / float(PARTS)
			var v1 := 1 - (i + 1) / float(PARTS)
			var normal := (b - a).cross(d - a).normalized()
			if normal.y < 0:
				normal = -normal
			for k: Array in [[a, u0, v0, i], [c, u1, v1, i + 1], [b, u1, v0, i], [a, u0, v0, i], [d, u0, v1, i + 1], [c, u1, v1, i + 1]]:
				var t: float = k[3] / float(PARTS)
				tool.set_uv(Vector2(k[1], k[2]))
				tool.set_color(Color(light * lerpf(.35, 1, t), t, 1))
				# Rounded shading: the crown as a whole turns away from the light, not each card.
				tool.set_normal((normal + (k[0] - Vector3(0, k[0].y - .12, 0)).normalized() * .55).normalized())
				tool.add_vertex(k[0])


func _trunk(radius: float, top: float, sides := 7) -> void:
	var heights := [-.02, .03, .3, .65, top]
	for i in heights.size() - 1:
		for s in sides:
			var corner := func(h: float, k: int) -> void:
				var r := radius * (1 - .93 * maxf(0, h) / top) * (1.35 if h < 0 else 1.0)
				var a := TAU * k / sides
				tool.set_uv(Vector2(1 - BARK + .004 + (BARK - .008) * absf(1 - 2.0 * k / sides), h * 4))
				tool.set_color(Color(lerpf(.75, .35, clampf(h * 3, 0, 1)), 0, 0))
				tool.set_normal(Vector3(cos(a), 0, sin(a)))
				tool.add_vertex(Vector3(cos(a) * r, h, sin(a) * r))
			corner.call(heights[i], s)
			corner.call(heights[i], s + 1)
			corner.call(heights[i + 1], s + 1)
			corner.call(heights[i], s)
			corner.call(heights[i + 1], s + 1)
			corner.call(heights[i + 1], s)


func _spruce(low: float, boughs: int, reach: float, curve: float) -> ArrayMesh:
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(.0115, .97)
	for i in boughs:
		var t := pow(i / float(boughs - 1), 1.12)
		var y := lerpf(low, .95, t)
		# Some boughs broke off, some outgrew their neighbours.
		var length := (reach * pow(1 - t, curve) + .024) * rng.randf_range(.62, 1.16)
		# Old boughs hang under their snow, young ones reach for the light.
		var pitch := lerpf(-.38, .62, pow(t, 1.5)) + rng.randf_range(-.18, .18)
		_card(Vector3(0, y + rng.randf_range(-.01, .01), 0), i * 2.39996 + rng.randf_range(-.4, .4), pitch, length,
			lerpf(.34, .05, t), rng.randf_range(.45, .8), rng.randf_range(-.4, .4), rng.randi() % 3, lerpf(.58, 1, t), 2, 1.5)
	# Dead and shaded twigs close to the trunk keep the light out of the middle.
	for i in 16:
		var t := i / 15.0
		_card(Vector3(0, lerpf(low + .03, .86, t), 0), i * 2.1, -.9, .11 * (1.15 - t), .1, .1, PI / 2, rng.randi() % 3, .34, 2, 2.0)
	for b in 3:
		_card(Vector3(0, .925, 0), b * TAU / 3, 1.25, .085, 0, .3, 0, b, 1)
	return _finish()


func _larch() -> ArrayMesh:
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(.013, .98)
	for i in 34:
		var t := i / 33.0
		var length := (.24 * pow(1 - t, .75) + .03) * rng.randf_range(.75, 1.15)
		_card(Vector3(0, lerpf(.2, .95, t), 0), i * 2.4, lerpf(.05, .7, t), length, .1, .22, rng.randf_range(-.7, .7), 3, 1)
	return _finish()


func _finish() -> ArrayMesh:
	tool.generate_tangents()
	tool.index()
	return tool.commit()


func _run() -> void:
	rng.seed = 88
	# A dense lone tree, a slim forest tree with a bare foot, a young one and a leafless larch.
	var meshes: Array[ArrayMesh] = [_spruce(.045, 122, .185, .82), _spruce(.19, 108, .150, .74), _spruce(.02, 80, .235, .95), _larch()]
	for i in meshes.size():
		ResourceSaver.save(meshes[i], "res://assets/trees/tree_%d.res" % i, ResourceSaver.FLAG_COMPRESS)
		print("tree ", i, ": ", meshes[i].surface_get_array_index_len(0) / 3, " triangles, ", meshes[i].get_aabb())
	var sheet := SubViewport.new()
	sheet.size = Vector2i(CELL.x * 8, CELL.y * 4) * SCALE
	sheet.own_world_3d = true
	sheet.transparent_bg = true
	sheet.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sheet)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = FRAME.y * 4
	camera.position = Vector3(FRAME.x * 4, -FRAME.y * 2, 50)
	sheet.add_child(camera)
	var materials: Array[ShaderMaterial] = []
	for kind in 4:
		for view in 8:
			var paint := ShaderMaterial.new()
			paint.shader = preload("res://scripts/tree.gdshader")
			paint.set_shader_parameter("branch_color", preload("res://assets/trees/branch_color.png"))
			paint.set_shader_parameter("branch_shape", preload("res://assets/trees/branch_shape.png"))
			materials.append(paint)
			var node := MeshInstance3D.new()
			node.mesh = meshes[kind]
			node.material_override = paint
			node.rotation.y = -TAU * view / 8
			node.position = Vector3((view + .5) * FRAME.x, -(kind + 1) * FRAME.y + .015, 0)
			sheet.add_child(node)
	for mode in [1, 2]:
		for paint in materials:
			paint.set_shader_parameter("bake_mode", mode)
		for i in 6:
			await process_frame
		var image := sheet.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.save_png("user://views_%d.png" % mode)
	print(ProjectSettings.globalize_path("user://"))
	quit()
