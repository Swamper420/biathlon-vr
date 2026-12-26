extends Node3D
## Grandstands, spectators, floodlights and trackside dressing. Child of the course.
const Builder := preload("res://scripts/stadium_builder.gd")
const NAVY := Builder.NAVY
const BLUE := Builder.BLUE
const SNOW := Builder.SNOW
const ORANGE := Builder.ORANGE
const MINT := Builder.MINT
const STEEL := Color("c3d3e2")
const TIMBER := Color("743d30")
## Fan colors: [coat, coat, accent]. Every block of seats supports one team.
const CLUBS := [
	["197bbb", "2b5fa8", "ffd23f"], ["de4929", "c22f3a", "ffffff"], ["0d927d", "1d6b55", "ffb347"],
	["8a48bf", "5b3b8c", "7df0d2"], ["ee951c", "d9b13b", "1c3f8f"], ["c93668", "e8e2f0", "e0315c"],
	["3b4a63", "a9b7c9", "ff6a3d"],
]
const SPONSORS := ["SKARNFELL", "BRELVIK TIMING", "ISKAVLE", "TUNDREL WAX"]
## Ground the venue stands on, as x, z and radius. Trees inside are felled.
const SITES: Array[Vector3] = [
	Vector3(-28, 21, 9), Vector3(-17, 21, 8), Vector3(-6, 21, 9), Vector3(13, 36, 8), Vector3(27, 36, 8),
	Vector3(22, -6, 8), Vector3(-22, -6, 8), Vector3(-66, 20, 8), Vector3(-59, 6, 8), Vector3(-21, -20, 5),
	Vector3(20, 17, 12), Vector3(18, -47, 3), Vector3(-18, -47, 3),
]
const PODIUM := Vector3(20, 0, 16.9)
const BOOTH := Vector3(-17, 0, 20.6)
const SCREEN := Vector2i(640, 400)
const CELEBRATION := {"start": Vector2(.62, 1.5), "hit": Vector2(.52, .12), "clean": Vector2(1.15, 2.6),
	"lap": Vector2(.8, 1.6), "finish": Vector2(1.2, 6), "record": Vector2(1.45, 11)}

var _course: BiathlonCourse
var _rng := RandomNumberGenerator.new()
var _crowd := ShaderMaterial.new()
var _cloth := ShaderMaterial.new()
var _trees: Array[Vector3] = []
var _batches: Array[MultiMesh] = []
var _floods: Array[SpotLight3D] = []
var _cheer := 0.0
var _hold := 0.0
var _shown := 0.0
var _wave := 0.0
var _sag := 0.0
var _runner := Vector3.ZERO
var _pace := 0.0
var _flutter := 0.0
var _clock := ShaderMaterial.new()
var _confetti: MultiMeshInstance3D
var _paper := ShaderMaterial.new()
var _paper_age := 100.0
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
	var seated := _spectator(4)
	var standing := _spectator(5)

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
	_build_confetti()
	_build_floods()


## Trees are planted at random. Remove any that grow through the venue and
## remember the rest, so that nobody has to stand inside a branch.
func _clear_sites() -> void:
	for node in _course.get_children():
		if not node is MultiMeshInstance3D:
			continue
		var batch: MultiMesh = node.multimesh
		for i in batch.instance_count:
			var tree := batch.get_instance_transform(i)
			var at := tree.origin
			# Lamps and other raised instances may stay.
			if at.y > 3.5:
				continue
			_trees.append(Vector3(at.x, at.z, tree.basis.x.length() * .2 + .4))
			for site in SITES:
				if Vector2(at.x - site.x, at.z - site.y).length() < site.z:
					batch.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * .001), Vector3(at.x, -2, at.z)))
					break


