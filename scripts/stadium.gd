extends Node3D
## Grandstands, Tyrolean timing chalet, spectators, floodlights and trackside dressing.
## Child of the course.
const Builder := preload("res://scripts/stadium_builder.gd")
const NAVY := Builder.NAVY
const BLUE := Builder.BLUE
const SNOW := Builder.SNOW
const ORANGE := Builder.ORANGE
const PALE := Color("c4c8ca")
const STEEL := Color("c3d3e2")
const TIMBER := Color("7a442d")
const DARK_TIMBER := Color("3d251d")
const STONE := Color("5b687d")
const PLASTER := Color("e5ddd0")
const SHUTTER := Color("1f5a4c")

## Fan colors: [coat, coat, accent]. Every block of seats supports one team.
const CLUBS := [
	["2f4d7a", "26303f", "c9a63c"], ["8f2c28", "4a2024", "cfd2d4"], ["2f5c4a", "33403a", "c08a45"],
	["4d4a5e", "2c2b36", "a9b6b4"], ["a8762f", "6b5a34", "2a3c66"], ["6f2a3c", "b9b6b4", "8f2f3a"],
	["2b323d", "7d858d", "b5633a"],
]
const SPONSORS := ["SKARNFELL", "BRELVIK TIMING", "ISKAVLE", "TUNDREL WAX"]
const PODIUM := Vector3(20, 0, 16.9)
const BOOTH := Vector3(-17, 0, 20.6)
const SCREEN := Vector2i(640, 400)
const CELEBRATION := {"start": Vector2(.62, 1.5), "hit": Vector2(.42, .12), "clean": Vector2(1.15, 2.6),
	"lap": Vector2(.8, 1.6), "finish": Vector2(1.2, 6), "record": Vector2(1.45, 11)}

var _course: BiathlonCourse
var _rng := RandomNumberGenerator.new()
var _crowd := ShaderMaterial.new()
var _cloth := ShaderMaterial.new()
var _trees: Array[Vector3] = []
var _batches: Array[MultiMesh] = []
var _cheer := 0.0
var _hold := 0.0
var _shown := 0.0
var _wave := 0.0
var _sag := 0.0
var _runner := Vector3.ZERO
var _pace := 0.0
var _flutter := 0.0
var _clock := ShaderMaterial.new()
var _page := SubViewport.new()
var _canvas := Control.new()
var _panel := MeshInstance3D.new()
var _rows: Array = []


func build(course: BiathlonCourse) -> void:
	_course = course
	_rng.seed = 2612
	_clear_sites()
	_crowd.shader = preload("res://scripts/stadium_crowd.gdshader")
	_cloth.shader = preload("res://scripts/stadium_cloth.gdshader")
	var kit := Builder.new()
	var shade := Builder.new()
	var seated := _spectator(6)
	var standing := _spectator(8)

	# Both flanks of the range face the shooters. Each side of the venue is a
	# separate batch, because no view contains all of them.
	for side in [-1, 1]:
		_populate(_stand(kit, Vector3(side * 19.4, 0, -6), side * -PI/2, 11.5, 5, true), seated)
		# Only these two are near enough to need shadows. Two slabs throw them.
		shade.box(Vector3(4.3, 1.8, 11.5), Vector3(side * 21.5, .9, -6), NAVY)
		shade.box(Vector3(5.1, .2, 12.3), Vector3(side * 21.5, 5.4, -6), NAVY)
	# Two blocks around the outside of the last bend into the stadium.
	var block: Array[Transform3D] = []
	for d: float in [318.5, 334]:
		var front := course.track_position(d, -9.2)
		var facing := course.track_direction(d).cross(Vector3.UP)
		block.append_array(_stand(kit, front, atan2(facing.x, facing.z), 11, 5, false))
	_populate(block, seated)
	# The main stand looks over the straight at the shooters and the targets.
	block = _stand(kit, Vector3(-27.2, 0, 17.8), PI, 13, 6, true)
	block.append_array(_stand(kit, Vector3(-6.8, 0, 17.8), PI, 13, 6, true))
	# Two open blocks count the penalty loops.
	block.append_array(_stand(kit, Vector3(13.2, 0, 33), PI, 11, 5, false))
	block.append_array(_stand(kit, Vector3(26.8, 0, 33), PI, 11, 5, false))
	_populate(block, seated)
	_populate(_finish_fans(kit), standing)
	_populate(_lap_fans(), standing)

	_booth(kit)
	_podium(kit)
	_masts(kit)
	_scoreboard_tower(kit)
	_finish_crown(kit)
	kit.commit(self, false)
	shade.commit(self, true).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_build_cloth()
	_build_clock()


## Remember the trees near the course, so that nobody has to stand inside a branch.
func _clear_sites() -> void:
	for tree: Vector4 in _course._scenery._trees:
		_trees.append(Vector3(tree.x, tree.y, tree.w * .8 + .4))


