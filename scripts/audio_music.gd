extends Node
## Adaptive playback of the score. Every stem runs on one shared clock, so a
## change of state only moves faders and the harmony never stumbles.

const Bank = preload("res://scripts/audio_bank.gd")
enum { MENU, SKIING, SHOOTING, FINISHED }  # BiathlonGame.GameState
const MIXES := {
	MENU: {"pad": .9, "arp": .85, "lead": .75},
	SKIING: {"pad": .5, "pulse": .8, "bass": .75, "drums": .6, "lead": .5},
	SHOOTING: {"range": .8},
	FINISHED: {"pad": .8, "arp": .65},
}
const CYCLE := 240.0/7.0
const HORN := 1.7
const FINALE := 8.0

var bank: Bank
var state := MENU
## Nobody plays a score over a real race. With race aids off it is for the menu and the finish.
var scored := true
## Share of top speed. The rhythm section answers to effort, not to the clock.
var drive := 0.0
var _players := {}
var _levels := {}
var _phrase := 0
var _ahead := 0.0
var _finish := -1.0


func _ready() -> void:
	for stem in Bank.Score.ORDER:
		var player := AudioStreamPlayer.new()
		player.bus = "Music"
		add_child(player)
		_players[stem] = player
		_levels[stem] = 0.0


func enter(value: int) -> void:
	if value == state:
		return
	state = value
	_finish = 0.0 if state == FINISHED else -1.0


func silence() -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stop()


func _process(delta: float) -> void:
	_count_phrases()
	if _finish >= 0:
		var before := _finish
		_finish += delta
		if before < HORN and _finish >= HORN:
			_levels.finale = 1.0
			_players.finale.volume_db = 0
			_start("finale",0)
	_gather()
	for stem: String in _players:
		var player: AudioStreamPlayer = _players[stem]
		if not player.playing:
			continue
		var target := _target(stem)
		var seconds: float = 2.6 if target > _levels[stem] else (1.0 if _finish >= 0 else 1.8)
		var level := move_toward(_levels[stem],target,delta/seconds)
		_levels[stem] = level
		player.volume_db = linear_to_db(maxf(level*level*(3.0-2.0*level),.00001))
		if level <= 0 and not _wanted(stem):
			player.stop()


## Bring in the stems of this state together. Holding the mixer gives them the
## same first frame, and silent ones keep running so they never lose the beat.
func _gather() -> void:
	var absent := []
	for stem: String in _mix():
		if _wanted(stem) and not _players[stem].playing:
			if bank.find(stem).is_empty():
				return
			absent.append(stem)
	if absent.is_empty():
		return
	AudioServer.lock()
	var clock := _clock()
	for stem: String in absent:
		_levels[stem] = 0.0
		_players[stem].volume_db = -80
		_start(stem,clock)
	AudioServer.unlock()


func _mix() -> Dictionary:
	return MIXES[state] if scored or state in [MENU,FINISHED] else {}


func _wanted(stem: String) -> bool:
	if stem == "finale":
		return state == FINISHED
	return _mix().has(stem) and (_finish < 0 or _finish > HORN+FINALE)


func _start(stem: String, at: float) -> void:
	var made := bank.find(stem)
	if made.is_empty():
		return
	var player: AudioStreamPlayer = _players[stem]
	var wav: AudioStreamWAV = made[0]
	player.stream = wav
	player.play(fmod(at,float(wav.loop_end-wav.loop_begin)/wav.mix_rate) if wav.loop_mode else 0.0)


func _target(stem: String) -> float:
	if not _wanted(stem):
		return 0.0
	var level: float = _mix().get(stem,1.0)
	match stem:
		"drums": level *= smoothstep(.12,.6,drive)
		"bass": level *= .45+.55*smoothstep(.05,.5,drive)
		# The tune visits every other phrase so it stays welcome.
		"lead": level *= float(_phrase%2)
	return level


## Seconds into the cycle, taken from whichever stem is sounding.
func _clock() -> float:
	var at := 0.0
	for stem: String in _players:
		var player: AudioStreamPlayer = _players[stem]
		if stem != "finale" and player.playing:
			at = player.get_playback_position()
			if player.stream.get_length() > 30:
				break
	return at


## Turn the page slightly early: faders need time before the first new note.
func _count_phrases() -> void:
	var ahead := fmod(_clock()+2.7,CYCLE)
	if ahead < _ahead-CYCLE*.5:
		_phrase += 1
	_ahead = ahead
