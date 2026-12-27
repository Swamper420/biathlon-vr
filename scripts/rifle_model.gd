extends RefCounted
## Anschütz 1827F Fortner Olympic Biathlon Rifle: one high-detail rigged mesh,
## authored in the firing hand's frame. Barrel along -Z, bore at y .045.

const Forge = preload("res://scripts/mesh_forge.gd")
const BONES := ["body", "rear", "elevation", "windage", "bolt", "trigger", "front_flap", "rear_flap",
	"magazine", "spare0", "spare1", "spare2", "spare3"]
const SPARES := 4
const TRIGGER := Vector3(0, -0.012, -0.040)
const FRONT_HINGE := Vector3(0, -0.0185, -0.018) # Folds down, out of the sight picture.
const REAR_HINGE := Vector3(-0.0185, 0, -0.012)
const HANDLE := 0.052 # Knob to pivot.

# Oiled walnut, blued and stainless steel, black anodised aluminium and rubber. GOLD and MINT
# name the small accent parts, which are plain anodised aluminium on a real rifle.
const WALNUT := Color("6e4429")
const BIRCH := Color("8a6a48")
const ESPRESSO := Color("3a2418")
const CARBON := Color("1b1c1f")
const STEEL := Color("85898d")
const BLUED := Color("33363c")
const GUNMETAL := Color("3d4045")
const DARK := Color("2a2c30")
const RUBBER := Color("161719")
const GOLD := Color("3b3e43")
const BRASS := Color("b08a45")
const MINT := Color("55585d")
const NAVY := Color("1c1e22")
const ARCTIC := Color("c4c7c9")

static var _finish: ShaderMaterial
var forge := Forge.new()


## One material shared by the rifle, SMG, and alpine gloves.
static func finish() -> ShaderMaterial:
	if not _finish:
		var noise := FastNoiseLite.new()
		noise.frequency = .038
		noise.fractal_octaves = 3
		noise.fractal_lacunarity = 2.15
		var figure := noise.get_seamless_image(128, 128)
		figure.generate_mipmaps()
		_finish = ShaderMaterial.new()
		_finish.shader = preload("res://scripts/rifle.gdshader")
		_finish.set_shader_parameter("figure", ImageTexture.create_from_image(figure))
		_finish.set_shader_parameter("weave", preload("res://assets/cloth/weave.png"))
	return _finish


## Where a spare rests in the right side of the fore-end cassette.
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


## A .22 burns out long before the muzzle. What little glows shows only at night.
static func flash() -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Outer warm orange-amber blast petals (4 crossed blades).
	for i in 4:
		var side := Vector3.RIGHT.rotated(Vector3.BACK, PI * i / 4.0)
		for point: Vector2 in [Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)]:
			surface.set_color(Color("ff9e3d", .07 if point.y == 0 else 0.0))
			surface.add_vertex(side * point.x * .030 + Vector3.FORWARD * point.y * .105)
	# Hot white-gold inner core lance (3 crossed blades).
	for i in 3:
		var side := Vector3.RIGHT.rotated(Vector3.BACK, PI * i / 3.0 + .26)
		for point: Vector2 in [Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)]:
			surface.set_color(Color("fff6d6", .12 if point.y == 0 else 0.0))
			surface.add_vertex(side * point.x * .014 + Vector3.FORWARD * point.y * .058)
	# Radial muzzle star flare right at the crown.
	for i in 6:
		var a0 := TAU * i / 6.0
		var a1 := a0 + TAU / 12.0
		var a2 := a0 - TAU / 12.0
		var tip := Vector3(cos(a0), sin(a0), -.004) * .028
		var p1 := Vector3(cos(a1), sin(a1), -.002) * .005
		var p2 := Vector3(cos(a2), sin(a2), -.002) * .005
		surface.set_color(Color("fff0ba", .10))
		surface.add_vertex(Vector3(0, 0, -.002))
		surface.set_color(Color("ffae42", 0.0))
		surface.add_vertex(tip)
		surface.set_color(Color("ffd980", .06))
		surface.add_vertex(p1)
		surface.set_color(Color("fff0ba", .10))
		surface.add_vertex(Vector3(0, 0, -.002))
		surface.set_color(Color("ffd980", .06))
		surface.add_vertex(p2)
		surface.set_color(Color("ffae42", 0.0))
		surface.add_vertex(tip)
	var burst := MeshInstance3D.new()
	burst.mesh = surface.commit()
	burst.material_override = _glow(BaseMaterial3D.BLEND_MODE_ADD)
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return burst


