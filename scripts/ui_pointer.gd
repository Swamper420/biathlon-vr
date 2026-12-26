extends Node3D
## Laser and soft dot for aiming at the menu with a controller. Two draws.
const REACH := 6.0
const WIDTH := .0035
var _beam := MeshInstance3D.new()
var _dot := MeshInstance3D.new()
var _light := StandardMaterial3D.new()


func build() -> void:
	top_level = true
	_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_light.vertex_color_use_as_albedo = true
	_light.vertex_color_is_srgb = true
	_light.cull_mode = BaseMaterial3D.CULL_DISABLED
	_light.disable_fog = true
	_light.render_priority = 14
	# Two crossed ribbons of unit length look round from either eye. They fade
	# in from the hand so nothing bright sits close to the face.
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: Vector3 in [Vector3.RIGHT*WIDTH*.5,Vector3.UP*WIDTH*.5]:
		for corner: Array in [[-1,0],[1,0],[1,1],[-1,0],[1,1],[-1,1]]:
			strip.set_color(Color(.62,.97,.9,.12 if corner[1] == 0 else .85))
			strip.add_vertex(side*corner[0]*(1.0-.45*corner[1])+Vector3.FORWARD*corner[1])
	_beam.mesh = strip.commit()
	_beam.material_override = _light
	var glow := GradientTexture2D.new()
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(.5,.5)
	glow.fill_to = Vector2(.5,0)
	glow.width = 64
	glow.height = 64
	glow.gradient = Gradient.new()
	glow.gradient.offsets = PackedFloat32Array([0,.34,.46,1])
	glow.gradient.colors = PackedColorArray([Color.WHITE,Color.WHITE,Color(.36,.9,.81,.55),Color(.36,.9,.81,0)])
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE*.075
	_dot.mesh = disc
	var paint: StandardMaterial3D = _light.duplicate()
	paint.albedo_texture = glow
	paint.render_priority = 15
	_dot.material_override = paint
	for part: MeshInstance3D in [_beam,_dot]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	hide()


## Follow the hand. The dot appears where the ray meets the panel.
func aim(hand: Transform3D, panel: Transform3D, size: Vector2, tracked: bool) -> void:
	visible = tracked
	if not tracked:
		return
	var origin := hand.origin
	var direction := -hand.basis.z.normalized()
	var face := Plane(panel.basis.z.normalized(),panel.origin)
	var hit: Variant = face.intersects_ray(origin,direction)
	var on_panel := false
	if hit is Vector3 and direction.dot(face.normal) < 0:
		var local: Vector3 = panel.affine_inverse()*hit
		on_panel = absf(local.x) <= size.x*.5 and absf(local.y) <= size.y*.5
	var length := origin.distance_to(hit) if on_panel else REACH
	_beam.global_transform = Transform3D(hand.basis.orthonormalized().scaled_local(Vector3(1,1,length)),origin)
	_dot.visible = on_panel
	if on_panel:
		_dot.global_transform = Transform3D(panel.basis.orthonormalized(),hit+face.normal*.004)
