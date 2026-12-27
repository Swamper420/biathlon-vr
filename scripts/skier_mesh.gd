extends RefCounted
## Builds athletes as one vertex-colored skin each (1 draw call per skier).
## The body is lofted around a bind pose with blended joints and baked vertex AO, and wears
## what biathletes wear: knit race suit, bib, visor, hat, boots, skis, carbon poles and rifle.
## Geometry templates are shared and only recolored between lanes.

# Dyed fabric: no channel near the ends, see the albedo table in docs/REALISM.md.
const COLORS := [Color("2a4f86"), Color("a02c26"), Color("2c5f4c"), Color("55586a"), Color("b8792c"), Color("6b2438")]
enum { PELVIS, SPINE, CHEST, HEAD, RIFLE, SIDE }
# Offsets from SIDE + 8 * index, left then right.
enum { THIGH, SHIN, FOOT, SKI, UPPER, FORE, HAND, POLE }
const BONES := 21
const CENTER_NAMES := ["pelvis", "spine", "chest", "head", "rifle"]
const SIDE_NAMES := ["thigh", "shin", "foot", "ski", "upper", "fore", "hand", "pole"]

# Bind pose joints, for the right side where they come in pairs.
const PELVIS_AT := Vector3(0, .93, 0)
const SPINE_AT := Vector3(0, 1.06, 0)
const CHEST_AT := Vector3(0, 1.23, 0)
const HEAD_AT := Vector3(0, 1.5, -.01)
const HIP_AT := Vector3(.095, .915, 0)
const KNEE_AT := Vector3(.098, .487, -.012)
const SHOULDER_AT := Vector3(.178, 1.385, 0)
const ARM_DIRECTION := Vector3(.42, -.9, 0)
const THIGH_LENGTH := .428
const SHIN_LENGTH := .405
const UPPER_LENGTH := .285
const FORE_LENGTH := .255
const POLE_LENGTH := 1.42

enum {
	INK, NAVY, SNOW, TEAM, SHADE, ACCENT, SKIN, BLUSH, HAIR,
	LENS, WOOD, WOOD_DARK, STEEL, GLOVE, FRAME, CORK
}
# What each slot is made of, as kind + roughness for athlete.gdshader. Moulded parts of the
# same colour are glossier and carry no knit.
const FINISH := [1.62, 1.56, 1.66, 1.54, 1.56, 1.60, 4.52, 4.46, 0.70, 0.07, 0.44, 0.50, 3.38, 2.58, 0.36, 0.82]
const MOULDED := .34
# Skin, hair, headwear style, visor tint, trim color.
const LOOKS := [
	["d9a88a", "4a3021", "hat", "2b1a12", "c9ccd0"],
	["7a4e34", "1c1614", "band", "10171c", "c9ccd0"],
	["dcae96", "a07a45", "tail", "1a1416", "b9bdc2"],
	["b07c56", "2a1e1a", "pom", "20190f", "a8adb4"],
	["50342a", "161212", "hat", "10181a", "1d2430"],
	["d8a98e", "7a4024", "tail", "121820", "c4c0b8"],
]
# Strokes in a unit box, drawn as mitred ribbons.
const DIGITS := [
	[[Vector2(-.27,.68), Vector2(.05,.9), Vector2(.05,0)]],
	[[Vector2(-.38,.66), Vector2(-.22,.9), Vector2(.2,.9), Vector2(.37,.74), Vector2(.35,.56), Vector2(-.3,.1), Vector2(.42,.1)]],
	[[Vector2(-.38,.9), Vector2(.3,.9), Vector2(-.02,.56), Vector2(.2,.55), Vector2(.37,.42), Vector2(.37,.24), Vector2(.18,.1), Vector2(-.18,.1), Vector2(-.38,.25)]],
	[[Vector2(.06,1), Vector2(-.36,.3), Vector2(.45,.3)], [Vector2(.17,.58), Vector2(.17,0)]],
	[[Vector2(.36,.9), Vector2(-.28,.9), Vector2(-.32,.55), Vector2(.16,.57), Vector2(.37,.43), Vector2(.37,.24), Vector2(.18,.1), Vector2(-.18,.1), Vector2(-.38,.23)]],
	[[Vector2(.3,.9), Vector2(-.12,.9), Vector2(-.37,.66), Vector2(-.37,.24), Vector2(-.18,.1), Vector2(.18,.1), Vector2(.37,.24), Vector2(.37,.4), Vector2(.18,.54), Vector2(-.3,.54)]],
]
# Four colors mean front, outer, back and inner faces.
const VEST := [SNOW, TEAM, SNOW, TEAM]
const TIGHTS := [NAVY, TEAM, NAVY, NAVY]
const JACKET := [TEAM, SHADE, TEAM, SHADE]
const COLLAR := [INK, INK, INK, INK]

# Sculpted athletic torso: defined glutes & hips, narrow tapered waist,
# contoured ribcage & pectorals, broad athletic shoulders, fitted racing collar & neck gaiter.
# Columns: y, half_w, front_d, back_d, tones, bone_a, bone_b, blend, z_offset, ao_factor
const TORSO := [
	[.795, 0, 0, 0, NAVY, PELVIS, PELVIS, 0.0, 0.0, 0.72],
	[.822, .102, .068, .094, NAVY, PELVIS, PELVIS, 0.0, 0.004, 0.80],
	[.868, .152, .090, .140, NAVY, PELVIS, PELVIS, 0.0, 0.008, 0.88],
	[.918, .162, .098, .142, TIGHTS, PELVIS, PELVIS, 0.0, 0.006, 0.94],
	[.964, .148, .094, .118, TIGHTS, PELVIS, PELVIS, 0.0, 0.002, 0.96],
	[.996, .130, .087, .096, INK, PELVIS, SPINE, .20, 0.0, 0.92],
	[1.006, .138, .095, .103, INK, PELVIS, SPINE, .24, 0.0, 0.98],
	[1.028, .135, .096, .101, TEAM, PELVIS, SPINE, .45, 0.0, 0.97],
	[1.068, .134, .100, .098, VEST, SPINE, SPINE, 0.0, -0.002, 0.98],
	[1.128, .144, .110, .102, VEST, SPINE, CHEST, .22, -0.004, 1.00],
	[1.198, .162, .122, .114, VEST, SPINE, CHEST, .58, -0.005, 1.02],
	[1.272, .180, .132, .126, VEST, CHEST, CHEST, 0.0, -0.006, 1.04],
	[1.335, .192, .126, .130, VEST, CHEST, CHEST, 0.0, -0.004, 1.05],
	[1.384, .194, .110, .124, JACKET, CHEST, CHEST, 0.0, -0.002, 1.06],
	[1.418, .172, .092, .110, TEAM, CHEST, CHEST, 0.0, 0.0, 1.04],
	[1.445, .126, .078, .094, TEAM, CHEST, CHEST, 0.0, 0.0, 0.98],
	[1.468, .084, .068, .080, SHADE, CHEST, HEAD, .15, 0.0, 0.88],
	[1.488, .073, .067, .074, COLLAR, CHEST, HEAD, .35, 0.0, 0.92],
	[1.528, .069, .068, .072, INK, HEAD, HEAD, 0.0, -0.004, 0.90],
	[1.544, .054, .056, .058, INK, HEAD, HEAD, 0.0, -0.006, 0.84],
]

