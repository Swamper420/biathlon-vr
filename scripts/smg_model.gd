extends RefCounted
## Nordic Tactical Submachine Gun (MP5 / APC9 / MPX hybrid) — unlimited-mag alpine stash weapon.
## Right-hand pistol grip sits at origin Vector3.ZERO, barrel pointing along -Z.
## Muzzle: (0, 0.055, -0.38) | Ejection port: (0.025, 0.058, -0.06) | Foregrip: (0, -0.02, -0.22).

const Forge = preload("res://scripts/mesh_forge.gd")
const RifleModel = preload("res://scripts/rifle_model.gd")

const GUNMETAL := Color("34373b")
const RECEIVER := Color("2a2c2f")
const POLYMER := Color("191a1c")
const CARBON := Color("1d1e20")
const STEEL := Color("85898d")
const DARK := Color("151617")
const ARCTIC := Color("8d9194")
const GOLD := Color("3b3e43")
const BRASS := Color("b08a45")
const CYAN := Color("3b3e43")
const OLIVE := Color("3d4033")
const ORANGE := Color("3d4033")

var forge := Forge.new()


static func _glow(blend: BaseMaterial3D.BlendMode) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = blend
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	return mat


func _at(origin: Vector3, basis := Basis.IDENTITY) -> Transform3D:
	return Transform3D(basis, origin)


## Full SMG model: single forged PBR draw call + crisp glowing holographic reflex optic reticle.
func build() -> Node3D:
	_upper_receiver()
	_lower_and_grip()
	_magazine()
	_handguard_and_foregrip()
	_barrel_and_compensator()
	_pdw_stock()
	_reflex_optic_housing()

	var root := Node3D.new()
	root.name = "SMGModel"

	var body := MeshInstance3D.new()
	body.mesh = forge.commit(false)
	body.material_override = RifleModel.finish()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)

	# Subtle anti-reflective cyan-tinted optic lens glass.
	var glass := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(.026, .022)
	glass.mesh = quad
	glass.position = Vector3(0, .106, -.036)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.18, 0.85, 0.92, 0.11)
	glass_mat.metallic = 0.25
	glass_mat.roughness = 0.08
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.material_override = glass_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glass)

	# Floating glowing cyan/mint holographic reflex reticle (dot + segmented ring + 4 stadia ticks).
	var reticle := _build_reticle()
	reticle.position = Vector3(0, .106, -.040)
	root.add_child(reticle)

	return root


func _upper_receiver() -> void:
	# Monolithic CNC-machined chamfered gunmetal upper receiver (y centered around 0.056).
	forge.paint(GUNMETAL, .90, .28)
	var rows := [
		[.068, .054, .0165, .0195, 3.6, 1.0],
		[.058, .056, .0215, .0225, 4.2, .94],
		[-.015, .056, .0222, .0230, 4.4, .94],
		[-.155, .056, .0220, .0228, 4.4, .94],
		[-.168, .055, .0195, .0205, 3.8, .96]]
	var rings: Array[PackedVector3Array] = []
	for r: Array in rows:
		rings.append(Forge.section(Vector3(0, r[1], r[0]), Vector3.RIGHT * r[2], Vector3.UP * r[3], 20, r[4], r[5]))
	forge.loft(rings, false, true)

	# Arctic-white & Nordic gold racing accent strips along both upper flanks.
	forge.paint(ARCTIC, .12, .42)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .0223, .064, -.075)), Vector3(.0012, .0036, .145), .0004)
	forge.paint(GOLD, .80, .24)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .0224, .060, -.075)), Vector3(.0012, .0018, .125), .0003)

	# Chamfered right-side ejection port at (0.025, 0.058, -0.06) with visible steel bolt carrier.
	forge.paint(DARK, .35, .60)
	forge.box(_at(Vector3(.0218, .058, -.060)), Vector3(.0030, .0155, .052), .0008)
	forge.paint(STEEL, .95, .18)
	forge.box(_at(Vector3(.0212, .058, -.060)), Vector3(.0018, .0115, .042), .0005)
	# Brass deflector boss just aft of the ejection port.
	forge.paint(RECEIVER, .88, .30)
	forge.smooth_box(_at(Vector3(.0245, .058, -.026), Basis(Vector3.UP, -.35)), Vector3(.0065, .013, .012), .0016, 10, 3.5)

	# Full-length top Picatinny rail spine with 18 machined cross-teeth.
	forge.paint(RECEIVER, .88, .30)
	forge.smooth_box(_at(Vector3(0, .0815, -.115)), Vector3(.0205, .0065, .360), .0012, 12, 4.5)
	forge.paint(GUNMETAL, .90, .26)
	for i in 18:
		var z := .052 - i * .0195
		forge.box(_at(Vector3(0, .0852, z)), Vector3(.0212, .0030, .0095), .0006)

	# Left-side non-reciprocating folding charging handle with knurled tip.
	forge.paint(STEEL, .94, .22)
	forge.box(_at(Vector3(-.024, .063, -.145)), Vector3(.006, .0055, .014), .0010)
	forge.paint(GOLD, .78, .24)
	forge.fluted(_at(Vector3(-.026, .063, -.145), Basis(Vector3.UP, PI * .5)), 0.0, .019, .0058, .0049, 12)


