extends Node3D
## First-person thin race gloves, leather palm and knit back. Follow tracked controllers in VR
## and pose anatomically on the rifle, submachine gun, and ski poles.
## Both hands are one rigged mesh. In a hand's own frame the fingers point along
## -Z, the palm faces -Y and the thumb of the right hand is on -X.

const Forge := preload("res://scripts/mesh_forge.gd")
const Model := preload("res://scripts/rifle_model.gd")
const HAND_BONES := 19 # Palm, five digits of three, pole strap, cuff, sleeve.
const STRAP := 16
const CUFF := 17
const SLEEVE := 18
const WRIST := Vector3(0, 0, .058)
const INK := Color("1b1c1f")
const CHARCOAL := Color("232529")
const ARMOR := Color("2c2e33")
const SILICONE := Color("141517")
const SNOW := Color("b9bcbe")
const GOLD := Color("55585d")
const MINT := Color("3b3e43")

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

# Palm positions against the SMG, in the SMG's frame.
const SMG_GRIP_AT := Vector3(.028, -.032, .035)
const SMG_FORE_AT := Vector3(-.004, -.045, -.220)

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
		_digit(forge, digit)
	# Wide ergonomic biathlon pole loop around the back of the wrist.
	forge.bone = STRAP
	forge.paint(SNOW, 0.0, .76)
	forge.sweep(PackedVector3Array([
		Vector3(-.050, -.040, -.022), Vector3(-.049, -.002, .010), Vector3(-.026, .0255, .035),
		Vector3(.012, .0275, .041), Vector3(.040, .002, .036), Vector3(.020, -.026, .012)]),
		.0092, .0016, Vector3(-.3, 0, 1), 8, 3)
	forge.mirror_x(HAND_BONES)
	_left_sports_watch(forge)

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
	# Palm with its natural taper and knuckle arch.
	var rings: Array[PackedVector3Array] = []
	for row: Array in [
		[.053, .000, .0240, .0178, 2.5],
		[.037, .000, .0298, .0190, 2.7],
		[.014, -.001, .0392, .0192, 2.9],
		[-.014, .001, .0418, .0170, 3.0],
		[-.035, .002, .0408, .0146, 3.1],
		[-.047, .002, .0365, .0108, 2.9]]:
		rings.append(Forge.section(Vector3(0, row[1], row[0]), Vector3.RIGHT * row[2], Vector3.UP * row[3], 20, row[4]))
	forge.paint(INK, 0.0, .74)
	forge.loft(rings)

	# Knit back of the hand with a padded strip over the knuckles.
	forge.paint(CHARCOAL, 0.0, .84)
	forge.smooth_box(Transform3D(Basis(Vector3.RIGHT, .05), Vector3(0, .0148, .004)), Vector3(.064, .0085, .058), .0042, 16, 2.8)
	forge.paint(INK, 0.0, .74)
	forge.smooth_box(Transform3D(Basis(Vector3.RIGHT, -.10), Vector3(-.001, .0132, -.034)), Vector3(.072, .0085, .017), .0042, 16, 2.8)

	# Leather patches on the thumb saddle and the heel of the hand, where the pole wears.
	forge.paint(SILICONE, 0.0, .72)
	forge.smooth_box(Transform3D(Basis(Vector3.UP, -.22), Vector3(-.022, -.0155, .006)), Vector3(.026, .0075, .036), .0036, 12, 2.4)
	forge.smooth_box(Transform3D(Basis(Vector3.UP, .12), Vector3(.017, -.0158, .018)), Vector3(.032, .0075, .040), .0036, 12, 2.4)

	# Knit cuff.
	forge.bone = CUFF
	rings.clear()
	for row: Array in [
		[-.018, .0235, .0170],
		[-.005, .0288, .0218],
		[.014, .0315, .0248],
		[.022, .0292, .0225]]:
		rings.append(Forge.section(Vector3(0, 0, row[0]), Vector3.RIGHT * row[1], Vector3.UP * row[2], 18, 2.6))
	forge.paint(INK, 0.0, .86)
	forge.loft(rings)
	# Hook-and-loop tab.
	forge.paint(CHARCOAL, 0.0, .78)
	forge.smooth_box(Transform3D(Basis.IDENTITY, Vector3(.004, .0232, .004)), Vector3(.040, .0040, .016), .0014, 12, 3.6)

	rings.clear()
	for row: Array in [
		[.016, .0290, .0228],
		[.027, .0352, .0286],
		[.052, .0372, .0306],
		[.059, .0374, .0308]]:
		rings.append(Forge.section(Vector3(0, 0, row[0]), Vector3.RIGHT * row[1], Vector3.UP * row[2], 18, 2.4))
	forge.paint(INK, 0.0, .86)
	forge.loft(rings)

	forge.bone = SLEEVE
	rings.clear()
	for row: Array in [[0, .0376, .0312], [.10, .0425, .0385], [.245, .0475, .0445]]:
		rings.append(Forge.section(Vector3(0, 0, row[0]), Vector3.RIGHT * row[1], Vector3.UP * row[2], 16, 2.3))
	forge.paint(color, 0.0, .84)
	forge.loft(rings)


