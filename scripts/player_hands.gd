extends Node3D
## First person gloves. Follow tracked controllers in VR and hold the rifle on desktop.
## Both hands are one rigged mesh. In a hand's own frame the fingers point along
## -Z, the palm faces -Y and the thumb of the right hand is on -X.

const Forge := preload("res://scripts/mesh_forge.gd")
const Model := preload("res://scripts/rifle_model.gd")
const HAND_BONES := 19 # Palm, five digits of three, pole strap, cuff, sleeve.
const STRAP := 16
const CUFF := 17
const SLEEVE := 18
const WRIST := Vector3(0, 0, .058)
const INK := Color("141c2b")
const SNOW := Color("eef6fb")
# Base joint, then the three phalanx lengths and the radius at the knuckle.
const DIGITS := [
	[Vector3(-.0305, .000, -.041), Vector3(.038, .025, .022), .0106],
	[Vector3(-.0105, .003, -.045), Vector3(.042, .028, .023), .0110],
	[Vector3(.0100, .002, -.042), Vector3(.039, .026, .022), .0106],
	[Vector3(.0290, -.003, -.035), Vector3(.031, .021, .020), .0096],
	[Vector3(-.0300, -.008, .016), Vector3(.034, .030, .026), .0118]]
# Per digit: spread and the bend of each joint. The thumb swings in, then folds.
const OPEN := [[.10, .20, .25, .15], [.02, .16, .22, .14], [-.06, .20, .25, .15], [-.16, .28, .28, .18], [.70, .20, .15, .15]]
const FIST := [[.02, 1.30, 1.45, .85], [.0, 1.36, 1.48, .90], [-.02, 1.38, 1.48, .90], [-.05, 1.36, 1.45, .85], [.05, .55, .95, .70]]
const POLE := [[.02, 1.02, 1.30, .80], [.0, 1.06, 1.32, .82], [-.02, 1.08, 1.32, .82], [-.05, 1.10, 1.30, .80], [.55, .30, .62, .50]]
const PISTOL := [[.10, .16, .62, .30], [.0, 1.14, 1.30, .72], [-.02, 1.20, 1.32, .75], [-.05, 1.22, 1.30, .75], [.42, -.30, .22, .10]]
const CRADLE := [[.12, .62, .78, .45], [.03, .62, .82, .48], [-.05, .66, .84, .48], [-.14, .74, .82, .48], [.80, .42, .40, .30]]
const PINCH := [[.02, .74, .72, .42], [-.03, .80, .76, .44], [-.06, 1.0, 1.0, .60], [-.10, 1.2, 1.2, .70], [.35, .95, .30, .20]]
const HOOK := [[.04, .70, 1.10, .60], [.0, .74, 1.12, .62], [-.03, .92, 1.25, .70], [-.06, 1.1, 1.3, .75], [.45, .70, .35, .25]]

# Palm positions against the rifle, in the rifle's frame.
const GRIP_AT := Vector3(.0315, -.040, .052)
const FORE_AT := Vector3(-.004, -.0500, -.300)
const PULL_AT := Vector3(.034, -.014, .050) # From the knob.
const MAGAZINE_AT := Vector3(-.008, -.052, .030) # From the magazine.

## Optional racer view of the local skier. Its poles place the desktop gloves on skis.
var skier: Node3D
var _rig: Skeleton3D
var _shape: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _task: PackedStringArray = ["", ""]
var _drift: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _arm: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _sleeve := 1.0
var _palm: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]


func build(color: Color) -> void:
	var forge := Forge.new()
	_palm_mesh(forge, color)
	for digit in 5:
		_digit(forge, digit, color)
	# A wide loop from the pole's top, around the back of the wrist.
	forge.bone = STRAP
	forge.paint(SNOW, 0, .8)
	forge.sweep(PackedVector3Array([Vector3(-.050, -.040, -.022), Vector3(-.049, -.002, .010), Vector3(-.026, .0245, .035), Vector3(.012, .0265, .041), Vector3(.040, .002, .036), Vector3(.020, -.026, .012)]),
		.0085, .0013, Vector3(-.3, 0, 1), 6)
	forge.mirror_x(HAND_BONES)
	var names := PackedStringArray()
	for hand in 2:
		for i in HAND_BONES:
			names.append("%d_%d" % [hand, i])
	_rig = forge.rig(names, Model.finish())
	for hand in 2:
		for digit in 5:
			for joint in 3:
				_rig.set_bone_parent(hand * HAND_BONES + 1 + digit * 3 + joint, hand * HAND_BONES + (0 if joint == 0 else digit * 3 + joint))
		for bone: int in [STRAP, CUFF]:
			_rig.set_bone_parent(hand * HAND_BONES + bone, hand * HAND_BONES)
		_rig.set_bone_parent(hand * HAND_BONES + SLEEVE, hand * HAND_BONES + CUFF)
		_shape[hand].resize(20)
	add_child(_rig)
	_rig.top_level = true
	_rig.hide()