static var _templates := {}
static var _meshes := {}
static var _material: ShaderMaterial
static var _rests: Array[Transform3D] = []

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _slots := PackedByteArray()
var _ao := PackedFloat32Array()
var _cloth := PackedVector2Array() # Unrolled position in metres.
var _surface := PackedVector2Array() # Finish and creasing.
var _hard := false
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()
var _indices := PackedInt32Array()
var _bone := 0
var _side := 1
var _fine := true


## Right-handed frame with Y along the limb and the joint folding towards -Z.
static func limb(direction: Vector3, fold: Vector3) -> Basis:
	var back := (direction * fold.dot(direction) - fold)
	if back.length_squared() < 1e-8:
		back = direction.cross(Vector3.RIGHT)
		if back.length_squared() < 1e-8:
			back = direction.cross(Vector3.UP)
	back = back.normalized()
	return Basis(direction.cross(back), direction, back)


## Analytical 2-bone IK solver. Returns [upper_transform, fore_transform, joint_pos].
## Handles full reach, near-zero reach, and degenerate pole directions cleanly.
static func solve_two_bone(a: Vector3, b: Vector3, fold: Vector3, upper: float, fore: float) -> Array:
	var delta := b - a
	var reach := maxf(delta.length(), .04)
	var axis := delta / reach
	var max_reach := upper + fore - .002
	var stretch := maxf(1.0, reach / max_reach)
	var u := upper * stretch
	var f := fore * stretch
	var along := clampf((reach * reach + u * u - f * f) / (2.0 * reach), -u * .995, u * .995)
	var bend := fold - axis * fold.dot(axis)
	if bend.length_squared() < 1e-6:
		bend = axis.cross(Vector3.UP)
		if bend.length_squared() < 1e-6:
			bend = axis.cross(Vector3.RIGHT)
	bend = bend.normalized()
	var joint := a + axis * along + bend * sqrt(maxf(0.0, u * u - along * along))
	var d0 := (joint - a).normalized()
	var d1 := (b - joint).normalized()
	var b0 := limb(d0, bend)
	var b1 := limb(d1, bend)
	b0.y *= stretch
	b1.y *= stretch
	return [Transform3D(b0, a), Transform3D(b1, joint), joint]


static func rests() -> Array[Transform3D]:
	if _rests.is_empty():
		_rests.resize(BONES)
		_rests.fill(Transform3D.IDENTITY)
		_rests[PELVIS].origin = PELVIS_AT
		_rests[SPINE].origin = SPINE_AT
		_rests[CHEST].origin = CHEST_AT
		_rests[HEAD].origin = HEAD_AT
		for i in 2:
			var mirror := Vector3(i * 2 - 1, 1, 1)
			var first := SIDE + i * 8
			var hip := HIP_AT * mirror
			var knee := KNEE_AT * mirror
			var leg := limb((knee - hip).normalized(), Vector3.FORWARD)
			_rests[first + THIGH] = Transform3D(leg, hip)
			_rests[first + SHIN] = Transform3D(limb(Vector3.DOWN, Vector3.FORWARD), knee)
			var arm := limb((ARM_DIRECTION * mirror).normalized(), Vector3.BACK)
			var shoulder := SHOULDER_AT * mirror
			_rests[first + UPPER] = Transform3D(arm, shoulder)
			_rests[first + FORE] = Transform3D(arm, shoulder + arm.y * UPPER_LENGTH)
	return _rests


func _vertex(at: Vector3, normal: Vector3, slot: int, a: int, b: int, blend: float, shade := 1.0, cloth := Vector2.INF) -> int:
	_cloth.append(cloth if cloth.is_finite() else Vector2(at.x + at.z, at.y))
	var finish: float = FINISH[slot]
	if _hard and finish >= 1.0 and finish < 2.0:
		finish = MOULDED
	# Stretch fabric creases where a joint gathers it and lies flat between.
	_surface.append(Vector2(finish, .30 + 2.8 * blend * (1.0 - blend)))
	_points.append(at)
	_normals.append(normal)
	_slots.append(slot)
	_ao.append(shade)
	_bones.append_array([a, b, 0, 0])
	_weights.append_array([1.0 - blend, blend, 0.0, 0.0])
	return _points.size() - 1


func _flat(a: Vector3, b: Vector3, c: Vector3, d: Vector3, slot: int, shade := 1.0) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 1e-12:
		normal = (d - a).cross(c - a)
	normal = normal.normalized()
	var first := _points.size()
	for point: Vector3 in [a, b, c, d]:
		_vertex(point, normal, slot, _bone, _bone, 0, shade)
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## Stack rings along +Y of the frame with optional anatomical contour shaping.
## Rows hold height, half width, front and back depth, color of the band below,
## then optional bones (5,6,7), depth offset (8), and AO factor (9).
func _loft(rows: Array, frame := Transform3D.IDENTITY, sides := 10, square := 1.0, sculpt := 0) -> void:
	var count := rows.size()
	var grid: Array[PackedVector3Array] = []
	for r_idx in count:
		var row: Array = rows[r_idx]
		var ring := PackedVector3Array()
		var offset: float = row[8] if row.size() > 8 else 0.0
		var y_val: float = row[0]
		for i in sides:
			var angle := TAU * (i + .5) / sides
			var sa := sin(angle)
			var ca := cos(angle)
			var x: float = signf(sa) * pow(absf(sa), square) * float(row[1])
			var z: float = signf(ca) * pow(absf(ca), square) * float(row[3] if ca > 0 else row[2]) + offset
			if sculpt == 1:
				# Anatomical torso sculpting: sternum/pectoral fullness, spine groove, glute curve.
				if y_val > 1.15 and y_val < 1.38 and ca < -0.2:
					var pec := sin(clampf(absf(sa) * 2.1, 0.0, PI)) * smoothstep(1.14, 1.28, y_val) * (1.0 - smoothstep(1.30, 1.40, y_val))
					z -= pec * 0.011
					# Subtle sternum hollow in the center of the chest.
					z += (1.0 - smoothstep(0.0, 0.35, absf(sa))) * 0.005 * smoothstep(1.16, 1.32, y_val)
				if ca > 0.35 and y_val > 0.94 and y_val < 1.40:
					# Subtle spinal furrow along the center back.
					z -= (1.0 - smoothstep(0.0, 0.32, absf(sa))) * 0.007
				if ca > 0.25 and y_val > 0.83 and y_val < 0.95:
					# Sculpted glute fullness on left/right sides.
					z += sin(clampf(absf(sa) * 2.2, 0.0, PI)) * 0.008
			elif sculpt == 2:
				# Anatomical head sculpting: cheekbones, tapered jaw/chin, slight brow ridge.
				if ca < -0.25 and y_val > 1.53 and y_val < 1.62:
					# Tapered chin/jawline narrowing toward front center.
					x *= lerpf(0.86, 1.0, smoothstep(1.52, 1.63, y_val))
				if ca < -0.35 and y_val > 1.61 and y_val < 1.65:
					# Subtle cheekbone fullness.
					x *= 1.04
			ring.append(frame * Vector3(x, y_val, z))
		grid.append(ring)
	var shared := {}
	var girth := 0.0
	for row: Array in rows:
		girth = maxf(girth, (float(row[1]) + float(row[2])) * PI)
	for r in range(1, count):
		var tones: Variant = rows[r][4]
		for i in sides:
			var slot: int
			if tones is Array:
				var facing := frame.basis * Vector3(sin(TAU * (i + 1.0) / sides), 0, cos(TAU * (i + 1.0) / sides))
				var part := 1 if facing.x * _side > 0 else 3
				if absf(facing.z) > .62:
					part = 0 if facing.z < 0 else 2
				slot = tones[part]
			else:
				slot = tones
			var corners: Array[int] = []
			for corner: Vector2i in [Vector2i(r - 1, i), Vector2i(r, i), Vector2i(r, i + 1), Vector2i(r - 1, i + 1)]:
				var key := (corner.x * 64 + corner.y) * 32 + slot
				var cloth := Vector2(corner.y * girth / sides, rows[corner.x][0])
				corner.y %= sides
				if not shared.has(key):
					var ring := grid[corner.x]
					var around := ring[(corner.y + 1) % sides] - ring[corner.y - 1]
					var up := grid[mini(corner.x + 1, count - 1)][corner.y] - grid[maxi(corner.x - 1, 0)][corner.y]
					var normal := around.cross(up)
					if around.length_squared() < 1e-9:
						normal = frame.basis.y * (1.0 if corner.x > 0 else -1.0)
					normal = normal.normalized()
					var row: Array = rows[corner.x]
					var bound := row.size() > 5
					var ao_val: float = row[9] if row.size() > 9 else 1.0
					# Gentle directional AO: slightly deeper shadow on downward-facing undersides.
					var shade := clampf(ao_val * (0.94 + 0.08 * normal.y), 0.65, 1.08)
					shared[key] = _vertex(ring[corner.y], normal, slot,
						row[5] if bound else _bone, row[6] if bound else _bone, row[7] if bound else 0.0, shade, cloth)
				corners.append(shared[key])
			_indices.append_array([corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]])


