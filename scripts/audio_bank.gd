extends RefCounted
## Synthesizes every sound on one low-priority thread, most urgent first.
## A sound which is not ready yet is simply an empty list.

const Dsp = preload("res://scripts/audio_dsp.gd")
const Effects = preload("res://scripts/audio_effects.gd")
const Score = preload("res://scripts/audio_score.gd")
## Menu music starts early, right after the sounds the first race needs.
const FIRST := 14

var _sounds := {}
var _lock := Mutex.new()
var _thread: Thread
var _dsp: Dsp


static func names() -> Array[String]:
	return Effects.ORDER + Score.ORDER


func start() -> void:
	if _thread or complete():
		return
	_dsp = Dsp.new()
	_thread = Thread.new()
	_thread.start(_work.bind(_dsp),Thread.PRIORITY_LOW)


## Blocks for at most the pass in progress. Unfinished work resumes on start().
func stop() -> void:
	if _thread:
		_dsp.cancelled = true
		_thread.wait_to_finish()
	_thread = null
	_dsp = null


func complete() -> bool:
	_lock.lock()
	var done := _sounds.size() == names().size()
	_lock.unlock()
	return done


func find(sound: String) -> Array:
	_lock.lock()
	var found: Array = _sounds.get(sound,[])
	_lock.unlock()
	return found


func _work(dsp: Dsp) -> void:
	var effects := Effects.new(dsp)
	var score := Score.new(dsp)
	var queue: Array[String] = Effects.ORDER.slice(0,FIRST)+Score.ORDER.slice(0,3)+Effects.ORDER.slice(FIRST)+Score.ORDER.slice(3)
	for sound in queue:
		if not find(sound).is_empty():
			continue
		var made: Array = score.make(sound) if sound in Score.ORDER else effects.make(sound)
		if dsp.cancelled:
			return
		_lock.lock()
		_sounds[sound] = made
		_lock.unlock()
