class_name BiathlonSoundFX
extends Node
## Self-contained procedural 16-bit PCM AudioStreamWAV synthesizer for Biathlon VR.

const SAMPLE_RATE := 22050

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _next_idx: int = 0
var _glide := AudioStreamPlayer.new()


func _ready() -> void:
	add_child(_glide)
	_glide.stream = _make_glide()
	for i in range(8):
		var player := AudioStreamPlayer.new()
		player.volume_db = -3.0
		add_child(player)
		_pool.append(player)

	_streams["rifle_shot"] = _make_rifle_shot()
	_streams["bolt_cycle"] = _make_bolt_cycle()
	_streams["dry_fire"] = _make_click(260.0, 0.04)
	_streams["target_hit"] = _make_target_ping()
	_streams["target_miss"] = _make_snow_thud()
	_streams["ski_push"] = _make_ski_swoosh()
	_streams["heartbeat"] = _make_heartbeat()
	_streams["ui_click"] = _make_click(720.0, 0.05)
	_streams["start_beep"] = _make_tone(880.0, 0.22, 0.45)
	_streams["lap_chime"] = _make_double_tone(660.0, 990.0, 0.26)
	_streams["finish_horn"] = _make_double_tone(523.25, 783.99, 0.55)


func play(sfx_name: String, volume_db: float = -3.0, pitch_scale: float = 1.0) -> void:
	if not _streams.has(sfx_name) or _pool.is_empty():
		return
	var player := _pool[_next_idx]
	_next_idx = (_next_idx + 1) % _pool.size()
	player.stream = _streams[sfx_name]
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	player.play()


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := clampf(samples[i], -1.0, 1.0)
		var pcm := int(round(v * 32767.0))
		data.encode_s16(i * 2, pcm)
	wav.data = data
	return wav


func _make_rifle_shot() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.28)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42022
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 28.0)
		var crack := exp(-t * 140.0) * sin(TAU * 180.0 * t) * 0.65
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.35)
		samples[i] = (lp * env * 0.9 + crack) * 0.9
	return _make_wav(samples)


func _make_bolt_cycle() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.24)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var c1 := exp(-pow((t - 0.04) / 0.012, 2.0)) * sin(TAU * 1100.0 * t)
		var c2 := exp(-pow((t - 0.14) / 0.014, 2.0)) * sin(TAU * 820.0 * t)
		var scrape := exp(-pow((t - 0.09) / 0.03, 2.0)) * rng.randf_range(-0.4, 0.4)
		samples[i] = (c1 * 0.45 + c2 * 0.5 + scrape * 0.35)
	return _make_wav(samples)


func _make_target_ping() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.42)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 9.5)
		var ring := sin(TAU * 1320.0 * t) * 0.55 + sin(TAU * 2640.0 * t) * 0.28 + sin(TAU * 1975.0 * t) * 0.17
		var thwack := exp(-t * 90.0) * sin(TAU * 240.0 * t) * 0.4
		samples[i] = ring * env + thwack
	return _make_wav(samples)


func _make_snow_thud() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.16)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 24.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.12)
		samples[i] = lp * env * 0.65
	return _make_wav(samples)


func _make_ski_swoosh() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.22)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var norm := t / 0.22
		var env := sin(PI * norm) * 0.45
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.22)
		samples[i] = lp * env
	return _make_wav(samples)


func _make_heartbeat() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.28)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var lub := exp(-pow((t - 0.04) / 0.025, 2.0)) * sin(TAU * 62.0 * t)
		var dub := exp(-pow((t - 0.15) / 0.022, 2.0)) * sin(TAU * 52.0 * t) * 0.75
		samples[i] = (lub + dub) * 0.7
	return _make_wav(samples)


func _make_click(freq: float, dur: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		samples[i] = sin(TAU * freq * t) * exp(-t * 65.0) * 0.55
	return _make_wav(samples)


func _make_tone(freq: float, dur: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := minf(t * 60.0, 1.0) * exp(-t * 5.0)
		samples[i] = sin(TAU * freq * t) * env * amp
	return _make_wav(samples)


func _make_double_tone(f1: float, f2: float, dur: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var half := dur * 0.45
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := f1 if t < half else f2
		var local_t := t if t < half else (t - half)
		var env := minf(local_t * 60.0, 1.0) * exp(-local_t * 6.0)
		samples[i] = (sin(TAU * freq * t) * 0.7 + sin(TAU * freq * 1.5 * t) * 0.25) * env * 0.55
	return _make_wav(samples)


func _make_glide() -> AudioStreamWAV:
	# Two filtered bands capture soft powder and a brighter edge scraping ice.
	var count := SAMPLE_RATE*2
	var data := PackedFloat32Array()
	data.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 781
	var low := 0.0
	var high := 0.0
	var drift := 0.0
	for i in count:
		var noise := rng.randf_range(-1,1)
		low = lerpf(low,noise,.045)
		high = lerpf(high,noise,.45)
		drift = lerpf(drift,noise,.002)
		var fade := smoothstep(0,200,minf(i,count-i))
		data[i] = (low*1.6 + (high-low)*.24)*(.72+drift*4)*fade
	var stream := _make_wav(data)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = count
	return stream


func glide(speed: float, edging: float, draft: bool) -> void:
	if speed < .25:
		if _glide.playing:
			_glide.stop()
		return
	var ratio := clampf(speed/11.5,0,1)
	_glide.volume_db = linear_to_db(.32*ratio*(1.0+.45*edging)) - (3 if draft else 0)
	_glide.pitch_scale = .68 + ratio*.5 + edging*.32
	if not _glide.playing:
		_glide.play()