## Sculpted .22 LR rimfire brass casings with distinct flanged rim & hollow mouth.
static func casings(count: int) -> MultiMeshInstance3D:
	var f := Forge.new()
	f.paint(BRASS, .92, .22)
	var frame := Transform3D(Basis(Vector3.RIGHT, PI * .5), Vector3(0, -.0082, 0))
	f.lathe(frame, PackedVector2Array([
		Vector2(0.0, .0038),
		Vector2(.0011, .0038),
		Vector2(.0013, .0029),
		Vector2(.0158, .00285),
		Vector2(.0165, .00265),
		Vector2(.0165, .0022),
		Vector2(.0130, .0022)
	]), 12)
	var material := StandardMaterial3D.new()
	material.albedo_color = BRASS
	material.metallic = .90
	material.roughness = .22
	var pool := MultiMeshInstance3D.new()
	pool.multimesh = MultiMesh.new()
	pool.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	pool.multimesh.mesh = f.commit(false)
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
func _body(rows: Array, sides := 22, tints := PackedColorArray()) -> void:
	var rings: Array[PackedVector3Array] = []
	for row: Array in rows:
		rings.append(Forge.section(Vector3(0, row[1], row[0]), Vector3.RIGHT * row[2], Vector3.UP * row[3], sides, row[4], row[5]))
	forge.loft(rings, false, true, tints)