## One tiered alpine grandstand. Returns a standing place for every spectator, facing the field.
func _stand(kit: Builder, front: Vector3, yaw: float, width: float, rows: int, roofed: bool) -> Array[Transform3D]:
	var turn := Basis(Vector3.UP, yaw)
	var depth := rows * .85
	front.y = 0
	for x: float in [-.5, 0, .5]:
		for z in 3:
			front.y = maxf(front.y, _ground(front + turn * Vector3(x * width, 0, z * -.5 * depth)))
	var frame := Transform3D(turn, front)
	var spots: Array[Transform3D] = []
	for row in rows:
		var top := .5 + row * .44
		kit.box(Vector3(width, .44, .85), frame * Vector3(0, top - .22, -.425 - row*.85), Color("7f97b0") if row % 2 else Color("91a8bf"), turn)
		kit.box(Vector3(width, .07, .32), frame * Vector3(0, top + .33, -.74 - row*.85), BLUE if row % 2 else Color("1a86c9"), turn)
		kit.box(Vector3(width, .26, .06), frame * Vector3(0, top + .16, -.84 - row*.85), Color("0d3c68"), turn)
		var seats := int(width / .66)
		for seat in seats:
			if _rng.randf() < .2:
				continue
			var x := (seat + .5) * width / seats - width * .5 + _rng.randf_range(-.09, .09)
			var spot := Vector3(x, top, -.36 - row*.85 + _rng.randf_range(-.07, .07))
			spots.append(Transform3D(turn * Basis(Vector3.UP, PI + _rng.randf_range(-.3, .3)), frame * spot))
	var peak := .5 + rows * .44
	if front.y > .02:
		kit.box(Vector3(width + .25, front.y + .6, depth), frame * Vector3(0, -front.y*.5 - .3, -depth*.5), STONE, turn)
	# Dark cladding below the terrace, sponsor boards & crisp safety railing in front.
	kit.box(Vector3(width, .5, .1), frame * Vector3(0, .25, -.02), NAVY, turn)
	var boards := int(width / 3.4)
	for i in boards:
		var pos := frame * Vector3((i + .5) * width / boards - width * .5, .52, .1)
		var light := (i + rows) % 2 == 0
		kit.sign_board(SPONSORS[(i + rows + int(absf(front.x))) % SPONSORS.size()], Vector2(width / boards - .12, .8), pos,
			SNOW if light else BLUE, NAVY if light else SNOW, turn)
	# Timber side cheeks with chamfered handrails & rear protective barrier.
	for side in [-1, 1]:
		var x: float = side * (width * .5 + .06)
		var toe := frame * Vector3(x, 0, 0)
		var heel := frame * Vector3(x, 0, -depth)
		var rail := frame * Vector3(x, peak + .65, -depth)
		var lip := frame * Vector3(x, 1.08, 0)
		if side > 0:
			kit.quad(toe, heel, rail, lip, TIMBER)
		else:
			kit.quad(heel, toe, lip, rail, TIMBER)
		kit.cylinder(lip + Vector3.UP*.06, rail + Vector3.UP*.06, .055, .055, STEEL, 6)
		kit.beam(lip + Vector3.UP*.13, rail + Vector3.UP*.13, .05, SNOW)
	kit.box(Vector3(width + .2, peak + .6, .14), frame * Vector3(0, (peak + .6) * .5, -depth - .07), Color("23486b"), turn)
	kit.railing(frame * Vector3(-width * .5, peak + .55, -depth - .06), frame * Vector3(width * .5, peak + .55, -depth - .06), .45, 6, STEEL, DARK_TIMBER, true)
	if roofed:
		var pitch := turn * Basis(Vector3.RIGHT, .16)
		var high := peak + 2.85
		# Alpine timber-soffit & steel-truss cantilevered roof canopy with snow blanket & icicles.
		kit.box(Vector3(width + 1.0, .14, depth + 1.2), frame * Vector3(0, high - .05, -depth*.48), TIMBER, pitch)
		kit.box(Vector3(width + 1.05, .15, depth + 1.25), frame * Vector3(0, high + .06, -depth*.48), Color("2c4763"), pitch)
		kit.box(Vector3(width + 1.15, .26, depth + 1.35), frame * Vector3(0, high + .25, -depth*.48), SNOW, pitch)
		kit.box(Vector3(width + 1.05, .32, .10), frame * Vector3(0, high - .32, .56), ORANGE, turn)
		kit.box(Vector3(width + 1.05, .09, .12), frame * Vector3(0, high - .50, .56), PALE, turn)
		kit.icicle_row(frame * Vector3(-width * .52, high - .54, .56), frame * Vector3(width * .52, high - .54, .56), int(width * 1.1), 0.30)
		for i in 4:
			var x := (i / 3.0 - .5) * (width - .3)
			# Heavy steel rear columns + diagonal roof trusses.
			kit.cylinder(frame * Vector3(x, 0, -depth - .18), frame * Vector3(x, high + .28, -depth - .18), .10, .085, STEEL, 6)
			kit.cylinder(frame * Vector3(x, high - 1.05, -depth - .14), frame * Vector3(x, high - .16, -depth*.18), .060, .052, STEEL, 6)
			kit.cylinder(frame * Vector3(x, high - .30, -depth - .14), frame * Vector3(x, high - .50, .35), .050, .042, DARK_TIMBER, 5)
	return spots


