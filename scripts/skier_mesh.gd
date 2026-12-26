extends RefCounted
## Builds athletes as one vertex-colored skin each. The body is lofted around
## a bind pose with blended joints, while boots, gloves, skis, poles and rifle
## follow a single bone. Geometry is shared and only recolored between lanes.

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
const TORSO := [
	[.80, 0, 0, 0, NAVY, PELVIS, PELVIS, 0.0],
	[.825, .1, .068, .085, NAVY, PELVIS, PELVIS, 0.0],
	[.87, .15, .092, .128, NAVY, PELVIS, PELVIS, 0.0],
	[.92, .163, .099, .13, TIGHTS, PELVIS, PELVIS, 0.0],
	[.965, .156, .098, .117, TIGHTS, PELVIS, PELVIS, 0.0],
	[1.0, .143, .094, .102, INK, PELVIS, SPINE, .2],
	[1.002, .152, .104, .112, TEAM, PELVIS, SPINE, .2],
	[1.022, .148, .103, .109, TEAM, PELVIS, SPINE, .45],
	[1.06, .14, .102, .102, VEST, SPINE, SPINE, 0.0],
	[1.12, .141, .105, .1, VEST, SPINE, CHEST, .2],
	[1.19, .152, .113, .111, VEST, SPINE, CHEST, .6],
	[1.27, .168, .122, .124, VEST, CHEST, CHEST, 0.0],
	[1.335, .18, .12, .13, VEST, CHEST, CHEST, 0.0],
	[1.38, .183, .108, .125, VEST, CHEST, CHEST, 0.0],
	[1.412, .172, .094, .115, TEAM, CHEST, CHEST, 0.0],
	[1.438, .137, .08, .1, TEAM, CHEST, CHEST, 0.0],
	[1.464, .094, .069, .086, SHADE, CHEST, HEAD, .15],
	[1.482, .074, .067, .077, INK, CHEST, HEAD, .3],
	[1.53, .069, .068, .073, ACCENT, HEAD, HEAD, 0.0],
	[1.535, .05, .05, .055, INK, HEAD, HEAD, 0.0],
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
	var back := (direction * fold.dot(direction) - fold).normalized()
	return Basis(direction.cross(back), direction, back)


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


## A chain of rectangular sections with crisp edges. Rows hold the center,
## half width, half height, side color and top color.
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
	var x := signf(sin(angle)) * pow(absf(sin(angle)), .86)
	var z := -signf(cos(angle)) * pow(absf(cos(angle)), .86)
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
	_loft(TORSO, Transform3D.IDENTITY, 20 if _fine else 10, .86)
	for side in [-1, 1]:
		# Rifle harness over both shoulders, joined by a waist strap.
		var path := []
		for point: Vector2 in [Vector2(1.33,2.62), Vector2(1.4,2.5), Vector2(1.436,2.05), Vector2(1.45,1.57),
				Vector2(1.43,1.05), Vector2(1.385,.74), Vector2(1.3,.68), Vector2(1.2,.74), Vector2(1.14,1.05),
				Vector2(1.12,1.55), Vector2(1.13,2.2), Vector2(1.15,2.75)]:
			path.append(Vector2(point.x, point.y * side))
		_strap(path, .032, INK)
		if _fine:
			_strap([Vector2(1.335,.7*side), Vector2(1.3,.68*side), Vector2(1.265,.69*side)], .038, LIME, .011)
	_bone = CHEST
	# Padded back plate between the harness and the stock.
	_beam([[Vector3(-.04,1.13,.12),.03,.012,INK,INK], [Vector3(-.04,1.15,.13),.04,.016,INK,INK],
		[Vector3(-.045,1.33,.14),.04,.016,INK,INK], [Vector3(-.045,1.36,.13),.03,.012,INK,INK]], Vector3.BACK)


func _limbs(index: int) -> void:
	_side = index * 2 - 1
	var first := SIDE + index * 8
	var frames := rests()
	var thigh := first + THIGH
	var shin := first + SHIN
	var stripe := [NAVY, TEAM, NAVY, NAVY]
	var guard := [TEAM, TEAM, NAVY, NAVY]
	_loft([[-.03,0,0,0,NAVY,PELVIS,PELVIS,0.0], [-.005,.062,.076,.092,stripe,PELVIS,thigh,.35],
		[.055,.082,.09,.106,stripe,PELVIS,thigh,.8], [.13,.083,.092,.097,stripe,thigh,thigh,0.0],
		[.23,.077,.087,.081,stripe,thigh,thigh,0.0], [.32,.066,.075,.067,stripe,thigh,thigh,0.0],
		[.375,.06,.069,.057,stripe,thigh,shin,.15], [.4,.058,.069,.053,SNOW,thigh,shin,.3],
		[.43,.057,.069,.052,guard,thigh,shin,.5], [.47,.055,.063,.055,guard,thigh,shin,.8],
		[.53,.056,.054,.067,guard,shin,shin,0.0], [.59,.057,.05,.073,guard,shin,shin,0.0],
		[.67,.049,.045,.062,guard,shin,shin,0.0], [.72,.044,.043,.052,SNOW,shin,shin,0.0],
		[.735,.05,.052,.058,INK,shin,shin,0.0], [.8,.047,.05,.052,INK,shin,shin,0.0],
		[.86,.047,.052,.053,INK,shin,shin,0.0]], frames[thigh], 12 if _fine else 7)
	var upper := first + UPPER
	var fore := first + FORE
	var sleeve := [TEAM, TEAM, TEAM, SHADE]
	_loft([[-.07,.01,.02,.02,TEAM,CHEST,CHEST,0.0], [-.045,.036,.048,.05,TEAM,CHEST,CHEST,0.0],
		[-.01,.055,.063,.063,TEAM,CHEST,upper,.4], [.04,.061,.066,.064,sleeve,CHEST,upper,.85],
		[.1,.056,.058,.057,sleeve,upper,upper,0.0], [.135,.053,.055,.053,SNOW,upper,upper,0.0],
		[.15,.052,.054,.052,ACCENT,upper,upper,0.0], [.225,.046,.049,.044,sleeve,upper,fore,.1],
		[.285,.043,.046,.044,sleeve,upper,fore,.5], [.33,.045,.048,.046,NAVY,upper,fore,.88],
		[.39,.044,.046,.043,NAVY,fore,fore,0.0], [.46,.037,.039,.037,NAVY,fore,fore,0.0],
		[.54,.029,.031,.03,NAVY,fore,fore,0.0]], frames[upper], 10 if _fine else 6)
	_boot(first + FOOT)
	_glove(first + HAND)


# Boot space starts on the ski below the ankle. The toe points to -Z.
func _boot(bone: int) -> void:
	_bone = bone
	var axis := Transform3D(Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN), Vector3.ZERO)
	# Rows run from heel to toe, so the front depth is height above the sole.
	_loft([[-.085,.02,.03,0,INK,bone,bone,0.0,-.02], [-.078,.034,.075,.015,INK,bone,bone,0.0,-.02],
		[-.04,.039,.115,.02,TEAM,bone,bone,0.0,-.02], [.02,.041,.112,.02,TEAM,bone,bone,0.0,-.02],
		[.065,.043,.074,.02,SNOW,bone,bone,0.0,-.02], [.12,.045,.052,.02,SNOW,bone,bone,0.0,-.02],
		[.17,.038,.036,.018,TEAM,bone,bone,0.0,-.02], [.195,.016,.014,.012,INK,bone,bone,0.0,-.02],
		[.197,0,0,0,INK,bone,bone,0.0,-.02]], axis, 10 if _fine else 6, .85)
	_box(Vector3(0, .008, -.05), Vector3(.076, .016, .27), INK)
	if _fine:
		for z in [-.005, -.042, -.078]:
			_box(Vector3(0, .108 + z * .42 + z * z * 1.5, z), Vector3(.066, .016, .014), ACCENT)


