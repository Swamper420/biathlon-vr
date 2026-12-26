extends RefCounted
## A held rifle that somebody has knocked. The hands pull it back like a damped
## spring, so it swings out, past the middle and settles within a second.
const STIFFNESS := 62.0
const DAMPING := 7.0
const LIMIT := .42
const HARDEST := 4.5 # m/s of a hand that still adds force
const LEVER := .45 # metres from the grip where a push has its full effect

## Pitch and yaw in radians, then their speed.
var angle := Vector2.ZERO
var speed := Vector2.ZERO


func reset() -> void:
	angle = Vector2.ZERO
	speed = Vector2.ZERO


func resting() -> bool:
	return angle == Vector2.ZERO and speed == Vector2.ZERO


## twist comes from turn(). Several knocks in a row add up.
func knock(twist: Vector2) -> void:
	speed = (speed + twist).limit_length(HARDEST)


func step(delta: float) -> void:
	if resting():
		return
	# Short steps keep the spring stable through a slow frame.
	var steps := maxi(1, ceili(delta * 90))
	var part := delta / steps
	for i in steps:
		speed -= (angle * STIFFNESS + speed * DAMPING) * part
		angle = (angle + speed * part).limit_length(LIMIT)
	if angle.length() < .0015 and speed.length() < .02:
		reset()


func basis() -> Basis:
	return Basis.from_euler(Vector3(angle.x, angle.y, 0))


## Turning speed from a push in world space at a point along the rifle, where
## the muzzle is negative. Pushing behind the grip swings the muzzle the other way.
static func turn(gun: Transform3D, push: Vector3, along: float) -> Vector2:
	var local := gun.basis.inverse() * push.limit_length(HARDEST)
	var lever := clampf(-along / LEVER, -1, 1)
	return Vector2(local.y, -local.x) * lever * .75
