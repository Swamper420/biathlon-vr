extends RefCounted
## The rifle's appearance: one rigged mesh, authored in the firing hand's frame.
## Barrel along -Z, bore at y .045. Dimensions follow biathlon_rifle.gd.

const Forge = preload("res://scripts/mesh_forge.gd")
const BONES := ["body", "rear", "elevation", "windage", "bolt", "trigger", "front_flap", "rear_flap",
	"magazine", "spare0", "spare1", "spare2", "spare3"]
const SPARES := 4
const TRIGGER := Vector3(0, -0.012, -0.040)
const FRONT_HINGE := Vector3(0, -0.0185, -0.018) # Folds down, out of the sight picture.
const REAR_HINGE := Vector3(-0.0185, 0, -0.012)
const HANDLE := 0.052 # Knob to pivot.

const WALNUT := Color("a86334")
const BIRCH := Color("d6a46c")
const STEEL := Color("c3ccd6")
const BLUED := Color("1f2b3a")
const DARK := Color("26303d")
const RUBBER := Color("151b26")
const GOLD := Color("f2a832")
const MINT := Color("22e6b3")
const NAVY := Color("173a63")

static var _finish: ShaderMaterial
var forge := Forge.new()


## One material for the rifle and the gloves.
static func finish() -> ShaderMaterial:
	if not _finish:
		var noise := FastNoiseLite.new()
		noise.frequency = .045
		noise.fractal_octaves = 2
		var figure := noise.get_seamless_image(64, 64)
		figure.generate_mipmaps()
		_finish = ShaderMaterial.new()
		_finish.shader = preload("res://scripts/rifle.gdshader")
		_finish.set_shader_parameter("figure", ImageTexture.create_from_image(figure))
	return _finish


## Where a spare rests in the right side of the fore-end.
static func spare(index: int) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, .30) * Basis(Vector3.UP, PI * .5), Vector3(.031, -.034, -.170 - index * .0225))


static func _glow(blend: BaseMaterial3D.BlendMode) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = blend
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	return material


## A close aperture is out of focus: its edge fades instead of ending.
static func soft_rim() -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for j in 6:
		for i in 97:
			var angle := TAU * i / 48
			for k in 2:
				var t := (j + k) / 6.0
				var radius := lerpf(.0054, .0086, t)
				surface.set_color(Color(Color("0b111c"), smoothstep(0, 1, t)))
				surface.add_vertex(Vector3(sin(angle) * radius, cos(angle) * radius, 0))
	var rim := MeshInstance3D.new()
	rim.mesh = surface.commit()
	rim.material_override = _glow(BaseMaterial3D.BLEND_MODE_MIX)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return rim


## A dim cone of burning powder, about as large as a fist.
static func flash() -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var side := Vector3.RIGHT.rotated(Vector3.BACK, PI * i / 3.0)
		for point: Vector2 in [Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)]:
			surface.set_color(Color("ffc56b", .55 if point.y == 0 else 0.0))
			surface.add_vertex(side * point.x * .026 + Vector3.FORWARD * point.y * .085)
	var burst := MeshInstance3D.new()
	burst.mesh = surface.commit()
	burst.material_override = _glow(BaseMaterial3D.BLEND_MODE_ADD)
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return burst


static func casings(count: int) -> MultiMeshInstance3D:
	var brass := CylinderMesh.new()
	brass.top_radius = .0036
	brass.bottom_radius = .0040
	brass.height = .0165
	brass.radial_segments = 8
	brass.rings = 0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("e2ab43")
	material.metallic = .8
	material.roughness = .28
	var pool := MultiMeshInstance3D.new()
	pool.multimesh = MultiMesh.new()
	pool.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	pool.multimesh.mesh = brass
	pool.multimesh.instance_count = count
	pool.material_override = material
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.top_level = true
	return pool


func build(front: Vector3) -> Skeleton3D:
	_stock()
	_butt()
	_harness()
	_action()
	_barrel(front)
	_rear()
	_bolt()
	_moving()
	return forge.rig(BONES, finish())


func _at(origin: Vector3, basis := Basis.IDENTITY) -> Transform3D:
	return Transform3D(basis, origin)