## A chain of beveled sections along a spine. Rows hold center, half width,
## half height, side color and top color.
func _beam(rows: Array, up := Vector3.UP, frame := Transform3D.IDENTITY) -> void:
	var last := PackedVector3Array()
	for r in rows.size():
		var row: Array = rows[r]
		var along: Vector3 = (rows[mini(r + 1, rows.size() - 1)][0] - rows[maxi(r - 1, 0)][0]).normalized()
		var x := along.cross(up).normalized()
		var y := x.cross(along) * float(row[2])
		x *= float(row[1])
		var section := PackedVector3Array()
		for corner: Vector3 in [x + y, x - y, -x - y, -x + y]:
			section.append(frame * (row[0] + corner))
		if r == 0:
			_flat(section[0], section[1], section[2], section[3], row[3], 0.90)
		else:
			for i in 4:
				var shade := 1.04 if i == 0 else (0.78 if i == 2 else 0.92)
				_flat(last[i - 1], section[i - 1], section[i], last[i], row[4] if i == 0 else row[3], shade)
		last = section
	_flat(last[3], last[2], last[1], last[0], rows[-1][3], 0.90)


func _box(center: Vector3, size: Vector3, slot: int, frame := Transform3D.IDENTITY) -> void:
	var half := Vector3.BACK * size.z * .5
	_beam([[center + half, size.x * .5, size.y * .5, slot, slot], [center - half, size.x * .5, size.y * .5, slot, slot]], Vector3.UP, frame)


## Point on the torso, its outward normal and bone blend. The angle starts at
## the chest and grows towards +X.
func _skin(height: float, angle: float, lift: float) -> Array:
	var r := 1
	while r < TORSO.size() - 1 and TORSO[r][0] < height:
		r += 1
	var a: Array = TORSO[r - 1]
	var b: Array = TORSO[r]
	var t := clampf(inverse_lerp(a[0], b[0], height), 0, 1)
	var depth := 2 if absf(angle) < PI * .5 else 3
	var x := signf(sin(angle)) * pow(absf(sin(angle)), .92)
	var z := -signf(cos(angle)) * pow(absf(cos(angle)), .92)
	var wide := lerpf(a[1], b[1], t)
	var deep := lerpf(a[depth], b[depth], t)
	var z_off := lerpf(a[8], b[8], t)
	var normal := Vector3(sin(angle) / maxf(wide, 0.01), 0, -cos(angle) / maxf(deep, 0.01)).normalized()
	normal = (normal + Vector3.UP * (a[1] - b[1]) / maxf(b[0] - a[0], 0.001)).normalized()
	var tight: Array = b if t > .5 else a
	return [Vector3(x * wide, height, z * deep + z_off) + normal * lift, normal, tight[5], tight[6], tight[7]]


## Lay a ribbon of (height, angle) points on the torso.
func _strap(path: Array, width: float, slot: int, lift := .008, shade := 0.96) -> void:
	var previous := []
	for i in path.size():
		var here := _skin(path[i].x, path[i].y, lift)
		var ahead: Vector2 = path[mini(i + 1, path.size() - 1)]
		var behind: Vector2 = path[maxi(i - 1, 0)]
		var along: Vector3 = _skin(ahead.x, ahead.y, lift)[0] - _skin(behind.x, behind.y, lift)[0]
		var across: Vector3 = along.normalized().cross(here[1]) * width * .5
		var pair := []
		for edge: Vector3 in [here[0] + across, here[0] - across]:
			pair.append(_vertex(edge, here[1], slot, here[2], here[3], here[4], shade))
		if not previous.is_empty():
			_indices.append_array([previous[1], pair[1], pair[0], previous[1], pair[0], previous[0]])
		previous = pair


## Draw a contoured race bib panel curved snugly onto the chest or back.
func _bib_plate(y_min: float, y_max: float, angle_center: float, half_arc: float, lift: float) -> void:
	var cols := 6 if _fine else 3
	var rows_n := 4 if _fine else 2
	var y_header := lerpf(y_min, y_max, 0.78)
	var border := 0.012
	# Hem, face, and the sponsor bar along the top.
	_bib_quad(y_min - border, y_max + border, angle_center - half_arc - 0.06, angle_center + half_arc + 0.06, lift - 0.002, cols, rows_n, SNOW, 0.85)
	_bib_quad(y_min, y_header, angle_center - half_arc, angle_center + half_arc, lift, cols, rows_n, SNOW, 1.03)
	_bib_quad(y_header, y_max, angle_center - half_arc, angle_center + half_arc, lift + 0.0005, cols, 1, NAVY, 1.0)


