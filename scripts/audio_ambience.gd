extends Node
## Wind, running skis, the crowd at the stadium and the quiet forest beyond it.

const Bank = preload("res://scripts/audio_bank.gd")
const Voices = preload("res://scripts/audio_voices.gd")
const STANDS := Vector3(-6,2,18)
const TOP_SPEED := 11.5
const SHOOTING := 2  # BiathlonGame.GameState
const LOOPS := {"wind": "Ambience", "howl": "Ambience", "rush": "Ambience", "ski_glide": "SFX"}
## event: how far it lifts the murmur, then [sound, delay, level] calls.
const REACTIONS := {
	"start": [.5,["cheer",.1,-5.0],["cowbell",.3,-9.0]],
	"hit": [.25,["hey",.32,-4.5]],
	"miss": [-.2,["groan",.38,-5.0]],
	"clean": [.9,["roar",.25,-4.0],["cowbell",.5,-8.0],["cowbell",1.3,-10.0]],
	"lap": [.6,["cheer",.05,-4.0],["cowbell",.2,-9.0]],
	"finish": [1.0,["roar",.1,-2.5],["cowbell",.4,-7.0],["cowbell",1.6,-9.0]],
	"record": [1.0,["roar",.1,-1.5],["cheer",2.2,-4.0],["cowbell",.4,-6.0],["cowbell",1.5,-8.0],["cowbell",3.0,-9.0]],
}

var bank: Bank
var state := 0
var _loops := {}
var _gains := {}
var _beds: Array[AudioStreamPlayer3D] = []
var _voices := Voices.new()
var _rng := RandomNumberGenerator.new()
var _heat := 0.0
var _streak := 0
var _time := 0.0
var _wind := 1.2
var _ear := Vector3.ZERO
var _speed := 0.0
var _edge := 0.0
var _shelter := 1.0
var _quiet := 6.0


func _ready() -> void:
	_rng.randomize()
	_time = _rng.randf()*300.0
	for sound: String in LOOPS:
		var player := AudioStreamPlayer.new()
		player.bus = LOOPS[sound]
		add_child(player)
		_loops[sound] = player
		_gains[sound] = 0.0
	# Two halves of the stands give the murmur a width you can turn towards.
	for side: float in [-7.0,7.0]:
		var bed := AudioStreamPlayer3D.new()
		bed.bus = "Crowd"
		bed.unit_size = 14
		bed.max_db = 0
		bed.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		bed.position = STANDS+Vector3.RIGHT*side
		add_child(bed)
		_beds.append(bed)
	add_child(_voices)
	_voices.build(8,16)


func glide(speed: float, edging: float, draft: bool) -> void:
	_speed = clampf(speed/TOP_SPEED,0,1) if speed >= .25 else 0.0
	_edge = edging
	_shelter = .45 if draft else 1.0


func tick(new_state: int, wind: Vector3, ear: Vector3) -> void:
	state = new_state
	_wind = wind.length()
	_ear = ear


func react(event: String) -> void:
	if not REACTIONS.has(event):
		return
	# A run of hits winds the stands up. One miss lets the air out.
	if event == "hit":
		_streak += 1
	var lift := 1.2*mini(_streak-1,4) if event == "hit" else 0.0
	if event != "hit":
		_streak = 0
	var calls: Array = REACTIONS[event]
	_heat = clampf(_heat+calls[0],0,1)
	for i in range(1,calls.size()):
		var call: Array = calls[i]
		var spot := STANDS+Vector3(_rng.randf_range(-8,8),0,_rng.randf_range(-1,2))
		_emit(call[0],"Crowd",spot,call[2]+lift,call[1])


func silence() -> void:
	_voices.silence()
	for player: AudioStreamPlayer in _loops.values():
		player.stop()
	for bed in _beds:
		bed.stop()


func _emit(sound: String, bus: String, at: Vector3, db: float, delay: float) -> void:
	var made := bank.find(sound)
	if not made.is_empty():
		_voices.emit(made[_rng.randi()%made.size()],bus,at,db,_rng.randf_range(.95,1.05),delay)


func _process(delta: float) -> void:
	_time += delta
	# Unrelated slow waves: lulls and gusts without a pattern to notice.
	var gust := .5+.24*sin(_time*.31)+.17*sin(_time*.83+1.3)+.09*sin(_time*1.97)
	var strength := _wind*(.7+.75*gust)
	_loop("wind",lerpf(.05,.36,clampf(strength/6.0,0,1)),.9+strength*.045,delta)
	_loop("howl",.2*smoothstep(2.8,6.0,strength),.8+strength*.05,delta)
	_loop("rush",.4*_speed*_speed*_shelter,.75+.45*_speed,delta)
	_loop("ski_glide",.3*_speed*(1.0+.45*_edge)*(.75 if _shelter < 1 else 1.0),.68+_speed*.5+_edge*.32,delta)
	_murmur(delta)
	_forest(delta)


func _loop(sound: String, target: float, pitch: float, delta: float) -> void:
	var player: AudioStreamPlayer = _loops[sound]
	var level: float = lerpf(_gains[sound],target,1.0-exp(-delta*7))
	_gains[sound] = level
	if level < .002 and target <= 0:
		player.stop()
		return
	if not player.playing:
		var made := bank.find(sound)
		if made.is_empty():
			_gains[sound] = 0.0
			return
		player.stream = made[0]
		player.play(_rng.randf()*player.stream.get_length())
	player.volume_db = linear_to_db(maxf(level,.0001))
	player.pitch_scale = pitch


func _murmur(delta: float) -> void:
	_heat = move_toward(_heat,0,delta*.11)
	for i in _beds.size():
		var bed := _beds[i]
		if not bed.playing:
			var made := bank.find("crowd_bed")
			if made.is_empty():
				return
			bed.stream = made[0]
			bed.pitch_scale = 1.0-i*.04
			bed.volume_db = -40
			bed.play(i*3.7)
		# Spectators hold their breath while someone is on the mat.
		var level := -4.0+5.0*_heat-(2.5 if state == SHOOTING else 0.0)
		bed.volume_db = lerpf(bed.volume_db,level,1.0-exp(-delta*2.2))


## Now and then something stirs beside the trail, never near the stadium.
func _forest(delta: float) -> void:
	if state > 1 or _ear.distance_to(STANDS) < 34:
		return
	_quiet -= delta
	if _quiet > 0:
		return
	_quiet = _rng.randf_range(9,24)
	var angle := _rng.randf()*TAU
	var spot := _ear+Vector3(cos(angle),0,sin(angle))*_rng.randf_range(18,34)+Vector3.UP*_rng.randf_range(4,8)
	var birds := GameSettings.value("conditions") < 2 and _rng.randf() < .6
	_emit("bird" if birds else "creak","Ambience",spot,-13 if birds else -11,0)
