extends RefCounted
## Builds athletes as one vertex-colored skin each (1 draw call per skier).
## The body is lofted around a bind pose with blended joints and smooth athletic
## contours, while boots, gloves, skis, poles and rifle follow single bones.
## Geometry templates are shared and only recolored between lanes.

const COLORS := [Color("197bbb"), Color("de4929"), Color("0d927d"), Color("8a48bf"), Color("ee951c"), Color("c93668")]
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

enum { INK, NAVY, SNOW, TEAM, SHADE, ACCENT, SKIN, BLUSH, HAIR, LENS, WOOD, STEEL, GLOVE, FRAME, LIME, GLINT }
# Skin, hair, headwear style, lens and accent keep neighbours apart at a glance.
const LOOKS := [
	["f0bd98", "6b4226", "hat", "ff9d3c", "ffd23f"],
	["8a5636", "241a18", "band", "57d6ff", "22e6b3"],
	["f6cdb0", "d9a54a", "tail", "ff6bb0", "ffe45c"],
	["c98a5e", "33211c", "pom", "ffd84a", "7dffd4"],
	["5d3a28", "1a1414", "hat", "39e0c0", "2f6bff"],
	["f3c4a4", "b5522b", "tail", "7db2ff", "58d2f5"],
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
# Height, half width, front depth, back depth, colors and the two spine bones.
# Four colors mean front, outer, back and inner faces.
const VEST := [SNOW, TEAM, SNOW, TEAM]
const TIGHTS := [NAVY, TEAM, NAVY, TEAM]
const JACKET := [TEAM, SHADE, TEAM, SHADE]
# Sculpted athletic torso: tapered waist, contoured hips/glutes, broad chest,
# sleek shoulder slope and fitted high race collar.
const TORSO := [
	[.80, 0, 0, 0, NAVY, PELVIS, PELVIS, 0.0],
	[.825, .098, .066, .088, NAVY, PELVIS, PELVIS, 0.0],
	[.868, .148, .088, .132, NAVY, PELVIS, PELVIS, 0.0],
	[.918, .160, .096, .134, TIGHTS, PELVIS, PELVIS, 0.0],
	[.962, .150, .094, .115, TIGHTS, PELVIS, PELVIS, 0.0],
	[.998, .134, .088, .096, INK, PELVIS, SPINE, .2],
	[1.004, .142, .096, .104, ACCENT, PELVIS, SPINE, .22],
	[1.026, .138, .096, .102, TEAM, PELVIS, SPINE, .45],
	[1.065, .134, .098, .098, VEST, SPINE, SPINE, 0.0],
	[1.125, .139, .105, .100, VEST, SPINE, CHEST, .2],
	[1.195, .154, .116, .112, VEST, SPINE, CHEST, .6],
	[1.275, .172, .125, .124, VEST, CHEST, CHEST, 0.0],
	[1.338, .184, .120, .128, VEST, CHEST, CHEST, 0.0],
	[1.384, .186, .106, .122, JACKET, CHEST, CHEST, 0.0],
	[1.416, .168, .090, .110, TEAM, CHEST, CHEST, 0.0],
	[1.442, .128, .076, .094, TEAM, CHEST, CHEST, 0.0],
	[1.466, .086, .066, .080, SHADE, CHEST, HEAD, .15],
	[1.486, .071, .064, .072, INK, CHEST, HEAD, .35],
	[1.528, .067, .065, .070, ACCENT, HEAD, HEAD, 0.0],
	[1.536, .048, .048, .052, INK, HEAD, HEAD, 0.0],
]
static var _templates := {}
static var _meshes := {}
static var _material: StandardMaterial3D
static var _rests: Array[Transform3D] = []

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _slots := PackedByteArray()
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


func _vertex(at: Vector3, normal: Vector3, slot: int, a: int, b: int, blend: float) -> int:
	_points.append(at)
	_normals.append(normal)
	_slots.append(slot)
	_bones.append_array([a, b, 0, 0])
	_weights.append_array([1.0 - blend, blend, 0.0, 0.0])
	return _points.size() - 1


func _flat(a: Vector3, b: Vector3, c: Vector3, d: Vector3, slot: int) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 1e-12:
		normal = (d - a).cross(c - a)
	normal = normal.normalized()
	var first := _points.size()
	for point: Vector3 in [a, b, c, d]:
		_vertex(point, normal, slot, _bone, _bone, 0)
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## Stack rings along +Y of the frame. Rows hold height, half width, front and
## back depth, color of the band below, then optional bones and a depth offset.
func _loft(rows: Array, frame := Transform3D.IDENTITY, sides := 10, square := 1.0) -> void:
	var count := rows.size()
	var grid: Array[PackedVector3Array] = []
	for row: Array in rows:
		var ring := PackedVector3Array()
		var offset: float = row[8] if row.size() > 8 else 0.0
		for i in sides:
			var angle := TAU * (i + .5) / sides
			var x := sin(angle)
			var z := cos(angle)
			x = signf(x) * pow(absf(x), square) * row[1]
			z = signf(z) * pow(absf(z), square) * (row[3] if z > 0 else row[2]) + offset
			ring.append(frame * Vector3(x, row[0], z))
		grid.append(ring)
	var shared := {}
	for r in range(1, count):
		var tones: Variant = rows[r][4]
		for i in sides:
			var next := (i + 1) % sides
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
			for corner: Vector2i in [Vector2i(r - 1, i), Vector2i(r, i), Vector2i(r, next), Vector2i(r - 1, next)]:
				var key := (corner.x * 64 + corner.y) * 32 + slot
				if not shared.has(key):
					var ring := grid[corner.x]
					var around := ring[(corner.y + 1) % sides] - ring[corner.y - 1]
					var up := grid[mini(corner.x + 1, count - 1)][corner.y] - grid[maxi(corner.x - 1, 0)][corner.y]
					var normal := around.cross(up)
					# A closed tip has no ring to follow, so point along the axis.
					if around.length_squared() < 1e-9:
						normal = frame.basis.y * (1.0 if corner.x > 0 else -1.0)
					var row: Array = rows[corner.x]
					var bound := row.size() > 5
					shared[key] = _vertex(ring[corner.y], normal.normalized(), slot,
						row[5] if bound else _bone, row[6] if bound else _bone, row[7] if bound else 0.0)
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
			_flat(section[0], section[1], section[2], section[3], row[3])
		else:
			for i in 4:
				_flat(last[i - 1], section[i - 1], section[i], last[i], row[4] if i == 0 else row[3])
		last = section
	_flat(last[3], last[2], last[1], last[0], rows[-1][3])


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
	var normal := Vector3(sin(angle) / wide, 0, -cos(angle) / deep).normalized()
	normal = (normal + Vector3.UP * (a[1] - b[1]) / (b[0] - a[0])).normalized()
	var tight: Array = b if t > .5 else a
	return [Vector3(x * wide, height, z * deep) + normal * lift, normal, tight[5], tight[6], tight[7]]


## Lay a ribbon of (height, angle) points on the torso.
func _strap(path: Array, width: float, slot: int, lift := .008) -> void:
	var previous := []
	for i in path.size():
		var here := _skin(path[i].x, path[i].y, lift)
		var ahead: Vector2 = path[mini(i + 1, path.size() - 1)]
		var behind: Vector2 = path[maxi(i - 1, 0)]
		var along: Vector3 = _skin(ahead.x, ahead.y, lift)[0] - _skin(behind.x, behind.y, lift)[0]
		var across: Vector3 = along.normalized().cross(here[1]) * width * .5
		var pair := []
		for edge: Vector3 in [here[0] + across, here[0] - across]:
			pair.append(_vertex(edge, here[1], slot, here[2], here[3], here[4]))
		if not previous.is_empty():
			_indices.append_array([previous[1], pair[1], pair[0], previous[1], pair[0], previous[0]])
		previous = pair


func _digit(number: int, height: float, angle: float, size: Vector2, lift: float) -> void:
	var stroke := .085
	for line: Array in DIGITS[number]:
		var spine := PackedVector2Array()
		for i in line.size():
			spine.append(line[i])
			if _fine and i + 1 < line.size() and absf(line[i].x - line[i + 1].x) > .4:
				spine.append(line[i].lerp(line[i + 1], .5))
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
				pair.append(_vertex(at[0], at[1], INK, at[2], at[3], at[4]))
			if i > 0:
				_indices.append_array([previous[1], pair[1], pair[0], previous[1], pair[0], previous[0]])
			previous = pair


func _torso() -> void:
	_side = 1
	_loft(TORSO, Transform3D.IDENTITY, 20 if _fine else 10, .92)
	for side in [-1, 1]:
		# Rifle harness over both shoulders, joined by a waist strap.
		var path := []
		for point: Vector2 in [Vector2(1.33,2.62), Vector2(1.4,2.5), Vector2(1.436,2.05), Vector2(1.45,1.57),
				Vector2(1.43,1.05), Vector2(1.385,.74), Vector2(1.3,.68), Vector2(1.2,.74), Vector2(1.14,1.05),
				Vector2(1.12,1.55), Vector2(1.13,2.2), Vector2(1.15,2.75)]:
			path.append(Vector2(point.x, point.y * side))
		_strap(path, .030, INK)
		if _fine:
			_strap([Vector2(1.335,.7*side), Vector2(1.3,.68*side), Vector2(1.265,.69*side)], .036, LIME, .011)
	if _fine:
		# Sleek front collar zipper & athletic chest seam.
		_strap([Vector2(1.48, 0.0), Vector2(1.43, 0.0), Vector2(1.38, 0.0)], .012, INK, .005)
	_bone = CHEST
	# Contoured back plate between the harness and the stock.
	var plate := Transform3D(Basis.IDENTITY, Vector3(-.042, 1.24, .132))
	_loft([[-.11, 0, 0, 0, INK], [-.10, .032, .012, .014, INK], [-.06, .042, .014, .018, INK],
		[.06, .042, .014, .018, INK], [.10, .032, .012, .014, INK], [.11, 0, 0, 0, INK]], plate, 8 if _fine else 5, .88)


func _limbs(index: int) -> void:
	_side = index * 2 - 1
	var first := SIDE + index * 8
	var frames := rests()
	var thigh := first + THIGH
	var shin := first + SHIN
	var stripe := [NAVY, TEAM, NAVY, NAVY]
	var guard := [TEAM, TEAM, NAVY, NAVY]
	# Sculpted athletic leg: quad fullness, tapered knee, defined calf, slim ankle.
	_loft([[-.03,0,0,0,NAVY,PELVIS,PELVIS,0.0], [-.005,.060,.074,.090,stripe,PELVIS,thigh,.35],
		[.055,.080,.090,.104,stripe,PELVIS,thigh,.8], [.14,.082,.094,.096,stripe,thigh,thigh,0.0],
		[.24,.075,.086,.078,stripe,thigh,thigh,0.0], [.33,.063,.072,.064,stripe,thigh,thigh,0.0],
		[.38,.056,.066,.054,stripe,thigh,shin,.15], [.405,.055,.067,.051,SNOW,thigh,shin,.3],
		[.43,.054,.067,.050,guard,thigh,shin,.5], [.47,.053,.061,.054,guard,thigh,shin,.8],
		[.535,.057,.054,.070,guard,shin,shin,0.0], [.60,.056,.049,.074,guard,shin,shin,0.0],
		[.68,.046,.043,.058,guard,shin,shin,0.0], [.73,.041,.040,.048,SNOW,shin,shin,0.0],
		[.745,.046,.048,.053,INK,shin,shin,0.0], [.805,.044,.047,.049,INK,shin,shin,0.0],
		[.86,.044,.048,.050,INK,shin,shin,0.0]], frames[thigh], 14 if _fine else 7, .96)
	var upper := first + UPPER
	var fore := first + FORE
	var sleeve := [TEAM, TEAM, TEAM, SHADE]
	# Sculpted athletic arm: rounded deltoid cap, bicep taper, slim forearm & wrist.
	_loft([[-.068,.012,.018,.018,TEAM,CHEST,CHEST,0.0], [-.042,.038,.048,.050,TEAM,CHEST,CHEST,0.0],
		[-.008,.056,.064,.064,TEAM,CHEST,upper,.4], [.042,.060,.066,.063,sleeve,CHEST,upper,.85],
		[.105,.054,.057,.055,sleeve,upper,upper,0.0], [.14,.051,.053,.051,SNOW,upper,upper,0.0],
		[.156,.050,.052,.050,ACCENT,upper,upper,0.0], [.228,.044,.047,.042,sleeve,upper,fore,.1],
		[.285,.041,.044,.042,sleeve,upper,fore,.5], [.332,.044,.047,.045,NAVY,upper,fore,.88],
		[.392,.042,.044,.041,NAVY,fore,fore,0.0], [.465,.034,.036,.034,NAVY,fore,fore,0.0],
		[.538,.027,.029,.028,NAVY,fore,fore,0.0]], frames[upper], 12 if _fine else 6, .96)
	_boot(first + FOOT)
	_glove(first + HAND)


# Boot space starts on the ski below the ankle. The toe points to -Z.
func _boot(bone: int) -> void:
	_bone = bone
	var axis := Transform3D(Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN), Vector3.ZERO)
	# Sleek contoured XC racing boot from heel counter to aerodynamic toe box.
	_loft([[-.088,.018,.028,0,INK,bone,bone,0.0,-.018], [-.080,.034,.078,.014,INK,bone,bone,0.0,-.018],
		[-.042,.038,.118,.019,TEAM,bone,bone,0.0,-.018], [.018,.040,.110,.020,TEAM,bone,bone,0.0,-.018],
		[.068,.042,.072,.020,SNOW,bone,bone,0.0,-.018], [.124,.043,.049,.019,SNOW,bone,bone,0.0,-.018],
		[.172,.035,.033,.016,TEAM,bone,bone,0.0,-.018], [.196,.014,.013,.010,INK,bone,bone,0.0,-.018],
		[.200,0,0,0,INK,bone,bone,0.0,-.018]], axis, 12 if _fine else 6, .92)
	# Tapered carbon sole instead of a blocky rectangle.
	var sole := Transform3D(Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN), Vector3(0, .008, 0))
	_loft([[-.090,.022,.008,.008,INK], [-.055,.034,.009,.009,INK], [.06,.038,.009,.009,INK],
		[.165,.034,.008,.008,INK], [.198,.014,.006,.006,INK], [.201,0,0,0,INK]], sole, 8 if _fine else 5, .82)
	if _fine:
		# Contoured lace cover & carbon ankle cuff strap.
		_loft([[-.048,.041,.014,.014,ACCENT], [-.032,.042,.014,.014,ACCENT], [-.028,.038,.012,.012,INK]],
			Transform3D(Basis.IDENTITY, Vector3(0, .098, .008)), 10, .92)