func _palm_mesh(forge: Forge, color: Color) -> void:
	forge.bone = 0
	var rings: Array[PackedVector3Array] = []
	for row: Array in [[.052, .000, .0235, .0175, 2.6], [.036, .000, .0290, .0185, 2.8], [.012, .000, .0385, .0185, 3.0],
			[-.016, .001, .0410, .0165, 3.0], [-.036, .002, .0400, .0140, 3.0], [-.047, .002, .0360, .0105, 2.8]]:
		rings.append(Forge.section(Vector3(0, row[1], row[0]), Vector3.RIGHT * row[2], Vector3.UP * row[3], 16, row[4]))
	forge.paint(INK, 0, .72)
	forge.loft(rings)
	# Padded back in the team color with a pale chevron, knuckle guard and heel pad.
	forge.paint(color, 0, .62)
	forge.box(Transform3D(Basis(Vector3.RIGHT, .04), Vector3(0, .0165, .002)), Vector3(.058, .008, .050), .0035)
	forge.paint(SNOW, 0, .6)
	for side in [-1, 1]:
		forge.box(Transform3D(Basis(Vector3.UP, side * .55), Vector3(side * .0115, .0207, .002)), Vector3(.026, .0016, .006), .0006)
	forge.paint(Color("28364d"), 0, .5)
	forge.box(Transform3D(Basis(Vector3.RIGHT, -.10), Vector3(-.001, .0145, -.035)), Vector3(.068, .009, .014), .0035)
	forge.box(Transform3D(Basis.IDENTITY, Vector3(.016, -.0165, .018)), Vector3(.030, .007, .038), .003)
	# Wrist strap and a gauntlet closed by the sleeve.
	forge.bone = CUFF
	rings.clear()
	for row: Array in [[-.016, .0230, .0165], [-.004, .0280, .0210], [.014, .0305, .0240], [.020, .0285, .0220]]:
		rings.append(Forge.section(Vector3(0, 0, row[0]), Vector3.RIGHT * row[1], Vector3.UP * row[2], 14, 2.5))
	forge.paint(INK, 0, .78)
	forge.loft(rings)
	forge.paint(Color("22e6b3"), 0, .6)
	forge.box(Transform3D(Basis.IDENTITY, Vector3(.004, .0232, .004)), Vector3(.026, .005, .014), .0015)
	rings.clear()
	for row: Array in [[.016, .0285, .0225], [.026, .0345, .0280], [.052, .0365, .0300], [.058, .0368, .0303]]:
		rings.append(Forge.section(Vector3(0, 0, row[0]), Vector3.RIGHT * row[1], Vector3.UP * row[2], 14, 2.3))
	forge.paint(color, 0, .74)
	forge.loft(rings, true, true, PackedColorArray([color, color, SNOW, SNOW]))
	forge.bone = SLEEVE
	rings.clear()
	for row: Array in [[0, .0372, .0307], [.10, .0420, .0380], [.245, .0470, .0440]]:
		rings.append(Forge.section(Vector3(0, 0, row[0]), Vector3.RIGHT * row[1], Vector3.UP * row[2], 14, 2.3))
	forge.paint(Color("1c2c49"), 0, .8)
	forge.loft(rings)


func _digit(forge: Forge, digit: int, color: Color) -> void:
	var lengths: Vector3 = DIGITS[digit][1]
	var radius: float = DIGITS[digit][2]
	for joint in 3:
		forge.bone = 1 + digit * 3 + joint
		var length := lengths[joint]
		var wide := radius * (1.0 - .07 * joint)
		var slim := radius * (.90 - .07 * joint)
		var tip := joint == 2
		var rows := [[.55, .55], [.22, .92], [-.10, 1.0], [-length / wide * .55, .93], [-length / wide, 1.0 if not tip else .84]]
		rows.append([-length / wide - .45, .72 if not tip else .55])
		var rings: Array[PackedVector3Array] = []
		for i in rows.size():
			var size: float = rows[i][1] * lerpf(wide, slim, i / 5.0)
			rings.append(Forge.section(Vector3(0, 0, rows[i][0] * wide), Vector3.RIGHT * size, Vector3.UP * size * .96, 10, 2.5))
		forge.paint(INK if joint < 2 else Color("1d2940"), 0, .72)
		forge.loft(rings)
		if joint == 0:
			forge.paint(color if digit < 4 else Color("28364d"), 0, .6)
			forge.box(Transform3D(Basis.IDENTITY, Vector3(0, wide * .82, -length * .55)), Vector3(wide * 1.35, wide * .55, length * .50), .002)