# Rows are distance z, middle y, half width, half height, squareness, base taper.
func _body(rows: Array, sides := 18, tints := PackedColorArray()) -> void:
	var rings: Array[PackedVector3Array] = []
	for row: Array in rows:
		rings.append(Forge.section(Vector3(0, row[1], row[0]), Vector3.RIGHT * row[2], Vector3.UP * row[3], sides, row[4], row[5]))
	forge.loft(rings, false, true, tints)


func _stock() -> void:
	forge.paint(WALNUT, 0, .34, 1)
	# Slim contoured fore-end with laminated birch/walnut tonal transitions, swelling into palm rest below the action.
	var stock_rows := [[-.445, .010, .006, .006, 2.4, 1.0], [-.442, .010, .015, .013, 2.6, .9], [-.425, .007, .0215, .019, 3.0, .85],
		[-.36, .003, .0245, .024, 3.2, .80], [-.27, .002, .0250, .026, 3.4, .80], [-.20, .001, .0255, .028, 3.6, .84],
		[-.165, -.003, .0265, .032, 3.8, .88], [-.085, -.003, .0265, .032, 3.8, .88], [-.055, .003, .0258, .025, 3.6, .86],
		[-.015, .004, .0245, .024, 3.2, .84], [.02, .003, .0225, .024, 2.9, .86], [.055, -.003, .0195, .022, 2.6, .92],
		[.09, -.013, .0180, .021, 2.5, .95], [.13, -.023, .0172, .021, 2.6, .92], [.17, -.028, .0168, .022, 2.8, .88],
		[.23, -.031, .0165, .025, 3.0, .84], [.30, -.035, .0165, .031, 3.0, .82], [.335, -.038, .0165, .036, 3.0, .82]]
	var stock_tints := PackedColorArray()
	for i in stock_rows.size():
		var t := float(i) / float(stock_rows.size() - 1)
		stock_tints.append(WALNUT.lerp(BIRCH, 0.28 * sin(t * PI * 3.0) * 0.5 + 0.16))
	_body(stock_rows, 20, stock_tints)
	# Ergonomic contoured pistol grip with palm swell & stippled side panels.
	var grip: Array[PackedVector3Array] = []
	for row: Array in [[.004, .021, .0155, .024], [-.018, .025, .0150, .0225], [-.036, .031, .0182, .0235], [-.056, .038, .0198, .0248],
			[-.076, .046, .0182, .0240], [-.094, .052, .0174, .0252], [-.104, .056, .0195, .0292], [-.108, .058, .0150, .0240]]:
		grip.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3(0, .25, 1).normalized() * row[3], 16, 2.5))
	forge.upright = true
	forge.loft(grip)
	forge.upright = false
	# Dark stippled rubber palm grip inlay on both sides of the pistol grip.
	forge.paint(RUBBER, 0.0, .88)
	for side in [-1, 1]:
		forge.smooth_box(_at(Vector3(side * .0175, -.054, .039), Basis(Vector3.RIGHT, .36)), Vector3(.0035, .052, .024), .0014, 10, 3.2)
	# Lower strut leaves a thumbhole and carries the hook side of the butt.
	forge.paint(WALNUT, 0, .34, 1)
	var strut: Array[PackedVector3Array] = []
	for row: Array in [[.055, -.096, .0125, .009], [.10, -.099, .0110, .0085], [.17, -.099, .0105, .0085], [.25, -.092, .0115, .011], [.335, -.080, .0135, .021]]:
		strut.append(Forge.section(Vector3(0, row[1], row[0]), Vector3.RIGHT * row[2], Vector3.UP * row[3], 12, 2.8))
	forge.loft(strut)
	# Anschutz-style aluminum fore-end accessory rail, hand stop & sling swivel studs.
	forge.paint(BLUED, .84, .30)
	forge.smooth_box(_at(Vector3(0, -.0255, -.315)), Vector3(.017, .007, .205), .0018, 12, 4.0)
	forge.smooth_box(_at(Vector3(0, -.031, -.405)), Vector3(.030, .010, .018), .0025, 12, 3.5)
	forge.paint(GOLD, .68, .28)
	forge.lathe(_at(Vector3(0, -.036, -.405), Basis(Vector3.RIGHT, -PI * .5)), PackedVector2Array([Vector2(0, .0065), Vector2(.002, .0065)]), 12)
	# Front & rear machined steel sling swivel studs with rings.
	forge.paint(STEEL, .92, .22)
	for stud_pos: Vector3 in [Vector3(0, -.031, -.428), Vector3(0, -.098, .285)]:
		forge.cylinder(_at(stud_pos, Basis(Vector3.RIGHT, -PI * .5)), .008, .0038, .0032, 10, .0008)
		forge.ring(_at(stud_pos + Vector3(0, -.009, 0), Basis(Vector3.UP, PI * .5)), .0032, .0050, .0022, 14)
	# Slim gold & birch contrast inlays plus ventilation slots along both fore-end flanks.
	forge.paint(GOLD, .62, .32)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .0247, .0125, -.31)), Vector3(.0015, .003, .19), .0005)
	forge.paint(RUBBER, 0.1, .75)
	for z in [-.38, -.345, -.31, -.275, -.24]:
		for side in [-1, 1]:
			forge.smooth_box(_at(Vector3(side * .0248, .002, z)), Vector3(.0020, .0075, .022), .0008, 8, 3.0)
	# Rack for the spare magazines.
	forge.paint(BLUED, .78, .36)
	forge.smooth_box(_at(Vector3(.027, -.014, -.2035), Basis(Vector3.BACK, .30)), Vector3(.009, .008, .100), .002, 10, 4.0)
	forge.box(_at(Vector3(.0275, -.040, -.2035), Basis(Vector3.BACK, .30)), Vector3(.004, .006, .100), .0015)


