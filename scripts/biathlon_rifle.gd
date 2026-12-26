class_name BiathlonRifle
extends Node3D
## Procedural 3D biathlon .22 LR bolt-action rifle with diopter rear sight,
## front globe sight, bolt cycle animation, and muzzle flash.

signal fired(muzzle_pos: Vector3, direction: Vector3)

const MUZZLE_SPEED := 260.0  # Tuned .22 LR for crisp 50m VR feedback (~0.19s flight)
const BOLT_CYCLE_TIME := 0.55

var ammo_in_mag: int = 5
var bolt_cooldown: float = 0.0
var _muzzle: Marker3D
var _bolt_handle: MeshInstance3D
var _flash: MeshInstance3D
var _flash_timer: float = 0.0
var _recoil_offset: float = 0.0
var _visual_root: Node3D


func _ready() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.32, 0.20, 0.12)
	wood_mat.roughness = 0.65

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.14, 0.16, 0.19)
	steel_mat.metallic = 0.85
	steel_mat.roughness = 0.30

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.86, 0.72, 0.28)
	brass_mat.metallic = 0.9
	brass_mat.roughness = 0.25

	# Wooden biathlon stock
	var stock := MeshInstance3D.new()
	var stock_mesh := BoxMesh.new()
	stock_mesh.size = Vector3(0.055, 0.095, 0.62)
	stock.mesh = stock_mesh
	stock.material_override = wood_mat
	stock.position = Vector3(0.0, -0.025, 0.05)
	_visual_root.add_child(stock)

	# Heavy target barrel
	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.011
	barrel_mesh.bottom_radius = 0.014
	barrel_mesh.height = 0.58
	barrel.mesh = barrel_mesh
	barrel.rotation.x = PI * 0.5
	barrel.position = Vector3(0.0, 0.035, -0.34)
	barrel.material_override = steel_mat
	_visual_root.add_child(barrel)

	# Rear diopter peep sight
	var rear_sight := MeshInstance3D.new()
	var rear_mesh := TorusMesh.new()
	rear_mesh.inner_radius = 0.009
	rear_mesh.outer_radius = 0.018
	rear_sight.mesh = rear_mesh
	rear_sight.rotation.x = PI * 0.5
	rear_sight.position = Vector3(0.0, 0.068, 0.04)
	rear_sight.material_override = steel_mat
	_visual_root.add_child(rear_sight)

	# Front globe sight hood
	var front_sight := MeshInstance3D.new()
	var front_mesh := TorusMesh.new()
	front_mesh.inner_radius = 0.008
	front_mesh.outer_radius = 0.014
	front_sight.mesh = front_mesh
	front_sight.rotation.x = PI * 0.5
	front_sight.position = Vector3(0.0, 0.068, -0.60)
	front_sight.material_override = brass_mat
	_visual_root.add_child(front_sight)

	# Bolt handle
	_bolt_handle = MeshInstance3D.new()
	var bolt_mesh := CylinderMesh.new()
	bolt_mesh.top_radius = 0.007
	bolt_mesh.bottom_radius = 0.007
	bolt_mesh.height = 0.055
	_bolt_handle.mesh = bolt_mesh
	_bolt_handle.rotation.z = PI * 0.5
	_bolt_handle.position = Vector3(0.036, 0.035, -0.02)
	_bolt_handle.material_override = steel_mat
	_visual_root.add_child(_bolt_handle)

	# Muzzle marker
	_muzzle = Marker3D.new()
	_muzzle.position = Vector3(0.0, 0.035, -0.64)
	_visual_root.add_child(_muzzle)

	# Muzzle flash
	_flash = MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.045
	flash_mesh.height = 0.09
	_flash.mesh = flash_mesh
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1.0, 0.85, 0.4)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.72, 0.2)
	flash_mat.emission_energy_multiplier = 4.0
	_flash.material_override = flash_mat
	_flash.position = Vector3(0.0, 0.035, -0.68)
	_flash.visible = false
	_visual_root.add_child(_flash)


func _process(delta: float) -> void:
	if bolt_cooldown > 0.0:
		bolt_cooldown = maxf(bolt_cooldown - delta, 0.0)
		var phase := 1.0 - (bolt_cooldown / BOLT_CYCLE_TIME)
		if _bolt_handle:
			_bolt_handle.position.z = -0.02 + sin(phase * PI) * 0.055
			_bolt_handle.rotation.z = PI * 0.5 - sin(phase * PI) * 0.65
	elif _bolt_handle:
		_bolt_handle.position.z = -0.02
		_bolt_handle.rotation.z = PI * 0.5

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash:
			_flash.visible = false

	if _recoil_offset > 0.0005:
		_recoil_offset = lerpf(_recoil_offset, 0.0, minf(delta * 14.0, 1.0))
		_visual_root.position.z = _recoil_offset
		_visual_root.rotation.x = _recoil_offset * 1.4
	else:
		_visual_root.position.z = 0.0
		_visual_root.rotation.x = 0.0


func reload_mag(rounds: int = 5) -> void:
	ammo_in_mag = rounds
	bolt_cooldown = 0.0


func can_fire() -> bool:
	return ammo_in_mag > 0 and bolt_cooldown <= 0.0


func try_fire(aim_basis_override: Basis = Basis.IDENTITY, use_override: bool = false) -> bool:
	if not can_fire():
		return false
	ammo_in_mag -= 1
	bolt_cooldown = BOLT_CYCLE_TIME
	_recoil_offset = 0.032
	if _flash:
		_flash.visible = true
		_flash_timer = 0.055

	var dir := (-aim_basis_override.z).normalized() if use_override else (-_muzzle.global_basis.z).normalized()
	fired.emit(_muzzle.global_position, dir)
	return true
