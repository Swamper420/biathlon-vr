extends Node3D
## Presentation only. All positions are in the stationary course's coordinates.
## Gaits are short keyframe tables blended by speed and grade. Limbs, skis and
## poles are then solved against the snow, so tips stay planted on a slope.
const Athlete = preload("res://scripts/skier_mesh.gd")
const Logbook = preload("res://scripts/race_log.gd")
const COLORS := Athlete.COLORS
enum Gait { IDLE, DOUBLE, SKATE, CLIMB, TUCK, WALK }
enum Finish { RAISE, LEAN, PUMP }
const FINISHES := [Finish.RAISE, Finish.LEAN, Finish.PUMP, Finish.RAISE, Finish.LEAN, Finish.RAISE]
const STEPS := 32
const HIP_HEIGHT := .93
const LEG_REACH := .831
const WRIST := .085
const SHOULDER := Vector3(.178, .155, 0)
const TOE := Vector3(0, .047, -.19)
# Slung on the harness with the muzzle up, clear of the number on the right.
const CARRY := Transform3D(Vector3(.993,.12,0), Vector3(0,0,1), Vector3(.12,-.993,0), Vector3(-.045,-.02,.222))
const AIRBORNE := .58
const FAR := 45.0

# Body keys: time, forward pitch, hip drop, hips back.
const DOUBLE_BODY := [[0,-.28,.01,0],[.14,-.58,.05,.05],[.33,-.98,.11,.12],[.47,-1.06,.12,.13],[.66,-.82,.09,.09],[.86,-.4,.02,.01]]
const SKATE_BODY := [[0,-.36,.05,0],[.18,-.55,.08,.03],[.4,-.74,.12,.06],[.6,-.64,.115,.05],[.82,-.42,.07,.01]]
const CLIMB_BODY := [[0,-.52,.07,.02],[.18,-.68,.1,.05],[.4,-.82,.14,.09],[.64,-.66,.11,.05],[.85,-.54,.08,.02]]
# Grip keys: time, then outward, up and back from the shoulder.
const POLE_GRIP := [[0,.05,.02,-.42],[.12,.07,-.17,-.41],[.27,.09,-.42,-.2],[.4,.1,-.51,.08],[.5,.12,-.42,.33],[.59,.12,-.48,.22],[.69,.11,-.49,.02],[.79,.1,-.42,-.18],[.89,.07,-.22,-.34]]
const WALK_GRIP := [[0,.1,-.22,-.36],[.25,.1,-.42,-.14],[.5,.12,-.44,.18],[.75,.11,-.44,-.1]]
# Shaft keys: time, tip height, then the outward and backward run.
const POLE_SHAFT := [[0,0,.05,1],[.4,0,.1,1],[.55,.16,.2,1],[.75,.2,.22,1],[.92,.07,.1,1]]
const WALK_SHAFT := [[0,0,.1,1],[.5,.02,.14,1],[.75,.07,.14,1]]
# One skate from landing: outward, lift, back. Then toe-out, edge, heel lift.
const SKATE_FOOT := [[0,.01,0,-.1],[.2,.07,0,-.05],[.38,.18,0,.02],[.5,.31,0,.1],[.58,.41,0,.17],[.67,.36,.075,.25],[.8,.18,.11,.14],[.92,.04,.05,-.05]]
const SKATE_EDGE := [[0,1,-.03,0],[.3,1,.03,0],[.48,1,.26,.05],[.58,1.02,.4,.3],[.7,1.05,.2,.42],[.85,1,.02,.14]]
const WALK_FOOT := [[0,.125,0,-.24],[.55,.125,0,.25],[.68,.125,.03,.27],[.9,.125,.025,-.16]]

static var _double_body := _bake(DOUBLE_BODY)
static var _skate_body := _bake(SKATE_BODY)
static var _climb_body := _bake(CLIMB_BODY)
static var _pole_grip := _bake(POLE_GRIP)
static var _walk_grip := _bake(WALK_GRIP)
static var _pole_shaft := _bake(POLE_SHAFT)
static var _walk_shaft := _bake(WALK_SHAFT)
static var _skate_foot := _bake(SKATE_FOOT)
static var _skate_edge := _bake(SKATE_EDGE)
static var _walk_foot := _bake(WALK_FOOT)
static var _dice := RandomNumberGenerator.new()

var body := Node3D.new()
var tag := Label3D.new()
var rig: Skeleton3D
var local: bool
var lane := 0
## Read by snow_fx.gd. The load is zero while a ski is in the air.
var speed := 0.0
var distance := 0.0
var ski_load := PackedFloat32Array([0, 0])
var ski_edge := PackedFloat32Array([0, 0])
var ski_pose: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var on_snow := true
var plants := 0
## Pose of the hand that has stolen these poles, or null.
var loot: Variant
var plant_spots := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])

var _fine: MeshInstance3D
var _coarse: MeshInstance3D
var _state := {}
var _driven := false
var _initialized := false
var _pending := 0.0
var _frame := 0
var _time := 0.0
var _phase := 0.0
var _gait := Gait.IDLE
var _gaits := PackedFloat32Array([1, 0, 0, 0, 0, 0])
var _grade := 0.0
var _gradient := Vector2.ZERO
var _bank := 0.0
var _exertion := 0.0
var _breath := 0.0
var _turning := false
var _look := Vector2.ZERO
var _glance := Vector2.ZERO
var _glance_wait := 0.0
var _finish_age := -1.0
var _tag_step := -1