# Glove space holds the pole along Y with the wrist towards +Z.
func _glove(bone: int) -> void:
	_bone = bone
	var axis := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3.ZERO)
	# Ergonomic contoured race glove with smooth cuff and tapered fingers.
	_loft([[-.054,0,0,0,GLOVE], [-.050,.020,.028,.030,GLOVE], [-.030,.032,.041,.043,GLOVE],
		[.0,.035,.045,.046,GLOVE], [.022,.033,.041,.042,TEAM], [.045,.030,.033,.034,TEAM],
		[.062,.031,.033,.033,INK], [.068,.037,.038,.038,INK], [.104,.040,.042,.042,ACCENT],
		[.110,.033,.034,.034,INK]], axis, 12 if _fine else 6, .94)
	if not _fine:
		return
	var thumb := Transform3D(Basis(Vector3.BACK, _side * .25) * Basis(Vector3.RIGHT, -PI * .5 - .35), Vector3(-_side * .033, .016, .022))
	_loft([[-.012,0,0,0,GLOVE], [0,.012,.013,.013,GLOVE], [.028,.012,.013,.013,GLOVE],
		[.052,.010,.011,.011,GLOVE], [.061,0,0,0,GLOVE]], thumb, 8, .95)


func _equipment(index: int) -> void:
	_side = index * 2 - 1
	_bone = SIDE + index * 8 + SKI
	# Sleek cambered racing ski with smoothly sweeping curved tip shovel.
	var deck := [
		[.88,.012,.005,.014,SNOW], [.84,.019,.006,.012,SNOW], [.76,.021,.007,.011,TEAM],
		[.60,.022,.009,.012,TEAM], [.54,.022,.0095,.0125,SNOW], [.48,.022,.01,.013,ACCENT],
		[.28,.0215,.0125,.016,TEAM], [.12,.0215,.015,.019,TEAM], [.10,.0215,.015,.019,INK],
		[-.24,.0215,.015,.019,INK], [-.26,.0215,.015,.019,TEAM], [-.50,.022,.011,.015,TEAM],
		[-.56,.022,.0105,.014,SNOW], [-.62,.022,.01,.014,TEAM], [-.68,.022,.009,.013,SNOW],
		[-.76,.0225,.008,.012,TEAM], [-.85,.022,.0065,.014,TEAM], [-.91,.021,.0058,.023,TEAM],
		[-.96,.019,.0052,.040,ACCENT], [-1.00,.014,.0045,.064,ACCENT], [-1.03,.005,.0035,.084,ACCENT],
	]
	var rows := []
	for i in deck.size():
		if _fine or i % 3 == 0 or i > 16:
			var row: Array = deck[i]
			rows.append([Vector3(0, row[3], row[0]), row[1], row[2], INK, row[4]])
	_beam(rows)
	# Sleek NNN binding rail.
	var bind := Transform3D(Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN), Vector3(0, .036, 0))
	_loft([[-.08,.020,.007,.007,STEEL], [-.05,.024,.008,.008,STEEL], [.15,.024,.009,.009,STEEL],
		[.20,.026,.012,.012,ACCENT], [.215,0,0,0,ACCENT]], bind, 6 if _fine else 4, .8)

	_bone = SIDE + index * 8 + POLE
	var sides := 8 if _fine else 5
	# Tapered carbon-fiber pole with ergonomic cork/rubber grip and flared pommel.
	_loft([[-1.42,0,0,0,STEEL], [-1.395,.0045,.0045,.0045,STEEL], [-1.365,.008,.008,.008,INK],
		[-1.28,.008,.008,.008,INK], [-1.08,.0085,.0085,.0085,TEAM], [-.58,.0092,.0092,.0092,SNOW],
		[-.50,.0094,.0094,.0094,ACCENT], [-.12,.010,.010,.010,INK], [-.10,.014,.015,.016,LIME],
		[-.082,.015,.015,.017,INK], [.032,.0145,.015,.017,INK], [.055,.018,.018,.023,INK],
		[.068,.011,.011,.013,TEAM], [.072,0,0,0,TEAM]], Transform3D.IDENTITY, sides, .96)
	# Aerodynamic half-moon race basket trailing behind the tip.
	_loft([[-1.364,.004,.004,.004,TEAM], [-1.358,.034,.018,.045,TEAM], [-1.35,.034,.018,.045,TEAM], [-1.338,.006,.006,.006,INK]], Transform3D.IDENTITY, 8 if _fine else 5)
	if _fine:
		_beam([[Vector3(0,.045,.018),.008,.002,INK,INK], [Vector3(0,.02,.058),.010,.002,INK,ACCENT],
			[Vector3(0,-.02,.082),.012,.002,INK,ACCENT], [Vector3(0,-.055,.052),.010,.002,INK,ACCENT], [Vector3(0,-.05,.018),.007,.002,INK,INK]])