# Glove space holds the pole along Y with the wrist towards +Z.
func _glove(bone: int) -> void:
	_bone = bone
	var axis := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3.ZERO)
	_loft([[-.052,.0,0,0,GLOVE], [-.05,.02,.03,.032,GLOVE], [-.03,.032,.043,.045,GLOVE],
		[.0,.036,.047,.049,GLOVE], [.022,.034,.044,.045,TEAM], [.045,.031,.034,.036,TEAM],
		[.062,.033,.035,.035,INK], [.066,.04,.041,.041,INK], [.105,.043,.045,.045,ACCENT],
		[.11,.035,.036,.036,INK]], axis, 10 if _fine else 6, .85)
	if not _fine:
		return
	# Finger creases, then a thumb closed over the grip.
	for y in [-.022, .001, .024]:
		_box(Vector3(-_side * .002, y, -.046), Vector3(.05, .004, .012), INK)
	var thumb := Transform3D(Basis(Vector3.BACK, _side * .25) * Basis(Vector3.RIGHT, -PI * .5 - .35), Vector3(-_side * .034, .018, .022))
	_loft([[-.012,.0,0,0,GLOVE], [0,.013,.014,.014,GLOVE], [.03,.013,.014,.014,GLOVE],
		[.055,.011,.012,.012,GLOVE], [.063,0,0,0,GLOVE]], thumb, 6)


