extends RefCounted
## One vertex-colored skin per skier. Rigid bone groups keep the boot,
## glove, ski and rifle profiles crisp while sharing one draw surface.

const INK := Color("172440")
const NAVY := Color("283859")
const SNOW := Color("f5fcff")
const LIME := Color("d6ff48")
const WOOD := Color("ba6735")
var tool := SurfaceTool.new()
var rig := Skeleton3D.new()
var team: Color


func _bone(key: String) -> void:
	var index := rig.add_bone(key)
	tool.set_bones(PackedInt32Array([index,0,0,0]))


func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	for point in [a,b,c,a,c,d]:
		tool.add_vertex(point)


# Rows are height, radius X, radius Z and fabric color, base to crown.
func _profile(rows: Array, at := Vector3.ZERO, sides := 10, basis := Basis.IDENTITY) -> void:
	var last := PackedVector3Array()
	for row in rows:
		var ring := PackedVector3Array()
		for i in sides:
			var angle := TAU * i / sides
			ring.append(at + basis * Vector3(sin(angle)*row[1],row[0],cos(angle)*row[2]))
		if not last.is_empty():
			tool.set_color(row[3])
			for i in sides:
				_quad(last[i-1],ring[i-1],ring[i],last[i])
		last = ring


func _box(center: Vector3, size: Vector3, color: Color) -> void:
	var x := Vector3.RIGHT * size.x * .5
	var y := Vector3.UP * size.y * .5
	var z := Vector3.BACK * size.z * .5
	tool.set_color(color)
	for axes in [[x,y,z],[y,z,x],[z,x,y]]:
		var u: Vector3 = axes[0]
		var v: Vector3 = axes[1]
		var front: Vector3 = center + axes[2]
		var back: Vector3 = center - axes[2]
		_quad(front+u+v,front+u-v,front-u-v,front-u+v)
		_quad(back+u+v,back-u+v,back-u-v,back+u-v)


func _upper_body() -> void:
	_bone("bib")
	_profile([[-.09,0,0,INK],[-.04,.159,.124,INK],[.066,.165,.118,NAVY],
		[.09,.154,.115,team],[.12,.148,.11,INK],[.24,.155,.114,team],
		[.39,.207,.142,SNOW],[.46,.21,.128,SNOW],[.505,.179,.104,team],
		[.54,.088,.09,team],[.625,.078,.073,INK]],Vector3.ZERO,14)
	for side in [-1,1]:
		_box(Vector3(.125*side,.37,.104),Vector3(.034,.252,.024),INK)
		_box(Vector3(.125*side,.41,.122),Vector3(.035,.025,.014),LIME)
	# Contrasting mountain emblem across the bib.
	tool.set_color(INK)
	for center in [-.037,.024]:
		var apex := Vector3(center,.421,-.15)
		var left := Vector3(center-.055,.316,-.15)
		var right := Vector3(center+.055,.316,-.15)
		_quad(left,apex,apex+Vector3.RIGHT*.026,left+Vector3.RIGHT*.026)
		_quad(apex,apex+Vector3.RIGHT*.026,right+Vector3.RIGHT*.026,right)
	_box(Vector3(0,.297,-.14),Vector3(.207,.012,.008),team)
	_bone("helmet")
	_profile([[-.132,0,0,INK],[-.096,.084,.093,INK],[-.045,.106,.114,NAVY],
		[-.025,.114,.122,team],[.028,.116,.127,INK],[.049,.119,.131,SNOW],
		[.092,.1,.115,team],[.129,.065,.076,team],[.143,0,0,team]],Vector3.ZERO,14)
	_profile([[-.046,0,0,INK],[-.035,.112,.054,INK],[.01,.115,.06,Color("0286c5")],
		[.027,.109,.057,Color("75f4ff")],[.038,.106,.051,INK],[.04,0,0,INK]],Vector3(0,0,-.091))
	_bone("rifle")
	_box(Vector3(0,-.04,.20),Vector3(.061,.098,.32),WOOD)
	_box(Vector3(0,-.04,.365),Vector3(.067,.141,.032),INK)
	_box(Vector3(0,0,-.134),Vector3(.058,.055,.415),WOOD)
	_box(Vector3(0,.04,-.045),Vector3(.058,.043,.245),INK)
	_box(Vector3(0,.045,-.437),Vector3(.028,.028,.528),INK)
	_box(Vector3(0,.068,-.64),Vector3(.04,.081,.037),INK)
	_box(Vector3(0,-.063,-.11),Vector3(.056,.076,.085),INK)