## One terrace. Returns a standing place for every spectator, facing the field.
func _stand(kit: Builder, front: Vector3, yaw: float, width: float, rows: int, roofed: bool) -> Array[Transform3D]:
	var turn := Basis(Vector3.UP, yaw)
	var depth := rows * .85
	# Stand clear of sloping ground on a plinth.
	front.y = 0
	for x: float in [-.5, 0, .5]:
		for z in 3:
			front.y = maxf(front.y, _ground(front + turn * Vector3(x * width, 0, z * -.5 * depth)))
	var frame := Transform3D(turn, front)
	var spots: Array[Transform3D] = []
	for row in rows:
		var top := .5 + row * .44
		kit.box(Vector3(width, .44, .85), frame * Vector3(0, top - .22, -.425 - row*.85), Color("7f97b0") if row % 2 else Color("91a8bf"), turn)
		kit.box(Vector3(width, .07, .3), frame * Vector3(0, top + .33, -.74 - row*.85), BLUE if row % 2 else Color("1a86c9"), turn)
		kit.box(Vector3(width, .26, .05), frame * Vector3(0, top + .16, -.84 - row*.85), Color("0d3c68"), turn)
		var seats := int(width / .66)
		for seat in seats:
			if _rng.randf() < .2:
				continue
			var x := (seat + .5) * width / seats - width * .5 + _rng.randf_range(-.09, .09)
			var spot := Vector3(x, top, -.36 - row*.85 + _rng.randf_range(-.07, .07))
			spots.append(Transform3D(turn * Basis(Vector3.UP, PI + _rng.randf_range(-.3, .3)), frame * spot))
	var peak := .5 + rows * .44
	if front.y > .02:
		kit.box(Vector3(width + .2, front.y + .6, depth), frame * Vector3(0, -front.y*.5 - .3, -depth*.5), Color("6d88a3"), turn)
	# Dark cladding below the terrace, sponsor boards towards the cameras.
	kit.box(Vector3(width, .5, .1), frame * Vector3(0, .25, -.02), NAVY, turn)
	var boards := int(width / 3.4)
	for i in boards:
		var pos := frame * Vector3((i + .5) * width / boards - width * .5, .52, .1)
		var light := (i + rows) % 2 == 0
		kit.sign_board(SPONSORS[(i + rows + int(absf(front.x))) % SPONSORS.size()], Vector2(width / boards - .12, .8), pos,
			SNOW if light else BLUE, NAVY if light else SNOW, turn)
	for side in [-1, 1]:
		var x: float = side * (width * .5 + .06)
		var toe := frame * Vector3(x, 0, 0)
		var heel := frame * Vector3(x, 0, -depth)
		var rail := frame * Vector3(x, peak + .6, -depth)
		var lip := frame * Vector3(x, 1.05, 0)
		# Modern Nordic timber side cheeks with tubular steel handrails.
		if side > 0:
			kit.quad(toe, heel, rail, lip, TIMBER)
		else:
			kit.quad(heel, toe, lip, rail, TIMBER)
		kit.cylinder(lip + Vector3.UP*.05, rail + Vector3.UP*.05, .055, .055, STEEL, 6)
	kit.box(Vector3(width + .2, peak + .6, .12), frame * Vector3(0, (peak + .6) * .5, -depth - .06), Color("23486b"), turn)
	if roofed:
		var pitch := turn * Basis(Vector3.RIGHT, .14)
		var high := peak + 2.8
		# Sleek Nordic timber-soffit & cantilevered steel canopy with snow cap.
		kit.box(Vector3(width + .9, .12, depth + 1.0), frame * Vector3(0, high - .04, -depth*.48), TIMBER, pitch)
		kit.box(Vector3(width + .95, .14, depth + 1.05), frame * Vector3(0, high + .06, -depth*.48), Color("2c4763"), pitch)
		kit.box(Vector3(width + 1.0, .20, depth + 1.1), frame * Vector3(0, high + .22, -depth*.48), SNOW, pitch)
		kit.box(Vector3(width + .95, .30, .09), frame * Vector3(0, high - .30, .48), ORANGE, turn)
		kit.box(Vector3(width + .95, .08, .11), frame * Vector3(0, high - .48, .48), MINT, turn)
		for i in 4:
			var x := (i / 3.0 - .5) * (width - .3)
			kit.cylinder(frame * Vector3(x, 0, -depth - .18), frame * Vector3(x, high + .26, -depth - .18), .095, .082, STEEL, 6)
			kit.cylinder(frame * Vector3(x, high - .95, -depth - .12), frame * Vector3(x, high - .16, -depth*.30), .058, .050, STEEL, 6)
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
			kit.box(Vector3(.07, 1.1, .07), foot + turn.x * x + Vector3.UP*.5, NAVY, turn)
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


