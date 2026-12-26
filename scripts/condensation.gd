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
	particles.clear()
	multimesh.visible_instance_count = 0


func _emit(id: int, delta: float, mouth: Vector3, direction: Vector3, strength: float, speed: float, wind: float, local: bool, aiming := false) -> void:
	if strength < .05 or particles.size() >= LIMIT:
		return
	var count: float = budgets.get(id,0.0) + delta*(21 if local else 11)*sqrt(strength)
	budgets[id] = fmod(count,1.0)
	for i in mini(int(count),3):
		var air := Vector3(wind*.14 + rng.randf_range(-.07,.07),rng.randf_range(.1,.22),rng.randf_range(-.05,.05))
		var jet := direction * rng.randf_range(.72,1.02)
		if local:
			# Behind the sights, exhale past the chin so the plume stays below them.
			jet = jet*.9 - Vector3.UP*(.16 if aiming else .02)
			air.y *= .6 if aiming else 1.3
		particles.append({"p":mouth, "v":jet + direction*speed, "air":air, "age":0.0,
			"life":rng.randf_range(.83,1.24)/(1.0+.12*speed),
			"alpha":strength*((.5 if aiming else .95) if local else .7), "grow":.27 if local else .5, "spin":rng.randf_range(-PI,PI)})
		if particles.size() == LIMIT:
			break


func tick(delta: float, camera: Camera3D, vapor: float, speed: float, wind: float, racers: Dictionary, local_id: int, elapsed: float) -> void:
	var eye := camera.global_transform
	_emit(local_id,delta,eye*Vector3(0,-.118,-.155),-eye.basis.z,vapor,speed,wind,true,racers.get(local_id,{}).get("drawn",false))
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
		# Thin out right in front of the lens, where a wisp would fill the view.
		var near := smoothstep(.16,.55,(eye.origin-puff.p).dot(eye.basis.z))
		var alpha: float = puff.alpha*near*smoothstep(0,.2,t)*(1-smoothstep(.2,1,t))
		var size: float = .09 + sqrt(t)*puff.grow
		var basis := eye.basis * Basis(Vector3.BACK,puff.spin+t*.64)
		multimesh.set_instance_transform(i,Transform3D(basis.scaled(Vector3.ONE*size),puff.p))
		multimesh.set_instance_color(i,Color(1,1,1,alpha))
