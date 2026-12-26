class_name BiathlonCourse
extends Node3D
## Procedural alpine biathlon stadium, oval ski track, 50m target bank, and wind flags.

const RANGE_DISTANCE := 50.0
const TARGET_COUNT := 5
const TARGET_SPACING := 0.85

var targets: Array[BiathlonTarget] = []
var wind_flags: Array[MeshInstance3D] = []
var _flag_base_pos: Array[Vector3] = []
var _time: float = 0.0


func _ready() -> void:
	_build_ground_and_track()
	_build_target_bank()
	_build_wind_flags()
	_build_arch()
	_build_alpine_scenery()


func update_wind(delta: float, wind: Vector3) -> void:
	_time += delta
	var speed := wind.length()
	var dir_x := clampf(wind.x / 6.0, -1.0, 1.0)
	for i in range(wind_flags.size()):
		var flag := wind_flags[i]
		var flutter := sin(_time * (3.0 + speed * 1.4) + float(i) * 1.3) * (0.06 + speed * 0.015)
		flag.rotation.y = lerpf(flag.rotation.y, dir_x * 0.75 + flutter, minf(delta * 5.0, 1.0))
		flag.rotation.z = lerpf(flag.rotation.z, -dir_x * 0.12 + flutter * 0.4, minf(delta * 5.0, 1.0))


func reset_targets(stance_standing: bool) -> void:
	var radius := 0.28 if stance_standing else 0.19
	for t in targets:
		t.set_stance_radius(radius)
		t.reset_target()


func get_hits_count() -> int:
	var hits := 0
	for t in targets:
		if t.is_hit:
			hits += 1
	return hits


func _build_ground_and_track() -> void:
	# Main snow ground plane with collision (layer 1)
	var ground_body := StaticBody3D.new()
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	var ground_col := CollisionShape3D.new()
	var ground_shape := BoxShape3D.new()
	ground_shape.size = Vector3(260.0, 1.0, 260.0)
	ground_col.shape = ground_shape
	ground_col.position = Vector3(0.0, -0.5, 0.0)
	ground_body.add_child(ground_col)

	var snow_mesh := MeshInstance3D.new()
	var snow_box := BoxMesh.new()
	snow_box.size = Vector3(260.0, 0.2, 260.0)
	snow_mesh.mesh = snow_box
	snow_mesh.position = Vector3(0.0, -0.1, 0.0)
	var snow_mat := StandardMaterial3D.new()
	snow_mat.albedo_color = Color(0.90, 0.94, 0.98)
	snow_mat.roughness = 0.85
	snow_mesh.material_override = snow_mat
	ground_body.add_child(snow_mesh)
	add_child(ground_body)

	# Groomed shooting mat at origin
	var mat_mesh := MeshInstance3D.new()
	var mat_box := BoxMesh.new()
	mat_box.size = Vector3(2.8, 0.03, 2.2)
	mat_mesh.mesh = mat_box
	mat_mesh.position = Vector3(0.0, 0.015, 0.0)
	var mat_mat := StandardMaterial3D.new()
	mat_mat.albedo_color = Color(0.14, 0.18, 0.22)
	mat_mat.roughness = 0.9
	mat_mesh.material_override = mat_mat
	add_child(mat_mesh)

	# Groomed blue-tinted ski corridor lines guiding forward/loop
	var lane_mat := StandardMaterial3D.new()
	lane_mat.albedo_color = Color(0.76, 0.85, 0.95)
	lane_mat.roughness = 0.8
	for side in [-1.0, 1.0]:
		var berm := MeshInstance3D.new()
		var berm_box := BoxMesh.new()
		berm_box.size = Vector3(0.45, 0.22, RANGE_DISTANCE + 8.0)
		berm.mesh = berm_box
		berm.position = Vector3(side * 4.2, 0.08, -RANGE_DISTANCE * 0.5)
		berm.material_override = lane_mat
		add_child(berm)


func _build_target_bank() -> void:
	var bank := Node3D.new()
	bank.name = "TargetBank"
	bank.position = Vector3(0.0, 1.35, -RANGE_DISTANCE)
	add_child(bank)

	# Snow backstop berm behind targets
	var berm := MeshInstance3D.new()
	var berm_box := BoxMesh.new()
	berm_box.size = Vector3(14.0, 4.2, 3.0)
	berm.mesh = berm_box
	berm.position = Vector3(0.0, 0.65, -2.5)
	var berm_mat := StandardMaterial3D.new()
	berm_mat.albedo_color = Color(0.84, 0.89, 0.95)
	berm_mat.roughness = 0.92
	berm.material_override = berm_mat
	bank.add_child(berm)

	# Target support rail
	var rail := MeshInstance3D.new()
	var rail_box := BoxMesh.new()
	rail_box.size = Vector3(float(TARGET_COUNT) * TARGET_SPACING + 0.8, 0.14, 0.18)
	rail.mesh = rail_box
	rail.position = Vector3(0.0, -0.45, -0.05)
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.22, 0.25, 0.30)
	rail.material_override = rail_mat
	bank.add_child(rail)

	targets.clear()
	var start_x := -0.5 * float(TARGET_COUNT - 1) * TARGET_SPACING
	for i in range(TARGET_COUNT):
		var target := BiathlonTarget.new()
		target.target_index = i
		target.position = Vector3(start_x + float(i) * TARGET_SPACING, 0.0, 0.0)
		bank.add_child(target)
		targets.append(target)