func _digit(forge: Forge, digit: int) -> void:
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
			rings.append(Forge.section(Vector3(0, 0, rows[i][0] * wide), Vector3.RIGHT * size, Vector3.UP * size * .96, 14, 2.5))
		forge.paint(INK if joint < 2 else CHARCOAL, 0.0, .74)
		forge.loft(rings)
		if tip:
			# Leather fingertip.
			forge.paint(SILICONE, 0.0, .72)
			forge.smooth_box(Transform3D(Basis.IDENTITY, Vector3(0, -wide * .68, -length * .56)), Vector3(wide * 1.22, wide * .38, length * .62), .0022, 10, 2.4)
		elif digit < 4:
			# Knit gusset across the back of the finger.
			forge.paint(CHARCOAL, 0.0, .84)
			forge.smooth_box(Transform3D(Basis.IDENTITY, Vector3(0, wide * .60, -length * .50)), Vector3(wide * 1.30, wide * .66, length * .66), .0030, 10, 2.4)


func _left_sports_watch(forge: Forge) -> void:
	# A plain black polymer watch over the left cuff. ui_hud.gd draws its display.
	forge.bone = HAND_BONES + CUFF
	var up := Basis(Vector3.RIGHT, PI * .5)
	forge.paint(SILICONE, 0.0, .66)
	forge.ring(Transform3D(Basis.IDENTITY, Vector3(0, 0, .003)), .0285, .0322, .022, 22)
	forge.paint(INK, 0.0, .48)
	forge.cylinder(Transform3D(up, Vector3(0, .0235, .003)), .0105, .0250, .0240, 28, .0016)
	forge.paint(GOLD, .85, .38)
	forge.ring(Transform3D(up, Vector3(0, .0338, .003)), .0212, .0240, .0022, 32)
	for at: float in [-.55, 0.0, .55]:
		forge.cylinder(Transform3D(Basis(Vector3.UP, -PI * .5 + at), Vector3(.0235 * cos(at), .0290, .003 + .0235 * sin(at))), .0032, .0020, .0020, 8)


## Where the display of the watch is: X towards the hand, Z out of the glass.
func watch_face() -> Transform3D:
	var cuff := _rig.global_transform * _rig.get_bone_global_pose(HAND_BONES + CUFF)
	return cuff * Transform3D(Basis(Vector3.FORWARD, Vector3.LEFT, Vector3.UP), Vector3(0, .0345, .003))


## The left glove is drawn somewhere, and its watch with it.
func wears_watch() -> bool:
	return _rig.visible and _task[0] != ""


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


# Fingers forward, palm against the grip, thumb up. Shared by rifle, SMG, poles and controllers.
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


func _hold_smg(delta: float, smg: Node3D) -> void:
	var gun: Transform3D = smg.call("visual_transform") if smg.has_method("visual_transform") else smg.global_transform
	var trig: float = float(smg.call("trigger_value")) if smg.has_method("trigger_value") else 0.0
	var shape := _bend(PISTOL, PISTOL, 1, 1)
	shape[1] += trig * .12
	shape[2] += trig * .32
	_place(1, delta, "smg_grip", gun * _wrapped(1, SMG_GRIP_AT, .18), shape, Vector3(0, .08, 0))


func _fore_end() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -.42) * Basis(Vector3.BACK, PI) * Basis(Vector3.RIGHT, .10), FORE_AT)


func _smg_fore_end() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -.38) * Basis(Vector3.BACK, PI) * Basis(Vector3.RIGHT, .16), SMG_FORE_AT)


func _feed(delta: float, gun: Transform3D, rifle: BiathlonRifle) -> void:
	var magazine := rifle.magazine_transform()
	var turn := Basis(Vector3.UP, -.25) * Basis(Vector3.BACK, PI) * Basis(Vector3.RIGHT, -.55)
	_place(0, delta, "magazine", gun * Transform3D(magazine.basis * turn, magazine * MAGAZINE_AT), _bend(PINCH, PINCH, 1, 1), Vector3(.25, 0, 0))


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


func tick(delta: float, camera: Camera3D, left: XRController3D, right: XRController3D, vr: bool, rifle: BiathlonRifle, poles_in_hand: bool, smg: Node3D = null) -> void:
	# Skin close to the origin to keep millimetres on a course this size.
	_rig.global_transform = Transform3D(Basis.IDENTITY, camera.global_position)
	# VR-only short gauntlets so elbows never float disconnectedly.
	_sleeve = .10
	if vr and left and right:
		var poles := poles_in_hand and rifle.visible
		if smg != null and bool(smg.get("held")):
			_hold_smg(delta, smg)
			var gun: Transform3D = smg.call("visual_transform") if smg.has_method("visual_transform") else smg.global_transform
			if bool(smg.get("supported")):
				_place(0, delta, "smg_fore", gun * _smg_fore_end(), _bend(CRADLE, CRADLE, 1, 1), Vector3(-.78, -.10, 0))
			else:
				_tracked(0, delta, left, false)
		elif rifle.visible and rifle.drawn:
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
		_drop(0)
		_drop(1)
	_rig.visible = _task[0] != "" or _task[1] != ""
