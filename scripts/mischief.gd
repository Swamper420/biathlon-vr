extends Node3D
## What tracked hands do to the rivals on the range: knock a rifle aside, twist
## the knobs of its rear sight, or pick up a pair of poles and throw it away.
const Field = preload("res://scripts/race_field.gd")
const Rifle = preload("res://scripts/biathlon_rifle.gd")
const SLAP_SPEED := 1.7
const SLAP_REACH := .17
const KNOB_REACH := .14
const POLE_REACH := .45
## One click of the knob, the same angle its model turns.
const DETENT := TAU/32
const THROW := 1.35 # A little stronger than life.
const GLOW := Color("22e6b3")

var field: Field
## Id of the rival whose poles are in a hand, or zero, and where they are.
var victim := 0
var loot := Transform3D.IDENTITY
var _hands: Array[Hand] = [Hand.new(),Hand.new()]
var _ring := MeshInstance3D.new()


class Hand:
	var valid := false
	var closed := false
	var last := Vector3.ZERO
	var velocity := Vector3.ZERO
	var knob := 0 # Racer id
	var axis := Vector3.UP
	var turned := 0.0
	var basis := Basis.IDENTITY
	var carrying := false


func setup(racers: Field) -> void:
	field = racers
	top_level = true
	var torus := TorusMesh.new()
	torus.inner_radius = .030
	torus.outer_radius = .036
	torus.rings = 24
	torus.ring_segments = 6
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color = GLOW
	light.disable_fog = true
	torus.material = light
	_ring.mesh = torus
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_ring.hide()


func reset() -> void:
	for hand in _hands:
		hand.valid = false
		hand.closed = false
		hand.knob = 0
		hand.carrying = false
	victim = 0
	_ring.hide()


## Twisting somebody's sight or carrying their poles.
func busy(hand: int) -> bool:
	return _hands[hand].knob != 0 or _hands[hand].carrying


## Call once a frame, before the hands.
func begin() -> void:
	_ring.hide()


## Follow one hand. origin is the tracking space, so walking adds no speed.
## Returns what happened: "slap", "click", "grab", "throw" or nothing.
func track(index: int, delta: float, pose: Transform3D, origin: Transform3D, grip: bool, free_to_grab: bool) -> String:
	var hand := _hands[index]
	var local := origin.affine_inverse()*pose.origin
	var speed := Vector3.ZERO
	if hand.valid and delta > 0:
		speed = origin.basis*(local-hand.last)/delta
	hand.velocity = hand.velocity.lerp(speed,1-exp(-delta*28)) if hand.valid else Vector3.ZERO
	hand.last = local
	var pressed := grip and not hand.closed and hand.valid
	hand.valid = true
	hand.closed = grip
	if hand.carrying:
		return _carry(hand,pose,grip)
	if hand.knob:
		return _twist(hand,pose,grip)
	if speed.length() > SLAP_SPEED:
		return "slap" if _slap(pose.origin,speed) else ""
	if not free_to_grab:
		return ""
	var sight := field.sight_near(pose.origin,KNOB_REACH)
	if sight:
		var gun: Transform3D = field.racers[sight].gun
		var at := gun.affine_inverse()*pose.origin - Rifle.REAR
		# Elevation on top, windage on the right. The nearer one is taken.
		var axis := Vector3.RIGHT if at.x > at.y else Vector3.UP
		_mark(gun*(Rifle.REAR+axis*.027),gun.basis*axis)
		if pressed:
			hand.knob = sight
			hand.axis = axis
			hand.turned = 0.0
			hand.basis = pose.basis.orthonormalized()
			return "grab"
		return ""
	if victim:
		return ""
	var poles := field.poles_near(pose.origin,POLE_REACH)
	if poles:
		_mark(field.racers[poles].poles+Vector3.UP*.06,Vector3.UP,4.0)
		if pressed:
			hand.carrying = true
			victim = poles
			loot = pose.orthonormalized()
			return "grab"
	return ""


## A hand that is no longer tracked, or a player who left the range.
func lose(index: int) -> void:
	var hand := _hands[index]
	hand.valid = false
	hand.closed = false
	hand.knob = 0
	if hand.carrying:
		_release(hand,Vector3.ZERO)


func _mark(at: Vector3, axis: Vector3, size := 1.0) -> void:
	var side := axis.cross(Vector3.FORWARD if absf(axis.z) < .8 else Vector3.RIGHT).normalized()
	_ring.global_transform = Transform3D(Basis(side,axis.normalized(),side.cross(axis.normalized())).scaled_local(Vector3.ONE*size),at)
	_ring.show()


func _slap(at: Vector3, velocity: Vector3) -> bool:
	var hit := field.rifle_near(at,SLAP_REACH)
	return not hit.is_empty() and field.act(hit.id,"slap",{"push": velocity.limit_length(9),"at": hit.along})


## The knob turns with the wrist. Every detent is one click on the rival's rifle.
func _twist(hand: Hand, pose: Transform3D, grip: bool) -> String:
	var id := hand.knob
	if not grip or not field.can_reach(id,"windage") \
			or pose.origin.distance_to(field.racers[id].gun*Rifle.REAR) > KNOB_REACH*2:
		hand.knob = 0
		return ""
	var gun: Transform3D = field.racers[id].gun
	var now := pose.basis.orthonormalized()
	var step := (now*hand.basis.inverse()).get_rotation_quaternion()
	hand.basis = now
	if step.w < 0:
		step = -step
	var axis := gun.basis*hand.axis
	_mark(gun*(Rifle.REAR+hand.axis*.027),axis)
	hand.turned += 2*atan2(Vector3(step.x,step.y,step.z).dot(axis),step.w)
	var clicks := clampi(int(hand.turned/DETENT),-5,5)
	if clicks == 0 or not field.act(id,"windage" if hand.axis == Vector3.RIGHT else "elevation",{"clicks": clicks}):
		return ""
	hand.turned -= clicks*DETENT
	return "click"


func _carry(hand: Hand, pose: Transform3D, grip: bool) -> String:
	loot = pose.orthonormalized()
	if not field.racers.has(victim) or not field.racers[victim].down:
		# The owner got them back.
		hand.carrying = false
		victim = 0
		return ""
	if grip:
		return ""
	_release(hand,hand.velocity*THROW)
	return "throw"


func _release(hand: Hand, velocity: Vector3) -> void:
	if field.racers.has(victim):
		field.act(victim,"throw",{"landing": landing(loot.origin,velocity)})
	hand.carrying = false
	victim = 0


static func landing(from: Vector3, velocity: Vector3) -> Vector3:
	var time := (velocity.y+sqrt(velocity.y*velocity.y+2*9.81*maxf(0,from.y)))/9.81
	return Vector3(from.x+velocity.x*time,0,from.z+velocity.z*time)
