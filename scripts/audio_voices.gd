extends Node
## Fixed pool of positioned players. A sound may wait for its travel time.

var _players: Array[AudioStreamPlayer3D] = []
var _waiting := PackedFloat32Array()
var _next := 0


func build(size: int, reach: float) -> void:
	for i in size:
		var player := AudioStreamPlayer3D.new()
		# Full level within reach metres, then -6 dB per doubling of distance.
		player.unit_size = reach
		player.max_db = 0
		player.attenuation_filter_cutoff_hz = 7000
		player.attenuation_filter_db = -14
		player.panning_strength = .8
		add_child(player)
		_players.append(player)
	_waiting.resize(size)
	_waiting.fill(-1)


func emit(stream: AudioStream, bus: String, at: Vector3, db: float, pitch: float, delay: float) -> void:
	var slot := _next
	for i in _players.size():
		var k := (_next+i)%_players.size()
		if not _players[k].playing and _waiting[k] < 0:
			slot = k
			break
	_next = (slot+1)%_players.size()
	var player := _players[slot]
	player.stop()
	player.stream = stream
	player.bus = bus
	player.position = at
	player.volume_db = db
	player.pitch_scale = pitch
	_waiting[slot] = delay
	if delay < .012:
		_start(slot)


func silence() -> void:
	_waiting.fill(-1)
	for player in _players:
		player.stop()


func _start(slot: int) -> void:
	_waiting[slot] = -1
	_players[slot].play()


func _process(delta: float) -> void:
	for i in _players.size():
		if _waiting[i] >= 0:
			_waiting[i] -= delta
			if _waiting[i] < 0:
				_start(i)