func _lower_and_grip() -> void:
	# Carbon-slate polymer lower receiver housing.
	forge.paint(POLYMER, .08, .72)
	forge.smooth_box(_at(Vector3(0, .024, -.042)), Vector3(.036, .030, .185), .0032, 16, 4.2)

	# Flared tactical magwell funnel around z = -0.105.
	forge.paint(CARBON, .14, .62)
	var well_rings: Array[PackedVector3Array] = []
	for row: Array in [
		[.022, -.105, .0185, .030],
		[.004, -.105, .0195, .031],
		[-.014, -.105, .0225, .034],
		[-.022, -.105, .0245, .036]]:
		well_rings.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3.BACK * row[3], 16, 4.2))
	forge.loft(well_rings, false, true)
	# Arctic-white flared lip & gold magwell collar accent.
	forge.paint(ARCTIC, .10, .48)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .0218, -.005, -.105)), Vector3(.0016, .016, .036), .0005)
	forge.paint(GOLD, .78, .26)
	forge.box(_at(Vector3(0, -.020, -.072)), Vector3(.016, .009, .006), .0012) # Paddle mag release.

	# Ergonomic angled tactical pistol grip centered around origin (0, 0, 0).
	forge.paint(POLYMER, .05, .82)
	var grip: Array[PackedVector3Array] = []
	for row: Array in [
		[.016, .008, .0158, .0245],
		[-.004, .012, .0162, .0235],
		[-.028, .018, .0178, .0245],
		[-.054, .025, .0182, .0250],
		[-.080, .032, .0175, .0258],
		[-.098, .038, .0192, .0285],
		[-.104, .040, .0165, .0250]]:
		grip.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3(0, .28, 1).normalized() * row[3], 16, 2.8))
	forge.loft(grip, false, true)
	# Grooved frontstrap & stippled side grip panels.
	forge.paint(DARK, .04, .92)
	for side in [-1, 1]:
		forge.smooth_box(_at(Vector3(side * .0172, -.048, .023), Basis(Vector3.RIGHT, .28)), Vector3(.0030, .058, .024), .0012, 10, 3.2)
	for i in 4:
		var y := -.020 - i * .018
		var z := .001 + i * .005
		forge.smooth_box(_at(Vector3(0, y, z)), Vector3(.024, .0055, .008), .0016, 10, 2.8)
	# Gold grip heel flare cap.
	forge.paint(GOLD, .78, .26)
	forge.smooth_box(_at(Vector3(0, -.103, .040), Basis(Vector3.RIGHT, .28)), Vector3(.034, .005, .048), .0014, 12, 3.2)

	# Enlarged winter trigger guard bow & curved gold full-auto trigger.
	forge.paint(CARBON, .16, .58)
	forge.sweep(PackedVector3Array([
		Vector3(0, -.002, .006), Vector3(0, -.032, .002), Vector3(0, -.044, -.018),
		Vector3(0, -.044, -.054), Vector3(0, -.026, -.076), Vector3(0, -.008, -.084)]),
		.0072, .0022, Vector3.RIGHT, 10, 4)
	forge.paint(GOLD, .80, .24)
	forge.sweep(PackedVector3Array([
		Vector3(0, .006, -.030), Vector3(0, -.008, -.032),
		Vector3(0, -.021, -.028), Vector3(0, -.030, -.035)]), .0042, .0018, Vector3.RIGHT, 8, 4)

	# Ambidextrous fire-selector switch set to FULL-AUTO with orange-gold pip.
	forge.paint(STEEL, .92, .22)
	for side in [-1, 1]:
		forge.cylinder(_at(Vector3(side * .018, .016, .012), Basis(Vector3.UP, -side * PI * .5)), .0045, .0052, .0052, 12)
		forge.box(_at(Vector3(side * .021, .016, .004), Basis(Vector3.RIGHT, -.35)), Vector3(.0035, .0048, .018), .0008)
	forge.paint(ORANGE, .10, .42)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .019, .022, .002)), Vector3(.0010, .0028, .0065), .0003)