func _stock() -> void:
	forge.paint(WALNUT, 0, .40, 1)
	# Sculpted laminated Anschütz 1827F fore-end -> palm-rest swell -> tapered wrist -> buttstock.
	var stock_rows := [
		[-.455, .012, .006, .006, 2.3, 1.0],
		[-.449, .011, .016, .0135, 2.7, .92],
		[-.430, .008, .022, .0195, 3.1, .86],
		[-.375, .003, .0248, .0245, 3.4, .82],
		[-.285, .002, .0254, .0265, 3.6, .80],
		[-.210, .001, .0258, .0285, 3.8, .84],
		[-.168, -.0035, .0270, .0330, 4.0, .88],
		[-.085, -.0035, .0270, .0330, 4.0, .88],
		[-.052, .003, .0260, .0255, 3.6, .86],
		[-.012, .004, .0242, .0240, 3.2, .84],
		[.022, .002, .0220, .0235, 2.9, .86],
		[.058, -.004, .0192, .0215, 2.6, .92],
		[.094, -.014, .0178, .0210, 2.5, .95],
		[.135, -.024, .0170, .0215, 2.6, .92],
		[.178, -.029, .0168, .0230, 2.8, .88],
		[.240, -.032, .0168, .0265, 3.0, .84],
		[.305, -.036, .0168, .0325, 3.1, .82],
		[.338, -.039, .0168, .0375, 3.2, .82]]
	var stock_tints := PackedColorArray()
	for i in stock_rows.size():
		var t := float(i) / float(stock_rows.size() - 1)
		var wave := 0.5 + 0.5 * sin(t * PI * 4.0)
		stock_tints.append(WALNUT.lerp(BIRCH, 0.34 * wave).lerp(ESPRESSO, 0.16 * (1.0 - wave)))
	_body(stock_rows, 24, stock_tints)

	# Carbon-fiber accent flank inlays along the action & fore-end.
	forge.paint(CARBON, .22, .42)
	for side in [-1, 1]:
		forge.smooth_box(_at(Vector3(side * .0252, .004, -.315)), Vector3(.0022, .0145, .210), .0010, 10, 3.5)
	# Scalloped snow-grip ventilation ports along both fore-end flanks.
	forge.paint(RUBBER, .05, .82)
	for z in [-.395, -.358, -.321, -.284, -.247]:
		for side in [-1, 1]:
			forge.smooth_box(_at(Vector3(side * .0259, .004, z)), Vector3(.0016, .0070, .024), .0007, 8, 3.2)
	# Twin Nordic gold accent pinstripes above the fore-end scallop.
	forge.paint(GOLD, .75, .26)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .0252, .0142, -.315)), Vector3(.0014, .0024, .205), .0004)

	# Ergonomic contoured thumbhole pistol grip with palm swell & thumb shelf.
	forge.paint(WALNUT, 0, .40, 1)
	var grip: Array[PackedVector3Array] = []
	for row: Array in [
		[.004, .020, .0158, .0245],
		[-.016, .024, .0152, .0228],
		[-.034, .030, .0190, .0240],
		[-.056, .038, .0210, .0255],
		[-.076, .046, .0188, .0245],
		[-.094, .052, .0178, .0256],
		[-.105, .057, .0200, .0295],
		[-.110, .059, .0155, .0245]]:
		grip.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3(0, .25, 1).normalized() * row[3], 18, 2.5))
	forge.upright = true
	forge.loft(grip)
	forge.upright = false

	# Stippled dark rubber palm-swell inlays + carbon grip cap with gold medallion.
	forge.paint(RUBBER, 0.0, .88)
	for side in [-1, 1]:
		forge.smooth_box(_at(Vector3(side * .0185, -.054, .039), Basis(Vector3.RIGHT, .36)), Vector3(.0038, .054, .025), .0015, 12, 3.2)
	forge.paint(CARBON, .25, .44)
	forge.smooth_box(_at(Vector3(0, -.109, .059), Basis(Vector3.RIGHT, .25)), Vector3(.032, .005, .048), .0016, 12, 3.0)
	forge.paint(GOLD, .78, .24)
	forge.cylinder(_at(Vector3(0, -.112, .059), Basis(Vector3.RIGHT, -PI * .5 + .25)), .0016, .0065, .0065, 14)

	# Lower thumbhole strut carrying the butt-hook assembly.
	forge.paint(WALNUT, 0, .40, 1)
	var strut: Array[PackedVector3Array] = []
	for row: Array in [
		[.056, -.097, .0128, .0095],
		[.105, -.100, .0112, .0088],
		[.175, -.100, .0108, .0088],
		[.255, -.093, .0118, .0115],
		[.338, -.081, .0138, .0215]]:
		strut.append(Forge.section(Vector3(0, row[1], row[0]), Vector3.RIGHT * row[2], Vector3.UP * row[3], 14, 2.8))
	forge.loft(strut)

	# Full-length CNC UIT aluminum accessory rail & snow-grip handstop.
	forge.paint(BLUED, .88, .28)
	forge.smooth_box(_at(Vector3(0, -.0262, -.315)), Vector3(.0185, .0075, .215), .0018, 12, 4.2)
	forge.paint(STEEL, .94, .20)
	forge.box(_at(Vector3(0, -.0298, -.315)), Vector3(.0075, .0018, .205), .0004)
	# Ergonomic handstop with knurled gold lock wheel.
	forge.paint(DARK, .84, .30)
	forge.smooth_box(_at(Vector3(0, -.0325, -.405)), Vector3(.032, .0115, .020), .0028, 14, 3.4)
	forge.paint(RUBBER, 0.0, .86)
	forge.smooth_box(_at(Vector3(0, -.034, -.396)), Vector3(.026, .010, .006), .0018, 10, 3.0)
	forge.paint(GOLD, .78, .24)
	forge.fluted(_at(Vector3(0, -.0375, -.405), Basis(Vector3.RIGHT, -PI * .5)), 0.0, .0045, .0078, .0068, 12)

	# Front & rear machined steel sling swivel studs with rings.
	forge.paint(STEEL, .94, .20)
	for stud_pos: Vector3 in [Vector3(0, -.031, -.432), Vector3(0, -.099, .285)]:
		forge.cylinder(_at(stud_pos, Basis(Vector3.RIGHT, -PI * .5)), .0085, .0040, .0034, 12, .0008)
		forge.ring(_at(stud_pos + Vector3(0, -.0095, 0), Basis(Vector3.UP, PI * .5)), .0034, .0052, .0024, 16)

	# CNC-machined 4-slot spare magazine cassette on the right fore-end flank.
	forge.paint(BLUED, .86, .30)
	forge.smooth_box(_at(Vector3(.0272, -.014, -.2035), Basis(Vector3.BACK, .30)), Vector3(.010, .009, .104), .0022, 12, 4.0)
	forge.smooth_box(_at(Vector3(.0278, -.040, -.2035), Basis(Vector3.BACK, .30)), Vector3(.0045, .0065, .104), .0015, 10, 4.0)
	forge.paint(GOLD, .76, .26)
	forge.box(_at(Vector3(.0322, -.014, -.2035), Basis(Vector3.BACK, .30)), Vector3(.0012, .0022, .096), .0004)