static func _bend(from: Array, to: Array, weight: float, index: float) -> PackedFloat32Array:
	# The index finger follows the trigger, the others the grip.
	var shape := PackedFloat32Array()
	for digit in 5:
		for k in 4:
			shape.append(lerpf(from[digit][k], to[digit][k], index if digit == 0 else weight))
	return shape


static func _flip(pose: Transform3D) -> Transform3D:
	var mirror := Basis.from_scale(Vector3(-1, 1, 1))
	return Transform3D(mirror * pose.basis * mirror, mirror * pose.origin)


# The left hand is the mirrored copy, so its bones come second.
static func _first(hand: int) -> int:
	return (1 - hand) * HAND_BONES


# hand 0 is left. wrist turns the forearm against the palm, for a right hand.
# Blends the pose and lets go of the previous hold gradually.
func _place(hand: int, delta: float, task: String, palm: Transform3D, shape: PackedFloat32Array, wrist := Vector3.ZERO, strap := false) -> void:
	if _task[hand] != task:
		# Appear in place after being hidden, otherwise travel from the last hold.
		_drift[hand] = palm.affine_inverse() * _palm[hand] if _task[hand] != "" else Transform3D.IDENTITY
		_task[hand] = task
	_drift[hand] = _drift[hand].interpolate_with(Transform3D.IDENTITY, 1.0 - exp(-22.0 * delta))
	palm = palm * _drift[hand]
	_palm[hand] = palm
	var ease_in := 1.0 - exp(-24.0 * delta)
	var bones := _first(hand)
	_rig.set_bone_pose(bones, _rig.global_transform.affine_inverse() * palm)
	if _shape[hand] != shape:
		_curl(hand, shape, ease_in)
	_arm[hand] = _arm[hand].lerp(wrist, ease_in)
	var arm := Transform3D(Basis.from_euler(_arm[hand]), WRIST)
	_rig.set_bone_pose(bones + CUFF, arm if hand == 1 else _flip(arm))
	_rig.set_bone_pose(bones + SLEEVE, Transform3D(Basis.from_scale(Vector3(1, 1, _sleeve)), Vector3.BACK * .058))
	_rig.set_bone_pose(bones + STRAP, Transform3D(Basis.IDENTITY if strap else Basis.from_scale(Vector3.ONE * .0001), Vector3.ZERO))


# Fingers at rest cost nothing.
func _curl(hand: int, shape: PackedFloat32Array, weight: float) -> void:
	var bend := _shape[hand]
	var moving := false
	for i in shape.size():
		bend[i] = lerpf(bend[i], shape[i], weight)
		moving = moving or absf(bend[i] - shape[i]) > .001
	if not moving:
		bend = shape
	_shape[hand] = bend
	for digit in 5:
		var at: Vector3 = DIGITS[digit][0]
		var base := digit * 4
		var turn := Basis(Vector3.UP, bend[base])
		if digit == 4:
			turn = Basis.from_euler(Vector3(-.25, bend[base], 0)) * Basis(Vector3.BACK, .85)
		_joint(hand, digit, 0, Transform3D(turn * Basis(Vector3.RIGHT, -bend[base + 1]), at))
		for joint in 2:
			_joint(hand, digit, joint + 1, Transform3D(Basis(Vector3.RIGHT, -bend[base + 2 + joint]), Vector3.FORWARD * DIGITS[digit][1][joint]))


func _joint(hand: int, digit: int, joint: int, pose: Transform3D) -> void:
	_rig.set_bone_pose(_first(hand) + 1 + digit * 3 + joint, pose if hand == 1 else _flip(pose))


func _drop(hand: int) -> void:
	if _task[hand] != "":
		_task[hand] = ""
		_rig.set_bone_pose(_first(hand), Transform3D(Basis.from_scale(Vector3.ONE * .0001), Vector3.ZERO))


# Fingers forward, palm against the grip, thumb up. Shared by rifle, poles and controllers.
static func _wrapped(hand: int, at: Vector3, tilt := 0.0) -> Transform3D:
	var pose := Transform3D(Basis(Vector3.RIGHT, tilt) * Basis(Vector3.BACK, -PI * .5), at)
	return pose if hand == 1 else _flip(pose)