func _equipment(index: int) -> void:
	_side = index * 2 - 1
	_bone = SIDE + index * 8 + SKI
	# Cambered deck, side cut, bright race graphics and a raised shovel.
	var deck := [[.86,.018,.006,.012,SNOW], [.8,.021,.007,.011,TEAM], [.62,.022,.009,.012,TEAM], [.56,.022,.0095,.0125,SNOW],
		[.5,.022,.01,.013,ACCENT], [.3,.022,.0125,.016,TEAM], [.12,.022,.015,.019,TEAM], [.1,.022,.015,.019,INK],
		[-.24,.022,.015,.019,INK], [-.26,.022,.015,.019,TEAM], [-.5,.022,.011,.015,TEAM], [-.56,.022,.0105,.014,SNOW],
		[-.6,.022,.01,.014,TEAM], [-.66,.022,.009,.013,SNOW], [-.7,.0225,.008,.012,TEAM], [-.84,.0225,.0065,.013,TEAM],
		[-.9,.022,.006,.021,TEAM], [-.95,.0205,.0055,.036,ACCENT], [-.99,.016,.005,.056,ACCENT], [-1.01,.007,.004,.07,ACCENT]]
	var rows := []
	for i in deck.size():
		if _fine or i % 3 == 0 or i > 16:
			var row: Array = deck[i]
			rows.append([Vector3(0, row[3], row[0]), row[1], row[2], INK, row[4]])
	_beam(rows)
	_box(Vector3(0, .04, -.05), Vector3(.05, .014, .26), STEEL)
	if _fine:
		_box(Vector3(0, .052, -.19), Vector3(.054, .016, .045), ACCENT)
		_box(Vector3(0, .049, .055), Vector3(.03, .008, .035), INK)
	_bone = SIDE + index * 8 + POLE
	var sides := 7 if _fine else 4
	_loft([[-1.42,0,0,0,STEEL], [-1.4,.005,.005,.005,STEEL], [-1.37,.009,.009,.009,INK], [-1.3,.0085,.0085,.0085,INK],
		[-1.1,.009,.009,.009,TEAM], [-.6,.0098,.0098,.0098,SNOW], [-.52,.0098,.0098,.0098,ACCENT],
		[-.12,.0105,.0105,.0105,INK], [-.1,.015,.016,.017,LIME], [-.085,.016,.016,.018,INK],
		[.035,.0155,.016,.018,INK], [.055,.019,.019,.024,INK], [.066,.012,.012,.014,TEAM], [.068,0,0,0,TEAM]], Transform3D.IDENTITY, sides)
	# Half-moon race basket trails behind the tip.
	_loft([[-1.364,.004,.004,.004,TEAM], [-1.358,.034,.018,.045,TEAM], [-1.35,.034,.018,.045,TEAM], [-1.338,.006,.006,.006,INK]], Transform3D.IDENTITY, 8 if _fine else 5)
	if _fine:
		_beam([[Vector3(0,.045,.018),.009,.002,INK,INK], [Vector3(0,.02,.06),.011,.002,INK,ACCENT],
			[Vector3(0,-.02,.085),.013,.002,INK,ACCENT], [Vector3(0,-.055,.055),.011,.002,INK,ACCENT], [Vector3(0,-.05,.018),.008,.002,INK,INK]])