func _magazine() -> void:
	# Extended curved high-capacity 9mm tactical magazine with witness window & infinity twin-drum cue.
	forge.paint(CARBON, .18, .56)
	var mag_rings: Array[PackedVector3Array] = []
	for row: Array in [
		[-.015, -.105, .0140, .0245],
		[-.055, -.109, .0142, .0248],
		[-.098, -.117, .0142, .0248],
		[-.142, -.129, .0140, .0245],
		[-.184, -.144, .0138, .0242],
		[-.202, -.151, .0145, .0252]]:
		mag_rings.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3.BACK * row[3], 14, 4.2))
	forge.loft(mag_rings, false, true)

	# Translucent-style recessed side witness channel showing gleaming stacked 9mm brass cartridges!
	forge.paint(DARK, .10, .65)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .0142, -.110, -.122), Basis(Vector3.RIGHT, .25)), Vector3(.0012, .125, .011), .0004)
	forge.paint(BRASS, .94, .20)
	for side in [-1, 1]:
		for i in 10:
			var t := float(i) / 9.0
			var y := lerpf(-.052, -.170, t)
			var z := lerpf(-.108, -.140, t)
			forge.cylinder(_at(Vector3(side * .0144, y, z)), .007, .0034, .0034, 8)

	# Oversized gold-anodized tactical bumper baseplate with twin-ring infinity (∞) badge on flanks.
	forge.paint(GOLD, .80, .24)
	forge.smooth_box(_at(Vector3(0, -.208, -.154), Basis(Vector3.RIGHT, .30)), Vector3(.034, .017, .058), .0032, 14, 3.6)
	forge.paint(CYAN, .20, .32)
	for side in [-1, 1]:
		for z_off in [-.006, .006]:
			forge.ring(_at(Vector3(side * .0174, -.208, -.154 + z_off), Basis(Vector3.UP, PI * .5)), .0032, .0054, .0016, 16)


