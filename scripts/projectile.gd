class_name BiathlonProjectile
extends Node3D
## Ballistic .22 LR biathlon bullet with gravity drop and crosswind drift.

signal hit_target(target: BiathlonTarget, hit_pos: Vector3)
signal missed(hit_pos: Vector3)

var velocity: Vector3 = Vector3.ZERO
var wind: Vector3 = Vector3.ZERO
var gravity: float = 9.81
var max_lifetime: float = 1.6
var _age: float = 0.0
var _active: bool = true


func launch(start_pos: Vector3, start_velocity: Vector3, p_wind: Vector3) -> void:
	global_position = start_pos
	velocity = start_velocity
	wind = p_wind

	var tracer := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.022
	sphere.height = 0.044
	tracer.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.90, 0.55)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.35)
	mat.emission_energy_multiplier = 2.6
	tracer.material_override = mat
	add_child(tracer)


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