func _butt() -> void:
	# Adjustable cheekpiece on twin vertical stainless guide posts with knurled thumbwheel.
	forge.paint(STEEL, .94, .20)
	for z in [.222, .292]:
		forge.cylinder(_at(Vector3(0, -.014, z), Basis(Vector3.RIGHT, PI * .5)), .034, .0050, .0050, 14, .0006)
	forge.paint(GOLD, .75, .26)
	forge.fluted(_at(Vector3(.016, -.004, .257), Basis(Vector3.UP, -PI * .5)), -.003, .005, .0075, .0065, 12)
	forge.paint(WALNUT, 0, .40, 1)
	_body([
		[.190, .014, .010, .006, 2.6, 1.0],
		[.196, .018, .0170, .0110, 2.8, 1.0],
		[.225, .022, .0210, .0140, 3.0, .95],
		[.285, .022, .0212, .0140, 3.0, .95],
		[.315, .018, .0170, .0110, 2.8, 1.0],
		[.321, .014, .010, .006, 2.6, 1.0]], 20)
	# Soft contoured rubber cheek pad on top of cheekpiece.
	forge.paint(RUBBER, 0.0, .86)
	_body([
		[.199, .0295, .0125, .0038, 2.8, 1.2],
		[.228, .0335, .0172, .0048, 3.0, 1.2],
		[.282, .0335, .0175, .0048, 3.0, 1.2],
		[.312, .0295, .0125, .0038, 2.8, 1.2]], 16)

	# Aluminum spacer plates on twin chrome rods + ventilated contoured rubber recoil pad.
	forge.paint(STEEL, .94, .20)
	for y in [-.028, -.082]:
		forge.cylinder(_at(Vector3(0, y, .368)), .038, .0048, .0048, 14, .0006)
	forge.paint(DARK, .86, .28)
	forge.smooth_box(_at(Vector3(0, -.055, .354)), Vector3(.027, .118, .006), .002, 12, 4.0)
	forge.paint(STEEL, .92, .22)
	forge.smooth_box(_at(Vector3(0, -.055, .361)), Vector3(.026, .116, .0035), .0014, 12, 4.0)
	forge.paint(DARK, .86, .28)
	forge.smooth_box(_at(Vector3(0, -.055, .367)), Vector3(.027, .120, .0065), .002, 12, 4.0)
	forge.paint(RUBBER, 0.0, .90)
	var pad: Array[PackedVector3Array] = []
	for row: Array in [
		[.010, .375, .0135],
		[.003, .3785, .0170],
		[-.020, .3735, .0180],
		[-.055, .370, .0180],
		[-.090, .3735, .0180],
		[-.114, .379, .0170],
		[-.120, .378, .0135]]:
		pad.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3.BACK * .0105, 16, 3.2))
	forge.loft(pad)
	# Ribbed ventilation slots on buttpad flanks.
	forge.paint(CARBON, .1, .75)
	for y in [-.095, -.075, -.055, -.035, -.015]:
		for side in [-1, 1]:
			forge.box(_at(Vector3(side * .0178, y, .376)), Vector3(.0016, .0045, .012), .0005)
	# Adjustable curved stainless steel biathlon butt-hook + gold lock dial.
	forge.paint(STEEL, .94, .20)
	forge.sweep(PackedVector3Array([
		Vector3(0, -.108, .369),
		Vector3(0, -.129, .373),
		Vector3(0, -.143, .390),
		Vector3(0, -.144, .414),
		Vector3(0, -.132, .434)]), .0078, .0038, Vector3.RIGHT, 10, 4)
	forge.paint(GOLD, .75, .26)
	forge.fluted(_at(Vector3(.014, -.031, .354), Basis(Vector3.UP, -PI * .5)), -.002, .006, .0072, .0062, 12)