func _rifle() -> void:
	_bone = RIFLE
	_side = 1
	# Rows run from muzzle to butt. Front depth is up, back depth is down.
	var bore := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3.ZERO)
	var sides := 10 if _fine else 5
	var steel := Transform3D(bore.basis, Vector3(0, .045, 0))
	# Tapered blued steel barrel + cylindrical front sight hood + contoured action.
	_loft([[-.71,0,0,0,INK], [-.705,.0145,.0145,.0145,INK], [-.625,.0145,.0145,.0145,INK], [-.605,.009,.009,.009,STEEL],
		[-.25,.012,.012,.012,STEEL], [-.23,.019,.018,.021,INK], [.07,.020,.019,.021,INK], [.09,.012,.012,.012,STEEL], [.096,0,0,0,STEEL]], steel, sides, .96)
	# Ergonomic contoured Olympic biathlon wood stock with cheek rest and butt pad.
	_loft([[-.43,.007,.007,.009,WOOD], [-.40,.020,.015,.025,WOOD], [-.20,.024,.022,.032,WOOD], [-.02,.024,.020,.034,WOOD],
		[.04,.020,.012,.048,WOOD], [.10,.018,.012,.048,WOOD], [.14,.020,.025,.074,WOOD], [.22,.022,.028,.092,WOOD],
		[.33,.021,.024,.112,WOOD], [.352,.021,.024,.115,SNOW], [.358,.024,.031,.124,INK], [.382,.022,.029,.120,INK], [.386,0,0,0,INK]], bore, sides, .84)
	# Contoured pistol grip.
	var grip := Transform3D(Basis(Vector3.RIGHT, .36), Vector3(0, -.025, .022))
	_loft([[0,.016,.020,.020,WOOD], [-.045,.017,.022,.020,WOOD], [-.09,.016,.020,.019,WOOD], [-.118,.014,.018,.018,INK], [-.122,0,0,0,INK]], grip, 8 if _fine else 5, .9)
	# Sculpted cheekpiece pad.
	var cheek := Transform3D(bore.basis, Vector3(0, .032, 0))
	_loft([[.155,0,0,0,ACCENT], [.17,.017,.014,.014,ACCENT], [.295,.017,.014,.014,ACCENT], [.31,0,0,0,ACCENT]], cheek, 8 if _fine else 5, .88)
	# Curved magazine & diopter sights.
	var mag := Transform3D(Basis(Vector3.RIGHT, -.18), Vector3(0, -.018, -.115))
	_loft([[0,.011,.024,.024,INK], [-.068,.010,.023,.023,INK], [-.078,.011,.025,.025,INK], [-.082,0,0,0,INK]], mag, 6 if _fine else 4, .82)
	var rear := Transform3D(bore.basis, Vector3(0, .084, 0))
	_loft([[.028,0,0,0,INK], [.032,.015,.020,.020,INK], [.056,.015,.020,.020,INK], [.060,0,0,0,INK]], rear, 8 if _fine else 5, .92)
	var front := Transform3D(bore.basis, Vector3(0, .076, 0))
	_loft([[-.672,0,0,0,INK], [-.668,.012,.015,.015,INK], [-.642,.012,.015,.015,INK], [-.638,0,0,0,INK]], front, 8 if _fine else 5, .95)
	if _fine:
		# Straight-pull bolt arm + bright ergonomic bolt ball.
		var bolt := Transform3D(Basis(Vector3.BACK, -PI * .5), Vector3(.02, .045, -.035))
		_loft([[0,.005,.005,.005,STEEL], [.046,.005,.005,.005,STEEL], [.050,.010,.010,.010,LIME],
			[.062,.012,.012,.012,LIME], [.070,0,0,0,LIME]], bolt, 7, .96)
		_box(Vector3(0,-.012,-.4), Vector3(.028,.011,.048), LIME)
		for i in 4:
			_box(Vector3(-.028,-.01,-.32 + i * .036), Vector3(.013,.032,.024), STEEL)