## Two low-poly figures share this recipe. Four sides make the plain one for
## the terraces, where the next row hides legs, gloves and bells.
## UV.x names the body part and UV.y the arm for stadium_crowd.gdshader.
func _spectator(sides: int) -> ArrayMesh:
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plain := sides == 4
	if plain:
		_tube(skin, Vector2(1, 0), 4, [Vector4(0, -.02, .16, .1), Vector4(0, .84, .2, .12)], false)
	for x: float in ([] if plain else [-.1, .1]):
		_tube(skin, Vector2(1, 0), 4, [Vector4(x, -.3, .085, .1), Vector4(x, .84, .1, .12)], false)
	var coat: Array[Vector4] = [Vector4(0, .72, .215, .165), Vector4(0, 1.38, .225, .145), Vector4(0, 1.47, .08, .08)]
	if not plain:
		coat.insert(1, Vector4(0, 1.1, .19, .15))
	_tube(skin, Vector2(0, 0), sides, coat, false)
	_tube(skin, Vector2(4, 0), sides, [Vector4(0, 1.4, .15, .14), Vector4(0, 1.52, .12, .115)], false)
	_tube(skin, Vector2(2, 0), sides, [Vector4(0, 1.47, .095, .1), Vector4(0, 1.68, .115, .125)], false)
	_tube(skin, Vector2(3, 0), sides, [Vector4(0, 1.645, .125, .135), Vector4(0, 1.77, .11, .12), Vector4(0, 1.87, .03, .03)], true)
	skin.set_uv(Vector2(3.3, 0))
	skin.set_normal(Vector3.FORWARD)
	for corner: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
		skin.add_vertex(Vector3(corner.x * .085, 1.585 + corner.y * .042, -.135))
	for side in [-1, 1]:
		_tube(skin, Vector2(0, side), 4, [Vector4(side*.245, .84, .042, .048), Vector4(side*.225, 1.4, .058, .07)], not plain)
		if not plain:
			_tube(skin, Vector2(4, side), 4, [Vector4(side*.245, .74, .042, .048), Vector4(side*.245, .85, .048, .054)], false)
	# Everyone carries all props. The shader folds away the ones not in use.
	_tube(skin, Vector2(5, 1), 3, [Vector4(.235, -.32, .014, .014), Vector4(.235, .8, .014, .014)], false)
	var strips := 2 if plain else 3
	var fly := .68 / strips
	for face: bool in [false, true]:
		for i in strips:
			var x := .245 + i * fly
			var corners: Array[Vector3] = [Vector3(x, -.3, 0), Vector3(x + fly, -.3, 0), Vector3(x + fly, .14, 0), Vector3(x, .14, 0)]
			for k: int in ([0, 1, 2, 0, 2, 3] if face else [0, 2, 1, 0, 3, 2]):
				skin.set_uv(Vector2(6.3 if i % 2 else 6.0, 1))
				skin.set_normal(Vector3(0, .5, .86 if face else -.86))
				skin.add_vertex(corners[k])
	if not plain:
		_tube(skin, Vector2(7, 1), 4, [Vector4(.235, .54, .1, .08), Vector4(.235, .74, .045, .04)], true)
	var mesh := skin.commit()
	mesh.surface_set_material(0, _crowd)
	return mesh


