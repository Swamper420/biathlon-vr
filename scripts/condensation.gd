extends MultiMeshInstance3D
## A pool of camera-facing vapor wisps shared between all racers. Only the
## local plume follows mic input. Distant players use a purely visual cycle.
const LIMIT := 52
var particles: Array[Dictionary] = []
var budgets := {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	rng.seed = 7484
	var texture := NoiseTexture2D.new()
	texture.width = 128
	texture.height = 128
	texture.seamless = true
	var noise := FastNoiseLite.new()
	noise.frequency = .058
	noise.fractal_octaves = 3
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
	particles.clear()
	multimesh.visible_instance_count = 0


func _emit(id: int, delta: float, mouth: Vector3, direction: Vector3, strength: float, speed: float, wind: float, local: bool) -> void:
	if strength < .05 or particles.size() >= LIMIT:
		return
	var count: float = budgets.get(id,0.0) + delta*(21 if local else 11)*sqrt(strength)
	budgets[id] = fmod(count,1.0)
	for i in mini(int(count),3):
		var air := Vector3(wind*.085 + rng.randf_range(-.09,.09),rng.randf_range(.17,.32),0)
		var jet := direction * rng.randf_range(.72,1.02)
		if local:
			jet -= Vector3.UP*.13
		particles.append({"p":mouth, "v":jet + direction*speed, "air":air, "age":0.0,
			"life":rng.randf_range(.83,1.24)/(1.0+.12*speed),
			"alpha":strength*(.35 if local else .49), "spin":rng.randf_range(-PI,PI)})
		if particles.size() == LIMIT:
			break


func tick(delta: float, camera: Camera3D, vapor: float, speed: float, wind: float, racers: Dictionary, local_id: int, elapsed: float) -> void:
	var eye := camera.global_transform
	_emit(local_id,delta,eye*Vector3(0,-.118,-.155),-eye.basis.z,vapor,speed,wind,true)
	for id in racers:
		if id == local_id:
			continue
		var other: Dictionary = racers[id]
		var ahead := Vector3.FORWARD.rotated(Vector3.UP,other.yaw)
		var mouth: Vector3 = other.pos + Vector3.UP*1.54 + ahead*.23
		if eye.origin.distance_squared_to(mouth) > 225 or eye.basis.z.dot(mouth-eye.origin) >= 0:
			continue
		var flow := maxf(0,sin(elapsed*(3.25 if other.ski else 1.88)+id%13))
		_emit(id,delta,mouth,ahead,flow,6 if other.ski else 0,wind,false)
	for i in range(particles.size()-1,-1,-1):
		var puff := particles[i]
		puff.age += delta
		var t: float = puff.age/puff.life
		if t >= 1 or (puff.p-eye.origin).dot(eye.basis.z) > -.075:
			particles.remove_at(i)
			continue
		puff.p += (puff.v + puff.air)*delta
		puff.v *= exp(-delta*2.7)
	multimesh.visible_instance_count = particles.size()
	for i in particles.size():
		var puff := particles[i]
		var t: float = puff.age/puff.life
		var alpha: float = puff.alpha*smoothstep(0,.15,t)*(1-smoothstep(.15,1,t))
		var size := .11 + t*.65
		var basis := eye.basis * Basis(Vector3.BACK,puff.spin+t*.64)
		multimesh.set_instance_transform(i,Transform3D(basis.scaled(Vector3.ONE*size),puff.p))
		multimesh.set_instance_color(i,Color(1,1,1,alpha))
