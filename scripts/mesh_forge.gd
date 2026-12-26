extends RefCounted
## Writes hard-surface parts straight into packed arrays. Every part carries its
## own color, finish and bone, so a whole articulated prop is a single draw.

var bone := 0
var upright := false ## Wood figure climbs along Y instead of Z.
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _finish := PackedVector2Array()
var _grain := PackedVector2Array()
var _owners := PackedInt32Array()
var _indices := PackedInt32Array()
var _color := Color.WHITE
var _surface := Vector2(0, .6)


## The alpha channel carries the amount of wood figure drawn by rifle.gdshader.
func paint(color: Color, metallic := 0.0, roughness := .6, wood := 0.0) -> void:
	_color = Color(color, wood)
	_surface = Vector2(metallic, roughness)


func _add(at: Vector3, normal: Vector3) -> void:
	_vertices.append(at)
	_normals.append(normal)
	_colors.append(_color)
	_finish.append(_surface)
	_grain.append(Vector2(at.y, at.z + at.x * .6) if upright else Vector2(at.z, at.y + at.x * .6))
	_owners.append(bone)


static func section(center: Vector3, right: Vector3, up: Vector3, sides := 12, square := 2.0, taper := 1.0) -> PackedVector3Array:
	# A superellipse: 2 is round, 4 is a softly chamfered box. Taper narrows the base.
	var points := PackedVector3Array()
	for i in sides:
		var angle := TAU * (i + .5) / sides
		var x := cos(angle)
		var y := sin(angle)
		if square != 2.0:
			x = signf(x) * pow(absf(x), 2.0 / square)
			y = signf(y) * pow(absf(y), 2.0 / square)
		points.append(center + right * x * lerpf(taper, 1.0, y * .5 + .5) + up * y)
	return points


func _cap(ring: PackedVector3Array, outward: Vector3) -> void:
	var first := _vertices.size()
	var normal := (ring[ring.size() / 3] - ring[0]).cross(ring[ring.size() * 2 / 3] - ring[0]).normalized()
	var clockwise := normal.dot(outward) < 0
	for point in ring:
		_add(point, -normal if clockwise else normal)
	for i in range(1, ring.size() - 1):
		_indices.append_array([first, first + i, first + i + 1] if clockwise else [first, first + i + 1, first + i])


func _band(first: int, second: int, sides: int, flip: bool) -> void:
	for i in sides:
		var next := (i + 1) % sides
		if flip:
			_indices.append_array([first + i, first + next, second + i, first + next, second + next, second + i])
		else:
			_indices.append_array([first + i, second + i, first + next, first + next, second + i, second + next])


## Skin closed rings of equal size. Creased lofts keep an edge at every ring.
## tints optionally recolors each ring.
func loft(rings: Array[PackedVector3Array], creased := false, capped := true, tints := PackedColorArray()) -> void:
	var sides := rings[0].size()
	var last := rings.size() - 1
	var sign := 0.0
	for j in last:
		# Orient by the widest band, away from its own middle.
		var a := rings[j]
		var b := rings[j + 1]
		var middle := Vector3.ZERO
		for i in sides:
			middle += a[i] + b[i]
		middle /= sides * 2
		var normal := (a[1] - a[0] + b[1] - b[0]).cross(b[0] - a[0] + b[1] - a[1])
		sign += normal.dot(a[0] + b[1] - middle * 2)
	sign = -1.0 if sign < 0 else 1.0
	var own := _color
	for j in last if creased else last + 1:
		var spans: Array = [j, j + 1] if creased else [j]
		var before := rings[j if creased else maxi(j - 1, 0)]
		var after := rings[mini(j + 1, last)]
		for k: int in spans:
			var ring := rings[k]
			if not tints.is_empty():
				_color = Color(tints[j if creased else k], own.a)
			for i in sides:
				var around := before[(i + 1) % sides] - before[i - 1] + after[(i + 1) % sides] - after[i - 1]
				_add(ring[i], (around.cross(after[i] - before[i]) * sign).normalized())
	var stride := sides * 2 if creased else sides
	var base := _vertices.size() - (last * stride if creased else (last + 1) * sides)
	for j in last:
		var first := base + j * stride
		_band(first, first + sides, sides, sign < 0)
	if capped:
		_color = own if tints.is_empty() else Color(tints[0], own.a)
		_cap(rings[0], rings[0][0] - rings[1][0])
		_color = own if tints.is_empty() else Color(tints[tints.size() - 1], own.a)
		_cap(rings[last], rings[last][0] - rings[last - 1][0])
	_color = own


## rows are (distance along -Z, radius) pairs. Crisp machined shoulders.
func lathe(frame: Transform3D, rows: PackedVector2Array, sides := 16, tints := PackedColorArray(), capped := true) -> void:
	var rings: Array[PackedVector3Array] = []
	for row in rows:
		rings.append(section(frame * Vector3(0, 0, -row.x), frame.basis.x * row.y, frame.basis.y * row.y, sides))
	loft(rings, true, capped, tints)


