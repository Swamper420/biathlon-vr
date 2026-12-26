extends SceneTree
## Synthesis, buses, positioning and teardown. Runs on the Dummy driver.

const REQUIRED := [
	"rifle_shot", "bolt_cycle", "dry_fire", "target_hit", "target_miss", "ski_push", "heartbeat", "ui_click",
	"start_beep", "lap_chime", "finish_horn", "mag_in", "poles", "step", "inhale", "exhale", "ui_hover",
	"count", "go", "medal", "bump", "alert", "pass",
]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS ",message)
	else:
		push_error(message)
		failures += 1


func _buses() -> Array:
	var names := []
	for i in AudioServer.bus_count:
		names.append(AudioServer.get_bus_name(i))
	return names


func _run() -> void:
	# A muted capture bus from the microphone feature must come through untouched.
	AudioServer.add_bus()
	AudioServer.set_bus_name(1,"BreathInput")
	AudioServer.set_bus_mute(1,true)
	AudioServer.set_bus_volume_db(1,-7)

	var hasty := BiathlonSoundFX.new()
	var began := Time.get_ticks_msec()
	root.add_child(hasty)
	_check(Time.get_ticks_msec()-began < 150,"Startup leaves synthesis to the background")
	hasty.play("rifle_shot")
	hasty.play_at("target_hit",Vector3.ONE)
	hasty.react("hit")
	hasty.free()
	var buses := _buses()

	var sfx := BiathlonSoundFX.new()
	root.add_child(sfx)
	_check(_buses() == buses and buses.size() == 6,"Buses are created once")
	var limiters := 0
	for i in AudioServer.get_bus_effect_count(0):
		limiters += int(AudioServer.get_bus_effect(0,i) is AudioEffectHardLimiter)
	_check(limiters == 1,"One limiter protects the master")

	var deadline := Time.get_ticks_msec()+90000
	while not sfx._bank.complete() and Time.get_ticks_msec() < deadline:
		await create_timer(.1).timeout
	var missing := []
	for sound: String in REQUIRED+Array(sfx.Bank.names()):
		if sfx._pick(sound) == null:
			missing.append(sound)
	_check(missing.is_empty(),"Every sound resolves %s" % [missing])
	_check(sfx._pick("nonsense") == null,"Unknown names stay silent")
	var faulty := []
	var stems := 0
	for sound: String in sfx.Bank.names():
		for wav: AudioStreamWAV in sfx._bank.find(sound):
			if not _clean(wav):
				faulty.append(sound)
			if sound in sfx.Bank.Score.ORDER.slice(0,5) and wav.loop_end-wav.loop_begin == 756000:
				stems += 1
	_check(faulty.is_empty(),"No clipping, offset or clicks %s" % [faulty])
	_check(stems == 5,"Melodic stems share one exact loop length")

	var wind := Vector3(2,0,0)
	sfx.tick(.01,1,wind,Transform3D.IDENTITY)
	sfx.play_at("target_hit",Vector3(0,1,-50),-1)
	var waiting: float = Array(sfx._voices._waiting).max()
	_check(waiting > .13 and waiting < .17,"Sound from the targets takes about 0.15 s")
	await create_timer(.35).timeout
	var ringing := sfx._voices._players.filter(func(p: AudioStreamPlayer3D) -> bool: return p.playing)
	_check(ringing.size() == 1 and ringing[0].position.z == -50,"Delayed impact plays at the target")
	for event: String in ["start","hit","miss","clean","lap","finish","record","unknown"]:
		sfx.react(event)
	sfx.glide(9,.2,true)
	for state in [1,2,3,0]:
		sfx.tick(.01,state,wind,Transform3D.IDENTITY)
		await create_timer(.2).timeout
	var music: Node = sfx._music
	_check(music._players.pad.playing and music._players.arp.playing and not music._players.finale.playing,"Menu theme returns after a race")
	_check(sfx._ambience._loops.wind.playing and sfx._ambience._loops.ski_glide.playing,"Beds follow wind and speed")

	var saved := GameSettings.values.duplicate()
	for entry: Array in [["master","Master"],["music","Music"],["crowd","Crowd"]]:
		var index := AudioServer.get_bus_index(entry[1])
		GameSettings.values[entry[0]] = 0
		sfx.apply_settings()
		var silent := AudioServer.is_bus_mute(index)
		GameSettings.values[entry[0]] = 4
		sfx.apply_settings()
		_check(silent and not AudioServer.is_bus_mute(index) and is_zero_approx(sfx._levels[entry[1]]),"%s mutes at 0 and returns" % entry[1])
	GameSettings.values = saved
	_check(AudioServer.get_bus_index("BreathInput") == 1 and AudioServer.is_bus_mute(1) and AudioServer.get_bus_volume_db(1) == -7
		and AudioServer.get_bus_effect_count(1) == 0,"Microphone bus is untouched")
	for i in range(2,AudioServer.bus_count):
		_check(AudioServer.get_bus_send(i) == &"Master","%s feeds the master only" % AudioServer.get_bus_name(i))

	var bank: RefCounted = sfx._bank
	sfx.play("roar")
	sfx.free()
	_check(bank._thread == null,"Loader thread is joined on exit")
	quit(1 if failures else 0)


## Loops must meet at the seam, one-shots must start and end at rest.
func _clean(wav: AudioStreamWAV) -> bool:
	var data := wav.data
	var words := data.size()/2
	var channels := 2 if wav.stereo else 1
	var stride := maxi(1,words/8000)|1
	var top := 0
	var sum := 0.0
	var seen := 0
	for i in range(0,words,stride):
		var value := data.decode_s16(i*2)
		top = maxi(top,absi(value))
		sum += value
		seen += 1
	var first := data.decode_s16(wav.loop_begin*channels*2)
	var last := data.decode_s16((wav.loop_end-1 if wav.loop_mode else words/channels-1)*channels*2)
	if top > 31000 or top < 500 or absf(sum/seen) > 700:
		return false
	return absi(first-last) < 6000 if wav.loop_mode else absi(first) < 400 and absi(last) < 400