func _handguard_and_foregrip() -> void:
	# Octagonal chamfered M-LOK free-float aluminum handguard (z from -0.165 to -0.305).
	forge.paint(GUNMETAL, .90, .28)
	var hg_rings: Array[PackedVector3Array] = []
	for z in [-.162, -.172, -.296, -.306]:
		var scale := .94 if (z > -.168 or z < -.300) else 1.0
		hg_rings.append(Forge.section(Vector3(0, .055, z), Vector3.RIGHT * .0228 * scale, Vector3.UP * .0235 * scale, 16, 3.6))
	forge.loft(hg_rings, false, true)

	# Dark recessed M-LOK ventilation slots on left, right, and bottom flats.
	forge.paint(DARK, .30, .72)
	for z in [-.195, -.235, -.275]:
		for side in [-1, 1]:
			forge.smooth_box(_at(Vector3(side * .0226, .055, z)), Vector3(.0018, .0085, .026), .0008, 8, 3.0)
			forge.smooth_box(_at(Vector3(side * .0165, .071, z), Basis(Vector3.BACK, side * .78)), Vector3(.0016, .0055, .022), .0006, 8, 3.0)
	# Arctic-white alpine band & side mini-Picatinny rail.
	forge.paint(ARCTIC, .10, .44)
	forge.ring(_at(Vector3(0, .055, -.288)), .0218, .0234, .012, 16)
	forge.paint(RECEIVER, .88, .30)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .0242, .055, -.272)), Vector3(.0035, .011, .042), .0008)

	# Sculpted ergonomic angled tactical foregrip centered around Vector3(0, -0.02, -0.22).
	forge.paint(POLYMER, .06, .80)
	forge.smooth_box(_at(Vector3(0, .026, -.220)), Vector3(.026, .014, .082), .0024, 12, 4.0)
	var fg_rings: Array[PackedVector3Array] = []
	for row: Array in [
		[.022, -.225, .0142, .022],
		[.002, -.222, .0150, .021],
		[-.020, -.218, .0152, .020],
		[-.044, -.214, .0140, .0185],
		[-.056, -.212, .0122, .0165]]:
		fg_rings.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3.BACK * row[3], 14, 3.0))
	forge.loft(fg_rings, false, true)
	# Forward handstop lip & gold accent collar on foregrip.
	forge.paint(GOLD, .78, .26)
	forge.smooth_box(_at(Vector3(0, .016, -.260)), Vector3(.024, .018, .010), .0022, 10, 3.5)
	forge.paint(DARK, .05, .90)
	for y in [-.006, -.020, -.034]:
		forge.smooth_box(_at(Vector3(0, y, -.218)), Vector3(.031, .0045, .034), .0012, 10, 3.2)


func _barrel_and_compensator() -> void:
	# Fluted barrel + tactical tri-lug micro-suppressor/compensator ending at Vector3(0, 0.055, -0.38).
	var bore := _at(Vector3(0, .055, 0))
	forge.paint(STEEL, .94, .22)
	forge.fluted(bore, .165, .308, .0105, .0088, 10)
	# Gold locking collar at the handguard exit.
	forge.paint(GOLD, .80, .24)
	forge.lathe(bore, PackedVector2Array([Vector2(.304, .0145), Vector2(.312, .0145)]), 20)
	# Machined tactical compensator / micro-suppressor body (z = -0.312 to -0.380).
	forge.paint(DARK, .90, .26)
	forge.lathe(bore, PackedVector2Array([
		Vector2(.312, .0135),
		Vector2(.316, .0162),
		Vector2(.374, .0162),
		Vector2(.380, .0142),
		Vector2(.380, .0062),
		Vector2(.356, .0062)]), 24)
	# Triple machined cooling/brake ports on left & right flanks.
	forge.paint(STEEL, .94, .22)
	for z in [-.332, -.348, -.364]:
		for side in [-1, 1]:
			forge.box(_at(Vector3(side * .0158, .055, z)), Vector3(.0022, .0085, .0085), .0008)
	# Recessed dark blast slots inside ports.
	forge.paint(POLYMER, .15, .75)
	for z in [-.332, -.348, -.364]:
		for side in [-1, 1]:
			forge.box(_at(Vector3(side * .0162, .055, z)), Vector3(.0016, .0058, .0058), .0004)