func _harness() -> void:
	# Biathlon harness rail + dual carrying straps along the left side of the stock.
	forge.paint(DARK, .86, .30)
	forge.smooth_box(_at(Vector3(-.022, -.022, .065), Basis(Vector3.RIGHT, -.14)), Vector3(.0045, .011, .530), .0014, 10, 4.0)
	forge.paint(NAVY, 0.0, .82)
	forge.sweep(PackedVector3Array([
		Vector3(-.023, .006, -.215), Vector3(-.034, -.006, -.17), Vector3(-.044, -.058, -.07),
		Vector3(-.043, -.089, .03), Vector3(-.036, -.078, .13), Vector3(-.026, -.045, .20),
		Vector3(-.018, -.034, .235)]), .0120, .0016, Vector3.UP, 8, 4)
	forge.paint(ARCTIC, 0.0, .78)
	forge.sweep(PackedVector3Array([
		Vector3(-.0235, -.002, -.19), Vector3(-.036, -.040, -.12), Vector3(-.048, -.106, -.02),
		Vector3(-.047, -.143, .08), Vector3(-.038, -.129, .20), Vector3(-.026, -.082, .30),
		Vector3(-.017, -.050, .325)]), .0098, .0016, Vector3.UP, 8, 4)
	# Machined gold harness clamps & sling keepers.
	forge.paint(GOLD, .76, .28)
	for at: Vector3 in [Vector3(-.0238, .004, -.205), Vector3(-.0178, -.034, .235), Vector3(-.0172, -.048, .322)]:
		forge.smooth_box(_at(at), Vector3(.0075, .017, .021), .002, 10, 4.0)


