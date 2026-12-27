extends SceneTree
## godot --headless --script res://tools/bake_valley.gd -- CACHE_DIR
## Packs the raw floats of tools/bake_valley.py into resources the game loads directly.
const COLUMNS := 384
const SECTORS := 8
## Trees nearer than this are planted by alpine_scenery.gd around the trail.
const REACH := [700.0, 1100.0]


func _initialize() -> void:
	var raw: String = OS.get_cmdline_user_args()[0].path_join("raw")
	var ground := FileAccess.get_file_as_bytes(raw.path_join("ground.f32"))
	ResourceSaver.save(Image.create_from_data(257, 257, false, Image.FORMAT_RF, ground), "res://assets/valley/ground.res", ResourceSaver.FLAG_COMPRESS)
	_far(FileAccess.get_file_as_bytes(raw.path_join("far.f32")).to_float32_array())
	_trees(FileAccess.get_file_as_bytes(raw.path_join("trees.f32")).to_float32_array())
	quit()


func _far(data: PackedFloat32Array) -> void:
	var rings := data.size() / 3 / (COLUMNS + 1)
	var mesh := ArrayMesh.new()
	var span := COLUMNS / SECTORS
	for sector in SECTORS:
		var points := PackedVector3Array()
		var indices := PackedInt32Array()
		for r in rings:
			for c in span + 1:
				var k := (r * (COLUMNS + 1) + sector * span + c) * 3
				points.append(Vector3(data[k], data[k + 1], data[k + 2]))
		for r in rings - 1:
			for c in span:
				var a := r * (span + 1) + c
				var b := a + span + 1
				indices.append_array([a, b, b + 1, a, b + 1, a + 1])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_INDEX] = indices
		var part := ArrayMesh.new()
		part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		ResourceSaver.save(part, "res://assets/valley/far_%d.res" % sector, ResourceSaver.FLAG_COMPRESS)
	print("far mesh ", rings, " rings, ", (rings - 1) * COLUMNS * 2, " triangles")


## x, z, height, ground level per tree, nearest first.
func _trees(data: PackedFloat32Array) -> void:
	var count := 0
	while count * 4 < data.size() and Vector2(data[count * 4], data[count * 4 + 1] - 47.8).length() < REACH[1]:
		count += 1
	var image := Image.create_from_data(256, ceili(count / 256.0), false, Image.FORMAT_RGBAF, _padded(data.slice(0, count * 4)))
	ResourceSaver.save(image, "res://assets/valley/trees.res", ResourceSaver.FLAG_COMPRESS)
	print(count, " trees")


func _padded(data: PackedFloat32Array) -> PackedByteArray:
	data.resize(ceili(data.size() / 1024.0) * 1024)
	return data.to_byte_array()