func _bib_quad(y0: float, y1: float, a0: float, a1: float, lift: float, cols: int, rows_n: int, slot: int, shade: float) -> void:
	var grid: Array[Array] = []
	for r in rows_n + 1:
		var y := lerpf(y0, y1, r / float(rows_n))
		var row_ids: Array[int] = []
		for c in cols + 1:
			var ang := lerpf(a0, a1, c / float(cols))
			var pt := _skin(y, ang, lift)
			row_ids.append(_vertex(pt[0], pt[1], slot, pt[2], pt[3], pt[4], shade))
		grid.append(row_ids)
	for r in rows_n:
		for c in cols:
			var v00: int = grid[r][c]
			var v10: int = grid[r + 1][c]
			var v11: int = grid[r + 1][c + 1]
			var v01: int = grid[r][c + 1]
			_indices.append_array([v00, v10, v11, v00, v11, v01])


## Cut the wide corners of a stroke, so printed figures have bowls. Sharp corners stay.
static func _round(line: PackedVector2Array, passes: int) -> PackedVector2Array:
	for pass_index in passes:
		var out := PackedVector2Array([line[0]])
		for i in range(1, line.size() - 1):
			var into := line[i] - line[i - 1]
			var on := line[i + 1] - line[i]
			if absf(into.angle_to(on)) > 1.35:
				out.append(line[i])
			else:
				out.append_array([line[i] - into * .25, line[i] + on * .25])
		out.append(line[line.size() - 1])
		line = out
	return line


func _digit(number: int, height: float, angle: float, size: Vector2, lift: float) -> void:
	var stroke := .088
	for line: Array in DIGITS[number]:
		var spine := _round(PackedVector2Array(line), 2 if _fine else 0)
		var previous := []
		for i in spine.size():
			var into := (spine[i] - spine[maxi(i - 1, 0)]).normalized()
			var out := (spine[mini(i + 1, spine.size() - 1)] - spine[i]).normalized()
			if i == 0:
				into = out
			elif i == spine.size() - 1:
				out = into
			var miter := (into.orthogonal() + out.orthogonal()).normalized()
			miter *= stroke / maxf(.55, miter.dot(into.orthogonal()))
			var pair := []
			for edge: Vector2 in [spine[i] + miter, spine[i] - miter]:
				var around := angle - edge.x * size.x / .16
				var at := _skin(height + (edge.y - .5) * size.y, around, lift)
				pair.append(_vertex(at[0], at[1], INK, at[2], at[3], at[4], 0.92))
			if i > 0:
				_indices.append_array([previous[1], pair[1], pair[0], previous[1], pair[0], previous[0]])
			previous = pair


func _torso() -> void:
	_side = 1
	_hard = false
	_loft(TORSO, Transform3D.IDENTITY, 24 if _fine else 10, .92, 1 if _fine else 0)
	# Crisp front & back race bib plates with contrasting borders.
	_bib_plate(1.14, 1.38, 0.0, 0.56, .005 if _fine else .008)
	_bib_plate(1.13, 1.37, PI - .58, 0.52, .005 if _fine else .008)
	# Rifle harness over both shoulders, joined by a padded chest & waist strap.
	for side in [-1, 1]:
		var path := []
		for point: Vector2 in [Vector2(1.33,2.62), Vector2(1.40,2.50), Vector2(1.442,2.05), Vector2(1.454,1.57),
				Vector2(1.434,1.05), Vector2(1.388,.74), Vector2(1.30,.68), Vector2(1.20,.74), Vector2(1.14,1.05),
				Vector2(1.12,1.55), Vector2(1.13,2.20), Vector2(1.15,2.75)]:
			path.append(Vector2(point.x, point.y * side))
		_strap(path, .034, INK, .010, 0.90)
		if _fine:
			# Padded shoulder yoke and the buckle below it.
			_strap([Vector2(1.44, 1.85 * side), Vector2(1.452, 1.55 * side), Vector2(1.432, 1.15 * side)], .042, NAVY, .012, 0.96)
			_strap([Vector2(1.338,.70*side), Vector2(1.30,.68*side), Vector2(1.262,.69*side)], .038, INK, .013, 1.05)
	if _fine:
		# Front collar zipper seam + metallic zipper pull.
		_strap([Vector2(1.52, 0.0), Vector2(1.46, 0.0), Vector2(1.39, 0.0)], .012, INK, .006, 0.88)
		_strap([Vector2(1.495, 0.0), Vector2(1.472, 0.0)], .018, STEEL, .009, 1.08)
		# Horizontal sternum stabilizer strap connecting the two shoulder harness straps.
		_strap([Vector2(1.30, -.68), Vector2(1.30, -.34), Vector2(1.30, 0.0), Vector2(1.30, .34), Vector2(1.30, .68)], .020, INK, .011, 0.90)
		_strap([Vector2(1.30, -.10), Vector2(1.30, .10)], .028, FRAME, .013, 1.04)
	_bone = CHEST
	# Contoured ergonomic back plate between the harness and the rifle stock.
	var plate := Transform3D(Basis.IDENTITY, Vector3(-.042, 1.24, .136))
	_loft([[-.115, 0, 0, 0, INK], [-.105, .034, .012, .015, INK], [-.06, .045, .015, .019, NAVY],
		[.06, .045, .015, .019, NAVY], [.105, .034, .012, .015, INK], [.115, 0, 0, 0, INK]], plate, 8 if _fine else 5, .88)


func _limbs(index: int) -> void:
	_hard = false
	_side = index * 2 - 1
	var first := SIDE + index * 8
	var frames := rests()
	var thigh := first + THIGH
	var shin := first + SHIN
	var stripe := [NAVY, TEAM, NAVY, NAVY]
	var guard := [NAVY, SHADE, NAVY, NAVY]
	# Sculpted athletic leg: muscular quad & hamstring, articulated knee pad, defined calf, slim ankle.
	_loft([
		[-.035, 0, 0, 0, NAVY, PELVIS, PELVIS, 0.0, 0.0, 0.72],
		[-.005, .064, .078, .094, stripe, PELVIS, thigh, .35, 0.0, 0.84],
		[.060, .084, .095, .108, stripe, PELVIS, thigh, .80, 0.0, 0.94],
		[.145, .086, .099, .100, stripe, thigh, thigh, 0.0, -0.004, 1.00],
		[.245, .077, .090, .080, stripe, thigh, thigh, 0.0, -0.003, 0.99],
		[.335, .064, .074, .065, stripe, thigh, thigh, 0.0, 0.0, 0.97],
		[.382, .057, .068, .055, stripe, thigh, shin, .15, -0.002, 0.95],
		[.408, .056, .070, .052, stripe, thigh, shin, .32, -0.004, 1.02],
		[.432, .055, .069, .051, stripe, thigh, shin, .52, -0.003, 1.02],
		[.470, .054, .062, .055, guard, thigh, shin, .80, 0.0, 0.98],
		[.538, .059, .055, .074, guard, shin, shin, 0.0, 0.005, 1.00],
		[.605, .058, .050, .078, guard, shin, shin, 0.0, 0.006, 0.98],
		[.682, .047, .044, .059, guard, shin, shin, 0.0, 0.002, 0.95],
		[.732, .042, .041, .049, NAVY, shin, shin, 0.0, 0.0, 0.96],
		[.748, .048, .050, .055, INK, shin, shin, 0.0, 0.0, 0.92],
		[.808, .046, .049, .051, INK, shin, shin, 0.0, 0.0, 0.90],
		[.862, .045, .049, .051, INK, shin, shin, 0.0, 0.0, 0.88],
	], frames[thigh], 16 if _fine else 7, .96)
	var upper := first + UPPER
	var fore := first + FORE
	var sleeve := [TEAM, SHADE, TEAM, SHADE]
	var forearm := [NAVY, NAVY, NAVY, NAVY]
	# Sculpted athletic arm: rounded deltoid cap, defined bicep/tricep, tapered athletic forearm & cuff.
	_loft([
		[-.070, .012, .018, .018, TEAM, CHEST, CHEST, 0.0, 0.0, 0.86],
		[-.042, .042, .052, .054, TEAM, CHEST, CHEST, 0.0, 0.0, 0.95],
		[-.006, .060, .068, .068, TEAM, CHEST, upper, .40, 0.0, 1.02],
		[.044, .063, .069, .066, sleeve, CHEST, upper, .85, 0.0, 1.04],
		[.108, .056, .060, .057, sleeve, upper, upper, 0.0, 0.0, 1.00],
		[.142, .052, .055, .053, sleeve, upper, upper, 0.0, 0.0, 1.02],
		[.158, .051, .054, .052, sleeve, upper, upper, 0.0, 0.0, 1.03],
		[.230, .045, .048, .043, sleeve, upper, fore, .10, 0.0, 0.96],
		[.285, .042, .045, .043, sleeve, upper, fore, .50, 0.0, 0.95],
		[.335, .046, .049, .047, forearm, upper, fore, .88, 0.0, 0.98],
		[.395, .043, .046, .042, forearm, fore, fore, 0.0, 0.0, 0.97],
		[.468, .035, .037, .035, forearm, fore, fore, 0.0, 0.0, 0.95],
		[.540, .028, .030, .029, INK, fore, fore, 0.0, 0.0, 0.92],
	], frames[upper], 14 if _fine else 6, .96)
	_boot(first + FOOT)
	_glove(first + HAND)


