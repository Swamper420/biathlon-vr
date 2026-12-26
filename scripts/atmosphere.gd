extends Node3D
## Sun, sky, fog, falling snow and wind-blown powder for each weather preset.
## A preset lists every value it depends on, so switching never leaves traces.

## sun: direction toward the light. haze doubles as fog and horizon color.
## flakes: [count, size, fall speed, color, crystal glint]
const PRESETS: Array[Dictionary] = [
	{ # Clear: high sun over the right shoulder of the shooters
		"sun": Vector3(0.62, 0.60, 0.50), "sun_color": Color("fff3e0"), "sun_energy": 1.16, "shadow": 0.94,
		"ambient": Color("7fadf8"), "ambient_energy": 0.44, "haze": Color("a3c8f0"), "haze_density": 0.0016, "mist": 0.12,
		"zenith": Color("1b56ad"), "middle": Color("5ba4e6"), "haze_height": 0.30, "glow": Color("ffeccd"), "glow_strength": 0.42, "disk": 6.0,
		"cloud_lit": Color("ffffff"), "cloud_shade": Color("a9c3e2"), "cover": 0.54, "softness": 0.24, "stars": 0.0, "aurora": 0.0,
		"sparkle": 1.0, "baked_shadow": 0.78, "lamps": 0.0,
		"flakes": [150, 0.0065, 0.10, Color(1, 1, 1, 0.95), 1.0], "powder": Color(0.80, 0.90, 1, 0.40),
	},
	{ # Golden hour: the sun stands in the western gap
		"sun": Vector3(-0.955, 0.205, 0.215), "sun_color": Color("ffab66"), "sun_energy": 1.75, "shadow": 0.92,
		"ambient": Color("7f97e8"), "ambient_energy": 0.50, "haze": Color("f4b49c"), "haze_density": 0.0024, "mist": 0.30,
		"zenith": Color("2f5aa8"), "middle": Color("b7a3c4"), "haze_height": 0.34, "glow": Color("ffb05e"), "glow_strength": 0.95, "disk": 6.0,
		"cloud_lit": Color("ffc39a"), "cloud_shade": Color("9276a8"), "cover": 0.50, "softness": 0.26, "stars": 0.0, "aurora": 0.0,
		"sparkle": 1.3, "baked_shadow": 0.80, "lamps": 0.35,
		"flakes": [150, 0.0065, 0.10, Color(1, 0.86, 0.66, 0.95), 1.0], "powder": Color(1, 0.84, 0.72, 0.46),
	},
	{ # Snowfall: flat light, the peaks come and go in the cloud
		"sun": Vector3(0.35, 0.82, 0.45), "sun_color": Color("e6eefc"), "sun_energy": 0.52, "shadow": 0.45,
		"ambient": Color("b3c6e2"), "ambient_energy": 0.62, "haze": Color("adbccf"), "haze_density": 0.0088, "mist": 0.5,
		"zenith": Color("76889f"), "middle": Color("94a5bb"), "haze_height": 0.5, "glow": Color("ffffff"), "glow_strength": 0.07, "disk": 0.0,
		"cloud_lit": Color("b0bdce"), "cloud_shade": Color("8192aa"), "cover": 0.32, "softness": 0.45, "stars": 0.0, "aurora": 0.0,
		"sparkle": 0.0, "baked_shadow": 0.30, "lamps": 0.45,
		"flakes": [2200, 0.05, 1.15, Color(1, 1, 1, 1), 0.0], "powder": Color(0.95, 0.97, 1, 0.55),
	},
	{ # Night: a moon behind the range, aurora above it, lamps along the trail
		"sun": Vector3(-0.60, 0.50, -0.62), "sun_color": Color("a9c6ff"), "sun_energy": 0.42, "shadow": 0.85,
		"ambient": Color("3a5cab"), "ambient_energy": 0.42, "haze": Color("16294f"), "haze_density": 0.0030, "mist": 0.35,
		"zenith": Color("040a1e"), "middle": Color("0c1c42"), "haze_height": 0.42, "glow": Color("bcd2ff"), "glow_strength": 0.20, "disk": 1.5,
		"cloud_lit": Color("33466f"), "cloud_shade": Color("121d38"), "cover": 0.60, "softness": 0.25, "stars": 1.0, "aurora": 0.8,
		"sparkle": 1.0, "baked_shadow": 0.65, "lamps": 1.0,
		"flakes": [260, 0.0075, 0.22, Color(0.80, 0.90, 1, 0.8), 0.7], "powder": Color(0.42, 0.55, 0.85, 0.35),
	},
]
const FLAKES := 2200
const EXTENT := Vector3(17, 10, 17)
const GUSTS := 14

var _environment: Environment
var _sun: DirectionalLight3D
var _sky: ShaderMaterial
var _course: BiathlonCourse
var _flakes: MultiMeshInstance3D
var _powder: MultiMeshInstance3D
var _flake_material := ShaderMaterial.new()
var _powder_material := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
var _drift := Vector3.ZERO
var _fall := 0.0
var _clock := 0.0
var _next_gust := 0.0
var _gust := 0
var _quality := 1


