extends Node3D
## Pooled bullet impacts, sparks and muzzle smoke in world space.
## One draw and no per-frame work beyond a clock: the shader flies every particle.

const LIMIT := 96
# Bank wall behind the targets. Shots above it leave the stadium.
const WALL_TOP := 4.1
enum Shape { CLOUD, CHUNK, RING, SPARK }

var _pool := MultiMeshInstance3D.new()
var _material := ShaderMaterial.new()
var _next := 0
var _now := 0.0
var _until := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rng.seed = 5150
	var noise := FastNoiseLite.new()
	noise.frequency = .07
	noise.fractal_octaves = 2
	var turbulence := noise.get_seamless_image(64, 64)
	turbulence.generate_mipmaps()
	_material.shader = preload("res://scripts/impact_fx.gdshader")
	_material.set_shader_parameter("turbulence", ImageTexture.create_from_image(turbulence))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2
	_pool.multimesh = MultiMesh.new()
	_pool.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_pool.multimesh.use_colors = true
	_pool.multimesh.use_custom_data = true
	_pool.multimesh.mesh = quad
	_pool.multimesh.instance_count = LIMIT
	_pool.material_override = _material
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Instance bases carry data, so their bounds mean nothing.
	_pool.custom_aabb = AABB(Vector3(-170, -5, -170), Vector3(340, 40, 340))
	add_child(_pool)
	clear()


func clear() -> void:
	set_process(false)
	_pool.hide()
	_now = 0
	_until = 0
	_next = 0
	for i in LIMIT:
		_pool.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0, 0, 1)), Vector3.ZERO))


func _process(delta: float) -> void:
	_now += delta
	_material.set_shader_parameter("now", _now)
	if _now > _until:
		clear()


func _emit(shape: Shape, at: Vector3, velocity: Vector3, sizes: Vector2, life: float, drag: float, color: Color, wind := Vector3.ZERO, wait := 0.0) -> void:
	_pool.multimesh.set_instance_transform(_next, Transform3D(Basis(velocity, Vector3(sizes.x, sizes.y, shape), Vector3(_now + wait, life, drag)), at))
	_pool.multimesh.set_instance_color(_next, color.srgb_to_linear())
	_pool.multimesh.set_instance_custom_data(_next, Color(wind.x, wind.y, wind.z, _rng.randf_range(-3, 3)))
	_next = (_next + 1) % LIMIT
	_until = maxf(_until, _now + wait + life)
	if not _pool.visible:
		_material.set_shader_parameter("now", _now)
		_pool.show()
		set_process(true)


func _around(spread: float) -> Vector3:
	return Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * spread


func _count(full: int) -> int:
	return full if GameSettings.value("quality") > 0 else ceili(full * .5)


func impact(pos: Vector3, hit: bool) -> void:
	if hit:
		_metal(pos)
	elif pos.y < WALL_TOP:
		_snow(pos)


## Snow off a skier who goes down, anywhere on the course.
func burst(pos: Vector3) -> void:
	_snow(pos)


func _metal(pos: Vector3) -> void:
	var at := pos + Vector3.BACK * .10
	# Crisp dual ring + bright spark burst so 50 m hits pop unmistakably in VR.
	_emit(Shape.RING, at, Vector3.ZERO, Vector2(.22, 1.15), .50, 1.0, Color("ff8c28"))
	_emit(Shape.RING, at, Vector3.ZERO, Vector2(.14, .72), .32, 1.4, Color("fff0a8"))
	_emit(Shape.CLOUD, at, Vector3(0, .28, .55), Vector2(.18, .60), .85, 3.0, Color("66788c", .48))
	for i in _count(16):
		var angle := _rng.randf() * TAU
		var out := Vector3(cos(angle), sin(angle), _rng.randf_range(.35, 1.25)) * _rng.randf_range(3.0, 7.2)
		_emit(Shape.SPARK, at, out, Vector2(.34, .12), _rng.randf_range(.28, .58), 2.1, Color("ffd25a") if i % 2 == 0 else Color("ff8c28"))
	for i in _count(8):
		_emit(Shape.CHUNK, at, _around(1.8) + Vector3(0, 1.8, 1.2), Vector2(.06, .05), _rng.randf_range(.45, .8), .8, Color("11182a"))


func _snow(pos: Vector3) -> void:
	# Low hits throw a fan off the ground, others burst from the bank.
	var ground := pos.y < .15
	var at := pos + (Vector3.UP * .05 if ground else Vector3.BACK * .14)
	var out := Vector3(0, 3.6, .5) if ground else Vector3(0, 1.1, 1.5)
	for i in _count(8):
		_emit(Shape.CLOUD, at + _around(.05), out * _rng.randf_range(.3, 1.0) + _around(1.3), Vector2(.14, _rng.randf_range(.45, .85)),
			_rng.randf_range(.8, 1.4), 2.8, Color("c4d6ea") if i % 2 else Color("f4f9ff"), Vector3(0, -.12, 0), i * .008)
	for i in _count(16):
		var shade := Color("f2f8ff") if i % 3 else Color("6f8db0")
		_emit(Shape.CHUNK, at, out * _rng.randf_range(.5, 1.5) + _around(2.0), Vector2.ONE * _rng.randf_range(.05, .11), _rng.randf_range(.5, .95), .7, shade)


func muzzle(pos: Vector3, direction: Vector3, wind: Vector3) -> void:
	# Thin and quick to clear: the next target is right behind it.
	for i in _count(7):
		var speed := 2.6 * (1.0 - i * .11)
		_emit(Shape.CLOUD, pos + direction * .02, direction * speed + _around(.10), Vector2(.008, _rng.randf_range(.045, .085)),
			_rng.randf_range(.55, 1.15), 7.5, Color("aebccb", .34), wind * .22 + Vector3.UP * .10, i * .018)