func _pdw_stock() -> void:
	# Compact PDW telescoping stock: twin brushed stainless guide rods + contoured rubber buttplate.
	forge.paint(RECEIVER, .88, .30)
	forge.smooth_box(_at(Vector3(0, .048, .072)), Vector3(.042, .046, .022), .0030, 14, 4.0)
	forge.paint(STEEL, .95, .20)
	for side in [-1, 1]:
		forge.cylinder(_at(Vector3(side * .0195, .052, .208)), .150, .0048, .0048, 12, .0006)
	# Compact PDW cheek bar & rubber buttpad.
	forge.paint(CARBON, .20, .55)
	forge.smooth_box(_at(Vector3(0, .036, .208)), Vector3(.044, .086, .014), .0035, 14, 3.8)
	forge.paint(DARK, .04, .92)
	var pad_rings: Array[PackedVector3Array] = []
	for row: Array in [
		[.078, .218, .016],
		[.052, .220, .019],
		[.016, .217, .019],
		[-.008, .220, .017]]:
		pad_rings.append(Forge.section(Vector3(0, row[0], row[1]), Vector3.RIGHT * row[2], Vector3.BACK * .0095, 14, 3.4))
	forge.loft(pad_rings, false, true)
	# Gold QD sling socket on stock rear.
	forge.paint(GOLD, .80, .24)
	forge.ring(_at(Vector3(.022, .048, .072), Basis(Vector3.UP, PI * .5)), .0035, .0060, .0030, 14)


func _reflex_optic_housing() -> void:
	# Machined aluminum holographic/reflex optic mounted on the top Picatinny rail at z = -0.04.
	forge.paint(RECEIVER, .90, .26)
	# Riser clamp base & knurled thumbscrew.
	forge.smooth_box(_at(Vector3(0, .090, -.040)), Vector3(.027, .011, .056), .0018, 12, 4.2)
	forge.paint(GOLD, .80, .24)
	forge.fluted(_at(Vector3(.015, .090, -.040), Basis(Vector3.UP, -PI * .5)), 0.0, .007, .0058, .0050, 12)
	# Protective open-frame aluminum hood (left/right pillars + beveled top bridge).
	forge.paint(GUNMETAL, .90, .26)
	for side in [-1, 1]:
		forge.smooth_box(_at(Vector3(side * .0148, .107, -.040)), Vector3(.0046, .026, .036), .0012, 10, 4.0)
	forge.smooth_box(_at(Vector3(0, .1205, -.040)), Vector3(.034, .0048, .036), .0012, 10, 4.0)
	# Arctic-white & gold tactical trim on hood flanks.
	forge.paint(ARCTIC, .10, .44)
	for side in [-1, 1]:
		forge.box(_at(Vector3(side * .0173, .107, -.040)), Vector3(.0008, .004, .028), .0002)
	# Low-profile elevation & windage turret caps.
	forge.paint(DARK, .86, .30)
	forge.cylinder(_at(Vector3(.0175, .098, -.026), Basis(Vector3.UP, -PI * .5)), .004, .0042, .0042, 12)
	forge.cylinder(_at(Vector3(0, .1225, -.028), Basis(Vector3.RIGHT, PI * .5)), .004, .0042, .0042, 12)