func _butt() -> void:
	# Cheek piece floats on two posts so its height can be set.
	forge.paint(STEEL, .9, .24)
	for z in [.222, .292]:
		forge.lathe(_at(Vector3(0, -.012, z), Basis(Vector3.RIGHT, PI * .5)), PackedVector2Array([Vector2(0, .0048), Vector2(.030, .0048)]), 10)
	forge.paint(WALNUT, 0, .34, 1)
	_body([[.192, .015, .010, .006, 2.6, 1.0], [.197, .018, .0165, .0105, 2.8, 1.0], [.225, .021, .0200, .0135, 3.0, .95],
		[.285, .021, .0205, .0135, 3.0, .95], [.314, .018, .0165, .0105, 2.8, 1.0], [.319, .015, .010, .006, 2.6, 1.0]], 16)
	forge.paint(RUBBER, 0, .85)
	_body([[.200, .029, .012, .0035, 2.8, 1.2], [.228, .0325, .0165, .0045, 3.0, 1.2], [.282, .0325, .0168, .0045, 3.0, 1.2], [.311, .029, .012, .0035, 2.8, 1.2]], 14)
	# Butt plate on two rods, rubber pad and an adjustable hook.
	forge.paint(STEEL, .9, .24)
	for y in [-.028, -.082]:
		forge.lathe(_at(Vector3(0, y, .366)), PackedVector2Array([Vector2(0, .0045), Vector2(.036, .0045)]), 10)
	forge.paint(DARK, .8, .34)
	forge.box(_at(Vector3(0, -.055, .366)), Vector3(.026, .118, .007), .0025)
	forge.paint(RUBBER, 0, .88)
	var pad: Array[PackedVector3Array] = []
	for row: Array in [[.009, .374, .013], [.003, .377, .0165], [-.02, .3725, .0175], [-.055, .369, .0175], [-.09, .3725, .0175], [-.113, .378, .0165], [-.119, .377, .013]]:
		pad.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3.BACK * .0095, 12, 3.2))
	forge.loft(pad)
	forge.paint(STEEL, .92, .22)
	forge.sweep(PackedVector3Array([Vector3(0, -.108, .368), Vector3(0, -.128, .372), Vector3(0, -.142, .388), Vector3(0, -.143, .412), Vector3(0, -.132, .432)]), .0075, .0035, Vector3.RIGHT)
	forge.paint(GOLD, .6, .32)
	forge.lathe(_at(Vector3(.0135, -.031, .352), Basis(Vector3.UP, -PI * .5)), PackedVector2Array([Vector2(-.002, .0068), Vector2(.005, .0068), Vector2(.0065, .0055)]), 12)