# Boot space starts on the ski below the ankle. The toe points to -Z.
func _boot(bone: int) -> void:
	_bone = bone
	_hard = true
	var axis := Transform3D(Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN), Vector3.ZERO)
	# Sleek contoured XC racing boot from molded heel counter to aerodynamic toe box.
	_loft([
		[-.092, .016, .026, 0, INK, bone, bone, 0.0, -.018, 0.85],
		[-.084, .036, .084, .015, INK, bone, bone, 0.0, -.018, 0.90],
		[-.044, .040, .122, .020, INK, bone, bone, 0.0, -.018, 0.98],
		[.018, .042, .114, .021, INK, bone, bone, 0.0, -.018, 1.00],
		[.068, .044, .076, .021, INK, bone, bone, 0.0, -.018, 1.02],
		[.126, .044, .051, .020, ACCENT, bone, bone, 0.0, -.018, 1.02],
		[.174, .036, .034, .016, INK, bone, bone, 0.0, -.018, 0.98],
		[.198, .015, .014, .010, INK, bone, bone, 0.0, -.018, 0.90],
		[.204, 0, 0, 0, INK, bone, bone, 0.0, -.018, 0.85],
	], axis, 14 if _fine else 6, .92)
	# Tapered carbon racing sole with heel lug & toe flex bar.
	var sole := Transform3D(Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN), Vector3(0, .008, 0))
	_loft([
		[-.094, .024, .009, .009, INK],
		[-.056, .036, .010, .010, INK],
		[.060, .040, .010, .010, INK],
		[.168, .036, .009, .009, INK],
		[.200, .016, .007, .007, STEEL],
		[.204, 0, 0, 0, STEEL],
	], sole, 8 if _fine else 5, .82)
	if _fine:
		# Articulated carbon ankle cuff & high-contrast power strap.
		_loft([
			[-.054, .043, .016, .016, INK],
			[-.036, .045, .017, .017, INK],
			[-.022, .044, .016, .016, INK],
			[-.016, .039, .013, .013, INK],
		], Transform3D(Basis.IDENTITY, Vector3(0, .106, .012)), 12, .92)
		# Molded carbon heel counter cradle.
		_box(Vector3(0, .044, .084), Vector3(.064, .052, .024), INK)
		# Waterproof lace zipper ridge down the instep.
		_beam([
			[Vector3(0, .082, -.02), .007, .006, INK, STEEL],
			[Vector3(0, .056, -.10), .007, .006, INK, STEEL],
			[Vector3(0, .042, -.16), .006, .005, INK, INK],
		])


# Glove space holds the pole along Y with the wrist towards +Z.
func _glove(bone: int) -> void:
	_bone = bone
	_hard = false
	var axis := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3.ZERO)
	# Ergonomic contoured race glove with padded knuckles, smooth cuff, and tapered fingers.
	_loft([
		[-.056, 0, 0, 0, GLOVE],
		[-.051, .021, .029, .031, GLOVE],
		[-.030, .033, .042, .044, GLOVE],
		[.0, .036, .046, .047, GLOVE],
		[.022, .034, .042, .043, GLOVE],
		[.046, .031, .034, .035, GLOVE],
		[.064, .032, .034, .034, INK],
		[.070, .038, .039, .039, INK],
		[.106, .041, .043, .043, INK],
		[.112, .034, .035, .035, INK],
	], axis, 12 if _fine else 6, .94)
	if not _fine:
		return
	var thumb := Transform3D(Basis(Vector3.BACK, _side * .25) * Basis(Vector3.RIGHT, -PI * .5 - .35), Vector3(-_side * .033, .016, .022))
	_loft([
		[-.012, 0, 0, 0, GLOVE], [0, .012, .013, .013, GLOVE],
		[.028, .012, .013, .013, GLOVE], [.052, .010, .011, .011, GLOVE], [.061, 0, 0, 0, GLOVE]
	], thumb, 8, .95)