func _action() -> void:
	# Precision CNC-machined chamfered receiver in blued/satin gunmetal steel.
	forge.paint(GUNMETAL, .90, .26)
	_body([
		[-.170, .042, .0148, .0164, 2.8, 1.0],
		[-.165, .042, .0176, .0188, 3.6, 1.0],
		[-.020, .042, .0178, .0190, 3.8, 1.0],
		[.060, .042, .0176, .0188, 3.6, 1.0],
		[.072, .041, .0156, .0166, 2.8, 1.0]], 24)
	# Beveled ejection port recess with gleaming stainless steel bolt carrier face inside.
	forge.paint(RUBBER, .30, .62)
	forge.box(_at(Vector3(.0170, .046, -.055)), Vector3(.0024, .0142, .064), .0008)
	forge.paint(STEEL, .95, .18)
	forge.box(_at(Vector3(.0165, .046, -.055)), Vector3(.0016, .0108, .054), .0005)
	# Straight-pull Fortner bolt raceway & angled CNC lightening flutes.
	forge.paint(RUBBER, .30, .62)
	forge.box(_at(Vector3(.0172, .045, .020)), Vector3(.0022, .0068, .088), .0008)
	for z in [-.150, -.138, -.126, -.114]:
		for side in [-1, 1]:
			forge.box(_at(Vector3(side * .0172, .044, z), Basis(Vector3.RIGHT, .30)), Vector3(.0022, .0165, .0048), .0008)
	forge.box(_at(Vector3(-.0174, .046, .005)), Vector3(.0018, .0034, .105), .0006)
	# Signature Olympic mint & gold receiver racing stripes.
	forge.paint(MINT, .15, .42)
	forge.box(_at(Vector3(-.0176, .036, -.055)), Vector3(.0016, .0024, .066), .0005)
	forge.paint(GOLD, .76, .26)
	forge.box(_at(Vector3(-.0176, .039, -.055)), Vector3(.0016, .0014, .054), .0004)
	# Precision 11mm top dovetail rail with cross-slots.
	forge.paint(BLUED, .88, .28)
	forge.smooth_box(_at(Vector3(0, .0620, -.045)), Vector3(.0142, .0060, .218), .0012, 12, 4.5)
	forge.paint(RUBBER, .30, .70)
	for i in 10:
		forge.box(_at(Vector3(0, .0648, -.142 + i * .017)), Vector3(.0144, .0014, .0046), .0004)
	# Rear bolt shroud with polished steel cocking indicator ring & gold cocking pin.
	forge.paint(DARK, .86, .26)
	forge.lathe(_at(Vector3(0, .043, .071)), PackedVector2Array([
		Vector2(-.016, .0085), Vector2(-.014, .0122), Vector2(-.006, .0136), Vector2(.002, .0136)]), 24)
	forge.paint(STEEL, .96, .16)
	forge.ring(_at(Vector3(0, .043, .0775)), .0116, .0138, .0018, 24)
	forge.paint(GOLD, .78, .24)
	forge.cylinder(_at(Vector3(0, .043, .074)), .0045, .0034, .0030, 12)
	# Flared aluminum magazine well funnel, release paddle & trigger guard bow.
	forge.paint(DARK, .82, .32)
	forge.smooth_box(_at(Vector3(0, -.0325, -.115)), Vector3(.048, .013, .070), .0032, 14, 4.0)
	forge.smooth_box(_at(Vector3(0, -.018, -.038)), Vector3(.019, .0145, .072), .0022, 12, 4.0)
	forge.paint(GOLD, .76, .26)
	forge.box(_at(Vector3(0, -.036, -.079)), Vector3(.014, .010, .005), .0012)
	forge.paint(BLUED, .86, .30)
	forge.sweep(PackedVector3Array([
		Vector3(0, -.018, .002), Vector3(0, -.041, .000), Vector3(0, -.0545, -.018),
		Vector3(0, -.0555, -.046), Vector3(0, -.0465, -.069), Vector3(0, -.034, -.081)]),
		.0068, .0018, Vector3.RIGHT, 10, 4)


func _barrel(front: Vector3) -> void:
	var bore := _at(Vector3(0, .045, 0))
	# Heavy match-grade blued-steel stepped barrel with 12-flute match profile & recessed target crown.
	forge.paint(BLUED, .94, .22)
	forge.lathe_smooth(bore, PackedVector2Array([
		Vector2(.160, .0136), Vector2(.167, .0146), Vector2(.215, .0138), Vector2(.232, .0114)]), 24)
	forge.paint(Color("3a3d43"), .95, .20)
	forge.fluted(bore, .232, .578, .0114, .0090, 12)
	forge.paint(BLUED, .94, .22)
	forge.lathe_smooth(bore, PackedVector2Array([Vector2(.578, .0110), Vector2(.654, .0102)]), 24)
	# Heavy harmonic muzzle collar & deeply recessed 11-degree target crown.
	forge.paint(DARK, .88, .26)
	forge.lathe(bore, PackedVector2Array([
		Vector2(.654, .0120), Vector2(.658, .0138), Vector2(.691, .0138),
		Vector2(.698, .0118), Vector2(.698, .0048), Vector2(.694, .0038), Vector2(.668, .0038)]), 24)
	forge.paint(GOLD, .78, .24)
	forge.lathe(bore, PackedVector2Array([Vector2(.662, .0142), Vector2(.666, .0142)]), 24, PackedColorArray(), false)

	# Dovetail front sight clamp & globe tunnel.
	forge.paint(BLUED, .88, .28)
	forge.lathe(bore, PackedVector2Array([
		Vector2(.623, .0130), Vector2(.626, .0146), Vector2(.651, .0146), Vector2(.654, .0130)]), 20)
	forge.smooth_box(_at(Vector3(0, front.y - .0285, front.z)), Vector3(.0084, .0265, .022), .0016, 12, 4.0)
	forge.paint(STEEL, .94, .20)
	for z_off in [-.006, .006]:
		forge.cylinder(_at(Vector3(.0045, front.y - .030, front.z + z_off), Basis(Vector3.UP, -PI * .5)), .0025, .0024, .0024, 10)
	# Hooded front tunnel sight with crisp ring insert & rear silver retaining collar.
	forge.paint(RUBBER, .22, .62)
	forge.ring(_at(front), .0160, .0184, .035, 48)
	forge.paint(STEEL, .94, .20)
	forge.ring(_at(front + Vector3.BACK * .0165), .0164, .0187, .0026, 36)
	# Crisp ring insert framing a 50 m target with an even rim of white around it.
	forge.paint(RUBBER, .20, .70)
	forge.ring(_at(front), .0066, .0080, .0016, 48)
	for side in [-1, 1]:
		forge.box(_at(front + Vector3.RIGHT * side * .0121), Vector3(.0086, .0014, .0012), .0002)