func _rifle() -> void:
	_bone = RIFLE
	_side = 1
	# Rows run from muzzle to butt. Front depth is up, back depth is down.
	var bore := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3.ZERO)
	var sides := 8 if _fine else 5
	var steel := Transform3D(bore.basis, Vector3(0, .045, 0))
	_loft([[-.7,0,0,0,INK], [-.698,.014,.014,.014,INK], [-.62,.014,.014,.014,INK], [-.6,.0095,.0095,.0095,STEEL],
		[-.25,.012,.012,.012,STEEL], [-.23,.02,.019,.022,INK], [.07,.021,.02,.022,INK], [.09,.012,.012,.012,STEEL], [.095,0,0,0,STEEL]], steel, sides)
	_loft([[-.42,.008,.008,.01,WOOD], [-.4,.021,.016,.026,WOOD], [-.2,.026,.024,.034,WOOD], [-.02,.026,.022,.036,WOOD],
		[.04,.022,.012,.05,WOOD], [.1,.02,.012,.05,WOOD], [.14,.021,.025,.075,WOOD], [.33,.022,.024,.112,WOOD],
		[.352,.022,.024,.115,SNOW], [.356,.025,.032,.125,INK], [.38,.023,.03,.122,INK], [.382,0,0,0,INK]], bore, sides, .72)
	_beam([[Vector3(0,-.03,.02),.016,.022,WOOD,WOOD], [Vector3(0,-.075,.045),.017,.02,WOOD,WOOD], [Vector3(0,-.12,.06),.015,.02,INK,INK]], Vector3.FORWARD)
	_box(Vector3(0,.03,.235), Vector3(.034,.03,.15), ACCENT)
	_box(Vector3(0,-.055,-.115), Vector3(.022,.08,.05), INK)
	_box(Vector3(0,.084,.045), Vector3(.03,.046,.02), INK)
	_box(Vector3(0,.077,-.655), Vector3(.022,.044,.026), INK)
	if _fine:
		_box(Vector3(.045,.045,-.035), Vector3(.05,.01,.012), STEEL)
		_box(Vector3(.072,.045,-.035), Vector3(.018,.022,.022), LIME)
		_box(Vector3(0,-.012,-.4), Vector3(.03,.012,.05), LIME)
		for i in 4:
			_box(Vector3(-.03,-.01,-.32 + i * .036), Vector3(.014,.034,.026), STEEL)


