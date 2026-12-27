class_name BiathlonSoundFX
extends Node
## Everything audible. Sounds are synthesized in the background by audio_bank.gd;
## this node owns the buses, the effect players and the ducking.

const Bank = preload("res://scripts/audio_bank.gd")
const Voices = preload("res://scripts/audio_voices.gd")
const BUSES: Array[String] = ["Music", "SFX", "Ambience", "Crowd"]
const SOUND_SPEED := 340.0
const SHOOTING := 2  # GameState
## Random pitch spread for sounds which repeat all race long.
const SPREAD := {
	"ski_push": .05, "pole_plant": .07, "step": .06, "bolt_cycle": .025, "bolt_open": .03, "bolt_close": .03,
	"rifle_shot": .02, "smg_shot": .04, "smg_pickup": .03, "stow": .05, "target_hit": .012, "target_miss": .08,
	"inhale": .05, "exhale": .05, "pass": .08, "bump": .06, "poles": .05, "mag_in": .03,
}

var _bank := Bank.new()
var _voices := Voices.new()
var _music := preload("res://scripts/audio_music.gd").new()
var _ambience := preload("res://scripts/audio_ambience.gd").new()
var _pool: Array[AudioStreamPlayer] = []
var _next_idx: int = 0
var _last_variant := {}
var _rng := RandomNumberGenerator.new()
var _ear := Vector3.ZERO
var _state := 0
var _levels := {}
var _shot_duck := 0.0
var _focus := 0.0


func _enter_tree() -> void:
	_bank.start()


func _ready() -> void:
	_rng.randomize()
	_ensure_buses()
	apply_settings()
	for i in range(14):
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		_pool.append(player)
	add_child(_voices)
	_voices.build(12,30)
	_music.bank = _bank
	_ambience.bank = _bank
	add_child(_music)
	add_child(_ambience)


func _exit_tree() -> void:
	_bank.stop()
	AudioServer.lock()
	_voices.silence()
	_music.silence()
	_ambience.silence()
	for player in _pool:
		player.stop()
	AudioServer.unlock()
	_await_mix()


## The engine only frees a playback once its fade-out has been mixed, so
## quitting mid-sound would leak it. One mix takes a few ms on real hardware.
func _await_mix() -> void:
	var before := AudioServer.get_time_since_last_mix()
	for i in 300:
		OS.delay_msec(1)
		var now := AudioServer.get_time_since_last_mix()
		if now < before:
			break
		before = now
	# The mixer holds this lock for the whole mix which has just begun.
	AudioServer.lock()
	AudioServer.unlock()


## Only ever appends by name: buses owned by others keep their place and mute.
func _ensure_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count-1
			AudioServer.set_bus_name(index,bus)
			AudioServer.set_bus_send(index,"Master")
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0,i) is AudioEffectHardLimiter:
			return
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	limiter.release = .12
	AudioServer.add_bus_effect(0,limiter)


func play(sfx_name: String, volume_db: float = -3.0, pitch_scale: float = 1.0) -> void:
	var stream := _pick(sfx_name)
	if stream == null or _pool.is_empty():
		return
	var player := _pool[_next_idx]
	for i in _pool.size():
		var candidate := _pool[(_next_idx+i)%_pool.size()]
		if not candidate.playing:
			player = candidate
			break
	_next_idx = (_pool.find(player)+1)%_pool.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale*_detune(sfx_name)
	player.play()
	if sfx_name == "rifle_shot":
		_shot_duck = 1.0
	elif sfx_name == "smg_shot":
		_shot_duck = maxf(_shot_duck, 0.55)


## Same as play, positioned in the world and late by its travel time.
func play_at(sfx_name: String, pos: Vector3, volume_db: float = -3.0, pitch_scale: float = 1.0) -> void:
	var stream := _pick(sfx_name)
	if stream:
		_voices.emit(stream,"SFX",pos,volume_db,pitch_scale*_detune(sfx_name),pos.distance_to(_ear)/SOUND_SPEED)


## Read volumes from GameSettings. A squared ratio makes each step sound even.
func apply_settings() -> void:
	_music.scored = GameSettings.value("race_aids") == 1
	for entry: Array in [["master","Master"],["music","Music"],["crowd","Crowd"]]:
		var ratio := GameSettings.ratio(entry[0])
		var index := AudioServer.get_bus_index(entry[1])
		AudioServer.set_bus_mute(index,ratio <= 0)
		_levels[entry[1]] = linear_to_db(maxf(ratio*ratio,.0001))
		AudioServer.set_bus_volume_db(index,_levels[entry[1]])


## Crowd response. Same event names as stadium.gd.
func react(event: String) -> void:
	_ambience.react(event)


func glide(speed: float, edging: float, draft: bool, brake := 0.0, flow := 0.0) -> void:
	_ambience.glide(speed, clampf(maxf(edging, brake * 1.15), 0.0, 1.0), draft)
	_music.drive = clampf(speed / 11.5 + flow * 0.14, 0.0, 1.0)


## Wind, ambience and music follow the race. state is BiathlonGame.GameState.
func tick(_delta: float, state: int, wind: Vector3, listener: Transform3D) -> void:
	_state = state
	_ear = listener.origin
	_ambience.tick(state,wind,_ear)
	_music.enter(state)


func _process(delta: float) -> void:
	# Step aside at once for the player's own shot, return over half a second.
	_shot_duck = maxf(0,_shot_duck-delta*1.6)
	_focus = move_toward(_focus,1.0 if _state == SHOOTING else 0.0,delta*.8)
	_duck("Music",-6.0*_shot_duck-2.0*_focus)
	_duck("Crowd",-5.0*_shot_duck-1.5*_focus)
	_duck("Ambience",-4.0*_shot_duck)


func _duck(bus: String, amount: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus),_levels.get(bus,0.0)+amount)


func _detune(sfx_name: String) -> float:
	var spread: float = SPREAD.get(sfx_name,0.0)
	return 1.0+_rng.randf_range(-spread,spread)


## Never the same variant twice in a row.
func _pick(sfx_name: String) -> AudioStream:
	var made := _bank.find(sfx_name)
	if made.is_empty():
		return null
	var index := 0
	if made.size() > 1:
		index = (int(_last_variant.get(sfx_name,0))+_rng.randi_range(1,made.size()-1))%made.size()
	_last_variant[sfx_name] = index
	return made[index]