func _equipment(index: String) -> void:
	_bone("ski"+index)
	# Ski deck with a bent shovel and contrasting edge.
	_box(Vector3(0,.036,.025),Vector3(.077,.024,1.71),INK)
	_box(Vector3(0,.05,.024),Vector3(.068,.009,1.71),team)
	for z in [-.73,.54,.69]:
		_box(Vector3(0,.056,z),Vector3(.07,.006,.064),SNOW)
	var previous := Vector3(0,.05,-.828)
	for point in [Vector3(0,.066,-.92), Vector3(0,.111,-.984), Vector3(0,.148,-1)]:
		var x := Vector3.RIGHT*.038
		tool.set_color(team)
		_quad(previous-x,point-x,point+x,previous+x)
		tool.set_color(INK)
		_quad(previous+x,point+x,point-x,previous-x)
		previous = point
	_profile([[.057,.06,.147,INK],[.082,.064,.148,SNOW],[.12,.058,.135,INK],
		[.153,.046,.078,NAVY],[.16,0,0,INK]],Vector3(0,0,-.05))
	_profile([[.09,.054,.068,INK],[.195,.063,.078,INK],[.22,.063,.078,LIME],
		[.24,.056,.069,INK],[.24,0,0,INK]])
	_bone("pole"+index)
	_profile([[-1.42,.004,.004,INK],[-1.33,.012,.012,INK],[-1.32,.058,.058,INK],
		[-1.305,.058,.058,team],[-1.29,.011,.011,INK],[-.64,.012,.012,team],
		[-.54,.012,.012,SNOW],[-.13,.013,.013,INK],[-.11,.023,.023,LIME],
		[.08,.023,.023,INK],[.094,0,0,team]],Vector3.ZERO,7)


func _limbs(index: String) -> void:
	# Long bones run from zero to one, scaled to the posed segment length.
	_bone("thigh"+index)
	_profile([[-.08,.059,.069,NAVY],[.19,.084,.101,NAVY],[.37,.082,.093,INK],
		[.44,.081,.09,team],[.48,.08,.088,SNOW],[.92,.063,.069,INK],[1.08,.046,.054,NAVY]])
	_bone("shin"+index)
	_profile([[-.1,.048,.054,NAVY],[.09,.062,.07,NAVY],[.27,.064,.071,team],
		[.38,.061,.067,SNOW],[.85,.044,.052,INK],[1,.04,.05,team]])
	_bone("sleeve"+index)
	_profile([[-.22,0,0,team],[-.09,.063,.069,team],[.15,.073,.079,team],
		[.36,.067,.069,team],[.56,.061,.062,SNOW],[.91,.052,.054,team],[1.1,.04,.041,NAVY]])
	_bone("cuff"+index)
	_profile([[-.09,.042,.044,NAVY],[.17,.057,.058,NAVY],[.67,.045,.046,team],
		[.76,.045,.046,LIME],[1,.036,.038,INK]])
	_bone("glove"+index)
	_profile([[-.085,0,0,INK],[-.06,.049,.057,INK],[.021,.053,.064,NAVY],
		[.039,.051,.056,SNOW],[.07,.043,.043,INK],[.079,0,0,INK]],Vector3.ZERO,8)


func build(color: Color, local: bool) -> Skeleton3D:
	team = color
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	tool.set_weights(PackedFloat32Array([1,0,0,0]))
	if not local:
		_upper_body()
	for i in 2:
		_equipment(str(i))
		if not local:
			_limbs(str(i))
	tool.generate_normals()
	tool.index()
	var instance := MeshInstance3D.new()
	instance.mesh = tool.commit()
	instance.skeleton = NodePath("..")
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = .71
	instance.material_override = mat
	rig.add_child(instance)
	return rig