func _equipment(index: int) -> void:
	_side = index * 2 - 1
	_hard = true
	_bone = SIDE + index * 8 + SKI
	# Sleek cambered racing ski with realistic arch camber, racing graphic stripe,
	# dark P-Tex base, and smoothly upturned shovel tip.
	var deck := [
		[.88, .012, .005, .014, SNOW],
		[.84, .019, .006, .012, SNOW],
		[.76, .0215, .007, .011, SNOW],
		[.60, .022, .009, .013, INK],
		[.52, .022, .0095, .015, INK],
		[.44, .022, .010, .017, INK],
		[.26, .0215, .0125, .021, INK],
		[.10, .0215, .015, .023, INK],
		[.08, .0215, .015, .023, INK],
		[-.24, .0215, .015, .023, INK],
		[-.26, .0215, .015, .023, INK],
		[-.48, .022, .011, .018, TEAM],
		[-.56, .022, .0105, .016, TEAM],
		[-.64, .022, .010, .015, SNOW],
		[-.70, .022, .009, .014, SNOW],
		[-.78, .0225, .008, .013, SNOW],
		[-.86, .022, .0065, .016, SNOW],
		[-.92, .021, .0058, .028, SNOW],
		[-.97, .0185, .0052, .048, INK],
		[-1.01, .013, .0045, .074, INK],
		[-1.04, .005, .0035, .095, INK],
	]
	var rows := []
	for i in deck.size():
		if _fine or i % 3 == 0 or i > 16:
			var row: Array = deck[i]
			rows.append([Vector3(0, row[3], row[0]), row[1], row[2], INK, row[4]])
	_beam(rows)
	# Detailed NNN binding plate, flexor bumper & front latch clamp.
	var bind := Transform3D(Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN), Vector3(0, .039, 0))
	_loft([
		[-.09, .021, .007, .007, INK],
		[-.05, .024, .009, .009, STEEL],
		[.15, .024, .010, .010, STEEL],
		[.195, .026, .014, .014, INK],
		[.218, .022, .012, .012, INK],
		[.225, 0, 0, 0, INK],
	], bind, 8 if _fine else 4, .82)

	_bone = SIDE + index * 8 + POLE
	var sides := 10 if _fine else 5
	# Tapered carbon-fiber racing pole with ergonomic sculpted cork grip & flared pommel.
	_loft([
		[-1.425, 0, 0, 0, STEEL],
		[-1.395, .0042, .0042, .0042, STEEL],
		[-1.365, .0078, .0078, .0078, INK],
		[-1.26, .0080, .0080, .0080, INK],
		[-1.04, .0086, .0086, .0086, INK],
		[-.62, .0092, .0092, .0092, TEAM],
		[-.52, .0095, .0095, .0095, ACCENT],
		[-.12, .0102, .0102, .0102, INK],
		[-.10, .0145, .0155, .0165, INK],
		[-.080, .0155, .0160, .0180, CORK],
		[-.020, .0165, .0170, .0190, CORK],
		[.034, .0150, .0155, .0180, CORK],
		[.056, .0190, .0190, .0240, INK],
		[.070, .0120, .0120, .0140, INK],
		[.075, 0, 0, 0, INK],
	], Transform3D.IDENTITY, sides, .96)
	# Angled asymmetric racing snow basket with sculpted collar.
	_loft([
		[-1.366, .005, .005, .005, INK],
		[-1.360, .038, .020, .050, INK],
		[-1.351, .038, .020, .050, INK],
		[-1.338, .007, .007, .007, INK],
	], Transform3D.IDENTITY, 10 if _fine else 5)
	if _fine:
		# Ergonomic racing wrist strap loop.
		_beam([
			[Vector3(0, .048, .018), .008, .0025, INK, INK],
			[Vector3(0, .022, .060), .011, .0025, INK, INK],
			[Vector3(0, -.020, .086), .013, .0025, INK, INK],
			[Vector3(0, -.058, .054), .011, .0025, INK, INK],
			[Vector3(0, -.050, .018), .007, .0025, INK, INK],
		])


func _rifle() -> void:
	_bone = RIFLE
	_side = 1
	_hard = true
	# Rows run from muzzle (-Z) to butt (+Z). Front depth is up, back depth is down.
	var bore := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3.ZERO)
	var sides := 12 if _fine else 5
	var steel := Transform3D(bore.basis, Vector3(0, .046, 0))
	# Tapered blued steel match barrel, cylindrical front sight hood, receiver & bolt housing.
	_loft([
		[-.72, 0, 0, 0, INK],
		[-.715, .015, .015, .015, INK],
		[-.625, .015, .015, .015, INK],
		[-.605, .0095, .0095, .0095, STEEL],
		[-.25, .0125, .0125, .0125, STEEL],
		[-.23, .020, .019, .022, INK],
		[.075, .021, .020, .022, INK],
		[.095, .012, .012, .012, STEEL],
		[.102, 0, 0, 0, STEEL],
	], steel, sides, .96)
	# Ergonomic contoured Olympic walnut/laminate biathlon stock with thumbhole contour & buttpad.
	_loft([
		[-.44, .007, .007, .010, WOOD],
		[-.40, .021, .016, .026, WOOD],
		[-.20, .025, .023, .034, WOOD],
		[-.02, .025, .021, .036, WOOD],
		[.04, .021, .012, .050, WOOD_DARK],
		[.10, .019, .012, .050, WOOD_DARK],
		[.14, .021, .026, .076, WOOD],
		[.22, .023, .030, .096, WOOD],
		[.33, .022, .026, .116, WOOD],
		[.352, .022, .026, .118, STEEL],
		[.360, .025, .033, .128, INK],
		[.386, .023, .030, .124, INK],
		[.390, 0, 0, 0, INK],
	], bore, sides, .84)
	# Contoured ergonomic pistol grip.
	var grip := Transform3D(Basis(Vector3.RIGHT, .36), Vector3(0, -.025, .022))
	_loft([
		[0, .017, .021, .021, WOOD], [-.045, .018, .023, .021, WOOD_DARK],
		[-.092, .017, .021, .020, WOOD_DARK], [-.120, .015, .019, .019, INK], [-.124, 0, 0, 0, INK]
	], grip, 8 if _fine else 5, .90)
	# Raised adjustable cheekpiece pad with mounting posts.
	var cheek := Transform3D(bore.basis, Vector3(0, .034, 0))
	_loft([
		[.152, 0, 0, 0, INK], [.168, .018, .015, .015, INK],
		[.298, .018, .015, .015, INK], [.314, 0, 0, 0, INK]
	], cheek, 8 if _fine else 5, .88)
	# Curved 5-round magazine & precision diopter sights.
	var mag := Transform3D(Basis(Vector3.RIGHT, -.18), Vector3(0, -.018, -.115))
	_loft([
		[0, .011, .025, .025, INK], [-.068, .010, .024, .024, INK],
		[-.078, .011, .026, .026, INK], [-.082, 0, 0, 0, INK]
	], mag, 6 if _fine else 4, .82)
	var rear := Transform3D(bore.basis, Vector3(0, .086, 0))
	_loft([
		[.024, 0, 0, 0, INK], [.028, .016, .022, .022, INK],
		[.058, .016, .022, .022, INK], [.062, 0, 0, 0, INK]
	], rear, 8 if _fine else 5, .92)
	var front := Transform3D(bore.basis, Vector3(0, .078, 0))
	_loft([
		[-.676, 0, 0, 0, INK], [-.672, .013, .016, .016, INK],
		[-.640, .013, .016, .016, INK], [-.636, 0, 0, 0, INK]
	], front, 8 if _fine else 5, .95)
	if _fine:
		# Straight-pull Fortner bolt arm.
		var bolt := Transform3D(Basis(Vector3.BACK, -PI * .5), Vector3(.02, .046, -.035))
		_loft([
			[0, .005, .005, .005, STEEL], [.046, .005, .005, .005, STEEL],
			[.050, .010, .010, .010, STEEL], [.063, .012, .012, .012, STEEL], [.071, 0, 0, 0, STEEL]
		], bolt, 8, .96)
		# Forend hand-stop & spare magazine rack (4 spare 5-round mags).
		_box(Vector3(0, -.012, -.40), Vector3(.028, .012, .052), STEEL)
		for i in 4:
			_box(Vector3(-.029, -.010, -.32 + i * .036), Vector3(.014, .034, .025), STEEL)
		# Brass trigger guard loop.
		_box(Vector3(0, -.036, -.045), Vector3(.012, .005, .062), STEEL)


