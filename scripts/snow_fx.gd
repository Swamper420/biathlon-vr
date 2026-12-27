extends Node3D
## Ski spray, pole plants and tracks in the snow for every racer. Two pooled
## draws in world space. The GPU ages each instance, so only new ones cost time.
const FLAKES := 840
const FLAKES_PERF := 320
const TRACKS := 3000
const TRACKS_PERF := 900
const REACH := 48.0
const REACH_PERF := 30.0
const GROOVE := .05

var _powder: MultiMesh
var _grooves: MultiMesh
var _powder_node: MultiMeshInstance3D
var _groove_node: MultiMeshInstance3D
var _powder_material: ShaderMaterial
var _groove_material: ShaderMaterial
var _clock := 0.0
var _flake := 0
var _flakes := 0
var _track := 0
var _tracks := 0
var _max_flakes := FLAKES
var _max_tracks := TRACKS
var _last_birth := -9.0
var _strokes := 0.0
var _dice := RandomNumberGenerator.new()
# Per racer: spray owed by each ski, where its groove began and plants seen.
var _marks := {}


class Mark:
	var owed := PackedFloat32Array([0, 0])
	var cutting: Array[bool] = [false, false]
	var press := PackedFloat32Array([0, 0])
	var from := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	var plants := 0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_dice.seed = 9021
	var quad := QuadMesh.new()
	_powder_material = ShaderMaterial.new()
	_powder_material.shader = preload("res://scripts/snow_powder.gdshader")
	quad.material = _powder_material
	_powder_node = _pool(quad, FLAKES)
	_powder = _powder_node.multimesh
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	_groove_material = ShaderMaterial.new()
	_groove_material.shader = preload("res://scripts/snow_track.gdshader")
	_groove_material.render_priority = -2
	plane.material = _groove_material
	_groove_node = _pool(plane, TRACKS)
	_grooves = _groove_node.multimesh
	clear()