# Head space is the bind pose. The face looks to -Z.
func _head(lane: int) -> void:
	_bone = HEAD
	_side = 1
	var style: String = LOOKS[lane][2]
	var around := 14 if _fine else 8
	var face := [SKIN, SKIN, SKIN, SKIN]
	var nape := [SKIN, SKIN, HAIR, SKIN]
	var crown := HAIR
	_loft([[1.508,0,0,0,BLUSH,HEAD,HEAD,0.0,-.02], [1.512,.026,.036,.02,BLUSH,HEAD,HEAD,0.0,-.026], [1.53,.043,.064,.045,face,HEAD,HEAD,0.0,-.016],
		[1.556,.056,.078,.062,nape,HEAD,HEAD,0.0,-.012], [1.59,.066,.085,.08,nape,HEAD,HEAD,0.0,-.01],
		[1.63,.072,.086,.091,nape,HEAD,HEAD,0.0,-.01], [1.67,.075,.088,.097,nape,HEAD,HEAD,0.0,-.01],
		[1.695,.076,.086,.098,crown,HEAD,HEAD,0.0,-.01], [1.73,.068,.074,.088,crown,HEAD,HEAD,0.0,-.01],
		[1.76,.047,.05,.06,crown,HEAD,HEAD,0.0,-.01], [1.776,.02,.02,.025,crown,HEAD,HEAD,0.0,-.01], [1.779,0,0,0,crown,HEAD,HEAD,0.0,-.01]], Transform3D.IDENTITY, around, .94)
	var rows: Array
	if style == "hat" or style == "pom":
		rows = [[1.67,.076,.086,.098,INK], [1.664,.081,.092,.103,INK], [1.672,.084,.095,.107,TEAM],
			[1.7,.0845,.0945,.108,ACCENT], [1.714,.083,.0925,.106,SNOW], [1.742,.076,.084,.097,TEAM], [1.77,.062,.068,.08,TEAM],
			[1.793,.041,.045,.053,TEAM], [1.806,.018,.02,.023,TEAM], [1.809,0,0,0,TEAM]]
	else:
		rows = [[1.67,.075,.087,.097,INK], [1.664,.081,.092,.103,INK], [1.671,.083,.0945,.106,TEAM], [1.7,.0825,.0925,.106,SNOW], [1.715,.079,.0885,.102,TEAM], [1.718,.071,.079,.092,INK]]
	_loft(rows, Transform3D(Basis.IDENTITY, Vector3(0, 0, -.01)), around, .94)
	if style == "pom":
		_loft([[1.79,0,0,0,SNOW], [1.797,.022,.022,.022,SNOW], [1.815,.03,.03,.03,SNOW], [1.833,.02,.02,.02,ACCENT], [1.84,0,0,0,ACCENT]], Transform3D(Basis.IDENTITY, Vector3(0,0,-.005)), 8)
	elif style == "tail":
		var tail := Transform3D(Basis(Vector3.UP, .4) * Basis(Vector3.RIGHT, 2.3), Vector3(.012, 1.725, .072))
		_loft([[0,.014,.014,.014,ACCENT], [.03,.02,.02,.02,ACCENT], [.07,.027,.024,.026,HAIR], [.14,.025,.02,.024,HAIR], [.2,.012,.01,.012,HAIR], [.215,0,0,0,HAIR]], tail, 7 if _fine else 5)
	elif style == "band":
		_loft([[1.71,.066,.074,.088,HAIR], [1.75,.06,.066,.08,HAIR], [1.782,.044,.045,.056,HAIR], [1.795,.018,.018,.022,HAIR], [1.797,0,0,0,HAIR]], Transform3D(Basis.IDENTITY, Vector3(0,0,-.01)), 9)
	# Wrap-around race glasses, with a bright glint along the lens.
	var previous := PackedVector3Array()
	var steps := 8 if _fine else 4
	for i in steps + 1:
		var angle := lerpf(-1.32, 1.32, i / float(steps))
		var drop := .03 - .010 * absf(sin(angle)) - (.007 if absf(angle) < .15 and _fine else 0.0)
		var out := Vector3(sin(angle) * .0835, 0, -cos(angle) * .098 - .012)
		var edge := PackedVector3Array()
		for y in [1.66, 1.652, 1.645, 1.654 - drop]:
			edge.append(out * (Vector3.ONE if y > 1.63 else Vector3(.97, 1, .965)) + Vector3.UP * y)
		if i > 0:
			for band in 3:
				_flat(edge[band + 1], edge[band], previous[band], previous[band + 1], [FRAME, GLINT, LENS][band])
		previous = edge
	for side in [-1, 1]:
		_box(Vector3(side * .08, 1.65, .02), Vector3(.007, .011, .1), FRAME)
		if _fine and style != "hat":
			_box(Vector3(side * .077, 1.625, .008), Vector3(.014, .04, .024), BLUSH)
	# Nose and mouth.
	var tip := Vector3(0, 1.604, -.122)
	var bridge := Vector3(0, 1.648, -.106)
	for side in [-1, 1]:
		var wing := [Vector3(side * .014,1.598,-.092), Vector3(side * .007,1.648,-.092), bridge, tip]
		if side > 0:
			wing.reverse()
		_flat(wing[0], wing[1], wing[2], wing[3], SKIN)
	_flat(Vector3(-.014,1.598,-.092), tip, Vector3(.014,1.598,-.092), Vector3(0,1.592,-.09), BLUSH)
	if _fine:
		_box(Vector3(0, 1.569, -.0905), Vector3(.034, .006, .008), BLUSH)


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
		_material.roughness = .62
	var instance := MeshInstance3D.new()
	instance.mesh = new()._mesh(lane, body, fine)
	instance.skeleton = NodePath("..")
	instance.material_override = _material
	# Skinned bounds cost time to refresh, and a fixed reach covers every pose.
	instance.custom_aabb = AABB(Vector3(-2.2, -1.2, -2.6), Vector3(4.4, 4.4, 5.2))
	rig.add_child(instance)
	return instance