# Head space is the bind pose. The face looks to -Z.
func _head(lane: int) -> void:
	_bone = HEAD
	_side = 1
	var style: String = LOOKS[lane][2]
	var around := 16 if _fine else 8
	var face := [SKIN, SKIN, SKIN, SKIN]
	var nape := [SKIN, SKIN, HAIR, SKIN]
	var crown := HAIR
	# Smooth sculpted cranium & jawline.
	_loft([[1.506,0,0,0,BLUSH,HEAD,HEAD,0.0,-.02], [1.512,.025,.036,.020,BLUSH,HEAD,HEAD,0.0,-.026], [1.532,.042,.064,.044,face,HEAD,HEAD,0.0,-.016],
		[1.558,.055,.078,.062,nape,HEAD,HEAD,0.0,-.012], [1.592,.065,.085,.080,nape,HEAD,HEAD,0.0,-.01],
		[1.632,.072,.087,.092,nape,HEAD,HEAD,0.0,-.01], [1.672,.075,.088,.097,nape,HEAD,HEAD,0.0,-.01],
		[1.698,.076,.086,.098,crown,HEAD,HEAD,0.0,-.01], [1.732,.068,.074,.088,crown,HEAD,HEAD,0.0,-.01],
		[1.762,.047,.050,.060,crown,HEAD,HEAD,0.0,-.01], [1.778,.020,.020,.025,crown,HEAD,HEAD,0.0,-.01], [1.781,0,0,0,crown,HEAD,HEAD,0.0,-.01]], Transform3D.IDENTITY, around, .97)
	# Contoured aerodynamic race beanie or headband.
	var rows: Array
	if style == "hat" or style == "pom":
		rows = [[1.670,.076,.086,.098,INK], [1.664,.082,.092,.103,INK], [1.673,.085,.095,.107,TEAM],
			[1.702,.085,.0945,.108,ACCENT], [1.716,.083,.0925,.106,SNOW], [1.744,.076,.084,.097,TEAM], [1.772,.062,.068,.080,TEAM],
			[1.795,.040,.044,.052,TEAM], [1.808,.018,.020,.023,TEAM], [1.811,0,0,0,TEAM]]
	else:
		rows = [[1.670,.075,.087,.097,INK], [1.664,.081,.092,.103,INK], [1.672,.0835,.0945,.106,TEAM],
			[1.702,.083,.0925,.106,SNOW], [1.716,.079,.0885,.102,TEAM], [1.720,.071,.079,.092,INK]]
	_loft(rows, Transform3D(Basis.IDENTITY, Vector3(0, 0, -.01)), around, .97)
	if style == "pom":
		_loft([[1.792,0,0,0,SNOW], [1.800,.023,.023,.023,SNOW], [1.818,.031,.031,.031,SNOW], [1.836,.021,.021,.021,ACCENT], [1.843,0,0,0,ACCENT]], Transform3D(Basis.IDENTITY, Vector3(0,0,-.005)), 10, .98)
	elif style == "tail":
		var tail := Transform3D(Basis(Vector3.UP, .4) * Basis(Vector3.RIGHT, 2.3), Vector3(.012, 1.725, .072))
		_loft([[0,.014,.014,.014,ACCENT], [.03,.02,.02,.02,ACCENT], [.07,.027,.024,.026,HAIR], [.14,.025,.02,.024,HAIR], [.2,.012,.01,.012,HAIR], [.215,0,0,0,HAIR]], tail, 8 if _fine else 5, .96)
	elif style == "band":
		_loft([[1.71,.066,.074,.088,HAIR], [1.75,.06,.066,.08,HAIR], [1.782,.044,.045,.056,HAIR], [1.795,.018,.018,.022,HAIR], [1.797,0,0,0,HAIR]], Transform3D(Basis.IDENTITY, Vector3(0,0,-.01)), 10, .97)
	# Curved panoramic ski goggles with smooth visor sweep and specular glint.
	var previous := PackedVector3Array()
	var steps := 12 if _fine else 5
	for i in steps + 1:
		var angle := lerpf(-1.35, 1.35, i / float(steps))
		var drop := .034 - .011 * absf(sin(angle)) - (.007 if absf(angle) < .16 and _fine else 0.0)
		var out := Vector3(sin(angle) * .085, 0, -cos(angle) * .100 - .012)
		var edge := PackedVector3Array()
		for y in [1.662, 1.654, 1.646, 1.655 - drop]:
			edge.append(out * (Vector3.ONE if y > 1.63 else Vector3(.975, 1, .97)) + Vector3.UP * y)
		if i > 0:
			for band in 3:
				_flat(edge[band + 1], edge[band], previous[band], previous[band + 1], [FRAME, GLINT, LENS][band])
		previous = edge
	# Goggle strap wrapping cleanly around the head instead of rigid sticks.
	var strap_steps := 10 if _fine else 5
	var prev_strap := PackedVector3Array()
	for i in strap_steps + 1:
		var angle := lerpf(1.30, TAU - 1.30, i / float(strap_steps))
		var rad_x := .084
		var rad_z := .106
		var p := Vector3(sin(angle) * rad_x, 1.652, -cos(angle) * rad_z - .010)
		var cur := PackedVector3Array([p + Vector3.UP * .009, p - Vector3.UP * .009])
		if i > 0:
			_flat(cur[1], cur[0], prev_strap[0], prev_strap[1], FRAME)
		prev_strap = cur
	# Sculpted nose.
	var tip := Vector3(0, 1.604, -.120)
	var bridge := Vector3(0, 1.646, -.105)
	for side in [-1, 1]:
		var wing := [Vector3(side * .013,1.598,-.091), Vector3(side * .007,1.646,-.091), bridge, tip]
		if side > 0:
			wing.reverse()
		_flat(wing[0], wing[1], wing[2], wing[3], SKIN)
	_flat(Vector3(-.013,1.598,-.091), tip, Vector3(.013,1.598,-.091), Vector3(0,1.592,-.090), BLUSH)