func _pool(mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = count
	# Transforms carry flight data, so the engine cannot derive bounds from them.
	node.custom_aabb = AABB(Vector3(-170, -5, -170), Vector3(340, 40, 340))
	add_child(node)
	return node


func clear() -> void:
	_marks.clear()
	_clock = 0
	_flake = 0
	_flakes = 0
	_track = 0
	_tracks = 0
	_last_birth = -9
	_strokes = 0
	_powder.visible_instance_count = 0
	_powder_node.visible = false
	_grooves.visible_instance_count = 0
	_groove_node.visible = false


## racers: id -> snapshot dictionary, views: id -> racer_view.gd
func tick(delta: float, _racers: Dictionary, views: Dictionary, local_id: int, _local_speed: float) -> void:
	_clock += delta
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else Vector3.ZERO
	var high := GameSettings.value("quality") > 0
	var rich := 1.0 if high else .4
	var reach_sq := (REACH * REACH) if high else (REACH_PERF * REACH_PERF)
	_max_flakes = FLAKES if high else FLAKES_PERF
	_max_tracks = TRACKS if high else TRACKS_PERF
	if _flakes > _max_flakes:
		_flakes = _max_flakes
		_flake = _flake % _max_flakes
		_powder.visible_instance_count = _flakes
	if _tracks > _max_tracks:
		_tracks = _max_tracks
		_track = _track % _max_tracks
		_grooves.visible_instance_count = _tracks
	for id: int in views:
		var view: Node3D = views[id]
		if not view.visible:
			continue
		if not _marks.has(id):
			_marks[id] = Mark.new()
		var mark: Mark = _marks[id]
		var local := id == local_id
		if local and _strokes > 0:
			view.stroke()
			_poke_local(view, eye, _strokes)
			_strokes = 0
		var close: bool = view.body.position.distance_squared_to(eye) < reach_sq
		for i in 2:
			_cut(view, mark, i, close)
			if close and view.speed > 1.4:
				_spray(view, mark, i, delta, rich, local)
		if view.plants != mark.plants:
			mark.plants = view.plants
			if close:
				for i in 2:
					_puff(view.plant_spots[i], minf(1, .38 + view.speed * .085), 4 if high else 2)
	_powder_node.visible = _flakes > 0 and _clock < _last_birth + 1.25
	if _powder_node.visible:
		_powder_material.set_shader_parameter("clock", _clock)
		_powder_material.set_shader_parameter("head", eye)
	_groove_node.visible = _tracks > 0
	if _groove_node.visible:
		_groove_material.set_shader_parameter("clock", _clock)


## The local skier completed a poling stroke.
func plant(strength: float) -> void:
	_strokes = maxf(strength, .1)


## Puffs stay where the real or desktop tips meet the snow, out beside the skier.
func _poke_local(view: Node3D, eye: Vector3, strength: float) -> void:
	for i in 2:
		var tip: Vector3 = view.pole(i) * Vector3(0, -1.4, 0)
		var ground: float = view.body.position.y
		if tip.y < ground + .5 and Vector2(tip.x - eye.x, tip.z - eye.z).length() < 2.2:
			_puff(Vector3(tip.x, ground + .02, tip.z), clampf(strength * .24, .22, .85), 4)


func _puff(at: Vector3, force: float, count: int) -> void:
	for i in count:
		var drift := Vector3(_dice.randf_range(-.65, .65), _dice.randf_range(.38, 1.2), _dice.randf_range(-.65, .65)) * force
		if i == count - 1 and count >= 3:
			# Crisp airborne snow crystal fleck kicked up by the pole basket.
			_emit(at + Vector3.UP * .04, drift * 1.65, _dice.randf_range(.35, .65), _dice.randf_range(.022, .042), .92, 2.2)
		else:
			_emit(at + Vector3.UP * .03, drift, _dice.randf_range(.35, .68), _dice.randf_range(.11, .23) * (.6 + .52 * force), .48, .48)


func _spray(view: Node3D, mark: Mark, i: int, delta: float, rich: float, local: bool) -> void:
	var load: float = view.ski_load[i]
	if load <= 0:
		return
	var speed: float = view.speed
	var edge: float = view.ski_edge[i]
	var bite := clampf(absf(edge) * 2.5, 0, 1)
	mark.owed[i] += delta * speed * load * (2.2 + 21.0 * bite) * rich
	var count := mini(int(mark.owed[i]), 7)
	mark.owed[i] = fmod(mark.owed[i], 1.0)
	if count == 0:
		return
	var ski: Transform3D = view.ski_pose[i]
	var outward := ski.basis.x * signf(edge)
	for n in count:
		# Our own spray leaves the tails, well behind and below the headset.
		var along := _dice.randf_range(.35, .82) if local else _dice.randf_range(-.3, .82)
		var at := ski * Vector3(0, .0, along) + outward * .025
		var toss := outward * (.35 + 1.75 * bite) * _dice.randf_range(.5, 1.25) - ski.basis.z * speed * _dice.randf_range(.08, .28)
		toss.y += (.42 + 1.85 * bite) * _dice.randf_range(.5, 1.2) * (.52 if local else 1.0)
		var kind := n % 3
		if kind == 0:
			# Billowing alpine carving mist plume.
			_emit(at, toss * .78, _dice.randf_range(.55, 1.15), _dice.randf_range(.12, .26) * (.62 + .85 * bite), .32 + .46 * bite, .32)
		elif kind == 1:
			# Crisp heavy snow crystals arcing cleanly out of the carved groove.
			_emit(at, toss * 1.85, _dice.randf_range(.32, .60), _dice.randf_range(.022, .048), .96, 2.5)
		else:
			# Fine lingering airborne snow dust drifting lazily in the ski wake.
			var drift := toss * .45 + Vector3(_dice.randf_range(-.35, .35), _dice.randf_range(.18, .55), _dice.randf_range(-.35, .35))
			_emit(at + Vector3.UP * .04, drift, _dice.randf_range(.75, 1.25), _dice.randf_range(.035, .075), .55 + .25 * bite, .18)


func _emit(at: Vector3, velocity: Vector3, life: float, size: float, opacity: float, fall: float) -> void:
	_powder.set_instance_transform(_flake, Transform3D(velocity, Vector3(_clock, life, size), Vector3(fall, _dice.randf(), opacity), at))
	_flake = (_flake + 1) % _max_flakes
	if _flakes < _max_flakes:
		_flakes += 1
		_powder.visible_instance_count = _flakes
	_last_birth = _clock


## Extend the groove behind a loaded ski, and end it cleanly when it lifts.
func _cut(view: Node3D, mark: Mark, i: int, close: bool) -> void:
	var ski: Transform3D = view.ski_pose[i]
	var here := ski.origin
	here.y += .008 - .02 * absf(ski.basis.x.y)
	var down: bool = close and view.on_snow and view.ski_load[i] > 0
	if not mark.cutting[i]:
		if down:
			mark.cutting[i] = true
			mark.press[i] = 0.0
			mark.from[i] = here
		return
	var from := mark.from[i]
	var span := from.distance_squared_to(here)
	if down and span < .64:
		return
	mark.from[i] = here
	mark.cutting[i] = down
	# A gap this long is a teleport or a stale record, not a glide.
	if span < .02 or span > 9:
		return
	var run := here - from
	var across := Vector3(-run.z, 0, run.x).normalized() * (GROOVE + .02 * clampf(absf(view.ski_edge[i]) * 2, 0, 1))
	var before := mark.press[i]
	mark.press[i] = 1.0 * sqrt(view.ski_load[i]) if down else 0.0
	_grooves.set_instance_transform(_track, Transform3D(across, Vector3(_clock, before, mark.press[i]), run, (from + here) * .5))
	_track = (_track + 1) % _max_tracks
	if _tracks < _max_tracks:
		_tracks += 1
		_grooves.visible_instance_count = _tracks
