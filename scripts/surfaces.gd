extends RefCounted
## Chooses a scanned material for every painted part, see docs/REALISM.md.
## The builders still think in colors. pick() turns one into a physically plausible tint and a
## layer of assets/surfaces. Metal is layer 0 with METAL added.

enum { PAINT, PLANKS, MASONRY, PLASTER, ROCK, BARK, SNOW, CONCRETE, METAL, GLASS }
## Colors that the rules below would get wrong: [tint, layer].
const NAMED := {
	"f5fcff": [Color(.93, .935, .94), SNOW], "d2eeff": [Color(.80, .86, .90), GLASS], "d4eeff": [Color(.80, .86, .90), GLASS],
	"c3d3e2": [Color(.62, .64, .65), METAL], "8199b0": [Color(.55, .57, .58), METAL], "4b5f75": [Color(.45, .47, .48), METAL],
	"8da1b8": [Color(.55, .57, .58), METAL], "243446": [Color(.16, .17, .18), METAL], "253342": [Color(.16, .17, .18), METAL],
	"5b687d": [Color(.44, .43, .41), MASONRY], "596579": [Color(.44, .43, .41), MASONRY], "728096": [Color(.52, .51, .49), CONCRETE],
	"76859b": [Color(.52, .51, .49), CONCRETE], "5a6578": [Color(.44, .43, .41), MASONRY], "4b566a": [Color(.42, .41, .39), ROCK],
	"e6ded1": [Color(.78, .75, .69), PLASTER], "e5ddd0": [Color(.78, .75, .69), PLASTER],
	"6d88a3": [Color(.50, .49, .47), CONCRETE], "7f97b0": [Color(.52, .51, .49), CONCRETE], "91a8bf": [Color(.55, .54, .52), CONCRETE],
	"1b3a58": [Color(.24, .22, .20), PLANKS], "23486b": [Color(.30, .29, .27), PLANKS], "382735": [Color(.22, .18, .15), PLANKS],
	"2c4763": [Color(.20, .21, .22), METAL], "2a425a": [Color(.20, .21, .22), METAL], "3c5268": [Color(.35, .36, .37), METAL],
	"123452": [Color(.085, .11, .15), PAINT], "144b80": [Color(.10, .20, .33), PAINT], "1067b2": [Color(.09, .26, .46), PAINT],
	"0c2238": [Color(.05, .05, .055), PAINT], "0d3c68": [Color(.09, .16, .25), PAINT], "1a86c9": [Color(.13, .33, .50), PAINT],
	"22e6b3": [Color(.80, .81, .80), PAINT], "11b4c6": [Color(.70, .72, .73), PAINT], "a9c3da": [Color(.62, .64, .64), PAINT],
	"ef641f": [Color(.56, .21, .085), PAINT], "ef5724": [Color(.56, .21, .085), PAINT], "fc5228": [Color(.62, .19, .08), PAINT],
	"a8322c": [Color(.62, .20, .17), SNOW], "1f5a4c": [Color(.16, .24, .19), PLANKS], "20594b": [Color(.16, .24, .19), PLANKS],
}


static func pick(color: Color) -> Array:
	var name := color.to_html(false)
	if NAMED.has(name):
		return NAMED[name]
	var tint := Color.from_hsv(color.h, minf(color.s * .8, .72), color.v * .92, color.a)
	if color.s < .07 and color.v > .92:
		return [Color(.93, .935, .94), SNOW]
	if color.h < .12 and color.s > .28 and color.v < .85:
		return [Color.from_hsv(color.h, color.s * .72, color.v * .9), PLANKS]
	if color.s < .42 and color.v > .28 and color.v < .7:
		return [Color.from_hsv(.09, .06, color.v), CONCRETE]
	return [tint, PAINT]


static func material(shader: Shader) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = shader
	fill(paint)
	return paint


static func fill(paint: ShaderMaterial) -> void:
	paint.set_shader_parameter("surface_color", preload("res://assets/surfaces/color.png"))
	paint.set_shader_parameter("surface_detail", preload("res://assets/surfaces/detail.png"))


## A blanket of settled snow in place of a box: thin and rounded at its edges, and never level.
## Calls add(a, b, c, normal a, normal b, normal c) for each triangle, counter-clockwise from outside.
static func blanket(size: Vector3, frame: Transform3D, add: Callable) -> void:
	var nx := clampi(int(size.x / .8), 6, 14)
	var nz := clampi(int(size.z / .8), 6, 14)
	var at := func(i: int, j: int) -> Vector3:
		# Columns crowd toward the rim, where the surface curves down.
		var u := sin((i / float(nx) - .5) * PI)
		var v := sin((j / float(nz) - .5) * PI)
		var rim := pow(maxf(0, 1 - pow(absf(u), 7)), .5) * pow(maxf(0, 1 - pow(absf(v), 7)), .5)
		var p := Vector3(u * size.x * .5, 0, v * size.z * .5)
		var w := frame * p
		var lumps := .5 + .28 * sin(w.x * 1.7 + w.z * .9) + .22 * sin(w.z * 2.3 - w.x * .7 + 1.3)
		p.y = size.y * (rim * (.78 + .42 * lumps) - .5)
		return p
	for i in nx:
		for j in nz:
			var corners := [[i, j], [i, j + 1], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i + 1, j]]
			var points: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for k: Array in corners:
				var p: Vector3 = at.call(k[0], k[1])
				var dx: Vector3 = at.call(mini(k[0] + 1, nx), k[1]) - at.call(maxi(k[0] - 1, 0), k[1])
				var dz: Vector3 = at.call(k[0], mini(k[1] + 1, nz)) - at.call(k[0], maxi(k[1] - 1, 0))
				points.append(frame * p)
				normals.append((frame.basis * dz.cross(dx)).normalized())
			for t: int in [0, 3]:
				add.call(points[t], points[t + 1], points[t + 2], normals[t], normals[t + 1], normals[t + 2])