static func _build_reticle() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_core := Color(1.0, 0.16, 0.08, 0.95)
	var col_ring := Color(0.90, 0.08, 0.04, 0.80)

	# Crisp glowing center dot (12-sided disc).
	var r_dot := .00095
	for i in 12:
		var a0 := TAU * i / 12.0
		var a1 := TAU * (i + 1) / 12.0
		st.set_color(col_core)
		st.add_vertex(Vector3.ZERO)
		st.set_color(col_ring)
		st.add_vertex(Vector3(cos(a0) * r_dot, sin(a0) * r_dot, 0))
		st.add_vertex(Vector3(cos(a1) * r_dot, sin(a1) * r_dot, 0))

	# Segmented holographic outer circle (4 clean arcs) + 4 stadia ticks.
	var r_in := .0054
	var r_out := .0061
	for q in 4:
		var start_a := q * PI * .5 + .22
		var end_a := (q + 1) * PI * .5 - .22
		var segs := 8
		for s in segs:
			var a0 := lerpf(start_a, end_a, float(s) / segs)
			var a1 := lerpf(start_a, end_a, float(s + 1) / segs)
			var p0 := Vector3(cos(a0) * r_in, sin(a0) * r_in, 0)
			var p1 := Vector3(cos(a0) * r_out, sin(a0) * r_out, 0)
			var p2 := Vector3(cos(a1) * r_out, sin(a1) * r_out, 0)
			var p3 := Vector3(cos(a1) * r_in, sin(a1) * r_in, 0)
			st.set_color(col_ring)
			st.add_vertex(p0)
			st.add_vertex(p1)
			st.add_vertex(p2)
			st.add_vertex(p0)
			st.add_vertex(p2)
			st.add_vertex(p3)
		# Stadia tick at cardinal angle q * PI/2.
		var ta := q * PI * .5
		var dir := Vector3(cos(ta), sin(ta), 0)
		var perp := Vector3(-sin(ta), cos(ta), 0) * .00045
		var t0 := dir * .0042
		var t1 := dir * .0076
		st.set_color(col_core)
		st.add_vertex(t0 - perp)
		st.add_vertex(t1 - perp)
		st.add_vertex(t1 + perp)
		st.add_vertex(t0 - perp)
		st.add_vertex(t1 + perp)
		st.add_vertex(t0 + perp)

	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = st.commit()
	mesh_node.material_override = _glow(BaseMaterial3D.BLEND_MODE_ADD)
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh_node


## Dramatic multi-blade tactical SMG muzzle flash (hot white-yellow core + orange star + forward cone).
static func flash() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Forward blast lance (4 crossed blades).
	for i in 4:
		var side := Vector3.RIGHT.rotated(Vector3.BACK, PI * i / 4.0)
		for p: Vector2 in [Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)]:
			st.set_color(Color("ff9224", .72 if p.y == 0 else 0.0))
			st.add_vertex(side * p.x * .042 + Vector3.FORWARD * p.y * .165)
	# Hot white-yellow inner core cone.
	for i in 3:
		var side := Vector3.RIGHT.rotated(Vector3.BACK, PI * i / 3.0 + .22)
		for p: Vector2 in [Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)]:
			st.set_color(Color("fff9db", .95 if p.y == 0 else 0.0))
			st.add_vertex(side * p.x * .020 + Vector3.FORWARD * p.y * .092)
	# Compensator side-port blast jets + 6-pointed star burst.
	for i in 6:
		var a0 := TAU * i / 6.0
		var a1 := a0 + TAU / 12.0
		var a2 := a0 - TAU / 12.0
		var reach := .062 if (i == 0 or i == 3) else .038
		var tip := Vector3(cos(a0) * reach, sin(a0) * reach, -.010)
		var p1 := Vector3(cos(a1) * .009, sin(a1) * .009, -.004)
		var p2 := Vector3(cos(a2) * .009, sin(a2) * .009, -.004)
		st.set_color(Color("fff5c2", .92))
		st.add_vertex(Vector3(0, 0, -.004))
		st.set_color(Color("ff881a", 0.0))
		st.add_vertex(tip)
		st.set_color(Color("ffd066", .55))
		st.add_vertex(p1)
		st.set_color(Color("fff5c2", .92))
		st.add_vertex(Vector3(0, 0, -.004))
		st.set_color(Color("ffd066", .55))
		st.add_vertex(p2)
		st.set_color(Color("ff881a", 0.0))
		st.add_vertex(tip)

	var burst := MeshInstance3D.new()
	burst.mesh = st.commit()
	burst.material_override = _glow(BaseMaterial3D.BLEND_MODE_ADD)
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return burst