## Fans on foot where the trail enters the stadium, and boards along the straight.
func _finish_fans(kit: Builder) -> Array[Transform3D]:
	var spots: Array[Transform3D] = []
	for d in range(337, 355):
		if d % 6 < 5:
			_join(spots, d + _rng.randf_range(-.2, .2), -8.7 - _rng.randf_range(-.2, .5))
		if d % 3 == 0:
			_join(spots, d + .5, -9.7)
	for d in range(330, 346):
		if d % 5 < 4:
			_join(spots, d + _rng.randf_range(-.2, .2), 8.8 + _rng.randf_range(-.2, .5))
	for d in range(336, 378, 4):
		var turn := Basis(Vector3.UP, atan2(-_course.track_direction(d).z, _course.track_direction(d).x))
		var foot := _beside(d + 1.5, 7.6).origin
		for x: float in [-1.7, 1.7]:
			kit.box(Vector3(.08, 1.12, .08), foot + turn.x * x + Vector3.UP*.5, NAVY, turn)
		var light := d % 8 > 0
		kit.sign_board(SPONSORS[d / 4 % SPONSORS.size()], Vector2(3.5, .66), foot + Vector3.UP*.66,
			SNOW if light else BLUE, NAVY if light else SNOW, turn * Basis(Vector3.UP, PI))
	return spots


## Small groups give the far side of the lap something to ski towards.
func _lap_fans() -> Array[Transform3D]:
	var spots: Array[Transform3D] = []
	for group: Vector2 in [Vector2(22, -8.6), Vector2(58, -9), Vector2(92, -9), Vector2(112, -9), Vector2(150, 8.9),
			Vector2(196, 8.9), Vector2(234, -9), Vector2(262, -9), Vector2(290, 8.9)]:
		for i in 10:
			_join(spots, group.x + (i % 5) * .9 + _rng.randf_range(-.25, .25),
				group.y + signf(group.y) * (i / 5) * .95 + _rng.randf_range(-.15, .15))
	return spots


func _join(spots: Array[Transform3D], progress: float, lateral: float) -> void:
	var spot := _beside(progress, lateral)
	for tree in _trees:
		if absf(spot.origin.x - tree.x) < tree.z and absf(spot.origin.z - tree.y) < tree.z:
			return
	spots.append(spot)


func _beside(progress: float, lateral: float) -> Transform3D:
	var at := _course.track_position(progress, lateral)
	at.y = _ground(at)
	var inward := _course.track_direction(progress).cross(Vector3.UP) * -signf(lateral)
	return Transform3D(Basis(Vector3.UP, atan2(-inward.x, -inward.z) + _rng.randf_range(-.35, .35)), at)


## Height of the snow.
func _ground(at: Vector3) -> float:
	return _course._scenery.land.height(at.x, at.z)


## A spectator in a winter coat. UV.x names the body part and UV.y the arm for stadium_crowd.gdshader.
func _spectator(sides: int) -> ArrayMesh:
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plain := sides <= 6
	if plain:
		_tube(skin, Vector2(1, 0), 5, [Vector4(0, -.02, .15, .10), Vector4(0, .80, .19, .13)])
	for x: float in ([] if plain else [-.095, .095]):
		_tube(skin, Vector2(1, 0), 6, [Vector4(x, -.3, .070, .085), Vector4(x, .10, .066, .078), Vector4(x, .45, .074, .086), Vector4(x, .84, .098, .118)])
	# Coat: hem, waist, chest, and shoulders that slope into the collar.
	_tube(skin, Vector2(0, 0), sides, [Vector4(0, .66, .208, .158), Vector4(0, .98, .188, .146), Vector4(0, 1.24, .212, .152),
		Vector4(0, 1.38, .205, .132), Vector4(0, 1.455, .125, .098), Vector4(0, 1.50, .070, .075)])
	_tube(skin, Vector2(4, 0), sides, [Vector4(0, 1.43, .098, .098), Vector4(0, 1.475, .090, .094), Vector4(0, 1.51, .070, .076)])
	_tube(skin, Vector2(2, 0), sides, [Vector4(0, 1.49, .048, .055), Vector4(0, 1.53, .066, .082), Vector4(0, 1.60, .078, .096), Vector4(0, 1.67, .080, .098)])
	_tube(skin, Vector2(3, 0), sides, [Vector4(0, 1.645, .086, .103), Vector4(0, 1.70, .087, .104),
		Vector4(0, 1.755, .068, .082), Vector4(0, 1.785, .034, .040), Vector4(0, 1.792, .004, .004)])
	for side in [-1, 1]:
		_tube(skin, Vector2(0, side), 5, [Vector4(side*.25, .86, .038, .044), Vector4(side*.245, 1.10, .050, .056),
			Vector4(side*.225, 1.34, .062, .072), Vector4(side*.175, 1.42, .040, .050)])
		if not plain:
			_tube(skin, Vector2(1, side), 5, [Vector4(side*.25, .74, .018, .024), Vector4(side*.25, .79, .036, .044), Vector4(side*.25, .87, .032, .038)])
	# Everyone carries both props. The shader folds away the ones not in use.
	_tube(skin, Vector2(5, 1), 3, [Vector4(.235, .10, .008, .008), Vector4(.235, .8, .008, .008)])
	var strips := 2 if plain else 3
	var fly := .42 / strips
	for face: bool in [false, true]:
		for i in strips:
			var x := .240 + i * fly
			var corners: Array[Vector3] = [Vector3(x, .11, 0), Vector3(x + fly, .11, 0), Vector3(x + fly, .39, 0), Vector3(x, .39, 0)]
			for k: int in ([0, 1, 2, 0, 2, 3] if face else [0, 2, 1, 0, 3, 2]):
				skin.set_uv(Vector2(6.3 if i % 2 else 6.0, 1))
				skin.set_normal(Vector3(0, .5, .86 if face else -.86))
				skin.add_vertex(corners[k])
	if not plain:
		_tube(skin, Vector2(7, 1), 5, [Vector4(.235, .62, .045, .038), Vector4(.235, .72, .026, .022), Vector4(.235, .73, .004, .004)])
	skin.index()
	var mesh := skin.commit()
	mesh.surface_set_material(0, _crowd)
	return mesh


