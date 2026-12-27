extends Node3D
## Sun, sky, fog, falling snow and wind-blown powder for each weather preset.
## A preset lists every value it depends on, so switching never leaves traces.

## sun: azimuth from the range and elevation in degrees. It has to match SUNS in
## tools/bake_valley.py, which casts the shadows of the mountains.
## sky: photograph, energy, saturation. haze: color away from and toward the sun, and per metre.
## flakes: [count, size, fall speed, color, crystal glint]
const PRESETS: Array[Dictionary] = [
	{ # Clear: a cold high-pressure day in late February
		"sun": Vector2(150, 29), "sun_color": Color(1, .955, .885), "sun_energy": 3.3, "shadow": 1.0,
		"photo": preload("res://assets/sky/clear.webp"), "sky": Vector2(1.0, .92),
		"disc": Color(1, .97, .9), "disc_energy": 60.0, "disc_size": .0047,
		"ground": Color(.86, .87, .9), "ground_energy": 1.25,
		"haze": Color(.62, .72, .88), "haze_sun": Color(1, .98, .95), "haze_density": 5.5e-5,
		"exposure": .72, "white": 6.0, "glow": .05, "shadow_map": Vector3(1, 0, 0),
		"sparkle": 1.0, "baked_shadow": 1.0, "lamps": 0.0,
		"flakes": [90, .0035, .10, Color(1, 1, 1, .7), 1.0], "powder": Color(.95, .97, 1, .30),
	},
	{ # Golden hour: the sun stands in the opening of the valley
		"sun": Vector2(257, 8), "sun_color": Color(1, .60, .32), "sun_energy": 4.2, "shadow": 1.0,
		"photo": preload("res://assets/sky/golden.webp"), "sky": Vector2(.95, .85),
		"disc": Color(1, .72, .42), "disc_energy": 40.0, "disc_size": .005,
		"ground": Color(.72, .66, .66), "ground_energy": .55,
		"haze": Color(.52, .55, .64), "haze_sun": Color(1.0, .70, .42), "haze_density": 9e-5,
		"exposure": .98, "white": 6.0, "glow": .06, "shadow_map": Vector3(0, 1, 0),
		"sparkle": 1.0, "baked_shadow": 1.0, "lamps": .25,
		"flakes": [70, .0035, .10, Color(1, .92, .84, .7), 1.0], "powder": Color(1, .86, .74, .28),
	},
	{ # Snowfall: flat light, the peaks are gone in the cloud
		"sun": Vector2(150, 62), "sun_color": Color(.95, .97, 1), "sun_energy": .32, "shadow": .35,
		"photo": preload("res://assets/sky/snow.webp"), "sky": Vector2(1.9, .55),
		"disc": Color.BLACK, "disc_energy": 0.0, "disc_size": .005,
		"ground": Color(.80, .81, .83), "ground_energy": .62,
		"haze": Color(.61, .625, .65), "haze_sun": Color(.64, .65, .665), "haze_density": 3.6e-3,
		"exposure": .98, "white": 6.0, "glow": .04, "shadow_map": Vector3.ZERO,
		"sparkle": 0.0, "baked_shadow": .22, "lamps": .4,
		"flakes": [2200, .011, 1.15, Color(1, 1, 1, .9), 0.0], "powder": Color(.95, .96, 1, .4),
	},
	{ # Night: a high winter moon and the lights of the arena
		"sun": Vector2(316, 60), "sun_color": Color(.78, .86, 1), "sun_energy": .11, "shadow": 1.0,
		"photo": preload("res://assets/sky/night.webp"), "sky": Vector2(.035, .75),
		"disc": Color(1, .97, .92), "disc_energy": 3.0, "disc_size": .0052,
		"ground": Color(.8, .86, 1), "ground_energy": .03,
		"haze": Color(.012, .016, .026), "haze_sun": Color(.02, .025, .036), "haze_density": 5.5e-5,
		"exposure": 1.7, "white": 6.0, "glow": .12, "shadow_map": Vector3(0, 0, 1),
		"sparkle": .8, "baked_shadow": .9, "lamps": 2.4,
		"flakes": [90, .004, .2, Color(.9, .95, 1, .7), .6], "powder": Color(.42, .48, .6, .25),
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
	_sun.shadow_bias = 0.025
	_sun.shadow_normal_bias = 0.55
	_configure_environment()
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
	_powder_material.set_shader_parameter("grain", _course._scenery.noise(false))
	_powder = _pool(GUSTS, _powder_material)
	for i in range(GUSTS):
		_powder.multimesh.set_instance_custom_data(i, Color(-10, 1, 0, 0))


func _configure_environment() -> void:
	if _environment == null:
		return
	# A camera response without tricks: no color grading and no bloom on bright snow.
	_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_environment.adjustment_enabled = false
	# All skylight and reflections come from the photographed sky.
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.ambient_light_sky_contribution = 1.0
	_environment.ambient_light_energy = 1.0
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Scatter in the eye around lamps, muzzle flashes and the sun. Nothing else is bright enough.
	_environment.glow_enabled = true
	_environment.glow_normalized = true
	_environment.glow_strength = 0.9
	_environment.glow_bloom = 0.0
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_environment.glow_hdr_threshold = 3.0
	_environment.glow_hdr_scale = 1.0
	_environment.glow_hdr_luminance_cap = 12.0
	_environment.fog_enabled = true
	_environment.fog_aerial_perspective = 0.0
	_environment.fog_sun_scatter = 0.0
	_environment.fog_sky_affect = 0.0


static func sun_toward(preset: int) -> Vector3:
	var angles: Vector2 = PRESETS[preset].sun
	var a := deg_to_rad(angles.x)
	var e := deg_to_rad(angles.y)
	return Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))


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
	var toward := sun_toward(preset)
	_sun.top_level = true
	_sun.global_transform = Transform3D(Basis.looking_at(-toward, Vector3.UP), Vector3.ZERO)
	_sun.light_color = look.sun_color
	_sun.light_energy = look.sun_energy
	_sun.shadow_opacity = look.shadow
	_sun.shadow_bias = 0.025
	_sun.shadow_normal_bias = 0.55
	_sun.shadow_blur = 0.60 if quality > 0 else 0.25
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 34.0 if quality > 0 else 18.0
	RenderingServer.directional_shadow_atlas_set_size(2048 if quality > 0 else 1024, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if quality > 0 else RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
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
	_environment.tonemap_exposure = look.exposure
	_environment.tonemap_white = look.white
	_environment.glow_enabled = quality > 0 or look.lamps > 0
	_environment.glow_intensity = look.glow
	_environment.fog_light_color = look.haze.linear_to_srgb()
	_environment.fog_density = look.haze_density
	_sky.set_shader_parameter("photo", look.photo)
	_sky.set_shader_parameter("energy", look.sky.x)
	_sky.set_shader_parameter("saturation", look.sky.y)
	_sky.set_shader_parameter("haze", Vector4(look.haze.r, look.haze.g, look.haze.b, 1))
	_sky.set_shader_parameter("murk", clampf(look.haze_density * 300, 0, 1) if look.haze_density > 1e-3 else 0.0)
	for key: String in ["disc", "disc_energy", "disc_size", "ground", "ground_energy"]:
		_sky.set_shader_parameter(key, look[key])
	for pair: Array in [["haze_color", look.haze], ["haze_sunward", look.haze_sun], ["haze_density", look.haze_density], ["sun_toward", toward]]:
		RenderingServer.global_shader_parameter_set(pair[0], pair[1])
	var shared := {"sun_direction": toward}
	for key: String in ["sparkle", "baked_shadow", "lamps", "shadow_map"]:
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
		_course._scenery.follow(camera.global_position)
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