# Head space is the bind pose. The face looks to -Z.
func _head(lane: int) -> void:
	_bone = HEAD
	_side = 1
	var style: String = LOOKS[lane][2]
	var around := 20 if _fine else 8
	_hard = false
	_face()
	# Neck tube tucked under the jaw.
	_loft([
		[1.492, .070, .070, .074, INK],
		[1.512, .066, .072, .070, INK],
		[1.529, .061, .069, .066, INK],
		[1.535, .054, .060, .058, INK],
	], Transform3D(Basis.IDENTITY, Vector3(0, 0, -.012)), 14 if _fine else 6, .98)
	# Thin race hat, or a headband.
	var rows: Array
	if style == "hat" or style == "pom":
		rows = [
			[1.666, .076, .087, .098, INK],
			[1.663, .080, .091, .102, TEAM],
			[1.684, .0815, .0925, .104, TEAM],
			[1.706, .081, .091, .104, TEAM],
			[1.722, .079, .088, .102, ACCENT],
			[1.748, .072, .079, .094, TEAM],
			[1.770, .058, .063, .078, TEAM],
			[1.786, .038, .042, .053, TEAM],
			[1.794, .019, .021, .027, TEAM],
			[1.796, 0, 0, 0, TEAM],
		]
	else:
		rows = [
			[1.666, .076, .088, .098, INK],
			[1.663, .080, .091, .102, TEAM],
			[1.690, .0815, .091, .104, TEAM],
			[1.716, .078, .086, .101, TEAM],
			[1.719, .070, .078, .092, INK],
		]
	_loft(rows, Transform3D(Basis.IDENTITY, Vector3(0, 0, -.01)), around, 1.0)
	if style == "pom":
		_loft([
			[1.788, 0, 0, 0, ACCENT], [1.794, .017, .017, .017, ACCENT],
			[1.806, .023, .023, .023, ACCENT], [1.818, .017, .017, .017, ACCENT], [1.824, 0, 0, 0, ACCENT]
		], Transform3D(Basis.IDENTITY, Vector3(0, 0, -.005)), 10, .98)
	elif style == "tail":
		var tail := Transform3D(Basis(Vector3.UP, .4) * Basis(Vector3.RIGHT, 2.3), Vector3(.012, 1.725, .072))
		_loft([
			[0, .012, .012, .012, INK], [.02, .014, .014, .014, INK], [.07, .028, .025, .027, HAIR],
			[.14, .026, .021, .025, HAIR], [.20, .012, .010, .012, HAIR], [.216, 0, 0, 0, HAIR]
		], tail, 8 if _fine else 5, .96)
	elif style == "band":
		_loft([
			[1.710, .067, .075, .089, HAIR], [1.750, .061, .067, .081, HAIR],
			[1.784, .045, .046, .057, HAIR], [1.797, .018, .018, .022, HAIR], [1.800, 0, 0, 0, HAIR]
		], Transform3D(Basis.IDENTITY, Vector3(0, 0, -.01)), 10, .97)

	# Wraparound shooting visor: one curved tinted lens in a thin frame, cut out over the nose.
	_hard = true
	var steps := 20 if _fine else 6
	var heights := [1.669, 1.6655, 1.652, 1.636, 1.622, 1.619]
	var last := []
	for i in steps + 1:
		var angle := lerpf(-1.36, 1.36, i / float(steps))
		var nose := .013 * exp(-pow(angle / .15, 2.0))
		var rise := .012 * smoothstep(.45, 1.36, absf(angle))
		var here := []
		for k in heights.size():
			var low: float = k / float(heights.size() - 1)
			var y: float = heights[k] + (nose + rise) * low * low
			var bulge := 1.0 + .022 * sin(low * PI)
			var at := Vector3(sin(angle) * .0855 * bulge, y, -cos(angle) * .1035 * bulge - .010)
			var out := Vector3(sin(angle), .55 - low * 1.1, -cos(angle)).normalized()
			here.append([at, out])
		if i > 0:
			for k in heights.size() - 1:
				var slot := LENS if k > 0 and k < heights.size() - 2 else FRAME
				var corners: Array[int] = []
				for corner: Array in [here[k + 1], here[k], last[k], last[k + 1]]:
					corners.append(_vertex(corner[0], corner[1], slot, HEAD, HEAD, 0.0))
				_indices.append_array([corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]])
		last = here
	# Temples run back over the hat.
	for side in [-1, 1]:
		_beam([[Vector3(side * .0835, 1.660, -.030), .0016, .0050, FRAME, FRAME], [Vector3(side * .0850, 1.662, .030), .0014, .0032, FRAME, FRAME]])


## Skull and face as one displaced surface, with columns crowded towards the nose.
func _face() -> void:
	var rows: Array = [
		[1.500, .030, .030, .040, -.012], [1.512, .040, .050, .050, -.014], [1.535, .049, .070, .060, -.014],
		[1.562, .0585, .080, .072, -.012], [1.596, .0660, .0855, .086, -.010], [1.635, .0715, .0885, .096, -.010],
		[1.674, .0745, .089, .099, -.010], [1.700, .0755, .086, .099, -.010], [1.734, .067, .073, .088, -.010],
		[1.764, .046, .049, .060, -.010], [1.782, .004, .004, .004, -.010]]
	var heights := PackedFloat32Array([1.500, 1.512, 1.535, 1.562, 1.596, 1.635, 1.674, 1.734, 1.782])
	if _fine:
		heights = PackedFloat32Array([1.500, 1.507, 1.514, 1.521, 1.528, 1.536, 1.544, 1.552, 1.558, 1.5635, 1.568, 1.571, 1.5745,
			1.580, 1.586, 1.592, 1.597, 1.602, 1.608, 1.616, 1.626, 1.638, 1.654, 1.674, 1.700, 1.734, 1.764, 1.782])
	var columns := 40 if _fine else 8
	var grid: Array[PackedVector3Array] = []
	for y in heights:
		var r := 1
		while r < rows.size() - 1 and rows[r][0] < y:
			r += 1
		var t := clampf(inverse_lerp(rows[r - 1][0], rows[r][0], y), 0, 1)
		var size := PackedFloat32Array()
		for k in range(1, 5):
			size.append(cubic_interpolate(rows[r - 1][k], rows[r][k], rows[maxi(r - 2, 0)][k], rows[mini(r + 1, rows.size() - 1)][k], t))
		var ring := PackedVector3Array()
		for i in columns:
			var turn := TAU * i / columns - PI
			var angle := turn - (.62 * sin(turn) if _fine else 0.0)
			var x := sin(angle) * size[0]
			var z := -cos(angle) * (size[1] if cos(angle) > 0 else size[2]) + size[3]
			if _fine and cos(angle) > 0:
				z -= _relief(x, y)
			ring.append(Vector3(x, y, z))
		grid.append(ring)
	var made := {}
	for r in range(1, heights.size()):
		for i in columns:
			var middle := (i + .5) / columns - .5 # 0 is the nose.
			var y := (heights[r] + heights[r - 1]) * .5
			var slot := HAIR if y > 1.70 or (absf(middle) > .30 and y > 1.565) else SKIN
			var at := (grid[r][i] + grid[r - 1][(i + 1) % columns]) * .5
			if _fine and at.z < 0 and pow(at.x / .0235, 2.0) + pow((y - 1.5705) / .0095, 2.0) < 1.0:
				slot = BLUSH
			var corners: Array[int] = []
			for corner: Vector2i in [Vector2i(r - 1, i), Vector2i(r, i), Vector2i(r, i + 1), Vector2i(r - 1, i + 1)]:
				var c := corner.y % columns
				var key := (corner.x * 64 + c) * 32 + slot
				if not made.has(key):
					var ring := grid[corner.x]
					var side := ring[(c + 1) % columns] - ring[c - 1]
					var up := grid[mini(corner.x + 1, heights.size() - 1)][c] - grid[maxi(corner.x - 1, 0)][c]
					var normal := up.cross(side).normalized()
					if normal.dot(Vector3(ring[c].x, 0, ring[c].z + .01)) < 0:
						normal = -normal
					# The mouth line, nostrils and the underside of the jaw see less sky.
					var shade := lerpf(.72, 1.0, smoothstep(1.505, 1.548, ring[c].y))
					if ring[c].z < 0 and absf(ring[c].x) < .021:
						shade *= 1.0 - .45 * exp(-pow((ring[c].y - 1.571) / .0022, 2.0))
						shade *= 1.0 - .35 * exp(-pow((ring[c].y - 1.592) / .0045, 2.0)) * exp(-pow(ring[c].x / .012, 2.0))
					made[key] = _vertex(ring[c], normal, slot, HEAD, HEAD, 0.0, shade, Vector2(ring[c].x, ring[c].y))
				corners.append(made[key])
			_indices.append_array([corners[0], corners[2], corners[1], corners[0], corners[3], corners[2]])


