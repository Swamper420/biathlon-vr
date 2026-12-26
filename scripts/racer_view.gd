extends Node3D
## Presentation only. All positions are in the stationary course's coordinates.
const SkinBuilder = preload("res://scripts/skier_mesh.gd")
const COLORS := [Color("197bbb"), Color("de4929"), Color("0d927d"), Color("8a48bf"), Color("ee951c"), Color("c93668")]
var body := Node3D.new()
var tag := Label3D.new()
var local: bool
var grounded := false
var origin := Vector3.ZERO
var destination := Vector3.ZERO
var flight := 1.0
var initialized := false
var rig: Skeleton3D
var phase := 0.0
var effort := 0.0


func build(lane: int, own: bool) -> void:
	local = own
	add_child(body)
	rig = SkinBuilder.new().build(COLORS[lane],local)
	body.add_child(rig)
	add_child(tag)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 34
	if local:
		tag.text = "YOUR POLES"
	tag.pixel_size = 0.003
	phase = lane * 2.3


func _pose(key: String, pose: Transform3D) -> void:
	rig.set_bone_pose(rig.find_bone(key),pose)


func _segment(key: String, a: Vector3, b: Vector3) -> void:
	var axis := b-a
	var rotation := Basis(Quaternion(Vector3.UP,axis.normalized()))
	rotation.y *= axis.length()
	_pose(key,Transform3D(rotation,a))


func _joint(a: Vector3,b: Vector3,bend: Vector3,length: float) -> Vector3:
	var axis := (b-a).normalized()
	var lift := sqrt(maxf(.0004,length*length-a.distance_squared_to(b)*.25))
	return (a+b)*.5 + bend.slide(axis).normalized()*lift


func display(s: Dictionary, delta: float, left: XRController3D = null, right: XRController3D = null) -> void:
	var slope := 0.0
	if s.ski and s.has("progress"):
		var distance := fmod(s.progress,1000.0)
		var penalty := distance >= 310
		if penalty:
			distance = fmod(distance-310,75)
		slope = atan(.01*preload("res://scripts/ski_motion.gd").grade_at(distance,penalty))
	var weight := 1.0 - exp(-18.0 * delta) if initialized else 1.0
	var speed := body.position.distance_to(s.pos)*weight/maxf(delta,.001) if initialized else 0.0
	initialized = true
	body.position = body.position.lerp(s.pos, weight)
	body.rotation.y = lerp_angle(body.rotation.y, s.yaw, weight)
	effort = lerpf(effort,clampf(speed*.33,0,1),1.0-exp(-6*delta))
	phase = fmod(phase + minf(speed*1.35,10.0)*delta,TAU)
	var skate := effort if s.ski else 0.0
	var swing := sin(phase)*skate
	var push := cos(phase*2)*skate
	var lean := -.12 - skate*.36 + push*.18
	var hips := Vector3(.105*swing,.925-.09*skate+.035*push,.025)
	var torso := Transform3D(Basis(Vector3.RIGHT,lean),hips)
	var relative := body.transform.affine_inverse()
	var gun_pose: Transform3D = relative*s.gun if s.drawn else torso*Transform3D(
		Basis(Vector3.BACK,-.32)*Basis(Vector3.RIGHT,PI*.5),Vector3(0,.29,.232))
	if not local:
		_pose("bib",torso)
		_pose("helmet",Transform3D(Basis(Vector3.RIGHT,lean*.21),torso*Vector3(0,.679,-.062)))
		_pose("rifle",gun_pose)
		tag.position = body.position + Vector3.UP * 1.98
		var text: String = s.label
		if s.drawn:
			text += "   W %+d   E %+d" % [s.sights.x,s.sights.y]
		if tag.text != text:
			tag.text = text
	if s.down:
		if not grounded:
			destination = s.poles
			flight = 1.0
		elif destination != s.poles:
			origin = destination
			destination = s.poles
			flight = 0.0
		flight = minf(1, flight + delta / .95)
	grounded = s.down
	var arc := 4.42 * flight * (1.0 - flight)
	var center := origin.lerp(destination,flight) + Vector3.UP*arc
	for i in 2:
		var key := str(i)
		var side := i * 2 - 1
		var stride := side*swing
		var step := 0.0 if s.ski or s.drawn else effort*side*cos(phase*1.6)
		var boot := Vector3(side*(.127+.13*skate-.099*stride),.064*maxf(0,step),.227*stride-.167*step)
		var ski := Transform3D(Basis(Vector3.UP,-side*(.06+.21*skate)),boot)
		ski = Transform3D(Basis(Vector3.RIGHT,slope),Vector3.ZERO)*ski
		_pose("ski"+key,ski)
		var hand := left if i == 0 else right
		var pole: Transform3D
		if s.down:
			pole.basis = Basis(Vector3.UP,TAU*flight)*Basis(Vector3.RIGHT,PI/2)
			pole.origin = center + pole.basis*Vector3(side*.09,.64,0) + Vector3.UP*.07
			pole = relative*pole
		elif hand and hand.get_is_active():
			pole = body.global_transform.affine_inverse()*hand.global_transform
		else:
			var grip := torso*Vector3(side*.325,.252+.192*push,-.245-.3*push)
			var angle := -acos(clampf(grip.y/1.42,0,1))
			pole = Transform3D(Basis(Vector3.RIGHT,angle),grip)
		_pose("pole"+key,pole)
		if local:
			continue
		var hip := hips + Vector3(side*.092,0,0)
		var ankle := boot + Vector3.UP*.142
		var knee := _joint(hip,ankle,-ski.basis.z,.415)
		_segment("thigh"+key,hip,knee)
		_segment("shin"+key,knee,ankle)
		var shoulder := torso*Vector3(side*.204,.444,0)
		var wrist := pole.origin
		if s.drawn:
			wrist = gun_pose*Vector3(0,-.041,-.28 if i == 0 else .03)
		elif s.down:
			wrist = shoulder+Vector3(side*.062,-.54,-.174)
		var elbow := _joint(shoulder,wrist,Vector3(side*.38,-1,.76),.319)
		_segment("sleeve"+key,shoulder,elbow)
		_segment("cuff"+key,elbow,wrist)
		_pose("glove"+key,Transform3D(Basis.IDENTITY,wrist))
	if local:
		tag.visible = s.down
		tag.position = center + Vector3.UP * .38