## Loft of elliptical rings given as x, y, radius x and radius z, bottom up, with smooth normals.
func _tube(skin: SurfaceTool, part: Vector2, sides: int, rings: Array[Vector4]) -> void:
	skin.set_uv(part)
	var scale := 1.0 / lerpf(cos(PI / sides), 1.0, .5)
	var corner := func(r: int, i: int) -> void:
		var a := TAU * i / sides
		var ring := rings[r]
		var low := rings[maxi(r - 1, 0)]
		var high := rings[mini(r + 1, rings.size() - 1)]
		var lean := (low.z + low.w - high.z - high.w) * .5 / maxf(high.y - low.y, .001)
		skin.set_normal(Vector3(sin(a) / ring.z, 0, cos(a) / ring.w).normalized() + Vector3.UP * lean)
		skin.add_vertex(Vector3(ring.x + sin(a) * ring.z * scale, ring.y, cos(a) * ring.w * scale))
	for r in rings.size() - 1:
		for i in sides:
			for k: Vector2i in [Vector2i(r, i), Vector2i(r + 1, i + 1), Vector2i(r, i + 1), Vector2i(r, i), Vector2i(r + 1, i), Vector2i(r + 1, i + 1)]:
				corner.call(k.x, k.y)


func _populate(spots: Array[Transform3D], mesh: Mesh) -> void:
	var order := range(spots.size())
	for i in range(order.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var swap: int = order[i]
		order[i] = order[j]
		order[j] = swap
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = spots.size()
	for slot in spots.size():
		var i: int = order[slot]
		var club: Array = CLUBS[(i / 6 + i / 29 * 3) % CLUBS.size()] if _rng.randf() < .72 else CLUBS[_rng.randi() % CLUBS.size()]
		var coat := Color(club[_rng.randi() % 2]).srgb_to_linear() * _rng.randf_range(.45, 1.0)
		if _rng.randf() < .55:
			# Most people own a dark coat.
			coat = Color(["24272c", "2b2f3a", "3a3632", "1c1d20", "4a4d50"][_rng.randi() % 5]).srgb_to_linear() * _rng.randf_range(.8, 1.3)
		var accent := Color(club[2]).srgb_to_linear()
		var prop := _rng.randf()
		var held := 1 if prop < .07 else (2 if prop < .12 else 0)
		var tall := _rng.randf_range(.88, 1.07)
		batch.set_instance_transform(slot, spots[i] * Transform3D(Basis.from_scale(Vector3(_rng.randf_range(.94, 1.12), tall, 1)), Vector3.ZERO))
		batch.set_instance_color(slot, Color(coat.r, coat.g, coat.b, _rng.randf()))
		batch.set_instance_custom_data(slot, Color(accent.r, accent.g, accent.b, held))
	_batches.append(batch)
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 1
	add_child(node)


## Gorgeous multi-story Tyrolean Alpine Timing House / Commentary Chalet between the main stands.
func _booth(kit: Builder) -> void:
	var p := BOOTH
	var turn := Basis(Vector3.UP, PI)

	# Heavy stone-masonry foundation plinth + chamfered base ledge.
	kit.beveled_box(Vector3(7.0, 1.35, 5.0), p + Vector3.UP * 0.68, STONE, Basis.IDENTITY, .14)
	kit.beveled_box(Vector3(7.2, 0.16, 5.2), p + Vector3.UP * 1.38, Color("76859b"), Basis.IDENTITY, .06)
	# Lower Tyrolean lime-plaster & navy timing-control floor.
	kit.beveled_box(Vector3(6.8, 1.95, 4.8), p + Vector3.UP * 2.35, NAVY, Basis.IDENTITY, .12)
	# Upper warm spruce timber-framed broadcast story with horizontal log trim.
	kit.beveled_box(Vector3(7.2, 2.55, 5.2), p + Vector3.UP * 4.55, TIMBER, Basis.IDENTITY, .12)
	for y_log: float in [3.45, 4.10, 4.75, 5.40]:
		kit.box(Vector3(7.34, 0.09, 5.34), p + Vector3.UP * y_log, DARK_TIMBER)
	# Corner dark-timber structural pilasters.
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			kit.box(Vector3(0.28, 5.75, 0.28), p + Vector3(sx * 3.55, 2.95, sz * 2.55), DARK_TIMBER)

	# Carved wraparound wooden viewing balcony on the front (facing the range at -Z).
	kit.beveled_box(Vector3(7.8, 0.22, 6.2), p + Vector3(0, 3.28, -.45), DARK_TIMBER, Basis.IDENTITY, .06)
	kit.railing(p + Vector3(-3.75, 3.38, -3.45), p + Vector3(3.75, 3.38, -3.45), 0.92, 10, DARK_TIMBER, TIMBER, true)
	for side in [-1, 1]:
		kit.railing(p + Vector3(side * 3.75, 3.38, -3.45), p + Vector3(side * 3.75, 3.38, -2.55), 0.92, 2, DARK_TIMBER, TIMBER, true)
		kit.beam(p + Vector3(side * 3.45, 2.55, -2.45), p + Vector3(side * 3.72, 3.25, -3.35), 0.12, DARK_TIMBER)
		# Gable triangular timber infill on the left/right walls.
		var gx: float = side * 3.60
		kit.tri(
			p + Vector3(gx, 5.82, 2.60 * side),
			p + Vector3(gx, 5.82, -2.60 * side),
			p + Vector3(gx, 7.65, 0.0),
			TIMBER
		)

	# Deep overhanging pitched Tyrolean gable roof with exposed rafters, snow blanket & icicles!
	kit.pitched_roof(p + Vector3(0, 5.80, -0.15), 8.6, 3.65, 1.95, DARK_TIMBER, Color("2a425a"), Basis.IDENTITY, true)

	# Panoramic warm-glowing broadcast booth windows on the front (-Z) & mullioned shuttered windows on flanks.
	for i in 4:
		var win_pos := p + Vector3((i - 1.5) * 1.64, 4.60, -2.62)
		kit.mullioned_window(win_pos, Vector2(1.36, 1.24), DARK_TIMBER, Color("ffbf64"), SHUTTER, turn, false)
	for side in [-1, 1]:
		var flank_rot := Basis(Vector3.UP, side * PI * 0.5)
		kit.mullioned_window(p + Vector3(side * 3.62, 4.55, 0.0), Vector2(1.45, 1.25), DARK_TIMBER, Color("ffbf64"), SHUTTER, flank_rot, true)
		kit.mullioned_window(p + Vector3(side * 3.42, 2.25, 0.0), Vector2(1.25, 1.05), DARK_TIMBER, Color("ffbf64"), SHUTTER, flank_rot, true)

	# Illuminated venue signage on the lower front facade.
	kit.glow = Vector2(1, 0)
	kit.text("SKARNFELL", p + Vector3(0, 2.45, -2.46), .95, SNOW, turn)
	kit.text("RACE CONTROL", p + Vector3(0, 1.65, -2.46), .50, PALE, turn)
	kit.glow = Vector2.ZERO

	# Alpine stone-clad chimney + sleek steel broadcast timing truss mast.
	kit.beveled_box(Vector3(0.95, 2.95, 0.95), p + Vector3(2.4, 7.2, 1.2), STONE, Basis.IDENTITY, .06)
	kit.box(Vector3(1.14, 0.16, 1.14), p + Vector3(2.4, 8.70, 1.2), DARK_TIMBER)
	kit.box(Vector3(1.12, 0.22, 1.12), p + Vector3(2.4, 8.88, 1.2), SNOW)
	kit.truss(p + Vector3(-1.8, 7.5, .4), p + Vector3(-1.8, 11.4, .4), .36, 5, STEEL)


func _podium(kit: Builder) -> void:
	var p := PODIUM
	var turn := Basis(Vector3.UP, PI)
	# Stone & timber championship stage platform.
	kit.beveled_box(Vector3(6.8, .22, 4.1), p + Vector3(0, .09, .3), STONE, Basis.IDENTITY, .14)
	kit.beveled_box(Vector3(6.5, .08, 3.8), p + Vector3(0, .21, .3), Color("9fb7ce"), Basis.IDENTITY, .08)
	# From behind the mats the winner stands in the middle, second on the left.
	for step: Array in [[0.0, .86, "1", TIMBER], [1.38, .58, "2", TIMBER], [-1.38, .40, "3", TIMBER]]:
		var at := p + Vector3(step[0], step[1]*.5 + .22, 0)
		kit.beveled_box(Vector3(1.32, step[1], 1.18), at, PLASTER, Basis.IDENTITY, .06)
		kit.beveled_box(Vector3(1.36, .09, 1.22), at + Vector3.UP*step[1]*.5, step[3], Basis.IDENTITY, .03)
		kit.text(step[2], at + Vector3(0, -.02, -.60), .52, NAVY, turn)
	# Backdrop wall in a timber frame.
	kit.beveled_box(Vector3(6.4, 2.65, .18), p + Vector3(0, 1.72, 1.65), NAVY, Basis.IDENTITY, .07)
	for side in [-1, 1]:
		kit.beveled_box(Vector3(0.24, 2.85, 0.28), p + Vector3(side * 3.15, 1.70, 1.65), TIMBER, Basis.IDENTITY, .04)
	for i in 4:
		var side := -1 if i % 2 else 1
		kit.text(SPONSORS[i], p + Vector3(side*1.48, 1.42 + i / 2*.95, 1.54), .34 if i % 3 else .50, PALE if i % 3 else SNOW, turn)
	for side in [-1, 1]:
		kit.cylinder(p + Vector3(side*2.65, 1.65, 1.75), p + Vector3(side*2.65, 0, 2.75), .055, .068, STEEL, 6)


## Sculpted Start/Finish Gantry Arch with chamfered alpine pillars, laminated-timber & steel
## parabolic arch ribs, overhead timing bar trim, and snow-draped crest.
func _finish_crown(kit: Builder) -> void:
	var rot := Basis(Vector3.UP, PI * 0.5)
	var base := BiathlonCourse.START
	# Chamfered stone-and-timber reinforcement plinths at the arch feet.
	for side in [-1, 1]:
		var foot := base + Vector3(0, 0, side * 5.75)
		kit.beveled_box(Vector3(0.85, 1.15, 0.85), foot + Vector3.UP * 0.55, STONE, Basis.IDENTITY, .10)
		kit.beveled_box(Vector3(0.62, 5.45, 0.62), foot + Vector3.UP * 3.85, DARK_TIMBER, Basis.IDENTITY, .08)
		kit.box(Vector3(0.74, 0.12, 0.74), foot + Vector3.UP * 6.68, SNOW)
	# Layered parabolic laminated-timber, steel and snow-crest arch ribs.
	kit.arch(base + Vector3(0, 6.72, 0), 11.4, 1.55, 0.24, TIMBER, rot, 14)
	kit.arch(base + Vector3(0, 6.94, 0), 11.5, 1.58, 0.16, SNOW, rot, 14)
	# Radial steel truss struts linking the lower gantry beam to the parabolic crown.
	for i in range(-4, 5):
		var z_off := i * 1.15
		var t := (z_off / 5.7)
		var arch_y := 6.72 + 1.55 * (1.0 - t * t)
		kit.cylinder(base + Vector3(0, 6.55, z_off), base + Vector3(0, arch_y, z_off), 0.036, 0.032, STEEL, 5)


## Tall stadium floodlight towers with stone footings, lattice truss masts,
## maintenance catwalk platform, and hooded multi-lamp floodlight arrays.
func _masts(kit: Builder) -> void:
	for mast: Array in [[Vector3(25.2, 0, 1), Vector3(-6, 0, -14)], [Vector3(-18.7, 0, 1.6), Vector3(6, 0, -14)],
			[Vector3(18.8, 0, -46.5), Vector3(2, 0, -24)], [Vector3(-18.8, 0, -46.5), Vector3(-2, 0, -24)],
			[Vector3(20, 0, 35), Vector3(20, 0, 15)], [Vector3(-36.5, 0, 19.5), Vector3(-14, 0, 8)]]:
		var foot: Vector3 = mast[0]
		var top := foot + Vector3.UP * 12.6
		kit.beveled_box(Vector3(1.15, .65, 1.15), foot + Vector3.UP * .30, STONE, Basis.IDENTITY, .10)
		kit.truss(foot + Vector3.UP * .5, top, .46, 8, STEEL)
		var turn := Basis.looking_at(top - mast[1])
		# Cantilevered service catwalk below the lamp head.
		kit.box(Vector3(3.1, .10, .75), top - Vector3.UP * .95 - turn.z * .25, Color("3c5268"), turn)
		# Main floodlight frame + top snow hood.
		kit.beveled_box(Vector3(3.1, 1.65, .20), top, NAVY, turn, .06)
		kit.box(Vector3(3.2, .14, .34), top + turn.y * .86, SNOW, turn)
		# 8 individual hooded stadium lamps.
		for i in 4:
			for row in 2:
				var lamp_pos := top + turn * Vector3((i - 1.5) * .72, (row - .5) * .72, .12)
				kit.box(Vector3(.62, .62, .14), lamp_pos - turn.z * .04, DARK_TIMBER, turn)
				kit.glow = Vector2(0, 1)
				kit.box(Vector3(.52, .52, .08), lamp_pos + turn.z * .05, Color("fff3db"), turn)
				kit.glow = Vector2.ZERO


## Truss tower left of the range, angled to the mats. A painted event board
## fills it until there are results to show.
func _scoreboard_tower(kit: Builder) -> void:
	var frame := _scoreboard_frame()
	var turn := frame.basis
	for side in [-1, 1]:
		kit.beveled_box(Vector3(0.95, 0.65, 0.95), frame * Vector3(side * 4.1, -5.0, -.5), STONE, turn, .08)
		kit.truss(frame * Vector3(side*4.1, -5.1, -.5), frame * Vector3(side*4.1, 3.1, -.5), .52, 9, STEEL)
	kit.beveled_box(Vector3(8.8, 5.7, .45), frame * Vector3(0, 0, -.25), NAVY, turn, .12)
	kit.box(Vector3(9.1, .28, .85), frame * Vector3(0, 2.94, -.22), SNOW, turn)
	kit.icicle_row(frame * Vector3(-4.3, 2.78, .12), frame * Vector3(4.3, 2.78, .12), 10, 0.28)
	kit.box(Vector3(8.8, .12, .48), frame * Vector3(0, -2.80, -.25), PALE, turn)
	kit.glow = Vector2(1, 0)
	kit.text("SKARNFELL", frame * Vector3(0, 1.0, 0), 1.15, SNOW, turn)
	kit.text("WORLD SERIES", frame * Vector3(0, -.35, 0), .92, PALE, turn)
	kit.text("BRELVIK TIMING", frame * Vector3(0, -1.8, 0), .5, Color("8fb4d6"), turn)
	kit.glow = Vector2.ZERO

	_page.size = SCREEN
	_page.disable_3d = true
	_page.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_page)
	_page.add_child(_canvas)
	_canvas.draw.connect(_paint_scoreboard)
	var quad := QuadMesh.new()
	quad.size = Vector2(8.4, 5.25)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://scripts/stadium_screen.gdshader")
	paint.set_shader_parameter("page", _page.get_texture())
	quad.material = paint
	_panel.mesh = quad
	_panel.transform = frame * Transform3D(Basis.IDENTITY, Vector3(0, .05, .04))
	_panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_panel.visible = false
	add_child(_panel)