## Loft of elliptical rings given as x, y, radius x and radius z, bottom up.
func _tube(skin: SurfaceTool, part: Vector2, sides: int, rings: Array[Vector4], capped: bool) -> void:
	skin.set_uv(part)
	# The flats of a four-sided ring lie well inside its radius.
	var scale := 1.32 if sides == 4 else 1.05
	for r in rings.size() - 1:
		for i in sides:
			var p: Array[Vector3] = []
			for ring: Vector4 in [rings[r], rings[r + 1]]:
				for a: float in [TAU * (i + .5) / sides, TAU * (i + 1.5) / sides]:
					p.append(Vector3(ring.x + cos(a)*ring.z*scale, ring.y, sin(a)*ring.w*scale))
			skin.set_normal((p[1] - p[0]).cross(p[2] - p[0]).normalized() * -1)
			for corner in [0, 1, 2, 1, 3, 2]:
				skin.add_vertex(p[corner])
	if capped:
		var top := rings[-1]
		skin.set_normal(Vector3.UP)
		for i in range(1, sides - 1):
			for k: int in [0, i, i + 1]:
				var a := TAU * (k + .5) / sides
				skin.add_vertex(Vector3(top.x + cos(a)*top.z*scale, top.y, sin(a)*top.w*scale))


func _populate(spots: Array[Transform3D], mesh: Mesh) -> void:
	# Neighbors share a club. Shuffling afterwards lets quality 0 draw the
	# first half of the instances and still thin the whole crowd evenly.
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
		var coat := Color(club[_rng.randi() % 2]).srgb_to_linear() * _rng.randf_range(.7, 1.15)
		var accent := Color(club[2]).srgb_to_linear()
		var prop := _rng.randf()
		# Terrace fans have no bell to ring and simply wave their free hand.
		var held := 1 if prop < .13 else (3 if prop < .22 else (2 if prop < .33 else 0))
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


## Commentary cabin between the halves of the main stand.
func _booth(kit: Builder) -> void:
	var p := BOOTH
	var turn := Basis(Vector3.UP, PI)
	var roof_tilt := Basis(Vector3.RIGHT, -.08)
	kit.beveled_box(Vector3(6.6, 3.1, 4.6), p + Vector3.UP*1.55, NAVY, Basis.IDENTITY, .18)
	kit.beveled_box(Vector3(7.1, 2.35, 5.0), p + Vector3.UP*4.28, TIMBER, Basis.IDENTITY, .16)
	kit.beveled_box(Vector3(7.3, .22, 5.6), p + Vector3(0, 3.1, -.25), SNOW, Basis.IDENTITY, .06)
	# Cantilevered Nordic timber-and-steel roof overhang.
	kit.box(Vector3(8.1, .16, 6.5), p + Vector3(0, 5.58, -.35), Color("2c4763"), roof_tilt)
	kit.box(Vector3(8.2, .26, 6.6), p + Vector3(0, 5.78, -.35), SNOW, roof_tilt)
	kit.box(Vector3(8.1, .12, .12), p + Vector3(0, 5.38, -3.52), ORANGE)
	# Corner steel mullions framing the panoramic broadcast windows.
	for side in [-1, 1]:
		kit.cylinder(p + Vector3(side * 3.52, 3.18, -2.52), p + Vector3(side * 3.52, 5.45, -2.52), .07, .07, STEEL, 6)
	kit.glow = Vector2(1, 0)
	for i in 4:
		kit.box(Vector3(1.42, 1.28, .08), p + Vector3((i - 1.5)*1.62, 4.35, -2.52), Color("ffbf64"))
	kit.text("BIATHLON VR", p + Vector3(0, 2.25, -2.37), .95, SNOW, turn)
	kit.text("WORLD SERIES", p + Vector3(0, 1.45, -2.37), .5, MINT, turn)
	kit.glow = Vector2.ZERO
	kit.truss(p + Vector3(0, 5.85, .5), p + Vector3(0, 10.6, .5), .36, 6, STEEL)