## How far the face stands out from a plain skull at x and height y, in metres.
static func _relief(x: float, y: float) -> float:
	var out := 0.0
	# Nose: a ridge that grows to the tip, then the wings.
	var down := clampf(inverse_lerp(1.655, 1.601, y), 0, 1)
	var under := smoothstep(1.588, 1.599, y)
	out += .0225 * down * under * exp(-pow(x / lerpf(.0065, .0095, down), 2.0))
	out += .0085 * under * exp(-pow((absf(x) - .0125) / .0055, 2.0) - pow((y - 1.600) / .0075, 2.0))
	# Eye sockets, hidden by most visors.
	out -= .007 * exp(-pow((absf(x) - .031) / .016, 2.0) - pow((y - 1.645) / .012, 2.0))
	# Cheekbones, and the hollow below them.
	out += .0035 * exp(-pow((absf(x) - .043) / .016, 2.0) - pow((y - 1.618) / .014, 2.0))
	out -= .0045 * exp(-pow((absf(x) - .043) / .014, 2.0) - pow((y - 1.572) / .018, 2.0))
	# Lips around the mouth line, the groove above and the dip below.
	var lips := exp(-pow(x / .021, 4.0))
	out += lips * (.0042 * exp(-pow((y - 1.5765) / .0045, 2.0)) + .0046 * exp(-pow((y - 1.5650) / .0048, 2.0)))
	out -= lips * .0030 * exp(-pow((y - 1.571) / .0020, 2.0))
	out -= .0030 * exp(-pow(x / .018, 2.0) - pow((y - 1.552) / .006, 2.0))
	# Chin.
	out += .0075 * exp(-pow(x / .019, 2.0) - pow((y - 1.533) / .013, 2.0))
	return out


func _store() -> Array:
	return [_points, _normals, _slots, _ao, _bones, _weights, _indices, _cloth, _surface]


func _mesh(lane: int, body: bool, fine: bool) -> ArrayMesh:
	var key := Vector3i(lane, int(body), int(fine))
	if _meshes.has(key):
		return _meshes[key]
	_fine = fine
	var shape := Vector2i(int(body), int(fine))
	if not _templates.has(shape):
		for i in 2:
			_equipment(i)
			if body:
				_limbs(i)
		if body:
			_torso()
			_rifle()
		_templates[shape] = _store()
	var shared: Array = _templates[shape]
	_points = shared[0].duplicate()
	_normals = shared[1].duplicate()
	_slots = shared[2].duplicate()
	_ao = shared[3].duplicate()
	_bones = shared[4].duplicate()
	_weights = shared[5].duplicate()
	_indices = shared[6].duplicate()
	_cloth = shared[7].duplicate()
	_surface = shared[8].duplicate()
	if body:
		_head(lane)
		_digit(lane, 1.248, 0, Vector2(.13, .165), .008 if fine else .012)
		_digit(lane, 1.235, PI - .58, Vector2(.12, .165), .008 if fine else .012)
	var look: Array = LOOKS[lane]
	var team: Color = COLORS[lane]
	var skin := Color(look[0])
	var palette := PackedColorArray([
		Color("191b1f"),                     # INK
		Color("222732"),                     # NAVY
		Color("d6d8d8"),                     # SNOW
		team,                                # TEAM
		team.darkened(.28),                  # SHADE
		Color(look[4]),                      # ACCENT
		skin,                                # SKIN
		skin.lerp(Color("8c4038"), .38),     # BLUSH
		Color(look[1]),                      # HAIR
		Color(look[3]),                      # LENS
		Color("6a4127"),                     # WOOD
		Color("452a1a"),                     # WOOD_DARK
		Color("5b5f64"),                     # STEEL
		Color("1d1e21"),                     # GLOVE
		Color("141518"),                     # FRAME
		Color("94744f"),                     # CORK
	])
	var colors := PackedColorArray()
	colors.resize(_slots.size())
	for i in _slots.size():
		var c := palette[_slots[i]]
		var k := _ao[i]
		colors[i] = Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0), 1.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = _cloth
	arrays[Mesh.ARRAY_TEX_UV2] = _surface
	arrays[Mesh.ARRAY_BONES] = _bones
	arrays[Mesh.ARRAY_WEIGHTS] = _weights
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = mesh
	return mesh


static func skeleton() -> Skeleton3D:
	var rig := Skeleton3D.new()
	for key: String in CENTER_NAMES:
		rig.add_bone(key)
	for index in 2:
		for key: String in SIDE_NAMES:
			rig.add_bone(key + str(index))
	var frames := rests()
	for bone in BONES:
		rig.set_bone_rest(bone, frames[bone])
	rig.reset_bone_poses()
	return rig


## One draw. The body is optional because the local athlete only sees gear.
static func skin(rig: Skeleton3D, lane: int, body: bool, fine: bool) -> MeshInstance3D:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://scripts/athlete.gdshader")
		_material.set_shader_parameter("weave", preload("res://assets/cloth/weave.png"))
		_material.set_shader_parameter("folds", preload("res://assets/cloth/folds.png"))
	var instance := MeshInstance3D.new()
	instance.mesh = new()._mesh(lane, body, fine)
	instance.skeleton = NodePath("..")
	instance.material_override = _material
	# Skinned bounds cost time to refresh, and a fixed reach covers every pose.
	instance.custom_aabb = AABB(Vector3(-2.2, -1.2, -2.6), Vector3(4.4, 4.4, 5.2))
	rig.add_child(instance)
	return instance
