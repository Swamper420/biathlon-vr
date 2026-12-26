class_name BiathlonRifle
extends Node3D
## The origin is the firing hand. The bore, sights and bolt share this frame.

signal fired(muzzle_pos: Vector3, direction: Vector3)
signal cycled

const MUZZLE_SPEED := 260.0
const BOLT_TRAVEL := 0.07
const BOLT := Vector3(0.073, 0.045, -0.035)
const MAG_WELL := Vector3(0, -0.055, -0.115)
const REAR := Vector3(0, 0.094, 0.05)
# Rear is higher than the front to zero the bore at the 50 m target bank.
const FRONT := Vector3(0, 0.0908, -0.64)
const CLICK := 0.0004 # radians, 2 cm at the targets
const MAX_CLICKS := 20

enum Action { EMPTY, CLOSED, OPEN, CHAMBERED, SPENT }

var drawn := false
var ammo_in_mag := 0 # Includes the chambered round.
var action := Action.EMPTY
var windage := 0
var elevation := 0

var _muzzle: Marker3D
var _rear: Node3D
var _turrets: Array[Node3D] = []
var _bolt: Node3D
var _flash: MeshInstance3D
var _magazine: MeshInstance3D
var _visual_root: Node3D
var _carrying_mag := false
var _moving_bolt := false
var _bolt_start := 0.0
var _stick_held := false
var _slap_angle := 0.0
var supported := false
var _brace := false
var _prone := false
var _breath := 0.0
var _pulse := 0.0
var _time := 0.0
var _dt := 1.0 / 90
var _support_weight := 0.0
var _aim := Quaternion.IDENTITY
var _aim_valid := false
var _dry := 0.0
var _recoil := 0.0
var _kick := 0.0
var _case: MeshInstance3D
var _case_velocity := Vector3.ZERO
var _case_age := 0.0
var _bolt_tween: Tween