func _build_wind_flags() -> void:
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.28, 0.30, 0.34)
	var flag_mat := StandardMaterial3D.new()
	flag_mat.albedo_color = Color(0.92, 0.22, 0.16)
	flag_mat.roughness = 0.7

	for z_pos in [-16.0, -32.0, -45.0]:
		for side in [-3.4, 3.4]:
			var pole := MeshInstance3D.new()
			var pole_mesh := CylinderMesh.new()
			pole_mesh.top_radius = 0.03
			pole_mesh.bottom_radius = 0.04
			pole_mesh.height = 2.6
			pole.mesh = pole_mesh
			pole.position = Vector3(side, 1.3, z_pos)
			pole.material_override = pole_mat
			add_child(pole)

			var flag := MeshInstance3D.new()
			var flag_mesh := BoxMesh.new()
			flag_mesh.size = Vector3(0.85, 0.26, 0.02)
			flag.mesh = flag_mesh
			flag.position = Vector3(side + (0.42 if side < 0.0 else -0.42), 2.45, z_pos)
			flag.material_override = flag_mat
			add_child(flag)
			wind_flags.append(flag)
			_flag_base_pos.append(flag.position)


func _build_arch() -> void:
	var arch_mat := StandardMaterial3D.new()
	arch_mat.albedo_color = Color(0.10, 0.32, 0.62)
	arch_mat.roughness = 0.45

	for side in [-4.5, 4.5]:
		var post := MeshInstance3D.new()
		var post_mesh := BoxMesh.new()
		post_mesh.size = Vector3(0.45, 4.6, 0.45)
		post.mesh = post_mesh
		post.position = Vector3(side, 2.3, -6.5)
		post.material_override = arch_mat
		add_child(post)

	var banner := MeshInstance3D.new()
	var banner_mesh := BoxMesh.new()
	banner_mesh.size = Vector3(9.6, 0.85, 0.35)
	banner.mesh = banner_mesh
	banner.position = Vector3(0.0, 4.35, -6.5)
	banner.material_override = arch_mat
	add_child(banner)

	var banner_label := Label3D.new()
	banner_label.text = "BIATHLON VR  —  50M RANGE"
	banner_label.font_size = 48
	banner_label.pixel_size = 0.0085
	banner_label.modulate = Color(0.96, 0.98, 1.0)
	banner_label.position = Vector3(0.0, 4.35, -6.28)
	add_child(banner_label)


func _build_alpine_scenery() -> void:
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.30, 0.20, 0.12)
	var pine_mat := StandardMaterial3D.new()
	pine_mat.albedo_color = Color(0.10, 0.28, 0.17)
	var mtn_mat := StandardMaterial3D.new()
	mtn_mat.albedo_color = Color(0.68, 0.76, 0.86)
	mtn_mat.roughness = 0.95

	var rng := RandomNumberGenerator.new()
	rng.seed = 202612
	for _i in range(36):
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var x := side * rng.randf_range(9.5, 48.0)
		var z := rng.randf_range(-88.0, 28.0)
		var h := rng.randf_range(5.5, 11.0)

		var trunk := MeshInstance3D.new()
		var t_mesh := CylinderMesh.new()
		t_mesh.top_radius = 0.14
		t_mesh.bottom_radius = 0.22
		t_mesh.height = h * 0.35
		trunk.mesh = t_mesh
		trunk.position = Vector3(x, h * 0.175, z)
		trunk.material_override = trunk_mat
		add_child(trunk)

		var foliage := MeshInstance3D.new()
		var f_mesh := CylinderMesh.new()
		f_mesh.top_radius = 0.08
		f_mesh.bottom_radius = h * 0.24
		f_mesh.height = h * 0.78
		foliage.mesh = f_mesh
		foliage.position = Vector3(x, h * 0.58, z)
		foliage.material_override = pine_mat
		add_child(foliage)

	# Distant alpine peaks framing the range
	for i in range(9):
		var angle := lerpf(-1.05, 1.05, float(i) / 8.0)
		var dist := rng.randf_range(92.0, 128.0)
		var peak_h := rng.randf_range(26.0, 52.0)
		var peak := MeshInstance3D.new()
		var p_mesh := CylinderMesh.new()
		p_mesh.top_radius = 0.4
		p_mesh.bottom_radius = peak_h * 0.75
		p_mesh.height = peak_h
		p_mesh.radial_segments = 6
		peak.mesh = p_mesh
		peak.position = Vector3(sin(angle) * dist, peak_h * 0.45, -cos(angle) * dist)
		peak.material_override = mtn_mat
		add_child(peak)
