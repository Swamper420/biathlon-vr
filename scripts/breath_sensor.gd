extends Node
## Opt-in local breathing input. Samples go directly from the input ring buffer
## to the detector. There is no playback bus, file or networking path.
## A sustained airy sound is a game input, not a measure of respiratory health.

var enabled := false
var live: bool:
	get: return _active and _stalled < .25 and _detector.live
var exhale: float:
	get: return _detector.exhale if live else 0.0
var rate: float:
	get: return _detector.rate if live else 0.0
var status: String:
	get:
		if not enabled:
			return "Mic off"
		if not _active or _stalled > .8:
			return "Mic missing"
		if _detector.calibrating:
			return "Mic calibrating"
		if _detector.silent > 2.0:
			return "Mic silent"
		return "Mic active" if live else "Mic listening"

var _active := false
var _stalled := 0.0
var _received := false
var _detector := Detector.new()


func _ready() -> void:
	set_process(false)


func set_enabled(value: bool) -> void:
	if value == enabled:
		return
	enabled = value
	if not value:
		_stop()
		return
	if not ProjectSettings.get_setting("audio/driver/enable_input", false):
		return
	if AudioServer.get_driver_name() == "Dummy":
		return
	_active = AudioServer.set_input_device_active(true) == OK
	set_process(_active)


func _stop() -> void:
	set_process(false)
	if _active:
		AudioServer.set_input_device_active(false)
	_active = false
	_stalled = 0.0
	_received = false
	_detector = Detector.new()


func _exit_tree() -> void:
	set_enabled(false)


func suppress(seconds: float) -> void:
	# Prevent a rifle crack leaking from speakers from triggering a puff.
	_detector.mute = maxf(_detector.mute, seconds)


func _process(delta: float) -> void:
	_stalled += delta
	var hz := AudioServer.get_input_mix_rate()
	var available := AudioServer.get_input_frames_available()
	# Some low-latency headset drivers have a ring shorter than one window.
	var minimum := mini(ceili(hz * .022), AudioServer.get_input_buffer_length_frames() >> 1)
	if hz > 0.0 and available >= maxi(1, minimum):
		# Discard stale audio after a long render stall. Never queue raw frames.
		var count := mini(available, int(hz * .060))
		if available > count:
			AudioServer.get_input_frames(available - count)
		var frames := AudioServer.get_input_frames(count)
		if not frames.is_empty():
			_received = true
			_stalled = 0.0
			_detector.consume(frames, hz)
	if _stalled > (1.0 if _received else 4.0):
		_stop()


class Detector:
	## Track the background level separately from likely breath bursts. Attack,
	## release and a refractory period keep one puff from counting repeatedly.
	const CALIBRATION := 1.5
	const EXPIRY := 7.0
	var calibrating := true
	var live := false
	var exhale := 0.0
	var rate := 0.0
	var mute := 0.0
	var silent := 0.0
	var _noise := 0.0
	var _calibrated := 0.0
	var _burst := 0.0
	var _gap := 1.0
	var _age := INF
	var _triggered := false
	var _baseline := 0.0
	var _filtered := 0.0


	func consume(frames: PackedVector2Array, hz: float) -> void:
		if frames.is_empty() or hz <= 0.0:
			return
		var dt := frames.size() / hz
		# Sample at ~12 kHz to keep the workload independent of the headset's
		# mix rate. Reject DC, deep rumble, clicks and steady pitched sounds.
		var stride := maxi(1, roundi(hz / 12000.0))
		var low := 1.0 - exp(-TAU * 220 * stride / hz)
		var high := 1.0 - exp(-TAU * 3800 * stride / hz)
		var energy := 0.0
		var peak := 0.0
		var crossings := 0
		var samples := 0
		for i in range(0, frames.size(), stride):
			var pair := frames[i]
			var x := (pair.x + pair.y) * .5
			_baseline += (x - _baseline) * low
			var prev := _filtered
			_filtered += (x - _baseline - _filtered) * high
			if prev * _filtered < 0:
				crossings += 1
			energy += _filtered * _filtered
			peak = maxf(peak, absf(_filtered))
			samples += 1
		var rms := sqrt(energy / samples)
		var crest := peak / maxf(.000001, rms)
		var airy := crossings > dt * 950 and crest > 1.85 and crest < 6.5
		_update(dt, rms, airy)


	func _update(dt: float, rms: float, airy: bool) -> void:
		_age += dt
		mute = maxf(0, mute - dt)
		silent = silent + dt if rms < .00001 else 0.0
		if calibrating:
			if mute <= 0:
				_calibrated += dt
				_noise += (rms - _noise) * dt / _calibrated
				calibrating = _calibrated < CALIBRATION
			return

		var threshold := maxf(.00032, _noise * 2.6)
		if mute <= 0 and airy and rms > threshold:
			_burst += dt
			_gap = 0.0
		else:
			_gap += dt
			if _gap > .085:
				_burst = 0.0
			if _gap > .22:
				_triggered = false

		# A sustained fan or a shift in room noise should become background.
		if mute <= 0 and (_burst == 0.0 or _burst > 2.4):
			var speed := 1.5 if rms < _noise else .7
			_noise = lerpf(_noise, rms, 1.0 - exp(-speed * dt))

		if not _triggered and _burst >= .13 and _age >= .8:
			if _age <= EXPIRY:
				var cadence := 60.0 / _age
				rate = lerpf(rate, cadence, .4) if rate > 0 else cadence
			_age = 0
			_triggered = true
		live = _age < EXPIRY and silent < 2.0
		if not live:
			rate = 0
		var target := 0.0
		if live and _triggered and _burst <= 2.4 and _gap <= .085 and mute <= 0:
			target = clampf(.3 + log(maxf(1, rms / threshold)) * .34, .3, 1)
		exhale = lerpf(exhale, target, 1.0 - exp(-dt * (18 if target > exhale else 7)))