func _ready() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)
	var walnut := _material(Color("a75229"))
	var steel := _material(Color("506174"), 0.57)
	var rubber := _material(Color("131c29"))
	var accent := _material(Color("f8aa36"))

	var silver := _material(Color("adbed1"))
	var graphite := _material(Color("253646"))

	# Shoulder pad, raised cheek rest, grip, fore-end and receiver.
	_box(_visual_root, Vector3(0, -0.04, 0.21), Vector3(0.048, 0.075, 0.30), walnut)
	_box(_visual_root, Vector3(0, -0.04, 0.365), Vector3(0.055, 0.135, 0.025), rubber)
	_rail(Vector3(0, 0.009, 0.21), Vector3(0.058, 0.033, 0.16), rubber)
	_rail(Vector3(0, 0.004, 0.21), Vector3(0.059, 0.032, 0.154), accent)
	_box(_visual_root, Vector3(0, -0.018, 0.033), Vector3(0.04, 0.11, 0.065), walnut).rotation.x = -0.3
	_box(_visual_root, Vector3(0, 0.002, -0.16), Vector3(0.055, 0.045, 0.46), walnut)
	_box(_visual_root, Vector3(0, -0.024, -0.28), Vector3(0.05, 0.015, 0.18), rubber)
	_rail(Vector3(0, 0.04, -0.05), Vector3(0.042, 0.037, 0.26), graphite)
	_rail(Vector3(0, 0.04, 0.081), Vector3(0.036, 0.031, 0.005), silver)
	_rail(Vector3(0, 0.04, 0.085), Vector3(0.032, 0.028, 0.006), rubber)
	_rail(Vector3(0, 0.04, 0.09), Vector3(0.012, 0.012, 0.01), steel)
	_box(_visual_root, Vector3(0, 0.057, -0.055), Vector3(0.024, 0.006, 0.24), steel)
	for side in [-1, 1]:
		_box(_visual_root, Vector3(side * 0.0275, 0.01, -0.16), Vector3(0.002, 0.006, 0.455), accent)
		_box(_visual_root, Vector3(side * 0.023, 0.033, -0.004), Vector3(0.006, 0.017, 0.16), steel)
		for y in [0.029, 0.037]:
			_rail(Vector3(side * 0.023, y, 0.077), Vector3(0.004, 0.004, 0.004), rubber)
	_box(_visual_root, Vector3(0, -0.061, -0.035), Vector3(0.016, 0.005, 0.065), graphite)
	_box(_visual_root, Vector3(0, -0.04, -0.067), Vector3(0.016, 0.045, 0.005), graphite)
	_box(_visual_root, Vector3(0, -0.036, -0.026), Vector3(0.009, 0.032, 0.006), accent).rotation.x = 0.32
	_cylinder(_visual_root, Vector3(0, 0.045, -0.44), 0.012, 0.52, steel).rotation.x = PI / 2
	_magazine = _box(_visual_root, MAG_WELL, Vector3(0.035, 0.082, 0.055), steel)

	_rear = Node3D.new()
	_visual_root.add_child(_rear)
	_ring(_rear, Vector3.ZERO, 0.008, 0.019, graphite)
	_ring(_rear, Vector3.BACK * 0.004, 0.0075, 0.015, rubber)
	_ring(_rear, Vector3.BACK * 0.006, 0.0145, 0.0153, silver)
	_ring(_rear, Vector3.BACK * 0.0065, 0.0087, 0.0094, accent)
	for i in 12:
		var angle := TAU * i / 12
		var mark := Vector3(sin(angle) * 0.012, cos(angle) * 0.012, 0.00785)
		_box(_rear, mark, Vector3(0.0007, 0.002 if i % 3 == 0 else 0.001, 0.0004), silver).rotation.z = -angle
	_box(_rear, Vector3(0, -0.026, 0), Vector3(0.018, 0.027, 0.018), steel)
	for _dial in 2:
		var turret := Node3D.new()
		_rear.add_child(turret)
		_turrets.append(turret)
		_cylinder(turret, Vector3.UP * 0.022, 0.009, 0.014, graphite)
		_cylinder(turret, Vector3.UP * 0.021, 0.0096, 0.003, accent)
		_cylinder(turret, Vector3.UP * 0.029, 0.007, 0.002, steel)
		for i in 16:
			var angle := TAU * i / 16
			var ridge := Vector3(sin(angle) * 0.009, 0.026, cos(angle) * 0.009)
			_box(turret, ridge, Vector3(0.0015, 0.005, 0.001), accent if i == 0 else steel).rotation.y = angle
		_merge(turret)
	_merge(_rear)
	_box(_visual_root, FRONT + Vector3.DOWN * 0.025, Vector3(0.01, 0.032, 0.019), steel)
	_ring(_visual_root, FRONT, 0.014, 0.018, rubber)
	_ring(_visual_root, FRONT, 0.0058, 0.0088, accent)
	for side in [-1, 1]:
		_box(_visual_root, FRONT + Vector3.RIGHT * side * 0.01, Vector3(0.009, 0.0015, 0.002), rubber)

	_merge(_visual_root, _magazine)
	_bolt = Node3D.new()
	_visual_root.add_child(_bolt)
	_cylinder(_bolt, Vector3.LEFT * 0.032, 0.006, 0.055, steel).rotation.z = PI / 2
	_cylinder(_bolt, Vector3.ZERO, 0.014, 0.031, graphite)
	for y in [-0.011, 0.011]:
		_cylinder(_bolt, Vector3.UP * y, 0.0145, 0.005, accent)
	for y in [-0.005, 0, 0.005]:
		_cylinder(_bolt, Vector3.UP * y, 0.0145, 0.002, steel)
	_merge(_bolt)
	_case = _cylinder(self, Vector3.ZERO, 0.0035, 0.016, _material(Color("f6c963"), 0.55))
	_case.top_level = true
	_muzzle = Marker3D.new()
	_visual_root.add_child(_muzzle)
	_muzzle.position = Vector3(0, 0.045, -0.70)
	var glow := _material(Color("ffdd69"))
	glow.emission_enabled = true
	glow.emission = Color("ffbf30")
	glow.emission_energy_multiplier = 4
	_flash = _cylinder(_muzzle, Vector3.FORWARD * 0.035, 0.025, 0.07, glow)
	_flash.rotation.x = PI / 2
	reset_stage(true)


func _rail(at: Vector3, size: Vector3, mat: Material) -> void:
	var rail := _cylinder(_visual_root, at, size.x / 2, size.z, mat)
	rail.rotation.x = PI / 2
	rail.scale.z = size.y / size.x


# Bake rigid details into one vertex-coloured surface per moving assembly.
func _merge(parent: Node3D, skip: MeshInstance3D = null) -> void:
	var base := 0
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parent.get_children():
		if not part is MeshInstance3D or part == skip:
			continue
		var mat := part.material_override as StandardMaterial3D
		var arrays: Array = part.mesh.surface_get_arrays(0)
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normal_transform: Basis = part.basis.inverse().transposed()
		surface.set_color(mat.albedo_color.srgb_to_linear())
		for i in vertices.size():
			surface.set_normal((normal_transform * normals[i]).normalized())
			surface.add_vertex(part.transform * vertices[i])
		for index in arrays[Mesh.ARRAY_INDEX]:
			surface.add_index(base + index)
		base += vertices.size()
		part.free()
	var finish := _material(Color.WHITE, 0.28)
	finish.vertex_color_use_as_albedo = true
	finish.roughness = 0.42
	_mesh(parent, Vector3.ZERO, surface.commit(), finish)


