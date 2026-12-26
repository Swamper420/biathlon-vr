extends MultiMeshInstance3D
## A pool of camera-facing vapor wisps shared between all racers. Only the
## local plume follows mic input. Distant players use a purely visual cycle.
const LIMIT := 52
const LIMIT_PERF := 24
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _air := PackedVector3Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _alpha := PackedFloat32Array()
var _grow := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _count := 0
var budgets := {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	rng.seed = 7484
	_pos.resize(LIMIT)
	_vel.resize(LIMIT)
	_air.resize(LIMIT)
	_age.resize(LIMIT)
	_life.resize(LIMIT)
	_alpha.resize(LIMIT)
	_grow.resize(LIMIT)
	_spin.resize(LIMIT)
	var texture := NoiseTexture2D.new()
	texture.width = 64
	texture.height = 64
	texture.seamless = true
	var noise := FastNoiseLite.new()
	noise.frequency = .022
	noise.fractal_octaves = 2
	texture.noise = noise
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/condensation.gdshader")
	material.set_shader_parameter("turbulence",texture)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = LIMIT
	clear()


func clear() -> void:
	budgets.clear()
	_count = 0
	multimesh.visible_instance_count = 0
	visible = false


func _emit(id: int, delta: float, mouth: Vector3, direction: Vector3, strength: float, speed: float, wind: float, local: bool, aiming: bool, limit: int, rate_scale: float) -> void:
	if strength < .05 or _count >= limit:
		return
	var count: float = budgets.get(id,0.0) + delta*(21.0 if local else 11.0)*rate_scale*sqrt(strength)
	budgets[id] = fmod(count,1.0)
	for i in mini(int(count),3):
		var air := Vector3(wind*.14 + rng.randf_range(-.07,.07),rng.randf_range(.1,.22),rng.randf_range(-.05,.05))
		var jet := direction * rng.randf_range(.72,1.02)
		if local:
			# Behind the sights, exhale past the chin so the plume stays below them.
			jet = jet*.9 - Vector3.UP*(.16 if aiming else .02)
			air.y *= .6 if aiming else 1.3
		var idx := _count
		_pos[idx] = mouth
		_vel[idx] = jet + direction*speed
		_air[idx] = air
		_age[idx] = 0.0
		_life[idx] = rng.randf_range(.83,1.24)/(1.0+.12*speed)
		_alpha[idx] = strength*((.5 if aiming else .95) if local else .7)
		_grow[idx] = .27 if local else .5
		_spin[idx] = rng.randf_range(-PI,PI)
		_count += 1
		if _count >= limit:
			break


func tick(delta: float, camera: Camera3D, vapor: float, speed: float, wind: float, racers: Dictionary, local_id: int, elapsed: float) -> void:
	var high := GameSettings.value("quality") > 0
	var limit := LIMIT if high else LIMIT_PERF
	var rate_scale := 1.0 if high else 0.65
	var max_dist_sq := 225.0 if high else 100.0
	var eye := camera.global_transform
	_emit(local_id,delta,eye*Vector3(0,-.118,-.155),-eye.basis.z,vapor,speed,wind,true,racers.get(local_id,{}).get("drawn",false),limit,rate_scale)
	for id in racers:
		if id == local_id:
			continue
		var other: Dictionary = racers[id]
		var ahead := Vector3.FORWARD.rotated(Vector3.UP,other.yaw)
		var mouth: Vector3 = other.pos + Vector3.UP*1.54 + ahead*.23
		if other.get("prone",false):
			mouth = other.pos + Vector3.UP*.42 + ahead*.2
		elif other.ski:
			mouth += ahead*.2 - Vector3.UP*.12
		if eye.origin.distance_squared_to(mouth) > max_dist_sq or eye.basis.z.dot(mouth-eye.origin) >= 0:
			continue
		var flow := maxf(0,sin(elapsed*(3.25 if other.ski else 1.88)+id%13))
		_emit(id,delta,mouth,ahead,flow,6 if other.ski else 0,wind,false,false,limit,rate_scale)
	var drag := exp(-delta*2.7)
	var i := _count - 1
	while i >= 0:
		var age := _age[i] + delta
		var life := _life[i]
		var pos := _pos[i]
		if age >= life or (pos - eye.origin).dot(eye.basis.z) > -.075:
			_count -= 1
			if i != _count:
				_pos[i] = _pos[_count]
				_vel[i] = _vel[_count]
				_air[i] = _air[_count]
				_age[i] = _age[_count]
				_life[i] = _life[_count]
				_alpha[i] = _alpha[_count]
				_grow[i] = _grow[_count]
				_spin[i] = _spin[_count]
		else:
			var vel := _vel[i]
			_age[i] = age
			_pos[i] = pos + (vel + _air[i])*delta
			_vel[i] = vel * drag
		i -= 1
	visible = _count > 0
	multimesh.visible_instance_count = _count
	if _count == 0:
		return
	for idx in _count:
		var t := _age[idx] / _life[idx]
		var pos := _pos[idx]
		# Thin out right in front of the lens, where a wisp would fill the view.
		var near := smoothstep(.16,.55,(eye.origin-pos).dot(eye.basis.z))
		var alpha := _alpha[idx]*near*smoothstep(0,.2,t)*(1-smoothstep(.2,1,t))
		var size := .09 + sqrt(t)*_grow[idx]
		var basis := eye.basis * Basis(Vector3.BACK,_spin[idx]+t*.64)
		multimesh.set_instance_transform(idx,Transform3D(basis.scaled(Vector3.ONE*size),pos))
		multimesh.set_instance_color(idx,Color(1,1,1,alpha))