func _podium(kit: Builder) -> void:
	var p := PODIUM
	var turn := Basis(Vector3.UP, PI)
	kit.beveled_box(Vector3(6.4, .18, 3.8), p + Vector3(0, .07, .3), Color("9fb7ce"), Basis.IDENTITY, .12)
	# From behind the mats the winner stands in the middle, second on the left.
	for step: Array in [[0.0, .82, "1", Color("ffc93c")], [1.35, .56, "2", Color("d5dee8")], [-1.35, .38, "3", Color("d98a4e")]]:
		var at := p + Vector3(step[0], step[1]*.5 + .14, 0)
		kit.beveled_box(Vector3(1.3, step[1], 1.15), at, SNOW, Basis.IDENTITY, .06)
		kit.beveled_box(Vector3(1.34, .08, 1.19), at + Vector3.UP*step[1]*.5, step[3], Basis.IDENTITY, .03)
		kit.text(step[2], at + Vector3(0, -.02, -.59), .5, NAVY, turn)
	kit.beveled_box(Vector3(6.1, 2.55, .14), p + Vector3(0, 1.65, 1.6), NAVY, Basis.IDENTITY, .06)
	kit.arch(p + Vector3(0, 2.90, 1.6), 6.0, 0.55, 0.14, MINT, Basis.IDENTITY, 10)
	for i in 4:
		var side := -1 if i % 2 else 1
		kit.text(SPONSORS[i], p + Vector3(side*1.45, 1.35 + i / 2*.95, 1.52), .34 if i % 3 else .5, MINT if i % 3 else SNOW, turn)
	for side in [-1, 1]:
		kit.cylinder(p + Vector3(side*2.6, 1.6, 1.7), p + Vector3(side*2.6, 0, 2.7), .055, .065, STEEL, 6)


## Sculpted parabolic Nordic crown rib atop the finish gantry.
func _finish_crown(kit: Builder) -> void:
	var rot := Basis(Vector3.UP, PI * 0.5)
	kit.arch(BiathlonCourse.START + Vector3(0, 6.72, 0), 11.2, 1.45, 0.22, TIMBER, rot, 12)
	kit.arch(BiathlonCourse.START + Vector3(0, 6.90, 0), 11.3, 1.48, 0.14, SNOW, rot, 12)
	kit.arch(BiathlonCourse.START + Vector3(0, 6.58, 0), 10.6, 1.22, 0.09, MINT, rot, 10)


func _masts(kit: Builder) -> void:
	for mast: Array in [[Vector3(25.2, 0, 1), Vector3(-6, 0, -14)], [Vector3(-18.7, 0, 1.6), Vector3(6, 0, -14)],
			[Vector3(18.8, 0, -46.5), Vector3(2, 0, -24)], [Vector3(-18.8, 0, -46.5), Vector3(-2, 0, -24)],
			[Vector3(20, 0, 35), Vector3(20, 0, 15)], [Vector3(-36.5, 0, 19.5), Vector3(-14, 0, 8)]]:
		var foot: Vector3 = mast[0]
		var top := foot + Vector3.UP*12.5
		kit.box(Vector3(.9, .5, .9), foot + Vector3.UP*.2, Color("6d88a3"))
		kit.truss(foot, top, .42, 7, STEEL)
		var turn := Basis.looking_at(top - mast[1])
		kit.box(Vector3(2.9, 1.5, .16), top, NAVY, turn)
		kit.glow = Vector2(0, 1)
		for i in 4:
			for row in 2:
				kit.box(Vector3(.56, .56, .1), top + turn * Vector3((i - 1.5)*.69, (row - .5)*.68, .1), Color("fff1d6"), turn)
		kit.glow = Vector2.ZERO


