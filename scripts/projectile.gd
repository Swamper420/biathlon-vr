class_name BiathlonProjectile
extends Node3D
## Ballistic .22 LR biathlon bullet with gravity drop and crosswind drift.

signal hit_target(target: BiathlonTarget, hit_pos: Vector3)
signal hit_racer(id: int, hit_pos: Vector3)
signal missed(hit_pos: Vector3)

const TRACE_LENGTH := 1.9
static var _trace: QuadMesh

## Finds a racer between two points: {"id", "at"}, or nothing.
var racers: Callable
var tracer := MeshInstance3D.new()
var velocity: Vector3 = Vector3.ZERO
var wind: Vector3 = Vector3.ZERO
var gravity: float = 9.81
var max_lifetime: float = 1.6
var _heading := Basis.IDENTITY
var _age: float = 0.0
var _active: bool = true


func launch(start_pos: Vector3, start_velocity: Vector3, p_wind: Vector3) -> void:
	global_position = start_pos
	velocity = start_velocity
	wind = p_wind

	# The trace trails the bullet, so its +Z points back towards the muzzle.
	tracer.mesh = _shared_trace()
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if start_velocity.cross(Vector3.UP).length_squared() > 0.0001:
		_heading = Basis.looking_at(start_velocity)
	_stretch(0.02)
	add_child(tracer)


# Grow out of the muzzle, never back towards the shooter's eye.
func _stretch(length: float) -> void:
	tracer.basis = _heading * Basis.from_scale(Vector3(1, 1, length))


static func _shared_trace() -> Mesh:
	if not _trace:
		var material := ShaderMaterial.new()
		material.shader = preload("res://scripts/tracer.gdshader")
		_trace = QuadMesh.new()
		_trace.size = Vector2.ONE * 2
		_trace.material = material
		_trace.custom_aabb = AABB(Vector3.ONE * -2.5, Vector3.ONE * 5)
	return _trace


func _physics_process(delta: float) -> void:
	if not _active:
		return
	_age += delta
	if _age >= max_lifetime:
		_active = false
		missed.emit(global_position)
		queue_free()
		return

	var prev_pos := global_position
	velocity.y -= gravity * delta
	# Crosswind drift affects slow .22 LR rounds realistically at 50m
	velocity += wind * 1.3 * delta
	var next_pos := prev_pos + velocity * delta

	var space_state := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos)
	query.collision_mask = 1 | 4  # World/snow (1) + targets (4)
	var result := space_state.intersect_ray(query)
	if racers.is_valid():
		var victim: Dictionary = racers.call(prev_pos, result.get("position", next_pos))
		if not victim.is_empty():
			_active = false
			hit_racer.emit(victim.id, victim.at)
			queue_free()
			return

	if not result.is_empty():
		_active = false
		var collider: Object = result["collider"]
		var hit_pos: Vector3 = result["position"]
		if collider is BiathlonTarget:
			hit_target.emit(collider as BiathlonTarget, hit_pos)
		else:
			missed.emit(hit_pos)
		queue_free()
		return

	# A shot that passes through the plane of the bank without a collision
	# has a measurable miss location. Don't wait for the lifetime timer.
	if prev_pos.z > -BiathlonCourse.RANGE_DISTANCE and next_pos.z <= -BiathlonCourse.RANGE_DISTANCE:
		var t := (-BiathlonCourse.RANGE_DISTANCE-prev_pos.z)/(next_pos.z-prev_pos.z)
		missed.emit(prev_pos.lerp(next_pos,t))
		_active = false
		queue_free()
		return
	global_position = next_pos
	_stretch(minf(TRACE_LENGTH, velocity.length() * _age))
