extends SceneTree
## Exercise the same detector as the game with synthesized frames only.
## Run with godot --headless --xr-mode off --script res://tests/breath_test.gd

const Sensor := preload("res://scripts/breath_sensor.gd")
const STEP := .03
var rng := RandomNumberGenerator.new()
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _feed(detector: Sensor.Detector, hz: int, count: int, noise: float, tone := 0.0) -> float:
	var frames := PackedVector2Array()
	frames.resize(roundi(hz * STEP))
	var maximum := 0.0
	for tick in count:
		for i in frames.size():
			# Sum independent uniforms to approximate turbulent air noise.
			var air := rng.randf() + rng.randf() + rng.randf() - 1.5
			var x := noise * air
			if tone > 0:
				x += .08 * sin(TAU * tone * (tick * frames.size() + i) / hz)
			frames[i] = Vector2(x, x)
		detector.consume(frames, hz)
		maximum = maxf(maximum, detector.exhale)
	return maximum


func _run() -> void:
	var sensor := Sensor.new()
	root.add_child(sensor)
	_check(not sensor.enabled and not sensor.live and not sensor.is_processing(), "No startup mic")
	if AudioServer.get_driver_name() == "Dummy":
		sensor.set_enabled(true)
		_check(not sensor.live and sensor.status == "Mic missing", "No driver fallback")
		sensor.set_enabled(false)
		_check(sensor.status == "Mic off" and sensor.exhale == 0, "Disable clears input")
	rng.seed = 12345
	for hz in [16000, 44100, 48000]:
		var d := Sensor.Detector.new()
		_check(_feed(d, hz, 60, .002) == 0.0 and not d.calibrating, "Calibrate against steady room noise")
		_check(_feed(d, hz, 12, .003) == 0.0, "Ambient variation rejected")
		_check(_feed(d, hz, 12, 0, 60) == 0.0, "Low hum rejected")
		_check(_feed(d, hz, 12, 0, 1200) == 0.0, "Narrow tone rejected")
		_feed(d, hz, 35, .002)
		_feed(d, hz, 2, .15)
		_feed(d, hz, 16, .002)
		_check(not d.live, "Click rejected")
		d.mute = .4
		_feed(d, hz, 10, .12)
		_feed(d, hz, 20, .002)
		_check(not d.live, "Rifle noise suppressed")
		var peak := _feed(d, hz, 20, .038)
		_check(d.live and peak > .6 and peak <= 1, "Exhale detected at %d Hz" % hz)
		_feed(d, hz, 60, .002)
		_check(d.exhale < .01 and d.rate == 0, "Release and wait for second puff")
		_feed(d, hz, 20, .038)
		_check(absf(d.rate - 25.0) < .8, "Pulse timing at %d Hz" % hz)
		_feed(d, hz, 245, .002)
		_check(not d.live and d.rate == 0, "Idle fallback")
		_feed(d, hz, 20, .038)
		_feed(d, hz, 75, 0)
		_check(not d.live, "Muted device fallback")
	print("Breath tests finished, %d failures" % failures)
	quit(1 if failures else 0)