func _hold_pole(hand: int, delta: float, pole: Transform3D) -> void:
	_place(hand, delta, "pole", pole.orthonormalized() * _wrapped(hand, Vector3(.041, -.006, .022)), _bend(POLE, POLE, 1, 1), Vector3(-.12, 0, 0), true)


func _hold_rifle(delta: float, rifle: BiathlonRifle, vr: bool) -> void:
	var gun := rifle.visual_transform()
	var busy := rifle.manipulating()
	# On desktop the firing hand flicks the bolt. A left hand reaching over would cross the sights.
	if busy == "bolt" and not vr:
		var knob := Transform3D(Basis.from_euler(Vector3(.35, .55, -.70)), rifle.knob_position() + PULL_AT)
		_place(1, delta, "bolt", gun * knob, _bend(HOOK, HOOK, 1, 1))
	else:
		var shape := _bend(PISTOL, PISTOL, 1, 1)
		shape[1] += rifle.trigger_value() * .10
		shape[2] += rifle.trigger_value() * .30
		_place(1, delta, "grip", gun * _wrapped(1, GRIP_AT, .22), shape, Vector3(0, .10, 0))


func _fore_end() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -.42) * Basis(Vector3.BACK, PI) * Basis(Vector3.RIGHT, .10), FORE_AT)


func _feed(delta: float, gun: Transform3D, rifle: BiathlonRifle) -> void:
	var magazine := rifle.magazine_transform()
	var turn := Basis(Vector3.UP, -.25) * Basis(Vector3.BACK, PI) * Basis(Vector3.RIGHT, -.55)
	_place(0, delta, "magazine", gun * Transform3D(magazine.basis * turn, magazine * MAGAZINE_AT), _bend(PINCH, PINCH, 1, 1), Vector3(.25, 0, 0))


func _desktop(delta: float, rifle: BiathlonRifle, poles: bool) -> void:
	if rifle.visible and rifle.in_hands():
		_hold_rifle(delta, rifle, false)
		var gun := rifle.visual_transform()
		if rifle.manipulating() == "magazine":
			_feed(delta, gun, rifle)
		else:
			_place(0, delta, "fore", gun * _fore_end(), _bend(CRADLE, CRADLE, 1, 1), Vector3(-.85, -.12, 0))
	elif poles and rifle.visible and is_instance_valid(skier) and skier.visible:
		for hand in 2:
			var pole: Transform3D = skier.rig.get_bone_global_pose(skier.rig.find_bone("pole%d" % hand))
			_hold_pole(hand, delta, skier.rig.global_transform * pole)
	else:
		_drop(0)
		_drop(1)


func _tracked(hand: int, delta: float, controller: XRController3D, poles: bool) -> void:
	if not controller.get_is_active():
		_drop(hand)
		return
	if poles:
		_hold_pole(hand, delta, controller.global_transform)
		return
	var grip := maxf(controller.get_float("grip"), float(controller.is_button_pressed("grip_click")))
	_place(hand, delta, "free", controller.global_transform * _wrapped(hand, Vector3(.030, -.012, .040)),
		_bend(OPEN, FIST, grip, controller.get_float("trigger")))


func tick(delta: float, camera: Camera3D, left: XRController3D, right: XRController3D, vr: bool, rifle: BiathlonRifle, poles_in_hand: bool) -> void:
	# Skin close to the origin to keep millimetres on a course this size.
	_rig.global_transform = Transform3D(Basis.IDENTITY, camera.global_position)
	# Nobody tracks the elbows, so a headset shows short gauntlets instead of loose arms.
	_sleeve = .10 if vr else 1.0
	if vr:
		var poles := poles_in_hand and rifle.visible
		if rifle.visible and rifle.drawn:
			_hold_rifle(delta, rifle, true)
			var gun := rifle.visual_transform()
			match rifle.manipulating():
				"magazine": _feed(delta, gun, rifle)
				"bolt":
					var knob := Transform3D(Basis.from_euler(Vector3(.25, -.5, .55)), rifle.knob_position() + Vector3(-.012, .026, .044))
					_place(0, delta, "bolt", gun * knob, _bend(HOOK, HOOK, 1, 1))
				_:
					if rifle.supported:
						_place(0, delta, "fore", gun * _fore_end(), _bend(CRADLE, CRADLE, 1, 1), Vector3(-.85, -.12, 0))
					else:
						_tracked(0, delta, left, poles)
		else:
			_tracked(0, delta, left, poles)
			_tracked(1, delta, right, poles)
	else:
		_desktop(delta, rifle, poles_in_hand)
	_rig.visible = _task[0] != "" or _task[1] != ""