## Gleaming 9x19mm Parabellum brass casings with extractor groove & hollow mouth.
static func casings(count: int) -> MultiMeshInstance3D:
	var f := Forge.new()
	f.paint(BRASS, .94, .20)
	var frame := Transform3D(Basis(Vector3.RIGHT, PI * .5), Vector3(0, -.0095, 0))
	f.lathe(frame, PackedVector2Array([
		Vector2(0.0, .0050),
		Vector2(.0014, .0050),
		Vector2(.0018, .0041),
		Vector2(.0030, .0041),
		Vector2(.0034, .00495),
		Vector2(.0186, .0048),
		Vector2(.0191, .0045),
		Vector2(.0191, .0039),
		Vector2(.0145, .0039)
	]), 12)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BRASS
	mat.metallic = .92
	mat.roughness = .20
	var pool := MultiMeshInstance3D.new()
	pool.multimesh = MultiMesh.new()
	pool.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	pool.multimesh.mesh = f.commit(false)
	pool.multimesh.instance_count = count
	pool.material_override = mat
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.top_level = true
	return pool


## The crate somebody left in the woods. The gun lies on its lid.
static func pickup_stand() -> Node3D:
	var f := Forge.new()

	# Base snow-anchoring skid rails.
	f.paint(DARK, .80, .38)
	for side in [-1, 1]:
		f.smooth_box(Transform3D(Basis.IDENTITY, Vector3(side * .34, .035, 0)), Vector3(.08, .07, .58), .012, 12, 4.0)

	# Heavy-duty weathered olive/slate aluminum Pelicase supply crate.
	f.paint(OLIVE, .35, .58)
	f.smooth_box(Transform3D(Basis.IDENTITY, Vector3(0, .30, 0)), Vector3(.82, .48, .50), .022, 16, 4.4)
	# Ribbed lid & protective corner bumpers.
	f.paint(GUNMETAL, .65, .42)
	f.smooth_box(Transform3D(Basis.IDENTITY, Vector3(0, .56, 0)), Vector3(.84, .08, .52), .016, 16, 4.4)
	for x_s in [-1, 1]:
		for z_s in [-1, 1]:
			f.smooth_box(Transform3D(Basis.IDENTITY, Vector3(x_s * .395, .30, z_s * .235)), Vector3(.065, .52, .065), .010, 10, 3.8)
	# Horizontal reinforcement ribs along crate walls.
	f.paint(DARK, .55, .48)
	for y in [.18, .30, .42]:
		f.box(Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), Vector3(.84, .026, .515), .004)
	# Orange-gold tactical trim stripe & heavy metal latches.
	f.paint(ORANGE, .25, .40)
	f.box(Transform3D(Basis.IDENTITY, Vector3(0, .515, 0)), Vector3(.835, .022, .512), .003)
	f.paint(GOLD, .82, .26)
	for x_latch in [-.24, .24]:
		for z_s in [-1, 1]:
			f.smooth_box(Transform3D(Basis.IDENTITY, Vector3(x_latch, .50, z_s * .262)), Vector3(.062, .11, .022), .004, 10, 3.8)
	# Side carry handles.
	f.paint(STEEL, .90, .24)
	for side in [-1, 1]:
		f.sweep(PackedVector3Array([
			Vector3(side * .415, .36, -.10), Vector3(side * .465, .34, -.09),
			Vector3(side * .465, .34, .09), Vector3(side * .415, .36, .10)]), .012, .009, Vector3.UP, 8, 3)

	var root := Node3D.new()
	root.name = "SMGPickupStand"

	var crate := MeshInstance3D.new()
	crate.mesh = f.commit(false)
	crate.material_override = RifleModel.finish()
	root.add_child(crate)

	return root