func _harness() -> void:
	# Two carrying loops hang on the left of the stock.
	forge.paint(NAVY, 0, .82)
	forge.sweep(PackedVector3Array([Vector3(-.023, .006, -.215), Vector3(-.034, -.006, -.17), Vector3(-.043, -.058, -.07), Vector3(-.042, -.088, .03),
		Vector3(-.036, -.078, .13), Vector3(-.026, -.045, .20), Vector3(-.018, -.034, .235)]), .0115, .0014, Vector3.UP, 6, 4)
	forge.paint(Color("e9f2f8"), 0, .8)
	forge.sweep(PackedVector3Array([Vector3(-.0235, -.002, -.19), Vector3(-.036, -.04, -.12), Vector3(-.047, -.105, -.02), Vector3(-.046, -.142, .08),
		Vector3(-.038, -.128, .20), Vector3(-.026, -.082, .30), Vector3(-.017, -.05, .325)]), .0095, .0014, Vector3.UP, 6, 4)
	forge.paint(GOLD, .5, .4)
	for at: Vector3 in [Vector3(-.0235, .004, -.205), Vector3(-.0175, -.034, .235), Vector3(-.0170, -.048, .322)]:
		forge.box(_at(at), Vector3(.007, .016, .020), .002)


func _action() -> void:
	forge.paint(Color("8d99a8"), .88, .30)
	_body([[-.168, .042, .0150, .0165, 2.6, 1.0], [-.164, .042, .0172, .0185, 3.0, 1.0], [-.02, .042, .0174, .0187, 3.4, 1.0],
		[.060, .042, .0172, .0185, 3.2, 1.0], [.071, .041, .0155, .0165, 2.8, 1.0]], 20)
	# Ejection port, bolt raceway and a row of machined lightening cuts.
	forge.paint(RUBBER, .3, .6)
	forge.box(_at(Vector3(.0168, .046, -.055)), Vector3(.0022, .0135, .062), .0008)
	forge.box(_at(Vector3(.0168, .045, .020)), Vector3(.0022, .0065, .088), .0008)
	for z in [-.148, -.136, -.124, -.112]:
		for side in [-1, 1]:
			forge.box(_at(Vector3(side * .0168, .044, z), Basis(Vector3.RIGHT, .3)), Vector3(.0022, .016, .0045), .0008)
	forge.box(_at(Vector3(-.0170, .046, .005)), Vector3(.0016, .003, .10), .0006)
	forge.paint(MINT, 0, .5)
	forge.box(_at(Vector3(-.0172, .036, -.055)), Vector3(.0015, .0022, .060), .0005)
	# Sight rail with cross slots.
	forge.paint(DARK, .75, .36)
	forge.box(_at(Vector3(0, .0615, -.045)), Vector3(.0135, .0055, .215), .0012)
	forge.paint(RUBBER, .3, .7)
	for i in 9:
		forge.box(_at(Vector3(0, .0640, -.140 + i * .017)), Vector3(.0137, .0012, .0045), .0004)
	# Shroud with a cocking indicator, the closest metal to the eye.
	forge.paint(DARK, .8, .30)
	forge.lathe(_at(Vector3(0, .043, .070)), PackedVector2Array([Vector2(-.015, .0085), Vector2(-.013, .0118), Vector2(-.006, .0132), Vector2(.002, .0132)]), 20)
	forge.paint(STEEL, .95, .18)
	forge.ring(_at(Vector3(0, .043, .0765)), .0115, .0136, .0016, 20)
	# Magazine well and trigger housing.
	forge.paint(DARK, .7, .38)
	forge.box(_at(Vector3(0, -.032, -.115)), Vector3(.046, .012, .068), .003)
	forge.box(_at(Vector3(0, -.018, -.038)), Vector3(.018, .014, .070), .002)
	forge.sweep(PackedVector3Array([Vector3(0, -.018, .002), Vector3(0, -.040, .000), Vector3(0, -.0535, -.018), Vector3(0, -.0545, -.045), Vector3(0, -.046, -.068), Vector3(0, -.034, -.080)]),
		.0065, .0016, Vector3.RIGHT)