# Shooting. Aim brings the rifle off the back, low goes down to the mat.
var _aim := 0.0
var _low := 0.0
var _gun := Transform3D.IDENTITY
var _pelvis_result := Transform3D.IDENTITY
var _chest_result := Transform3D.IDENTITY
var _rounds := 0
var _shot_age := 9.0

# Poles are held, planted at a point on the snow, laid down or in flight.
var _held := true
var _stroke := .8
var _pole_phase := PackedFloat32Array([0, 0])
var _planted: Array[bool] = [false, false]
var _slack := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _bias := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _pole_pose: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _pole_from: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _handover := 1.0
var _was_stolen := false
var _let_go := 9.0
var _fall := 0.0
var _flight := 1.0
var _origin := Vector3.ZERO
var _destination := Vector3.ZERO


## Periodic cubic through the keys, sampled evenly for a cheap lookup.
static func _bake(keys: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var count := keys.size()
	for step in STEPS + 1:
		var t := fposmod(step / float(STEPS), 1.0)
		var k := count - 1
		for i in count:
			if keys[i][0] <= t:
				k = i
		var points: Array[Vector3] = []
		var times: Array[float] = []
		for offset in [-1, 0, 1, 2]:
			var key: Array = keys[posmod(k + offset, count)]
			points.append(Vector3(key[1], key[2], key[3]))
			times.append(key[0] + floorf((k + offset) / float(count)))
		var span := times[2] - times[1]
		var value := points[1].cubic_interpolate_in_time(points[2], points[0], points[3], (t - times[1]) / span,
			span, times[0] - times[1], times[3] - times[1])
		# Splines overshoot. Values shared by both keys, such as contact, stay exact.
		for axis in 3:
			if points[1][axis] == points[2][axis]:
				value[axis] = points[1][axis]
		out.append(value)
	return out


static func _at(table: PackedVector3Array, t: float) -> Vector3:
	var x := t * STEPS
	var i := int(x)
	return table[i].lerp(table[i + 1], x - i)


func build(slot: int, own: bool) -> void:
	local = own
	lane = slot
	add_child(body)
	rig = Athlete.skeleton()
	body.add_child(rig)
	_fine = Athlete.skin(rig, lane, not local, true)
	_coarse = Athlete.skin(rig, lane, true, false)
	if local:
		# The player sees only gear, but casts the shadow of a whole athlete.
		_fine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_coarse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		tag.text = "YOUR POLES"
	else:
		_coarse.hide()
	add_child(tag)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# Close to its size on screen, which keeps the outline crisp without mipmaps.
	tag.font_size = 22
	tag.outline_size = 8
	tag.outline_modulate = Color("101c33")
	tag.modulate = COLORS[lane].lerp(Color.WHITE, .72)
	tag.pixel_size = .005
	tag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_phase = lane * .37
	_time = lane * 1.7


## Desktop strokes drive the arms of the local athlete.
func stroke() -> void:
	_stroke = 0.0


## World pose of a pole. The origin is the grip and the shaft points along -Y.
func pole(index: int) -> Transform3D:
	return body.global_transform * _pole_pose[index]


func display(s: Dictionary, delta: float, left: XRController3D = null, right: XRController3D = null) -> void:
	_state = s
	_driven = true
	_present(s, delta, left, right)


func _process(delta: float) -> void:
	# Nobody drives the athlete beside the menu, so it keeps itself alive.
	if not _driven and not _state.is_empty() and is_visible_in_tree():
		_present(_state, delta, null, null)
	_driven = false


func _present(s: Dictionary, delta: float, left: XRController3D, right: XRController3D) -> void:
	_follow(s, delta)
	_pending += delta
	_frame += 1
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := body.position + Vector3.ONE
	if camera and not local:
		eye = global_transform.affine_inverse() * camera.global_position
		distance = eye.distance_to(body.position + Vector3.UP * 1.2)
		var close := (9.0 if GameSettings.value("quality") == 0 else 17.0) + (1.5 if _fine.visible else 0.0)
		_fine.visible = distance < close
		_coarse.visible = not _fine.visible
	elif local:
		_coarse.visible = s.ski and GameSettings.value("quality") > 0
	# Distant athletes keep moving every frame but refresh joints less often.
	var interval := 1 if distance < 20 else (2 if distance < FAR else 3)
	if (_frame + lane) % interval == 0 or _pending > .2 or not _initialized or delta == 0:
		_animate(s, minf(_pending, .1), eye, left, right)
		_pending = 0.0
		_initialized = true
	_name(s)


func _follow(s: Dictionary, delta: float) -> void:
	var goal: Vector3 = s.pos
	_gradient = Vector2.ZERO
	_grade = 0.0
	var turn := 0.0
	on_snow = true
	if not s.has("progress"):
		goal = _settle(goal)
	elif not s.ski:
		var lift := _mat(goal)
		goal.y += lift
		on_snow = lift < .01
	else:
		var penalty := Logbook.on_loop(s.progress)
		var at := Logbook.along(s.progress)
		_grade = .01 * CoursePath.grade(at, penalty)
		var bearing: float = CoursePath.direction(at, penalty).angle() + body.rotation.y
		# The trail rises along its tangent, seen here in the body's own frame.
		var facing := sin(bearing)
		_gradient = Vector2(cos(bearing), facing) * _grade
		turn = clampf(-speed * speed * CoursePath.curve(at, penalty) / 9.81 * facing, -.3, .3)
	var weight := 1.0 - exp(-18.0 * delta)
	if not _initialized or body.position.distance_squared_to(goal) > 64:
		weight = 1.0
		body.position = goal
		body.rotation.y = s.yaw
	var before := body.position
	body.position = goal if local else before.lerp(goal, weight)
	if delta > 0:
		speed = lerpf(speed, minf(before.distance_to(body.position) / delta, 14.0), 1.0 - exp(-6.0 * delta))
	_bank = lerpf(_bank, turn, 1.0 - exp(-3.0 * delta))
	# Feet hold their stance until the head has clearly turned away.
	var turned := absf(angle_difference(body.rotation.y, s.yaw))
	if s.ski or speed > .4:
		body.rotation.y = lerp_angle(body.rotation.y, s.yaw, weight)
		_turning = false
	else:
		_turning = turned > (.05 if _turning else .7)
		if _turning:
			body.rotation.y = lerp_angle(body.rotation.y, s.yaw, 1.0 - exp(-6.0 * delta))


## Height of the shooting mats, with a short ramp so nobody pops onto one.
static func _mat(at: Vector3) -> float:
	var across := absf(fposmod(at.x, BiathlonCourse.LANE_SPACING) - BiathlonCourse.LANE_SPACING * .5)
	return .056 * (1 - smoothstep(1.3, 1.6, across)) * (1 - smoothstep(1.0, 1.4, absf(at.z)))


## Stand an athlete without race progress on the trail's own slope.
func _settle(at: Vector3) -> Vector3:
	var world: Vector3 = get_parent().global_transform * at if is_inside_tree() else at
	var spot := CoursePath.nearest(world.x, world.z)
	if absf(spot.y) > 5.5:
		return at
	world.y = CoursePath.height(spot.x) + .008
	var bearing := CoursePath.direction(spot.x).angle() + body.global_rotation.y
	_gradient = Vector2(cos(bearing), sin(bearing)) * .01 * CoursePath.grade(spot.x)
	return get_parent().global_transform.affine_inverse() * world


func _choose(ski: bool) -> Gait:
	if not ski:
		return Gait.WALK if speed > .4 else Gait.IDLE
	if speed < .35:
		return Gait.IDLE
	# Each threshold is easier to keep than to enter, so gaits don't flicker.
	if _grade < (-.022 if _gait == Gait.TUCK else -.034) and speed > (5.4 if _gait == Gait.TUCK else 6.4):
		return Gait.TUCK
	if speed < (3.2 if _gait == Gait.DOUBLE else 2.6):
		return Gait.DOUBLE
	return Gait.CLIMB if _grade > (.017 if _gait == Gait.CLIMB else .028) else Gait.SKATE


func _animate(s: Dictionary, delta: float, eye: Vector3, left: XRController3D, right: XRController3D) -> void:
	_time += delta
	_gait = _choose(s.ski)
	var ease := 1.0 - exp(-3.6 * delta)
	for i in 6:
		_gaits[i] = lerpf(_gaits[i], 1.0 if i == _gait else 0.0, ease)
	var idle := _gaits[Gait.IDLE]
	var double := _gaits[Gait.DOUBLE]
	var skate := _gaits[Gait.SKATE]
	var climb := _gaits[Gait.CLIMB]
	var tuck := _gaits[Gait.TUCK]
	var walk := _gaits[Gait.WALK]
	_phase = fposmod(_phase + delta * (double * (.4 + .06 * speed) + skate * (.46 + .034 * speed) \
		+ climb * (.6 + .045 * speed) + tuck * .12 + walk * clampf(speed * .4, .45, 1.3)), 1.0)
	_exertion = lerpf(_exertion, clampf(speed * .09 + _grade * 5, 0, 1), 1.0 - exp(-delta * (.5 if s.ski else .08)))
	_breath = fposmod(_breath + delta * (.24 + .5 * _exertion), 1.0)
	var air := sin(_breath * TAU)
	var strong := lane % 2
	var side_phase := fposmod(_phase + .5 * (1 - strong), 1.0)
	var beat := fposmod(_phase * 2 - .2, 1.0)
	var climb_beat := fposmod(side_phase - .03, 1.0)

	# Trunk: pitch, hip drop and hips back, plus the sway over the gliding ski.
	var trunk := Vector3(-.09, -.025 + .004 * air, .01) * idle + Vector3(-.2, .025, .01) * walk + Vector3(-1.13, .29, .2) * tuck
	if double > .01:
		trunk += _at(_double_body, beat) * double
	if skate > .01:
		trunk += _at(_skate_body, beat) * skate
	if climb > .01:
		trunk += _at(_climb_body, climb_beat) * climb
	var swing := sin(_phase * TAU)
	var skating := (skate + climb) * (.45 if local else 1.0)
	var sway := (.085 * skate + .1 * climb + .018 * walk) * swing
	if idle > .5:
		sway += .022 * sin(_time * .43 + lane) * idle
	var hip_yaw := -swing * (.1 * skating + .09 * walk)
	var chest_yaw := swing * (.09 * skate + .05 * climb + .13 * walk)
	var roll := -swing * (.05 * skate + .1 * climb)
	var finish := _finishing(s, delta)
	var celebrate: Finish = FINISHES[lane]
	if finish > 0:
		if celebrate == Finish.LEAN:
			trunk = trunk.lerp(Vector3(-.92 - .05 * air, .1 + .012 * air, .17), finish)
		else:
			trunk = trunk.lerp(Vector3(.1, -.035, -.03), finish)
	var bend := 0.0
	if _handover < 1 and not local:
		bend = sin(PI * _handover)
		trunk += Vector3(-.75, .2, .1) * bend
	# Climbing athletes press into the hill and descending ones sit back.
	trunk.z += _gradient.y * .5
	roll -= _bank

	var skis: Array[Transform3D] = []
	var hips := Vector3(sway + _bank * .8, HIP_HEIGHT - trunk.y, trunk.z)
	var normal := Vector3(-_gradient.x, 1, -_gradient.y).normalized()
	var toe_out := clampf(.78 / maxf(speed, 1), .09, .28) + .08 * climb
	var ground := body.global_transform
	for i in 2:
		var side := i * 2 - 1
		var p := fposmod(_phase + .5 * (1 - i), 1.0)
		var foot := Vector3(.115, 0, .02) * maxf(0, 1 - skating - walk)
		var edge := Vector3.ZERO
		if skating > .01:
			var share := _at(_skate_foot, p)
			share.x += .06 * climb * share.x / .4
			foot += share * skating
			edge = _at(_skate_edge, p) * skating
		if walk > .01:
			var stride := _at(_walk_foot, p)
			foot += stride * walk
			edge.z += maxf(0, stride.z - .06) * 1.7 * walk
		if local:
			foot.y *= .3
		foot.x *= side
		var yaw := -side * (edge.x * toe_out + .05 * idle + .03 * walk)
		var tilt := side * edge.y - _bank * .5
		foot.y = _gradient.x * foot.x + _gradient.y * foot.z + maxf(0, foot.y) + .02 * absf(sin(tilt)) + .009
		var z := Vector3(sin(yaw), 0, cos(yaw))
		z.y = _gradient.x * z.x + _gradient.y * z.z
		z = z.normalized()
		var x := normal.cross(z).normalized()
		var ski := Transform3D(Basis(x, z.cross(x), z) * Basis.from_euler(Vector3(.35 * maxf(0, foot.y - .02) * skating, 0, tilt)), foot)
		skis.append(ski)
		var grounded := p < AIRBORNE or skating < .3
		# Pressure builds after landing and fades as the ski peels off the snow.
		var press := minf(minf(p / .07, (AIRBORNE - p) / .12), 1.0) if skating > .3 else 1.0
		ski_load[i] = (.3 + clampf(edge.y * 1.9, 0, .7)) * maxf(press, .02) if grounded else 0.0
		ski_edge[i] = edge.y * side + (_bank if s.ski else 0.0)
		# Straighten the leg by lowering the hips instead of stretching it.
		var span := ski * (TOE + Vector3(0, .098, .2)) - Vector3(hips.x + side * .095, 0, hips.z)
		hips.y = minf(hips.y, span.y + sqrt(maxf(.09, LEG_REACH * LEG_REACH - span.x * span.x - span.z * span.z)) + .015)

	var pelvis := Transform3D(Basis.from_euler(Vector3(trunk.x * .42, hip_yaw, roll * .55)), hips)
	var chest := Transform3D(Basis.from_euler(Vector3(trunk.x, chest_yaw, roll)), Vector3.ZERO)
	var middle := Basis.from_euler(Vector3(trunk.x * .74, (hip_yaw + chest_yaw) * .5, roll * .8))
	chest.origin = pelvis * Vector3(0, .13, 0) + middle * Vector3(0, .17, 0)

	# Shooting reshapes the same skeleton around the rifle's own pose.
	_aim = move_toward(_aim, 1.0 if s.drawn and (_handover > .55 or local) else 0.0, delta * 1.5)
	_low = move_toward(_low, 1.0 if s.get("prone", false) and s.down else 0.0, delta * 1.15)
	# Our own skis stay under the headset, except when lying down behind a rifle.
	var aiming := 0.0 if local else smoothstep(0, 1, _aim)
	var low := smoothstep(0, 1, _low)
	var inverse := body.transform.affine_inverse()
	var sight := Basis.IDENTITY
	var rifle := chest * CARRY
	if aiming > 0 or low > 0:
		var pose: Transform3D = inverse * s.gun if s.drawn and not local else Transform3D(Basis.IDENTITY, Vector3(.12, lerpf(1.3, .3, low), -.36))
		_gun = pose if _gun.origin == Vector3.ZERO or local else _gun.interpolate_with(pose, 1.0 - exp(-22.0 * delta))
		_recoil(s, delta)
		sight = _shoulder_rifle(_gun, low, maxf(aiming, low), pelvis, chest, skis)
		pelvis = _pelvis_result
		chest = _chest_result
		rifle = (chest * CARRY).interpolate_with(_gun, aiming)
		rifle.origin += Vector3(.24, .1, .04) * sin(PI * aiming)
		rifle.origin.z += .035 * exp(-_shot_age * 16) * aiming
	else:
		_gun.origin = Vector3.ZERO

	for i in 2:
		rig.set_bone_pose(Athlete.SIDE + i * 8 + Athlete.SKI, skis[i])
		ski_pose[i] = ground * skis[i]
	_tumble(s, delta)
	_poles(s, delta, chest, inverse, left, right)
	if local and not _coarse.visible:
		return

	# Breathing lifts the ribs. Scale the chest instead of adding more bones.
	var swell := 1.0 + (.018 + .03 * _exertion) * air
	rig.set_bone_pose(Athlete.PELVIS, pelvis)
	rig.set_bone_pose(Athlete.SPINE, Transform3D(pelvis.basis.slerp(chest.basis, .55), pelvis * Vector3(0, .13, 0)))
	rig.set_bone_pose(Athlete.CHEST, Transform3D(Basis(chest.basis.x, chest.basis.y, chest.basis.z * swell), chest.origin))
	rig.set_bone_pose(Athlete.RIFLE, rifle)
	_face(s, delta, chest, trunk.x, eye, sight, maxf(aiming, low), finish)
	for i in 2:
		var side := i * 2 - 1
		var first := Athlete.SIDE + i * 8
		var heel := 0.0
		if low < .5:
			var p := fposmod(_phase + .5 * (1 - i), 1.0)
			heel = _at(_skate_edge, p).z * skating + maxf(0, _at(_walk_foot, p).z - .06) * 1.7 * walk
		var tip := Basis(Vector3.RIGHT, -heel)
		var boot := skis[i] * Transform3D(tip, TOE - tip * Vector3(0, 0, TOE.z))
		rig.set_bone_pose(first + Athlete.FOOT, boot)
		var fold := -skis[i].basis.z + chest.basis.x * side * .12
		_solve(first, pelvis * Vector3(side * .095, -.015, 0), boot * Vector3(0, .098, .01), fold.lerp(Vector3(side, .1, 0), low), Athlete.THIGH_LENGTH, Athlete.SHIN_LENGTH)
		_arm(i, chest, rifle, aiming, low, finish)


## Fit the body behind the rifle, standing side-on or flat on the mat. Returns
## the head's orientation behind the sights.
func _shoulder_rifle(gun: Transform3D, low: float, weight: float, pelvis: Transform3D, chest: Transform3D, skis: Array[Transform3D]) -> Basis:
	var line := -gun.basis.z
	var yaw := atan2(-line.x, -line.z)
	var pitch := asin(clampf(line.y, -1, 1))
	var butt := gun * Vector3(0, -.03, .37)
	var stand := Basis.from_euler(Vector3(.06 + pitch * .5, yaw - .92, -.05))
	var lie := Basis.from_euler(Vector3(-1.32, yaw - .16, .06))
	var upper := stand.slerp(lie, low) if low > 0 else stand
	var pocket := Vector3(.142, .158, -.095).lerp(Vector3(.142, .2, -.04), low)
	var torso := Transform3D(upper, butt - upper * pocket)
	torso.origin.y = maxf(torso.origin.y, .2)
	var target := Basis(Vector3.UP, yaw)
	var hips := torso.origin + Vector3(0, -.292, 0) + target * Vector3(-.02, 0, -.045)
	hips.y = minf(hips.y, .92)
	var flat := torso.origin + Basis(Vector3.UP, yaw - .16) * Vector3(0, 0, .3)
	flat.y = .13
	var seat := Transform3D(Basis.from_euler(Vector3(.02, yaw - 1.12, -.03)).slerp(Basis.from_euler(Vector3(-1.52, yaw - .13, 0)), low), hips.lerp(flat, low))
	_pelvis_result = pelvis.interpolate_with(seat, weight)
	_chest_result = chest.interpolate_with(torso, weight)
	var stance := Basis(Vector3.UP, yaw - 1.12)
	for i in 2:
		var side := i * 2 - 1
		var open := stance * Basis(Vector3.UP, -side * .12)
		var foot := Transform3D(open, Vector3(hips.x, .009, hips.z) + stance * Vector3(side * .2, 0, .02))
		if low > 0:
			# Skis splay on their edges behind, with one tail resting on the other.
			var nose := target * Vector3(side * .86, 0, .5)
			var shin := target * Vector3(-side * .5, 0, -.86)
			var up := (shin * .72 + Vector3.UP * .69).normalized()
			var rest := Vector3(flat.x, .008 + .03 * i, flat.z) + target * Vector3(side * .4 - .05, 0, .85)
			foot = foot.interpolate_with(Transform3D(Basis(up.cross(-nose), up, -nose), rest), low)
			foot.origin.y += .1 * sin(PI * low)
		skis[i] = skis[i].interpolate_with(foot, weight)
	return Basis.from_euler(Vector3(pitch - .04, yaw, -.14))


## A resolved round shows as a kick, then the right hand works the bolt.
func _recoil(s: Dictionary, delta: float) -> void:
	_shot_age += delta
	var rounds := Logbook.rounds(s.get("progress", 0.0))
	if rounds == _rounds + 1 and s.drawn:
		_shot_age = 0.0
	_rounds = rounds


func _finishing(s: Dictionary, delta: float) -> float:
	if s.get("time", 0.0) <= 0:
		_finish_age = -1
		return 0.0
	_finish_age = maxf(0, _finish_age) + delta
	var calm := 0.0 if FINISHES[lane] == Finish.LEAN else smoothstep(5.5, 7.0, _finish_age)
	return smoothstep(.1, .9, _finish_age) * (1 - calm)


## Two bones and a hinge. Reaches past full extension stretch both evenly.
func _solve(first: int, a: Vector3, b: Vector3, fold: Vector3, upper: float, fore: float) -> void:
	var axis := b - a
	var reach := maxf(axis.length(), .05)
	axis /= reach
	var stretch := maxf(1, reach / (upper + fore - .001))
	upper *= stretch
	fore *= stretch
	var along := clampf((reach * reach + upper * upper - fore * fore) / (2 * reach), -upper, upper)
	var bend := (fold - axis * fold.dot(axis)).normalized()
	var joint := a + axis * along + bend * sqrt(maxf(0, upper * upper - along * along))
	for half in 2:
		var direction := (joint - a) / upper if half == 0 else (b - joint) / fore
		var back := (direction * fold.dot(direction) - fold).normalized()
		rig.set_bone_pose(first + half, Transform3D(Basis(direction.cross(back), direction * stretch, back), a if half == 0 else joint))


func _face(s: Dictionary, delta: float, chest: Transform3D, pitch: float, eye: Vector3, sight: Basis, aiming: float, finish: float) -> void:
	var neck := chest * Vector3(0, .27, -.01)
	var goal := Vector2.ZERO
	var toward := body.transform.affine_inverse() * eye - neck
	var angle := atan2(-toward.x, -toward.z)
	var moving := speed > 1.5
	_glance_wait -= delta
	if distance < (5.0 if moving else 8.0) and absf(angle) < (1.0 if moving else 1.7) and not local:
		# Notice the player, turning only part of the way so it stays relaxed.
		var tall := atan2(toward.y - .13, Vector2(toward.x, toward.z).length())
		goal = Vector2(angle, tall) * (.4 if moving else .72)
	elif not moving and aiming < .1:
		if _glance_wait < 0:
			_glance_wait = _dice.randf_range(1.3, 4.2)
			_glance = Vector2(_dice.randf_range(-.8, .8), _dice.randf_range(-.1, .12))
		goal = _glance
	if finish > 0 and FINISHES[lane] == Finish.LEAN:
		goal = goal * .3 + Vector2(0, -.55)
	elif finish > 0:
		goal.y += .25
	goal.x = clampf(goal.x + angle_difference(body.rotation.y, s.yaw), -1.05, 1.05)
	_look = _look.lerp(goal, 1.0 - exp(-4.5 * delta))
	var level := Basis.from_euler(Vector3(_look.y - .06 + pitch * .16 - .12 * _exertion * _gaits[Gait.CLIMB], _look.x, -_bank * .35))
	var head := Transform3D(level, neck)
	if aiming > 0:
		# Bring the right eye in line with the sights, within reach of the neck.
		var cheek := _gun * Vector3(0, .1, .175) - sight * Vector3(.033, .15, -.09)
		head = head.interpolate_with(Transform3D(sight, neck + (cheek - neck).limit_length(.1)), aiming)
	rig.set_bone_pose(Athlete.HEAD, head)


## Knocked off the skis: over on one side, a moment in the snow, then up again.
func _tumble(s: Dictionary, delta: float) -> void:
	_fall = move_toward(_fall, 1.0 if s.get("fallen", false) and not local else 0.0, delta * (3.4 if s.get("fallen", false) else 1.5))
	if _fall == 0:
		rig.transform = Transform3D.IDENTITY
		return
	var over := smoothstep(0, 1, _fall)
	var side := 1.0 if lane % 2 else -1.0
	# Lying shooters only roll over. Everybody else goes down on a hip.
	var turn := Basis.from_euler(Vector3(-.22 * over, .5 * side * over, side * lerpf(1.38, .6, _low) * over))
	rig.transform = Transform3D(turn, Vector3(side * .25, .16 * (1 - _low), 0) * over)


## Update both poles in body space, whoever holds them.
func _poles(s: Dictionary, delta: float, chest: Transform3D, inverse: Transform3D, left: XRController3D, right: XRController3D) -> void:
	if s.down == _held:
		_held = not s.down
		_handover = 0.0 if _initialized else 1.0
		_flight = 1.0
		_destination = s.poles
		for i in 2:
			_pole_from[i] = body.transform * _pole_pose[i]
			_planted[i] = false
			_slack[i] = Vector3.ZERO
			_bias[i] = Vector3.ZERO
	elif loot is Transform3D:
		_was_stolen = true
		_let_go = 0.0
	elif s.down and _destination != s.poles:
		_origin = _pole_pose_center() if _was_stolen else _destination
		_was_stolen = false
		_destination = s.poles
		_flight = 0.0
	_handover = minf(1, _handover + delta / (.4 if local else .8))
	_flight = minf(1, _flight + delta / .95)
	_let_go += delta
	if _was_stolen and _let_go > .5:
		# Taken back, or the throw never arrived.
		_was_stolen = false
	_stroke = minf(_stroke + delta / .96, .9)
	var mix := smoothstep(0, 1, _handover)
	for i in 2:
		var side := i * 2 - 1
		var hand := left if i == 0 else right
		var pose: Transform3D
		if not _held:
			if loot is Transform3D:
				# Both shafts in one fist, held near the middle.
				pose = inverse * global_transform.affine_inverse() * loot * Transform3D(Basis.IDENTITY, Vector3(side * .025, .66, 0))
			elif _was_stolen:
				pose = _pole_pose[i]
			else:
				pose = inverse * _lying(side)
		elif hand and hand.get_is_active():
			pose = body.global_transform.affine_inverse() * hand.global_transform
		else:
			pose = _hold(i, delta, chest, inverse)
		if mix < 1:
			var from := inverse * _pole_from[i]
			pose = from.interpolate_with(pose, mix)
			if from.origin.distance_squared_to(pose.origin) > 9:
				pose = from
		_pole_pose[i] = pose
		# Poles on the ground don't fall over with their owner.
		rig.set_bone_pose(Athlete.SIDE + i * 8 + Athlete.POLE, pose if _held or _fall == 0 else rig.transform.affine_inverse() * pose)


func _pole_pose_center() -> Vector3:
	return body.transform * (_pole_pose[0] * Vector3(0, -.66, 0))


func _lying(side: int) -> Transform3D:
	var turn := Basis(Vector3.UP, TAU * _flight + side * .05) * Basis(Vector3.RIGHT, PI * .5 - .015)
	var center := _origin.lerp(_destination, _flight)
	center.y += 4.42 * _flight * (1 - _flight) + _mat(center) + .038
	return Transform3D(turn, center + turn * Vector3(side * .08, .64, 0))


## Swing the grip through its stroke, or pivot around a tip fixed in the snow.
func _hold(i: int, delta: float, chest: Transform3D, inverse: Transform3D) -> Transform3D:
	var side := i * 2 - 1
	var double := _gaits[Gait.DOUBLE]
	var skate := _gaits[Gait.SKATE]
	var climb := _gaits[Gait.CLIMB]
	var walk := _gaits[Gait.WALK]
	var beat := fposmod(_phase * 2 - .2, 1.0)
	var strong := lane % 2 == i
	var climb_beat := fposmod(_phase + .5 * (1 - lane % 2) - .03, 1.0)
	var walk_beat := fposmod(_phase + .5 * i, 1.0)
	var grip := Vector3(.12, -.35 + .004 * sin(_breath * TAU), -.27) * _gaits[Gait.IDLE] + Vector3(-.06, -.13, -.4) * _gaits[Gait.TUCK]
	var shaft := Vector3(0, .16, 1) * _gaits[Gait.IDLE] + Vector3(.62, .1, 1) * _gaits[Gait.TUCK]
	var phase := .9
	if local:
		beat = _stroke
		grip = _at(_pole_grip, beat) * Vector3(1, .55, .8) + Vector3(.09, -.12, .06)
		shaft = _at(_pole_shaft, beat)
		phase = beat
	else:
		if double + skate > .01:
			grip += _at(_pole_grip, beat) * (double + skate)
			shaft += _at(_pole_shaft, beat) * (double + skate)
		if climb > .01:
			# Offset technique: one hand high, the other low and wide.
			grip += (_at(_pole_grip, climb_beat) + (Vector3(-.02,.05,-.02) if strong else Vector3(.06,-.09,.05))) * climb
			shaft += (_at(_pole_shaft, climb_beat) + Vector3(0, 0 if strong else .18, 0)) * climb
		if walk > .01:
			grip += _at(_walk_grip, walk_beat) * walk
			shaft += _at(_walk_shaft, walk_beat) * walk
		phase = beat if _gait in [Gait.DOUBLE, Gait.SKATE] else (climb_beat if _gait == Gait.CLIMB else walk_beat)
	var shoulder := chest * Vector3(side * SHOULDER.x, SHOULDER.y, 0)
	var finishing := _finish_age >= 0
	if finishing:
		var pose := _celebration(i, grip, shaft)
		grip = pose[0]
		shaft = pose[1]
	grip = shoulder + Vector3(side * grip.x, grip.y, grip.z)
	grip.y = minf(grip.y, 2.2)

	var length := Athlete.POLE_LENGTH
	# Find the shaft that puts the tip at its height over the sloping snow.
	var run := Vector3(side * shaft.y, 0, shaft.z).normalized()
	var level := grip.y - shaft.x - .012
	var out := sqrt(maxf(.01, length * length - level * level)) if absf(level) < length else .1
	level -= _gradient.x * (grip.x + run.x * out) + _gradient.y * (grip.z + run.z * out)
	level = clampf(level, -length * .995, length * .995)
	var direction := (run * sqrt(length * length - level * level) + Vector3.DOWN * level) / length

	var poling := local or _gait == Gait.DOUBLE or _gait == Gait.SKATE or _gait == Gait.CLIMB or _gait == Gait.WALK
	var still := _gait == Gait.IDLE and _gaits[Gait.IDLE] > .97 and not finishing and not _turning and not local
	if (poling and phase < _pole_phase[i] and phase < .3) or (still and not _planted[i]):
		_planted[i] = true
		plant_spots[i] = body.transform * (grip + direction * length)
		if poling and i == 1 and _gait != Gait.WALK and not local:
			plants += 1
	_pole_phase[i] = phase
	if _planted[i]:
		var tip := inverse * plant_spots[i]
		var pull := grip - tip
		var span := pull.length()
		if span > length * 1.03 or span < length * .7 or (poling and phase > .46) or not (poling or still):
			_planted[i] = false
		else:
			pull /= span
			_slack[i] = tip + pull * length - grip
			_bias[i] = -pull - direction
	if not _planted[i]:
		var settle := exp(-13.0 * delta)
		_slack[i] *= settle
		_bias[i] *= settle
	grip += _slack[i]
	direction = (direction + _bias[i]).normalized()
	var reach := grip - shoulder
	grip = shoulder + reach.limit_length(.6)
	# A released pole may swing low while it settles. Rest its tip on the snow.
	var rest := grip + direction * length
	var ground := _gradient.x * rest.x + _gradient.y * rest.z + .012
	if rest.y < ground:
		var drop := clampf((ground - grip.y) / length, -.995, .995)
		direction = Vector3(direction.x, 0, direction.z).normalized() * sqrt(1 - drop * drop) + Vector3.UP * drop
	var x := (Vector3.RIGHT - direction * direction.x).normalized()
	return Transform3D(Basis(x, -direction, x.cross(-direction)), grip)


func _celebration(i: int, grip: Vector3, shaft: Vector3) -> Array[Vector3]:
	var calm := smoothstep(5.5, 7.0, _finish_age)
	var amount := smoothstep(.1, .9, _finish_age)
	match FINISHES[lane]:
		Finish.LEAN:
			# Hang on the grips with both tips well ahead of the boots.
			return [grip.lerp(Vector3(.02, -.17, -.4), amount), shaft.lerp(Vector3(0, .22, -1), amount)]
		Finish.PUMP:
			amount *= 1 - calm
			if i == 0:
				return [grip, shaft]
			var punch := maxf(0, sin(_finish_age * 5.2)) * .32
			return [grip.lerp(Vector3(.1, .12 + punch, -.24), amount), shaft.lerp(Vector3(.55 + punch, .6, 1), amount)]
	amount *= 1 - calm
	var wave := .05 * sin(_finish_age * 4.3 + i)
	return [grip.lerp(Vector3(.23 + wave, .47, -.06), amount), shaft.lerp(Vector3(.55 + wave, 1, .5), amount)]


func _arm(i: int, chest: Transform3D, rifle: Transform3D, aiming: float, low: float, finish: float) -> void:
	var side := i * 2 - 1
	var first := Athlete.SIDE + i * 8
	var shoulder := chest * Vector3(side * SHOULDER.x, SHOULDER.y, 0)
	var stick := _pole_pose[i]
	var hand := Transform3D(stick.basis, stick.origin)
	var follow := smoothstep(0, .4, _handover) if _held else 1 - smoothstep(.45, .85, _handover)
	if follow < 1:
		# Hands follow the poles down to the snow, then hang free.
		var free := shoulder + Vector3(side * .1, -.47, -.1 + .16 * _gaits[Gait.WALK] * side * sin(_phase * TAU))
		hand.origin = free.lerp(stick.origin, follow)
		hand.basis = Basis(Vector3.RIGHT, -.9).slerp(stick.basis.orthonormalized(), follow)
	# The elbow trails a quarter turn behind the arm wherever the hand goes.
	var arm := hand.origin - shoulder
	var fold := Vector3(side * .4 * arm.length(), arm.z, -arm.y).normalized()
	if finish > 0 and FINISHES[lane] == Finish.LEAN:
		fold = Vector3(side, -.1, -.2)
	# Point the wrist at the elbow, estimated from two equal bones.
	var bend := (fold - arm * fold.dot(arm) / maxf(arm.length_squared(), .01)).normalized()
	var y := hand.basis.y
	var z := bend * sqrt(maxf(.002, .084 - arm.length_squared() * .25)) - arm * .5
	if aiming > 0:
		var gripped: Vector3
		var up: Vector3
		var wrist: Vector3
		if i == 1:
			gripped = Vector3(0, -.065, .035)
			# Straight-pull bolt, worked between two shots.
			var work := smoothstep(.3, .48, _shot_age) * (1 - smoothstep(.95, 1.15, _shot_age))
			gripped = gripped.lerp(Vector3(.085, .045, -.02 + .075 * sin(PI * clampf((_shot_age - .48) / .42, 0, 1))), work)
			up = rifle.basis.y + rifle.basis.z * .3
			wrist = rifle.basis * Vector3(.35, -.35, 1)
			fold = fold.lerp(Vector3(.95, -.55, .1).lerp(Vector3(.6, -1, .1), low), aiming)
		else:
			gripped = Vector3(0, -.055, lerpf(-.2, -.25, low))
			up = -rifle.basis.z
			wrist = rifle.basis * Vector3(-.15, -1, .45)
			fold = fold.lerp(Vector3(-.12, -1, -.1), aiming)
		hand.origin = hand.origin.lerp(rifle * gripped, aiming)
		y = y.lerp(up, aiming)
		z = z.normalized().lerp(wrist.normalized(), aiming)
	var reach := (hand.origin - shoulder).limit_length(.6)
	hand.origin = shoulder + reach
	y = y.normalized()
	z = (z - y * z.dot(y)).normalized()
	hand.basis = Basis(y.cross(z), y, z)
	rig.set_bone_pose(first + Athlete.HAND, hand)
	_solve(first + Athlete.UPPER, shoulder, hand.origin + z * WRIST, fold, Athlete.UPPER_LENGTH, Athlete.FORE_LENGTH)


## Small captions that step in only when they help to tell racers apart.
func _name(s: Dictionary) -> void:
	var show := 0.0
	if local:
		var away := Vector2(_destination.x - body.position.x, _destination.z - body.position.z).length()
		tag.position = _origin.lerp(_destination, _flight) + Vector3.UP * (4.42 * _flight * (1 - _flight) + .4)
		show = smoothstep(1.0, 1.5, away) if s.down else 0.0
		tag.scale = Vector3.ONE * clampf(away * .22, 1, 3)
	else:
		tag.position = body.position + Vector3.UP * lerpf(1.98, .95, smoothstep(0, 1, _low))
		show = smoothstep(2.2, 3.6, distance) * (1 - smoothstep(24, 38, distance))
		tag.scale = Vector3.ONE * clampf(distance * .11, .7, 2.8)
		var text: String = s.label
		if s.drawn and distance < 7 and s.sights != Vector2i.ZERO:
			text += "   W %+d   E %+d" % [s.sights.x, s.sights.y]
		if tag.text != text:
			tag.text = text
	# Rebuilding a caption is costly, so fade in coarse steps.
	var step := roundi(show * 8)
	if step != _tag_step:
		_tag_step = step
		tag.visible = step > 0 and not tag.text.is_empty()
		tag.modulate.a = step / 8.0
		tag.outline_modulate.a = step / 8.0
