extends MeshInstance3D
## Optional narrowing of the view while the world moves without the head. It is
## one dome around the camera, hidden whenever it would be transparent.
const DISTANCE := 3.0
const OPEN := 1.02
const NARROW := .56
const TURN_HOLD := .22

var _material := ShaderMaterial.new()
var _amount := 0.0
var _turning := 0.0


func _ready() -> void:
	mesh = _dome()
	_material.shader = preload("res://scripts/comfort_vignette.gdshader")
	_material.render_priority = 10
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()


## The view turned without the head. Holds briefly so snap turns fade, not blink.
func turned() -> void:
	_turning = TURN_HOLD


func tick(delta: float, active: bool, speed: float) -> void:
	_turning -= delta
	var target := 0.0
	if active:
		target = 1.0 if _turning > 0 else .75*smoothstep(1.5,9.0,speed)
	_amount = lerpf(_amount,target,1-exp(-delta*(9.0 if target > _amount else 3.5)))
	visible = _amount > .02
	if visible:
		_material.set_shader_parameter("aperture",lerpf(OPEN,NARROW,_amount))
		_material.set_shader_parameter("strength",smoothstep(0,.3,_amount)*.96)


## A sphere without the part that is never dark.
func _dome() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 40
	var rings := 8
	for ring in rings+1:
		var polar := lerpf(NARROW-.02,2.2,ring/float(rings))
		for i in steps:
			var around := TAU*i/steps
			surface.add_vertex(DISTANCE*Vector3(sin(polar)*cos(around),sin(polar)*sin(around),-cos(polar)))
	for ring in rings:
		for i in steps:
			var a := ring*steps+i
			var b := ring*steps+(i+1)%steps
			for index: int in [a,b,a+steps,b,b+steps,a+steps]:
				surface.add_index(index)
	return surface.commit()