func _material(color: Color, metallic := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	return mat


func _mesh(parent: Node3D, at: Vector3, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.mesh = mesh
	part.material_override = mat
	part.position = at
	parent.add_child(part)
	return part


func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(parent, at, box, mat)


func _cylinder(parent: Node3D, at: Vector3, radius: float, length: float, mat: Material) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.radial_segments = 16
	cyl.rings = 0
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	return _mesh(parent, at, cyl, mat)


func _ring(parent: Node3D, at: Vector3, inner: float, outer: float, mat: Material) -> void:
	var ring := TorusMesh.new()
	ring.rings = 32
	ring.ring_segments = 8
	ring.inner_radius = inner
	ring.outer_radius = outer
	_mesh(parent, at, ring, mat).rotation.x = PI / 2


func reset_stage(reset_sights := false) -> void:
	set_process(false)
	drawn = false
	action = Action.EMPTY
	ammo_in_mag = 0
	_carrying_mag = false
	_moving_bolt = false
	_stick_held = false
	_slap_angle = 0
	_recoil = 0
	_dry = 0
	supported = false
	_brace = false
	_prone = false
	_breath = 0
	_pulse = 0
	_support_weight = 0
	_aim_valid = false
	_case.hide()
	if _bolt_tween:
		_bolt_tween.kill()
	_flash.hide()
	_visual_root.transform = Transform3D.IDENTITY
	_magazine.hide()
	_magazine.position = MAG_WELL
	_bolt.position = BOLT
	if reset_sights:
		windage = 0
		elevation = 0
	_update_rear()


func _process(delta: float) -> void:
	if _recoil > 0:
		_recoil = maxf(0, _recoil - delta)
		var age := 0.18 - _recoil
		# Fast rearward kick, then a smaller counter-motion as the shoulder settles.
		var kick := _kick * exp(-age * 24.0) * (_recoil / 0.18)
		_flash.visible = age < 0.025
		_visual_root.position.z = kick * 0.018
		_visual_root.rotation.x = kick * cos(age * 21.0) * 0.032
	if _case.visible:
		_case_age += delta
		_case.global_position += _case_velocity * delta + Vector3.DOWN * 4.905 * delta * delta
		_case_velocity.y -= 9.81 * delta
		_case.rotate_object_local(Vector3.RIGHT, 22.0 * delta)
		if _case_age > 0.7 or _case.global_position.y < 0.02:
			_case.hide()
	_dry = move_toward(_dry, 0, delta)
	_slap_angle = move_toward(_slap_angle, 0, delta * 0.34)
	if _slap_angle == 0 and _recoil == 0 and _dry == 0 and not _case.visible:
		set_process(false)


func _eject() -> void:
	_case.global_transform = _visual_root.global_transform * Transform3D(
		Basis(Vector3.RIGHT, PI / 2), Vector3(0.032, 0.05, -0.02))
	_case_velocity = global_basis * Vector3(1.25, 1.05, 0.16)
	_case_age = 0
	_case.show()
	set_process(true)


func _load() -> void:
	if drawn and action == Action.EMPTY:
		_carrying_mag = false
		_magazine.position = MAG_WELL
		_magazine.show()
		ammo_in_mag = 5
		action = Action.CLOSED
		_dry = 0


func _cycle(animate := false) -> void:
	if not drawn or ammo_in_mag == 0 or action == Action.CHAMBERED:
		return
	_dry = 0
	var destination := BOLT
	if action == Action.OPEN:
		action = Action.CHAMBERED
		cycled.emit()
	elif action == Action.SPENT or action == Action.CLOSED:
		if action == Action.SPENT:
			_eject()
		action = Action.OPEN
		destination.z += BOLT_TRAVEL
	if _bolt_tween:
		_bolt_tween.kill()
	if animate:
		_bolt_tween = create_tween().set_trans(Tween.TRANS_SINE)
		_bolt_tween.tween_property(_bolt, "position", destination, 0.085)
	else:
		_bolt.position = destination


func can_fire() -> bool:
	return drawn and action == Action.CHAMBERED and ammo_in_mag > 0


func try_fire() -> bool:
	if not can_fire():
		if drawn:
			_dry = 0.8
			set_process(true)
		return false
	# A quick trigger can arrive before the desktop bolt animation finishes.
	if _bolt_tween and _bolt_tween.is_running():
		_bolt_tween.kill()
		_bolt.position = BOLT
	action = Action.SPENT
	ammo_in_mag -= 1
	set_process(true)
	_recoil = 0.18
	_kick = (0.78 if _prone else 1.0) * (1.0 - _support_weight * 0.31)
	_flash.show()
	fired.emit(_muzzle.global_position, -_muzzle.global_basis.z.normalized())
	return true


func adjust_sights(horizontal: int, vertical: int) -> void:
	if drawn:
		windage = clampi(windage + horizontal, -MAX_CLICKS, MAX_CLICKS)
		elevation = clampi(elevation + vertical, -MAX_CLICKS, MAX_CLICKS)
		_update_rear()


func _update_rear() -> void:
	var turn := TAU / 32
	_turrets[0].basis = Basis(Vector3.UP, elevation * turn)
	_turrets[1].basis = Basis(Vector3.BACK, -PI / 2) * Basis(Vector3.UP, windage * turn)
	_rear.position = REAR + Vector3(windage, elevation, 0) * CLICK * (REAR.z - FRONT.z)


func slap(side := 1.0) -> void:
	if drawn:
		set_process(true)
		_slap_angle = clampf(side, -1.0, 1.0) * 0.21


func desktop_key(key: Key) -> void:
	match key:
		KEY_G: drawn = true
		KEY_L: _load()
		KEY_B: _cycle(true)
		KEY_LEFT: adjust_sights(-1, 0)
		KEY_RIGHT: adjust_sights(1, 0)
		KEY_UP: adjust_sights(0, 1)
		KEY_DOWN: adjust_sights(0, -1)


## Supply signed respiratory displacement and the current beat envelope.
## Keeping the phases in the game synchronizes movement with breathing and audio.
func set_motion(delta: float, breath: float, pulse: float, prone: bool, braced := false) -> void:
	_dt = maxf(delta, 0.0)
	_time += _dt
	_breath = clampf(breath, -1.0, 1.0)
	_pulse = clampf(pulse, 0.0, 1.0)
	_prone = prone
	_brace = braced


func _sway(bpm: float, vr: bool) -> Basis:
	var effort := clampf((bpm - 70.0) / 110.0, 0.0, 1.0)
	_support_weight = lerpf(_support_weight, float(supported), 1.0 - exp(-10.0 * _dt))
	var scale_factor := (0.66 if _prone else 1.0) * (1.0 - 0.49 * _support_weight)
	if vr:
		scale_factor *= 0.65
	# Respiratory rise, brief pulse and fine muscular tremor move the actual bore.
	var lift := _breath * (0.0011 + 0.0065 * effort)
	var beat := _pulse * (0.00042 + 0.0017 * effort)
	var tremor := 0.00014 + 0.00052 * effort
	var pitch := lift + beat + tremor * sin(_time * 43.0)
	var yaw := -0.28 * lift + 0.35 * beat + tremor * (sin(_time * 34.0) + sin(_time * 3.8))
	return Basis.from_euler(Vector3(pitch, yaw, 0) * scale_factor)


func update_pose(camera: Camera3D, left: XRController3D, right: XRController3D, vr: bool, enabled: bool, bpm: float) -> void:
	# Use head yaw alone for body anchors so looking down doesn't move the hip.
	var body := Transform3D(Basis(Vector3.UP, camera.global_rotation.y), camera.global_position)
	if not drawn:
		global_transform = body * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.14, -0.39, 0.24))
		if enabled and vr and _grip(right):
			var hand := body.affine_inverse() * right.global_position
			drawn = hand.z > -0.04 and hand.distance_to(Vector3(0.19, -0.12, 0.14)) < 0.29
		if not drawn:
			return

	if vr:
		global_transform = right.global_transform
		if not enabled:
			supported = false
			_aim_valid = false
		if enabled:
			var previous := action
			_handle_left(body, left.global_position, _grip(left))
			if previous != action and left.get_is_active():
				var strength := 0.32 if action == Action.CHAMBERED else 0.18
				left.trigger_haptic_pulse("haptic", 110, strength, 0.035, 0)
			var stick := right.get_vector2("primary")
			if stick.length() > 0.7 and not _stick_held:
				_stick_held = true
				var previous_clicks := Vector2i(windage, elevation)
				if absf(stick.x) > absf(stick.y):
					adjust_sights(signi(roundi(stick.x)), 0)
				else:
					adjust_sights(0, signi(roundi(stick.y)))
				if previous_clicks != Vector2i(windage, elevation) and right.get_is_active():
					right.trigger_haptic_pulse("haptic", 180, 0.13, 0.018, 0)
			elif stick.length() < 0.35:
				_stick_held = false
		# Filter only the aiming orientation. Magazine and bolt use tracked hands directly.
		var orientation := global_basis.get_rotation_quaternion()
		if _aim_valid and action == Action.CHAMBERED:
			var rate := (17.0 if supported else 38.0) + 145.0 * _aim.angle_to(orientation)
			orientation = _aim.slerp(orientation, 1.0 - exp(-rate * _dt)).normalized()
		_aim = orientation
		_aim_valid = enabled and action == Action.CHAMBERED
		global_basis = Basis(_aim) * _sway(bpm, true)
	else:
		supported = _brace and enabled
		# Desktop cheek weld aligns the eye with the actual movable aperture.
		var alignment := Basis.looking_at(FRONT - _rear.position).inverse()
		var offset := Vector3.FORWARD * 0.22 - alignment * _rear.position
		var sight := Transform3D(alignment, offset)
		global_transform = camera.global_transform * Transform3D(_sway(bpm, false), Vector3.ZERO) * sight
	rotate_object_local(Vector3.UP, _slap_angle)