func _barrel(front: Vector3) -> void:
	var bore := _at(Vector3(0, .045, 0))
	# Match-grade blued-steel tapered barrel with brushed flutes & muzzle crown.
	forge.paint(BLUED, .92, .24)
	forge.lathe_smooth(bore, PackedVector2Array([Vector2(.160, .0132), Vector2(.166, .0142), Vector2(.215, .0134), Vector2(.232, .0110)]), 20)
	forge.paint(Color("344354"), .94, .22)
	forge.fluted(bore, .232, .575, .0110, .0088, 10)
	forge.paint(BLUED, .92, .24)
	forge.lathe_smooth(bore, PackedVector2Array([Vector2(.575, .0106), Vector2(.655, .0098)]), 20)
	# Muzzle collar & snow-cover boss with recessed crown.
	forge.paint(DARK, .86, .28)
	forge.lathe(bore, PackedVector2Array([Vector2(.655, .0118), Vector2(.658, .0134), Vector2(.690, .0134), Vector2(.697, .0116), Vector2(.697, .0045), Vector2(.670, .0045)]), 20)
	forge.paint(GOLD, .72, .26)
	forge.lathe(bore, PackedVector2Array([Vector2(.6625, .0138), Vector2(.6655, .0138)]), 20, PackedColorArray(), false)
	# Slim dovetail column, clamp and front sight globe tunnel.
	forge.paint(BLUED, .84, .30)
	forge.lathe(bore, PackedVector2Array([Vector2(.624, .0128), Vector2(.626, .0142), Vector2(.650, .0142), Vector2(.652, .0128)]), 16)
	forge.smooth_box(_at(Vector3(0, front.y - .0285, front.z)), Vector3(.0078, .026, .021), .0016, 10, 4.0)
	forge.paint(RUBBER, .25, .65)
	forge.ring(_at(front), .0160, .0182, .034, 40)
	# Machined silver retaining collar on the rear of the front sight tunnel.
	forge.paint(STEEL, .92, .22)
	forge.ring(_at(front + Vector3.BACK * .016), .0164, .0185, .0024, 32)
	# The insert frames a 50 m target with an even rim of white around it.
	forge.paint(RUBBER, .2, .7)
	forge.ring(_at(front), .0066, .0080, .0016, 40)
	for side in [-1, 1]:
		forge.box(_at(front + Vector3.RIGHT * side * .0121), Vector3(.0086, .0014, .0012), .0002)


func _rear() -> void:
	forge.bone = BONES.find("rear")
	forge.paint(RUBBER, .1, .72)
	# The disc's solid part starts outside the soft rim drawn by the rifle.
	var rings: Array[PackedVector3Array] = []
	for row: Vector2 in [Vector2(-.004, .0078), Vector2(-.0055, .0084), Vector2(-.0065, .0130), Vector2(-.0045, .0158), Vector2(.0055, .0166),
			Vector2(.0075, .0150), Vector2(.0055, .0085), Vector2(-.004, .0078)]:
		rings.append(Forge.section(Vector3(0, 0, row.x), Vector3.RIGHT * row.y, Vector3.UP * row.y, 40))
	forge.loft(rings, true, false)
	forge.paint(STEEL, .9, .24)
	forge.ring(_at(Vector3.BACK * .0062), .0150, .0163, .0022, 40)
	forge.paint(DARK, .8, .32)
	forge.box(_at(Vector3(0, -.0245, -.001)), Vector3(.0165, .020, .017), .0025)
	forge.box(_at(Vector3(0, -.0335, -.001)), Vector3(.023, .008, .026), .002)
	forge.box(_at(Vector3(0, .0170, -.001)), Vector3(.013, .007, .012), .002)
	forge.box(_at(Vector3(.0170, 0, -.001)), Vector3(.007, .013, .012), .002)
	for key in ["elevation", "windage"]:
		forge.bone = BONES.find(key)
		var axis := _at(Vector3.ZERO, Basis(Vector3.RIGHT, PI * .5))
		forge.paint(DARK, .8, .3)
		forge.lathe(axis, PackedVector2Array([Vector2(.0190, .0052), Vector2(.0205, .0074), Vector2(.0225, .0074)]), 16)
		forge.fluted(axis, .0225, .0305, .0080, .0070, 12)
		forge.paint(GOLD, .6, .32)
		forge.lathe(axis, PackedVector2Array([Vector2(.0305, .0070), Vector2(.0318, .0056)]), 16)
		forge.box(_at(Vector3(0, .0265, .0079)), Vector3(.0014, .0075, .0010), .0003)