## Smooth-normal lathe along -Z for sculpted organic/tapered profiles.
func lathe_smooth(frame: Transform3D, rows: PackedVector2Array, sides := 16, tints := PackedColorArray(), capped := true) -> void:
	var rings: Array[PackedVector3Array] = []
	for row in rows:
		rings.append(section(frame * Vector3(0, 0, -row.x), frame.basis.x * row.y, frame.basis.y * row.y, sides))
	loft(rings, false, capped, tints)


## Rounded/chamfered cylinder along -Z with smooth barrel normals.
func cylinder(frame: Transform3D, length: float, r_start: float, r_end: float, sides := 16, bevel := 0.0, capped := true) -> void:
	var rows := PackedVector2Array()
	if bevel > 0.0 and length > bevel * 2.5:
		rows.append(Vector2(0.0, maxf(0.0002, r_start - bevel)))
		rows.append(Vector2(bevel, r_start))
		rows.append(Vector2(length - bevel, r_end))
		rows.append(Vector2(length, maxf(0.0002, r_end - bevel)))
	else:
		rows.append(Vector2(0.0, r_start))
		rows.append(Vector2(length, r_end))
	lathe_smooth(frame, rows, sides, PackedColorArray(), capped)


## Smooth beveled box using lofted superellipse cross-sections.
func smooth_box(frame: Transform3D, size: Vector3, bevel := .002, sides := 16, square := 4.5) -> void:
	var half := size * .5
	bevel = minf(bevel, minf(half.x, minf(half.y, half.z)) * .45)
	var rings: Array[PackedVector3Array] = []
	for row: Vector2 in [
		Vector2(-half.z, bevel),
		Vector2(-half.z + bevel * 0.35, bevel * 0.35),
		Vector2(-half.z + bevel, 0.0),
		Vector2(half.z - bevel, 0.0),
		Vector2(half.z - bevel * 0.35, bevel * 0.35),
		Vector2(half.z, bevel)
	]:
		var rx := maxf(0.0002, half.x - row.y)
		var ry := maxf(0.0002, half.y - row.y)
		rings.append(section(frame * Vector3(0, 0, row.x), frame.basis.x * rx, frame.basis.y * ry, sides, square))
	loft(rings, false, true)


## Loft a variable-radius smooth tube along a 3D path.
func tube(path: PackedVector3Array, radii: PackedFloat32Array, sides := 10, smooth_path := 3, capped := true) -> void:
	var curve := PackedVector3Array()
	var r_curve := PackedFloat32Array()
	for i in path.size() - 1:
		var r0 := radii[mini(i, radii.size() - 1)]
		var r1 := radii[mini(i + 1, radii.size() - 1)]
		for k in smooth_path:
			var t := k / float(smooth_path)
			curve.append(path[i].cubic_interpolate(path[i + 1], path[maxi(0, i - 1)], path[mini(i + 2, path.size() - 1)], t))
			r_curve.append(lerpf(r0, r1, t))
	curve.append(path[path.size() - 1])
	r_curve.append(radii[radii.size() - 1])
	var rings: Array[PackedVector3Array] = []
	for i in curve.size():
		var ahead := (curve[mini(i + 1, curve.size() - 1)] - curve[maxi(i - 1, 0)]).normalized()
		var ref := Vector3.UP if absf(ahead.y) < 0.92 else Vector3.RIGHT
		var side := ahead.cross(ref).normalized()
		var up := side.cross(ahead).normalized()
		var r := r_curve[i]
		rings.append(section(curve[i], side * r, up * r, sides, 2.0))
	loft(rings, false, capped)


## Grooves run the length of the part: barrel flutes and knurled knobs.
func fluted(frame: Transform3D, from: float, to: float, outer: float, inner: float, flutes: int) -> void:
	var rings: Array[PackedVector3Array] = []
	var bevel := (outer - inner) * 2.0
	for row: Vector2 in [Vector2(from, 0), Vector2(from + bevel, 1), Vector2(to - bevel, 1), Vector2(to, 0)]:
		var ring := PackedVector3Array()
		for i in flutes * 4:
			var angle := TAU * i / (flutes * 4)
			var radius := lerpf(outer, inner, row.y) if i % 4 >= 2 else outer
			ring.append(frame * Vector3(cos(angle) * radius, sin(angle) * radius, -row.x))
		rings.append(ring)
	var first := _vertices.size()
	loft(rings)
	# Smooth shading alone hides shallow grooves. Shade their floors instead.
	for j: int in [1, 2]:
		for i in flutes * 4:
			if i % 4 >= 2:
				var at := first + j * flutes * 4 + i
				_colors[at] = _colors[at].darkened(.55)


## A ring around Z with an octagonal wire.
func ring(frame: Transform3D, inner: float, outer: float, depth: float, sides := 32) -> void:
	var rows := PackedVector2Array()
	var middle := (inner + outer) * .5
	var wire := (outer - inner) * .5
	for i in 8:
		var angle := TAU * (i + .5) / 8
		rows.append(Vector2(cos(angle) * depth * .54, middle + sin(angle) * wire * 1.08))
	var rings: Array[PackedVector3Array] = []
	for i in sides:
		var angle := TAU * i / sides
		var spoke := Vector3(cos(angle), sin(angle), 0)
		var wires := PackedVector3Array()
		for k in 8:
			wires.append(frame * (spoke * rows[k].y + Vector3.BACK * rows[k].x))
		rings.append(wires)
	rings.append(rings[0])
	loft(rings, false, false)