func _rear() -> void:
	forge.bone = BONES.find("rear")
	# Sculpted Olympic diopter aperture disc & rubber glare-shield eyecup.
	forge.paint(RUBBER, .08, .76)
	var rings: Array[PackedVector3Array] = []
	for row: Vector2 in [
		Vector2(-.004, .0078), Vector2(-.0055, .0084), Vector2(-.0065, .0132),
		Vector2(-.0045, .0162), Vector2(.0055, .0170), Vector2(.0082, .0158),
		Vector2(.0060, .0086), Vector2(-.004, .0078)]:
		rings.append(Forge.section(Vector3(0, 0, row.x), Vector3.RIGHT * row.y, Vector3.UP * row.y, 44))
	forge.loft(rings, true, false)
	forge.paint(STEEL, .94, .20)
	forge.ring(_at(Vector3.BACK * .0064), .0152, .0166, .0024, 44)
	# Diopter housing block, dovetail clamp & knurled clamping thumbscrew.
	forge.paint(DARK, .86, .28)
	forge.smooth_box(_at(Vector3(0, -.0245, -.001)), Vector3(.0172, .0205, .018), .0026, 12, 4.0)
	forge.smooth_box(_at(Vector3(0, -.0338, -.001)), Vector3(.0240, .0085, .027), .0022, 12, 4.0)
	forge.smooth_box(_at(Vector3(0, .0172, -.001)), Vector3(.0135, .0075, .013), .0020, 10, 4.0)
	forge.smooth_box(_at(Vector3(.0172, 0, -.001)), Vector3(.0075, .0135, .013), .0020, 10, 4.0)
	forge.paint(STEEL, .92, .22)
	forge.fluted(_at(Vector3(.013, -.0338, -.001), Basis(Vector3.UP, -PI * .5)), 0.0, .0075, .0058, .0050, 12)
	# Precision knurled elevation & windage turrets with gold/white index rings.
	for key in ["elevation", "windage"]:
		forge.bone = BONES.find(key)
		var axis := _at(Vector3.ZERO, Basis(Vector3.RIGHT, PI * .5))
		forge.paint(DARK, .86, .28)
		forge.lathe(axis, PackedVector2Array([Vector2(.0190, .0054), Vector2(.0206, .0076), Vector2(.0226, .0076)]), 20)
		forge.paint(ARCTIC, .15, .45)
		forge.lathe(axis, PackedVector2Array([Vector2(.0210, .0078), Vector2(.0222, .0078)]), 20, PackedColorArray(), false)
		forge.paint(DARK, .86, .28)
		forge.fluted(axis, .0226, .0310, .0084, .0073, 16)
		forge.paint(GOLD, .78, .24)
		forge.lathe(axis, PackedVector2Array([Vector2(.0310, .0074), Vector2(.0326, .0058)]), 20)
		forge.box(_at(Vector3(0, .0268, .0082)), Vector3(.0014, .0078, .0012), .0003)