func _scoreboard_frame() -> Transform3D:
	var at := Vector3(-21.3, 5.1, -19)
	return Transform3D(Basis.looking_at((at - Vector3(2, 1.6, 4)) * Vector3(1, .5, 1)), at)


## Live results beside the range, same dictionaries as the HUD's results_rows.
## Cheap to call every frame: the page is painted only when a row changes.
func scoreboard(rows: Array) -> void:
	_panel.visible = not rows.is_empty()
	if rows == _rows:
		return
	_rows = rows.duplicate(true)
	_canvas.queue_redraw()
	_page.render_target_update_mode = SubViewport.UPDATE_ONCE


func _paint_scoreboard() -> void:
	var font := ThemeDB.fallback_font
	_canvas.draw_rect(Rect2(Vector2.ZERO, SCREEN), Color("0a1c30"))
	_canvas.draw_rect(Rect2(0, 0, SCREEN.x, 62), BLUE)
	_canvas.draw_rect(Rect2(0, 62, SCREEN.x, 5), PALE)
	_canvas.draw_string(font, Vector2(24, 46), "STANDINGS", HORIZONTAL_ALIGNMENT_LEFT, -1, 40)
	for i in mini(6, _rows.size()):
		var row: Dictionary = _rows[i]
		var y := 74 + i*54
		var local: bool = row.get("local", false)
		_canvas.draw_rect(Rect2(12, y, SCREEN.x - 24, 48), Color("17706f") if local else (Color("12304d") if i % 2 else Color("0f2740")))
		_canvas.draw_rect(Rect2(12, y, 12, 48), row.get("color", PALE))
		_canvas.draw_string(font, Vector2(38, y + 38), str(row.get("rank", i + 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, 38, PALE)
		_canvas.draw_string(font, Vector2(92, y + 38), str(row.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, 300, 36)
		var time := float(row.get("time", 0))
		var gap := float(row.get("gap", 0))
		var result := "racing"
		if time > 0:
			result = "+%.1f" % gap if gap > 0 else "%d:%04.1f" % [int(time / 60), fmod(time, 60)]
		_canvas.draw_string(font, Vector2(400, y + 38), result, HORIZONTAL_ALIGNMENT_RIGHT, 212, 36, SNOW if time > 0 else Color("7fa3c4"))


func _build_cloth() -> void:
	var sheet := BiathlonCourse.cloth_mesh(8, 3)
	sheet.surface_set_material(0, _cloth)
	var kit := Builder.new()
	# [upper hoist corner, width, height, mode, pattern, color, color]
	var flags: Array[Array] = []
	for i in 7:
		var club: Array = CLUBS[i]
		var pole := BOOTH + Vector3((i - 3)*4.6, 8.6, 3.2)
		if i != 3:
			flags.append([pole, 2.1, 1.3, 1, i % 4, club[0], club[2]])
			kit.cylinder(pole - Vector3.UP*8.6, pole + Vector3.UP*.15, .052, .034, STEEL, 6)
			kit.beveled_box(Vector3(.11, .11, .11), pole + Vector3.UP*.18, Color("8d6a3a"), Basis.IDENTITY, .03)
	for i in 3:
		var pole := PODIUM + Vector3((i - 1)*2.2, 5.6 + (.7 if i == 1 else 0.0), 2.2)
		flags.append([pole, 1.7, 1.05, 1, [1, 2, 0][i], CLUBS[[1, 0, 2][i]][0], CLUBS[[1, 0, 2][i]][2]])
		kit.cylinder(Vector3(pole.x, 0.0, pole.z), pole + Vector3.UP*.14, .048, .032, STEEL, 6)
		kit.beveled_box(Vector3(.10, .10, .10), pole + Vector3.UP*.16, Color("8d6a3a"), Basis.IDENTITY, .03)
	for i in 8:
		var side := -1 if i % 2 else 1
		var d: float = [24, 60, 94, 128, 168, 200, 246, 290][i]
		var foot := _beside(d + 2, side * -10.6).origin
		flags.append([foot + Vector3.UP*4.3, 1.9, 1.2, 1, (i + 1) % 4, CLUBS[i % 7][0], CLUBS[i % 7][2]])
		kit.cylinder(foot - Vector3.UP*.2, foot + Vector3.UP*4.42, .046, .030, STEEL, 6)
	for side in [-1, 1]:
		# Hanging banners dress the outside of the finish arch.
		flags.append([BiathlonCourse.START + Vector3(-.36, 4.9, side*6.35 - .42), .84, 3.9, 2, 4, "1a222d" if side > 0 else "2f4d7a", "c4c8ca"])
		kit.cylinder(BiathlonCourse.START + Vector3(0, 4.95, side*5.6), BiathlonCourse.START + Vector3(-.36, 4.95, side*6.8), .04, .035, STEEL, 6)
	kit.commit(self, false)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = sheet
	batch.instance_count = flags.size()
	for i in flags.size():
		var flag := flags[i]
		var basis := Basis(Vector3.UP, -PI/2 if flag[3] == 2 else 0.0) * Basis.from_scale(Vector3(flag[1], flag[2], 1))
		batch.set_instance_transform(i, Transform3D(basis, flag[0]))
		batch.set_instance_color(i, Color(flag[5]).srgb_to_linear())
		var other := Color(flag[6]).srgb_to_linear()
		batch.set_instance_custom_data(i, Color(other.r, other.g, other.b, flag[3]*10 + flag[4] + fmod(i*.37, .9)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 3
	add_child(node)


func _build_clock() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in [-1, 1]:
		var turn := Basis(Vector3.UP, face*PI/2)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			surface.set_uv(corner)
			surface.add_vertex(BiathlonCourse.START + Vector3(face*.185, 6.2, 0) + turn * Vector3((corner.x - .5)*3.5, (.5 - corner.y)*.9, 0))
	# A small one beside the start counts the athletes off, as at a real start gate.
	var gate := BiathlonCourse.START + Vector3(5.2, 1.32, -2.9)
	var toward := Basis(Vector3.UP, -PI/2 + .45)
	var kit := Builder.new()
	kit.box(Vector3(.92, .34, .10), gate - toward.z*.056, NAVY, toward)
	for side in [-1, 1]:
		var top: Vector3 = gate + toward.x*side*.28 - toward.z*.056
		kit.cylinder(Vector3(top.x, 0, top.z), top, .022, .022, STEEL, 6)
	kit.commit(self, false)
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		surface.set_uv(corner)
		surface.add_vertex(gate + toward * Vector3((corner.x - .5)*.86, (.5 - corner.y)*.26, 0))
	_clock.shader = preload("res://scripts/stadium_clock.gdshader")
	surface.set_material(_clock)
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Drives the clocks over the finish line and at the start. Before the start they count down.
func race_clock(seconds: float) -> void:
	_clock.set_shader_parameter("seconds", maxf(0, seconds))


func apply(preset: int, quality: int) -> void:
	for batch in _batches:
		batch.visible_instance_count = -1 if quality > 0 else batch.instance_count / 2
	var venue := Builder.material()
	# Lit rooms only show once the daylight outside is weaker.
	venue.set_shader_parameter("windows", [0.0, .35, .12, 1.0][preset])
	venue.set_shader_parameter("lamps", [0.0, 0.0, .25, 1.6][preset])
	var tint: Vector3 = [Vector3.ONE, Vector3(1, .88, .76), Vector3(.9, .94, 1), Vector3(.62, .64, .7)][preset]
	_cloth.set_shader_parameter("daylight", tint)
	_course.set_daylight(tint)


## event: "start", "hit", "miss", "clean", "lap", "finish", "record"
func react(event: String) -> void:
	if event == "miss":
		_sag = 1
		_cheer *= .35
		return
	if not CELEBRATION.has(event):
		return
	var mood: Vector2 = CELEBRATION[event]
	_cheer = maxf(_cheer, mood.x)
	_hold = maxf(_hold, mood.y)
	_sag = 0
	if mood.x > 1:
		_wave = .9


func tick(delta: float, listener: Vector3, wind: Vector3) -> void:
	_hold -= delta
	if _hold <= 0:
		_cheer *= exp(-delta*1.05)
	_shown = lerpf(_shown, _cheer, 1 - exp(-delta*(7 if _cheer > _shown else 2.5)))
	_wave *= exp(-delta*.24)
	_sag *= exp(-delta*.95)
	var travelled := listener.distance_to(_runner)
	_runner = listener
	if delta > 0 and travelled < 1.5:
		_pace = lerpf(_pace, clampf(travelled/delta/7, 0, 1), 1 - exp(-delta*2))
	_crowd.set_shader_parameter("excitement", _shown)
	_crowd.set_shader_parameter("wave", _wave)
	_crowd.set_shader_parameter("sag", _sag)
	_crowd.set_shader_parameter("runner", Vector4(listener.x, listener.y, listener.z, .12 + _pace*.62))
	_flutter += delta*(3 + wind.length()*1.4)
	_cloth.set_shader_parameter("wind", wind)
	_cloth.set_shader_parameter("flutter", _flutter)
	_cloth.set_shader_parameter("cheer", _shown)