func _grip(controller: XRController3D) -> bool:
	return controller.get_float("grip") > 0.55 or controller.is_button_pressed("grip_click")


func _handle_left(body: Transform3D, hand: Vector3, grip: bool) -> void:
	var local := to_local(hand)
	var reach := 0.22 if supported else 0.16
	supported = false
	if not grip:
		_moving_bolt = false
		_bolt.position = BOLT + Vector3.BACK * (BOLT_TRAVEL if action == Action.OPEN else 0.0)
		if _carrying_mag:
			_carrying_mag = false
			_magazine.hide()
	elif action == Action.EMPTY:
		# Keep the magazine reachable above the mat for physically prone users.
		var hip := body * Vector3(-0.2, -0.62, 0)
		hip.y = maxf(hip.y, 0.10)
		if hand.distance_to(hip) < 0.31:
			_carrying_mag = true
		if _carrying_mag:
			_magazine.show()
			_magazine.global_position = hand
			if local.distance_to(MAG_WELL) < 0.13:
				_load()
		return
	elif ammo_in_mag > 0 and action != Action.CHAMBERED:
		if not _moving_bolt and local.distance_to(_bolt.position) < 0.135:
			_moving_bolt = true
			_bolt_start = local.z - (_bolt.position.z - BOLT.z)
		if _moving_bolt:
			var travel := clampf(local.z - _bolt_start, 0, BOLT_TRAVEL)
			_bolt.position.z = BOLT.z + travel
			if action != Action.OPEN and travel >= BOLT_TRAVEL - 0.005:
				_cycle()
				_bolt_start = local.z - BOLT_TRAVEL
			elif action == Action.OPEN and travel < 0.005:
				_cycle()
				_moving_bolt = false
			return

	# A second hand beneath the fore-end steadies pitch and yaw.
	if local.z < -0.18 and local.distance_to(Vector3(0, -0.025, -0.31)) < reach:
		var forward := hand - global_position + global_basis.y * 0.025
		if absf(forward.normalized().dot(Vector3.UP)) < 0.98:
			supported = true
			global_basis = Basis.looking_at(forward)


func hint(vr: bool) -> String:
	if not drawn:
		return "Right grip behind shoulder" if vr else "[G] Draw rifle"
	var warning := "Dry • " if _dry > 0 else ""
	if action == Action.EMPTY:
		if vr:
			return warning + ("Insert below receiver" if _carrying_mag else "Left grip at left hip for magazine")
		return warning + "[L] Load magazine"
	var prompt := ""
	if ammo_in_mag == 0:
		prompt = "Empty"
	elif action == Action.CHAMBERED:
		prompt = "Trigger • stick sights" if vr else "Click • arrow sights"
		if supported:
			prompt += " • steady"
		elif vr:
			prompt += " • support fore-end"
	elif action == Action.OPEN:
		prompt = "Push bolt forward" if vr else "[B] Close bolt"
	else:
		prompt = "Left grip on gold bolt • pull back" if vr else "[B] Pull bolt"
	return warning + "%s   W %+d  E %+d" % [prompt, windage, elevation]