func _bolt() -> void:
	# The origin is the knob, which is where the hand reaches for it.
	forge.bone = BONES.find("bolt")
	forge.paint(STEEL, .92, .22)
	forge.sweep(PackedVector3Array([Vector3(-.058, 0, .002), Vector3(-.044, .001, .001), Vector3(-.024, .0015, -.001), Vector3(-.008, 0, 0)]), .0062, .0040, Vector3.BACK)
	var knob := _at(Vector3.ZERO, Basis(Vector3.RIGHT, PI * .5))
	forge.paint(GOLD, .55, .30)
	forge.fluted(knob, -.0145, .0145, .0122, .0102, 10)
	forge.paint(DARK, .8, .3)
	for side in [-1, 1]:
		forge.lathe(knob, PackedVector2Array([Vector2(side * .0142, .0112), Vector2(side * .0175, .0098), Vector2(side * .0188, .0070)]), 14)


func _moving() -> void:
	forge.bone = BONES.find("trigger")
	forge.paint(GOLD, .6, .3)
	forge.sweep(PackedVector3Array([Vector3(0, .002, .001), Vector3(0, -.010, -.002), Vector3(0, -.021, .001), Vector3(0, -.030, -.006)]), .0042, .0017, Vector3.RIGHT)
	for key in ["front_flap", "rear_flap"]:
		forge.bone = BONES.find(key)
		var front: bool = key == "front_flap"
		var radius := .0180 if front else .0160
		# The front one stays dark: folded, it lies next to the target.
		forge.paint(RUBBER if front else Color("ef641f"), 0, .55)
		forge.lathe(_at((Vector3.UP if front else Vector3.RIGHT) * .0185), PackedVector2Array([Vector2(0, radius - .001), Vector2(.0004, radius), Vector2(.0011, radius), Vector2(.0015, radius - .001)]), 20)
		forge.paint(DARK, .7, .4)
		forge.box(_at(Vector3.ZERO), Vector3(.010, .0034, .0034) if front else Vector3(.0034, .010, .0034), .0008)
	for i in SPARES + 1:
		forge.bone = BONES.find("magazine") + i
		_cartridge_box(GOLD if i % 2 == 0 else MINT, true)


func _cartridge_box(base: Color, full: bool) -> void:
	# Slightly curved Olympic .22 LR 5-round magazine body with contoured basepad.
	forge.paint(BLUED, .88, .28)
	var body_rings: Array[PackedVector3Array] = []
	for row: Array in [[-.030, .002, .0086, .0215], [-.012, .0005, .0088, .0220], [.010, -.0005, .0088, .0220], [.032, -.0018, .0086, .0215], [.039, -.0022, .0080, .0205]]:
		body_rings.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3.BACK * row[3], 12, 4.2))
	forge.loft(body_rings, false, true)
	forge.paint(RUBBER, .2, .65)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .0088, .006, .003)), Vector3(.0010, .042, .005), .0004)
	forge.paint(base, .15, .44)
	forge.smooth_box(_at(Vector3(0, -.035, .002)), Vector3(.0215, .010, .050), .0026, 12, 3.8)
	if full:
		forge.paint(Color("e8bd5a"), .92, .22)
		forge.lathe_smooth(_at(Vector3(0, .0425, .012)), PackedVector2Array([Vector2(0, .0030), Vector2(.020, .0030), Vector2(.026, .0012)]), 10)


## An empty magazine on its own, for the one that lands on the mat.
static func magazine() -> MeshInstance3D:
	var model := new()
	model._cartridge_box(GOLD, false)
	var node := MeshInstance3D.new()
	node.mesh = model.forge.commit(false)
	node.material_override = finish()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.top_level = true
	return node
