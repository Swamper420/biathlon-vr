extends Node3D
## Pooled bullet impacts and muzzle smoke in world space.
## One draw and no per-frame work beyond a clock: the shader flies every particle.

const LIMIT := 160
# Bank wall behind the targets. Shots above it leave the stadium.
const WALL_TOP := 4.1
enum Shape { CLOUD, CHUNK }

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


## A lead bullet on steel splashes: a grey smudge of dust and a few crumbs. The paddle and the
## clang that comes back a moment later say the rest.
func _metal(pos: Vector3) -> void:
	var at := pos + Vector3.BACK * .10
	for i in _count(3):
		_emit(Shape.CLOUD, at, Vector3(0, .25, .7) + _around(.35), Vector2(.03, _rng.randf_range(.16, .30)), _rng.randf_range(.35, .7), 4.0, Color("8d9092", .40))
	for i in _count(8):
		_emit(Shape.CHUNK, at, _around(1.6) + Vector3(0, .8, 1.5), Vector2(.012, .010), _rng.randf_range(.35, .6), .8, Color("4a4c4f"))


func _snow(pos: Vector3) -> void:
	# Low hits throw a crisp billowing fan off the ground, others burst from the bank.
	var ground := pos.y < .15
	var at := pos + (Vector3.UP * .05 if ground else Vector3.BACK * .14)
	var out := Vector3(0, 4.0, .6) if ground else Vector3(0, 1.35, 1.85)
	for i in _count(12):
		var plume_col := Color("dfe3e8", .55) if i % 2 else Color("eceef0", .70)
		_emit(Shape.CLOUD, at + _around(.06), out * _rng.randf_range(.32, 1.15) + _around(1.45),
			Vector2(.15, _rng.randf_range(.52, .98)), _rng.randf_range(.85, 1.55), 2.6,
			plume_col, Vector3(0, -.14, 0), i * .007)
	for i in _count(20):
		var shade := Color("eceef0") if i % 3 else Color("b9c2cc")
		_emit(Shape.CHUNK, at, out * _rng.randf_range(.55, 1.65) + _around(2.3),
			Vector2.ONE * _rng.randf_range(.015, .055), _rng.randf_range(.50, 1.0), .7, shade)


func muzzle(pos: Vector3, direction: Vector3, wind: Vector3) -> void:
	# Thin smoke, gone in a second. The wind takes it, which is worth watching.
	for i in _count(6):
		var speed := 2.8 * (1.0 - i * .11)
		_emit(Shape.CLOUD, pos + direction * .02, direction * speed + _around(.10), Vector2(.008, _rng.randf_range(.045, .088)),
			_rng.randf_range(.52, 1.10), 7.5, Color("c9ccd0", .20), wind * .24 + Vector3.UP * .11, i * .016)