func _store() -> Array:
	return [_points, _normals, _slots, _bones, _weights, _indices]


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
	_bones = shared[3].duplicate()
	_weights = shared[4].duplicate()
	_indices = shared[5].duplicate()
	if body:
		_head(lane)
		_digit(lane, 1.275, 0, Vector2(.13, .17), .007 if fine else .012)
		_digit(lane, 1.25, PI - .62, Vector2(.12, .17), .007 if fine else .012)
	var look: Array = LOOKS[lane]
	var team: Color = COLORS[lane]
	var skin := Color(look[0])
	var palette := PackedColorArray([Color("152036"), Color("253658"), Color("f4fafe"), team, team.darkened(.28), Color(look[4]),
		skin, skin.lerp(Color("a8402f"), .3), Color(look[1]), Color(look[3]), Color("a75c30"), Color("5b6c80"),
		Color("202c45"), Color("10182a"), Color("d6ff48"), Color(look[3]).lerp(Color.WHITE, .6)])
	var colors := PackedColorArray()
	colors.resize(_slots.size())
	for i in _slots.size():
		colors[i] = palette[_slots[i]]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = colors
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
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = .54
		_material.metallic_specular = .45
	var instance := MeshInstance3D.new()
	instance.mesh = new()._mesh(lane, body, fine)
	instance.skeleton = NodePath("..")
	instance.material_override = _material
	# Skinned bounds cost time to refresh, and a fixed reach covers every pose.
	instance.custom_aabb = AABB(Vector3(-2.2, -1.2, -2.6), Vector3(4.4, 4.4, 5.2))
	rig.add_child(instance)
	return instance