func box(frame: Transform3D, size: Vector3, bevel := .0015) -> void:
	var half := size * .5
	bevel = minf(bevel, minf(half.x, minf(half.y, half.z)) * .8)
	var rings: Array[PackedVector3Array] = []
	for row: Vector2 in [Vector2(-half.z, bevel), Vector2(-half.z + bevel, 0), Vector2(half.z - bevel, 0), Vector2(half.z, bevel)]:
		var x := half.x - row.y
		var y := half.y - row.y
		var ring := PackedVector3Array()
		for p: Vector2 in [Vector2(x, y - bevel), Vector2(x - bevel, y), Vector2(bevel - x, y), Vector2(-x, y - bevel),
				Vector2(-x, bevel - y), Vector2(bevel - x, -y), Vector2(x - bevel, -y), Vector2(x, bevel - y)]:
			ring.append(Vector3(p.x, p.y, row.x))
		rings.append(ring)
	# Facet each side by splitting the outline into flat strips.
	var first := _vertices.size()
	for j in 3:
		for i in 8:
			var next := (i + 1) % 8
			_facet(frame, [rings[j][i], rings[j + 1][i], rings[j + 1][next], rings[j][next]])
	for j: int in [0, 3]:
		_cap(rings[j], Vector3.BACK * (j - 1))
	for i in range(_vertices.size() - 16, _vertices.size()):
		_vertices[i] = frame * _vertices[i]
		_normals[i] = (frame.basis * _normals[i]).normalized()
	for i in range(first, _vertices.size()):
		_grain[i] = Vector2(_vertices[i].z, _vertices[i].y + _vertices[i].x * .6)


func _facet(frame: Transform3D, corners: Array[Vector3]) -> void:
	var first := _vertices.size()
	var normal := (corners[2] - corners[0]).cross(corners[1] - corners[3])
	var clockwise := normal.dot(corners[0] + corners[2]) > 0
	normal = (frame.basis * (normal if clockwise else -normal)).normalized()
	for corner in corners:
		_add(frame * corner, normal)
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3] if clockwise
		else [first, first + 2, first + 1, first, first + 3, first + 2])


## Bend a flat or round bar through a path. flat is the ribbon's broad direction.
func sweep(path: PackedVector3Array, width: float, thickness: float, flat: Vector3, sides := 8, smooth_path := 3) -> void:
	var curve := PackedVector3Array()
	for i in path.size() - 1:
		for k in smooth_path:
			curve.append(path[i].cubic_interpolate(path[i + 1], path[maxi(0, i - 1)], path[mini(i + 2, path.size() - 1)], k / float(smooth_path)))
	curve.append(path[path.size() - 1])
	var rings: Array[PackedVector3Array] = []
	for i in curve.size():
		var ahead := curve[mini(i + 1, curve.size() - 1)] - curve[maxi(i - 1, 0)]
		var side := (flat - ahead * flat.dot(ahead) / ahead.length_squared()).normalized()
		rings.append(section(curve[i], side * width, ahead.cross(side).normalized() * thickness, sides, 3.0))
	loft(rings)


## Repeat everything so far as its own reflection, on bones shifted by offset.
func mirror_x(offset: int) -> void:
	var count := _vertices.size()
	var flip := Vector3(-1, 1, 1)
	for i in count:
		_vertices.append(_vertices[i] * flip)
		_normals.append(_normals[i] * flip)
		_owners.append(_owners[i] + offset)
	_colors.append_array(_colors.duplicate())
	_finish.append_array(_finish.duplicate())
	_grain.append_array(_grain.duplicate())
	for i in range(0, _indices.size(), 3):
		_indices.append_array([_indices[i] + count, _indices[i + 2] + count, _indices[i + 1] + count])


func commit(rigged := true) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _grain
	arrays[Mesh.ARRAY_TEX_UV2] = _finish
	arrays[Mesh.ARRAY_INDEX] = _indices
	if rigged:
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		bones.resize(_owners.size() * 4)
		weights.resize(_owners.size() * 4)
		for i in _owners.size():
			bones[i * 4] = _owners[i]
			weights[i * 4] = 1
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Bake into a skeleton. The skin is bound to the parts' own origins, so each
## bone pose is simply where that part is now.
func rig(names: PackedStringArray, material: Material) -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	var skin := Skin.new()
	for i in names.size():
		skeleton.add_bone(names[i])
		skin.add_bind(i, Transform3D.IDENTITY)
	var instance := MeshInstance3D.new()
	instance.mesh = commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.skin = skin
	# Parts travel far from their bind pose.
	instance.custom_aabb = AABB(Vector3.ONE * -1.6, Vector3.ONE * 3.2)
	skeleton.add_child(instance)
	instance.skeleton = NodePath("..")
	return skeleton