func setup(environment: Environment, sun: DirectionalLight3D) -> void:
	_environment = environment
	_sun = sun
	# Lock the sun to world space so turning XROrigin3D never rotates shadows or sky lighting.
	_sun.top_level = true
	_sky = environment.sky.sky_material
	for node in get_parent().get_children():
		if node is BiathlonCourse:
			_course = node
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rng.seed = 5150
	_flake_material.shader = preload("res://scripts/flakes.gdshader")
	_flake_material.set_shader_parameter("extent", EXTENT)
	_flakes = _pool(FLAKES, _flake_material)
	for i in range(FLAKES):
		_flakes.multimesh.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	_powder_material.shader = preload("res://scripts/spindrift.gdshader")
	_powder_material.set_shader_parameter("grain", _sky.get_shader_parameter("clouds"))
	_powder = _pool(GUSTS, _powder_material)
	for i in range(GUSTS):
		_powder.multimesh.set_instance_custom_data(i, Color(-10, 1, 0, 0))


func _pool(count: int, material: ShaderMaterial) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.material = material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = quad
	instances.instance_count = count
	for i in range(count):
		instances.set_instance_transform(i, Transform3D.IDENTITY)
	var node := MultiMeshInstance3D.new()
	node.multimesh = instances
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shaders move the quads, so the engine cannot cull them by position.
	node.custom_aabb = AABB(Vector3.ONE * -300, Vector3.ONE * 600)
	add_child(node)
	return node


## preset follows GameSettings.OPTIONS.conditions, quality 0 is standalone headset.
func apply(preset: int, quality: int) -> void:
	var look := PRESETS[preset]
	_quality = quality
	var toward: Vector3 = look.sun.normalized()
	_sun.top_level = true
	_sun.global_transform = Transform3D(Basis.looking_at(-toward, Vector3.UP), Vector3.ZERO)
	_sun.light_color = look.sun_color
	_sun.light_energy = look.sun_energy
	_sun.shadow_opacity = look.shadow
	_sun.shadow_blur = 0.55 if quality > 0 else 0.25
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 32.0 if quality > 0 else 18.0
	RenderingServer.directional_shadow_atlas_set_size(2048 if quality > 0 else 1024, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_LOW if quality > 0 else RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
	)
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = Viewport.MSAA_4X if quality > 0 else Viewport.MSAA_2X
		if vp.use_xr:
			var xr := XRServer.find_interface("OpenXR") as OpenXRInterface
			if xr and xr.is_initialized() and xr.is_foveation_supported():
				vp.vrs_mode = Viewport.VRS_XR
				xr.set_foveation_level(2 if quality > 0 else 3)
				xr.set_foveation_dynamic(true)
	_environment.ambient_light_color = look.ambient
	_environment.ambient_light_energy = look.ambient_energy
	_environment.fog_light_color = look.haze
	_environment.fog_density = look.haze_density
	for key: String in ["zenith", "middle", "haze", "haze_height", "glow", "glow_strength", "disk", "cloud_lit", "cloud_shade", "cover", "softness", "stars", "aurora"]:
		_sky.set_shader_parameter(key, look[key])
	_sky.set_shader_parameter("aurora_steps", 9 if quality > 0 else 4)
	var shared := {"sun_direction": toward}
	for key: String in ["haze", "haze_density", "mist", "glow", "sparkle", "baked_shadow", "lamps"]:
		shared[key] = look[key]
	if _course:
		_course._scenery.look(shared, toward, quality)
	var flakes: Array = look.flakes
	var flake_count := int(flakes[0] * (1.0 if quality > 0 else 0.3))
	_flakes.multimesh.visible_instance_count = flake_count
	_flakes.visible = flake_count > 0
	_flake_material.set_shader_parameter("size", flakes[1] * (1.0 if quality > 0 else 1.25))
	_fall = flakes[2]
	_flake_material.set_shader_parameter("tint", flakes[3])
	_flake_material.set_shader_parameter("twinkle", flakes[4])
	_flake_material.set_shader_parameter("sun_direction", toward)
	_powder.visible = quality > 0
	if _powder.visible:
		_powder_material.set_shader_parameter("tint", look.powder)


func tick(delta: float, camera: Camera3D, wind: Vector3, _speed: float) -> void:
	_clock += delta
	_drift += (wind * 0.55 + Vector3.DOWN * _fall) * delta
	# Flake speeds are multiples of a fifth, so five boxes are one full period.
	_drift = _drift.posmodv(EXTENT * 5)
	if _flakes.visible:
		_flake_material.set_shader_parameter("drift", _drift)
	if _powder.visible:
		_powder_material.set_shader_parameter("clock", _clock)
		_powder_material.set_shader_parameter("gust", wind * 0.8 + Vector3(0.5, 0.06, 0.2))
	if _course:
		_course._scenery.breeze(0.25 + wind.length() * 0.16)
	if _clock > _next_gust and _quality > 0 and _course:
		_lift_powder(camera.global_position, wind.length())


func _lift_powder(eye: Vector3, wind: float) -> void:
	# Recycle the oldest wisp. Stronger wind lifts powder more often.
	_next_gust = _clock + _rng.randf_range(1.0, 2.6) / (0.6 + wind * 0.5)
	var angle := _rng.randf() * TAU
	var x := eye.x + sin(angle) * _rng.randf_range(10, 36)
	var z := eye.z + cos(angle) * _rng.randf_range(10, 36)
	# Nothing drifts between a shooter and the targets.
	if absf(x) < 26 and z < 6 and z > -56:
		return
	_powder.multimesh.set_instance_transform(_gust, Transform3D(Basis.IDENTITY, Vector3(x, _course._scenery.land.height(x, z) - 0.1, z)))
	_powder.multimesh.set_instance_custom_data(_gust, Color(_clock, _rng.randf_range(3.0, 5.0), _rng.randf(), _rng.randf_range(0.5, 1.0)))
	_gust = (_gust + 1) % GUSTS