## Truss tower left of the range, angled to the mats. A painted event board
## fills it until there are results to show.
func _scoreboard_tower(kit: Builder) -> void:
	var frame := _scoreboard_frame()
	var turn := frame.basis
	for side in [-1, 1]:
		kit.truss(frame * Vector3(side*4.1, -5.1, -.5), frame * Vector3(side*4.1, 3.1, -.5), .5, 9, STEEL)
	kit.box(Vector3(8.6, 5.5, .4), frame * Vector3(0, 0, -.25), NAVY, turn)
	kit.box(Vector3(8.8, .2, .7), frame * Vector3(0, 2.84, -.25), SNOW, turn)
	kit.box(Vector3(8.6, .1, .44), frame * Vector3(0, -2.7, -.25), MINT, turn)
	kit.glow = Vector2(1, 0)
	kit.text("BIATHLON VR", frame * Vector3(0, 1.0, 0), 1.7, SNOW, turn)
	kit.text("WORLD SERIES", frame * Vector3(0, -.35, 0), .92, MINT, turn)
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
	_canvas.draw_rect(Rect2(0, 62, SCREEN.x, 5), MINT)
	_canvas.draw_string(font, Vector2(24, 46), "STANDINGS", HORIZONTAL_ALIGNMENT_LEFT, -1, 40)
	for i in mini(6, _rows.size()):
		var row: Dictionary = _rows[i]
		var y := 74 + i*54
		var local: bool = row.get("local", false)
		_canvas.draw_rect(Rect2(12, y, SCREEN.x - 24, 48), Color("17706f") if local else (Color("12304d") if i % 2 else Color("0f2740")))
		_canvas.draw_rect(Rect2(12, y, 12, 48), row.get("color", MINT))
		_canvas.draw_string(font, Vector2(38, y + 38), str(row.get("rank", i + 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, 38, MINT)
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
		var pole := BOOTH + Vector3((i - 3)*4.6, 8.4, 2.8)
		if i != 3:
			flags.append([pole, 2.1, 1.3, 1, i % 4, club[0], club[2]])
			kit.cylinder(pole - Vector3.UP*8.4, pole + Vector3.UP*.15, .052, .034, STEEL, 6)
			kit.beveled_box(Vector3(.11, .11, .11), pole + Vector3.UP*.18, Color("ffc93c"), Basis.IDENTITY, .03)
	for i in 3:
		var pole := PODIUM + Vector3((i - 1)*2.2, 5.6 + (.7 if i == 1 else 0.0), 2.2)
		flags.append([pole, 1.7, 1.05, 1, [1, 2, 0][i], CLUBS[[1, 0, 2][i]][0], CLUBS[[1, 0, 2][i]][2]])
		kit.cylinder(Vector3(pole.x, 0.0, pole.z), pole + Vector3.UP*.14, .048, .032, STEEL, 6)
		kit.beveled_box(Vector3(.10, .10, .10), pole + Vector3.UP*.16, Color("ffc93c"), Basis.IDENTITY, .03)
	for i in 8:
		var side := -1 if i % 2 else 1
		var d: float = [24, 60, 94, 128, 168, 200, 246, 290][i]
		var foot := _beside(d + 2, side * -10.6).origin
		flags.append([foot + Vector3.UP*4.3, 1.9, 1.2, 1, (i + 1) % 4, CLUBS[i % 7][0], CLUBS[i % 7][2]])
		kit.cylinder(foot - Vector3.UP*.2, foot + Vector3.UP*4.42, .046, .030, STEEL, 6)
	for side in [-1, 1]:
		# Hanging banners dress the outside of the finish arch.
		flags.append([BiathlonCourse.START + Vector3(-.36, 4.9, side*6.35 - .42), .84, 3.9, 2, 4, "123452" if side > 0 else "ef641f", "22e6b3" if side > 0 else "ffffff"])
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
	_clock.shader = preload("res://scripts/stadium_clock.gdshader")
	surface.set_material(_clock)
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Drives the clock over the finish line.
func race_clock(seconds: float) -> void:
	_clock.set_shader_parameter("seconds", maxf(0, seconds))


func _build_confetti() -> void:
	var paper := QuadMesh.new()
	paper.size = Vector2(.085, .055)
	_paper.shader = preload("res://scripts/stadium_confetti.gdshader")
	paper.material = _paper
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = paper
	batch.instance_count = 420
	for i in batch.instance_count:
		var at := BiathlonCourse.START + Vector3(_rng.randf_range(-7, 9), _rng.randf_range(5.6, 9), _rng.randf_range(-7, 9))
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		batch.set_instance_color(i, ([MINT, ORANGE, Color("ffd23f"), Color("2b9be8"), SNOW][i % 5] as Color).srgb_to_linear())
		batch.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	_confetti = MultiMeshInstance3D.new()
	_confetti.multimesh = batch
	_confetti.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_confetti.custom_aabb = AABB(BiathlonCourse.START + Vector3(-10, 0, -10), Vector3(22, 10, 22))
	_confetti.visible = false
	add_child(_confetti)


func _build_floods() -> void:
	# One lamp follows the shooters' view downrange, one covers mats and finish.
	for beam: Array in [[Vector3(14, 13, 6), Vector3(0, 0, -40), 34.0, 85.0, 9.0], [Vector3(-18.7, 12.5, 1.6), Vector3(5, 0, 8), 52.0, 48.0, 3.5]]:
		var lamp := SpotLight3D.new()
		lamp.light_color = Color("ffeed2")
		lamp.spot_angle = beam[2]
		lamp.spot_range = beam[3]
		lamp.light_energy = beam[4]
		lamp.spot_attenuation = .7
		lamp.shadow_enabled = false
		lamp.visible = false
		add_child(lamp)
		lamp.look_at_from_position(beam[0], beam[1])
		_floods.append(lamp)


func apply(preset: int, quality: int) -> void:
	var night := preset == 3
	for lamp in _floods:
		lamp.visible = night and quality > 0
	for batch in _batches:
		batch.visible_instance_count = -1 if quality > 0 else batch.instance_count / 2
	_confetti.multimesh.visible_instance_count = -1 if quality > 0 else _confetti.multimesh.instance_count / 2
	# Floodlit stands glow a little on their own because real lights cost more
	# than the crowd they would reach.
	var fill: Vector3 = [Vector3.ZERO, Vector3(.05, .025, 0), Vector3.ZERO, Vector3(.22, .21, .2)][preset]
	var venue := Builder.material()
	venue.set_shader_parameter("windows", [.3, .85, .55, 1.0][preset])
	venue.set_shader_parameter("lamps", [0.0, .12, .5, 1.6][preset])
	venue.set_shader_parameter("fill", fill)
	_crowd.set_shader_parameter("fill", fill)
	var tint: Vector3 = [Vector3.ONE, Vector3(1, .88, .76), Vector3(.9, .94, 1), Vector3(.62, .64, .7)][preset]
	_cloth.set_shader_parameter("daylight", tint)
	_paper.set_shader_parameter("daylight", tint)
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
	if event in ["finish", "record"]:
		_paper_age = 0


func tick(delta: float, listener: Vector3, wind: Vector3) -> void:
	_hold -= delta
	if _hold <= 0:
		_cheer *= exp(-delta*1.05)
	_shown = lerpf(_shown, _cheer, 1 - exp(-delta*(7 if _cheer > _shown else 2.5)))
	_wave *= exp(-delta*.24)
	_sag *= exp(-delta*.95)
	# Teleports between the menu and the course must not look like a sprint.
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
	_paper_age += delta
	_confetti.visible = _paper_age < 16
	if _confetti.visible:
		_paper.set_shader_parameter("age", _paper_age)
		_paper.set_shader_parameter("wind", wind)