func _bolt() -> void:
	# Iconic gold-anodized Fortner straight-pull toggle bolt arm & knurled handle.
	forge.bone = BONES.find("bolt")
	forge.paint(STEEL, .95, .18)
	forge.sweep(PackedVector3Array([
		Vector3(-.060, 0, .002), Vector3(-.044, .0015, .001),
		Vector3(-.024, .002, -.001), Vector3(-.008, 0, 0)]), .0066, .0042, Vector3.BACK, 10, 4)
	# Machined pivot link collar.
	forge.paint(DARK, .88, .28)
	forge.cylinder(_at(Vector3(-.052, 0, .002), Basis(Vector3.RIGHT, PI * .5)), .010, .0062, .0062, 14, .001)
	var knob := _at(Vector3.ZERO, Basis(Vector3.RIGHT, PI * .5))
	forge.paint(GOLD, .76, .24)
	forge.fluted(knob, -.0155, .0155, .0128, .0108, 14)
	forge.paint(DARK, .86, .28)
	for side in [-1, 1]:
		forge.lathe(knob, PackedVector2Array([
			Vector2(side * .0152, .0116), Vector2(side * .0185, .0102), Vector2(side * .0198, .0072)]), 16)


func _moving() -> void:
	forge.bone = BONES.find("trigger")
	forge.paint(GOLD, .78, .24)
	forge.sweep(PackedVector3Array([
		Vector3(0, .002, .001), Vector3(0, -.010, -.002),
		Vector3(0, -.021, .001), Vector3(0, -.031, -.006)]), .0044, .0018, Vector3.RIGHT, 8, 4)
	for key in ["front_flap", "rear_flap"]:
		forge.bone = BONES.find(key)
		var front: bool = key == "front_flap"
		var radius := .0182 if front else .0162
		forge.paint(RUBBER if front else Color("7c3a22"), 0.0, .52)
		forge.lathe(_at((Vector3.UP if front else Vector3.RIGHT) * .0185), PackedVector2Array([
			Vector2(0, radius - .0012), Vector2(.0004, radius),
			Vector2(.0012, radius), Vector2(.0016, radius - .0012)]), 24)
		forge.paint(DARK, .80, .36)
		forge.box(_at(Vector3.ZERO), Vector3(.0105, .0036, .0036) if front else Vector3(.0036, .0105, .0036), .0008)
	for i in SPARES + 1:
		forge.bone = BONES.find("magazine") + i
		_cartridge_box(GOLD if i % 2 == 0 else MINT, true)


func _cartridge_box(base: Color, full: bool) -> void:
	# Slightly curved Olympic .22 LR 5-round magazine with witness slots & gleaming top round.
	forge.paint(BLUED, .90, .26)
	var body_rings: Array[PackedVector3Array] = []
	for row: Array in [
		[-.030, .0022, .0088, .0218],
		[-.012, .0006, .0090, .0222],
		[.010, -.0006, .0090, .0222],
		[.032, -.0020, .0088, .0218],
		[.040, -.0024, .0082, .0208]]:
		body_rings.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3.BACK * row[3], 14, 4.2))
	forge.loft(body_rings, false, true)
	# Witness slots with subtle brass glimpse when loaded.
	forge.paint(RUBBER, .20, .65)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .0090, .006, .003)), Vector3(.0010, .042, .0054), .0004)
	if full:
		forge.paint(BRASS, .92, .22)
		for side in [-1, 1]:
			for y_slot in [-.008, .002, .012, .022]:
				forge.box(_at(Vector3(side * .0093, y_slot, .003)), Vector3(.0006, .0036, .0036), .0002)
	# Ribbed polymer baseplate.
	forge.paint(base, .18, .42)
	forge.smooth_box(_at(Vector3(0, -.0355, .002)), Vector3(.0220, .0105, .051), .0028, 14, 3.8)
	if full:
		# Gleaming .22 LR rimfire brass case + copper-washed nose at the feed lips.
		forge.paint(BRASS, .94, .20)
		forge.lathe_smooth(_at(Vector3(0, .0425, .013)), PackedVector2Array([
			Vector2(0, .0032), Vector2(.017, .0031)]), 12)
		forge.paint(Color("b86b38"), .88, .26)
		forge.lathe_smooth(_at(Vector3(0, .0425, -.004)), PackedVector2Array([
			Vector2(0, .0030), Vector2(.006, .0026), Vector2(.010, .0010)]), 12)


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
