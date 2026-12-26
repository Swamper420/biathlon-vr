extends Node
## One trusted LAN lobby. The host owns the starting grid and bots, while
## each player publishes their own pose and resolves incoming contact.

signal race_started(mode: String, bots: int, ids: Array)
signal interaction(sender: int, target: int, action: String, data: Dictionary)
signal disconnected

const MAX_RACERS := 6
const GAME_PORT := 28502
const DISCOVERY_PORT := 28501
const QUERY := "BiathlonVR/4?"
const OFFER := "BiathlonVR/4!"
const Rules := preload("res://scripts/race_rules.gd")
const ACTIONS := ["tackle", "throw", "slap", "windage", "elevation", "shoot"]
## Optional extended avatar pose keys packed into a single compact byte buffer on the wire.
const POSE_KEYS := ["lhand", "rhand", "head", "head_h", "fall_t", "fall_dir", "tech", "item", "carve", "tuck"]
const WIRE_POSE_KEY := "_p"
const _MASK_LHAND := 1 << 0
const _MASK_RHAND := 1 << 1
const _MASK_HEAD := 1 << 2
const _MASK_HEAD_H := 1 << 3
const _MASK_FALL := 1 << 4
const _MASK_POSTURE := 1 << 5
const _MASK_CARVE_TUCK := 1 << 6
const _POS_SCALE := 4000.0 # ±8.19 m at 0.25 mm precision
const _QUAT_SCALE := 32767.0
const _ANG_SCALE := 10000.0 # ±3.27 rad at 0.006 deg precision

var status := "Offline"
var is_host := false
var connected := false
var local_id := 1
var ids: Array = [1]
var busy := false
var states := {}
## What the host chose for this race besides its format: "seed" and "names".
var details := {}

var _socket := PacketPeerUDP.new()
var _peer: ENetMultiplayerPeer
var _next_query := 0
var _next_send := 0
var _deadline := 0
var _racing := false
var _bot_count := 0


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_disconnect)
	multiplayer.server_disconnected.connect(_on_disconnect)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func host() -> void:
	leave()
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_server(GAME_PORT, MAX_RACERS - 1) != OK:
		_peer = null
		status = "Game port busy"
		return
	is_host = true
	connected = true
	multiplayer.multiplayer_peer = _peer
	status = "Hosting"
	if _socket.bind(DISCOVERY_PORT, "0.0.0.0") != OK:
		status = "Hosting by IP only"


func join_first() -> void:
	if busy or _peer != null:
		return
	# Ephemeral client ports let several games discover the same lobby
	# even when running on a single machine.
	if _socket.bind(0, "0.0.0.0") != OK:
		status = "Discovery unavailable"
		return
	_socket.set_broadcast_enabled(true)
	busy = true
	_next_query = 0
	_deadline = Time.get_ticks_msec() + 6000
	status = "Searching LAN"


func join(address: String) -> void:
	if _peer != null or not address.is_valid_ip_address():
		return
	_socket.close()
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(address, GAME_PORT) != OK:
		_peer = null
		busy = false
		status = "Cannot connect"
		return
	busy = true
	multiplayer.multiplayer_peer = _peer
	status = "Joining " + address
	_deadline = Time.get_ticks_msec() + 6000


func leave() -> void:
	if _peer != null:
		_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_peer = null
	is_host = false
	connected = false
	busy = false
	_racing = false
	_bot_count = 0
	local_id = 1
	ids = [1]
	states.clear()
	details = {}
	status = "Offline"
	_socket.close()


func _exit_tree() -> void:
	_socket.close()
	if _peer != null:
		_peer.close()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if busy and now >= _deadline:
		if _peer == null:
			leave()
			status = "No hosts found"
		else:
			_on_disconnect()
		return
	if _racing or not _socket.is_bound():
		return
	if not is_host and now >= _next_query:
		_next_query = now + 1000
		_socket.set_dest_address("255.255.255.255", DISCOVERY_PORT)
		_socket.put_packet(QUERY.to_ascii_buffer())
	for i in mini(_socket.get_available_packet_count(), 32):
		var message := _socket.get_packet().get_string_from_ascii()
		var address := _socket.get_packet_ip()
		if is_host:
			if message == QUERY and ids.size() < MAX_RACERS:
				_socket.set_dest_address(address, _socket.get_packet_port())
				_socket.put_packet((OFFER + str(ids.size())).to_ascii_buffer())
		elif message.begins_with(OFFER):
			var count := message.trim_prefix(OFFER)
			if count.is_valid_int() and int(count) in range(1, MAX_RACERS):
				join(address)
				return


func _on_connected() -> void:
	busy = false
	connected = true
	local_id = multiplayer.get_unique_id()
	status = "Waiting for host"


func _on_disconnect() -> void:
	leave()
	status = "Connection lost"
	disconnected.emit()


func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	if _racing or ids.size() >= MAX_RACERS:
		_peer.disconnect_peer(id)
		return
	ids.append(id)
	_roster.rpc(ids)


func _on_peer_disconnected(id: int) -> void:
	ids.erase(id)
	states.erase(id)


@rpc("authority", "call_remote", "reliable")
func _roster(players: Array) -> void:
	ids = players


func start_race(mode: String, bots: int, extra: Dictionary = {}) -> void:
	if not is_host or _racing or not Rules.STAGES.has(mode):
		return
	_peer.refuse_new_connections = true
	_socket.close()
	_start.rpc(mode, clampi(bots, 0, MAX_RACERS - ids.size()), ids, extra)


@rpc("authority", "call_local", "reliable")
func _start(mode: String, bots: int, players: Array, extra: Dictionary) -> void:
	if not Rules.STAGES.has(mode) or local_id not in players or players.size() > MAX_RACERS:
		return
	details = extra
	states.clear()
	ids = players
	_bot_count = clampi(bots, 0, MAX_RACERS - players.size())
	_racing = true
	status = "Racing"
	race_started.emit(mode, _bot_count, ids.duplicate())


## True when the next publish() will go out, 20 times a second.
func due() -> bool:
	return _racing and ids.size() > 1 and Time.get_ticks_msec() >= _next_send


func publish(state: Dictionary) -> void:
	if not due():
		return
	_next_send = Time.get_ticks_msec() + 50
	_snapshot.rpc(pack_state(state))


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _snapshot(state: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if _racing and sender in ids and var_to_bytes(state).size() <= 16384:
		states[sender] = unpack_state(state)


## Quantizes optional hand/head/fallen/posture fields into a compact byte buffer
## (~43 bytes total when all fields are present) without mutating the input dict.
static func pack_state(state: Dictionary) -> Dictionary:
	var has_any := false
	for key: String in POSE_KEYS:
		if state.has(key):
			has_any = true
			break
	if not has_any:
		return state
	var wire := {}
	for key in state:
		if not (key is String and key in POSE_KEYS):
			wire[key] = state[key]
	var buf := StreamPeerBuffer.new()
	var mask := 0
	var has_lhand: bool = state.get("lhand") is Transform3D and (state.lhand as Transform3D).is_finite()
	var has_rhand: bool = state.get("rhand") is Transform3D and (state.rhand as Transform3D).is_finite()
	var has_head: bool = state.get("head") is Vector3 and (state.head as Vector3).is_finite()
	var has_head_h: bool = (state.get("head_h") is float or state.get("head_h") is int) and is_finite(float(state.head_h))
	var has_fall: bool = (state.get("fall_t") is float or state.get("fall_t") is int) and is_finite(float(state.fall_t))
	var has_posture: bool = state.has("tech") or state.has("item")
	var has_carve_tuck: bool = state.has("carve") or state.has("tuck")
	if has_lhand:
		mask |= _MASK_LHAND
	if has_rhand:
		mask |= _MASK_RHAND
	if has_head:
		mask |= _MASK_HEAD
	if has_head_h:
		mask |= _MASK_HEAD_H
	if has_fall:
		mask |= _MASK_FALL
	if has_posture:
		mask |= _MASK_POSTURE
	if has_carve_tuck:
		mask |= _MASK_CARVE_TUCK
	if mask == 0:
		return wire
	buf.put_u8(mask)
	if has_lhand:
		_put_xform(buf, state.lhand)
	if has_rhand:
		_put_xform(buf, state.rhand)
	if has_head:
		var h: Vector3 = state.head
		buf.put_16(clampi(roundi(h.x * _ANG_SCALE), -32767, 32767))
		buf.put_16(clampi(roundi(h.y * _ANG_SCALE), -32767, 32767))
		buf.put_16(clampi(roundi(h.z * _ANG_SCALE), -32767, 32767))
	if has_head_h:
		buf.put_u16(clampi(roundi(float(state.head_h) * 1000.0), 0, 3000))
	if has_fall:
		buf.put_u16(clampi(roundi(float(state.fall_t) * 1000.0), 0, 15000))
		var fdir := float(state.get("fall_dir", 0.0))
		buf.put_8(clampi(roundi(fdir * 127.0), -127, 127))
	if has_posture:
		buf.put_u8(clampi(_tech_to_byte(state.get("tech", 0)), 0, 255))
		buf.put_u8(clampi(int(state.get("item", 0)), 0, 255))
	if has_carve_tuck:
		buf.put_8(clampi(roundi(float(state.get("carve", 0.0)) * 127.0), -127, 127))
		buf.put_u8(clampi(roundi(float(state.get("tuck", 0.0)) * 255.0), 0, 255))
	wire[WIRE_POSE_KEY] = buf.data_array
	return wire


## Restores compact wire pose bytes back into regular snapshot dictionary fields.
static func unpack_state(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get(WIRE_POSE_KEY)
	if not raw is PackedByteArray or (raw as PackedByteArray).size() < 1 or (raw as PackedByteArray).size() > 96:
		return state
	var out := state.duplicate()
	out.erase(WIRE_POSE_KEY)
	var buf := StreamPeerBuffer.new()
	buf.data_array = raw
	var mask := buf.get_u8()
	if (mask & _MASK_LHAND) != 0 and buf.get_available_bytes() >= 14:
		out["lhand"] = _get_xform(buf)
	if (mask & _MASK_RHAND) != 0 and buf.get_available_bytes() >= 14:
		out["rhand"] = _get_xform(buf)
	if (mask & _MASK_HEAD) != 0 and buf.get_available_bytes() >= 6:
		out["head"] = Vector3(buf.get_16() / _ANG_SCALE, buf.get_16() / _ANG_SCALE, buf.get_16() / _ANG_SCALE)
	if (mask & _MASK_HEAD_H) != 0 and buf.get_available_bytes() >= 2:
		out["head_h"] = buf.get_u16() / 1000.0
	if (mask & _MASK_FALL) != 0 and buf.get_available_bytes() >= 3:
		out["fall_t"] = buf.get_u16() / 1000.0
		var fdir := buf.get_8() / 127.0
		if absf(fdir) > 0.01:
			out["fall_dir"] = fdir
	if (mask & _MASK_POSTURE) != 0 and buf.get_available_bytes() >= 2:
		out["tech"] = buf.get_u8()
		out["item"] = buf.get_u8()
	if (mask & _MASK_CARVE_TUCK) != 0 and buf.get_available_bytes() >= 2:
		out["carve"] = buf.get_8() / 127.0
		out["tuck"] = buf.get_u8() / 255.0
	return out


static func _put_xform(buf: StreamPeerBuffer, xf: Transform3D) -> void:
	var p := xf.origin
	buf.put_16(clampi(roundi(p.x * _POS_SCALE), -32767, 32767))
	buf.put_16(clampi(roundi(p.y * _POS_SCALE), -32767, 32767))
	buf.put_16(clampi(roundi(p.z * _POS_SCALE), -32767, 32767))
	var q := xf.basis.orthonormalized().get_rotation_quaternion().normalized()
	buf.put_16(clampi(roundi(q.x * _QUAT_SCALE), -32767, 32767))
	buf.put_16(clampi(roundi(q.y * _QUAT_SCALE), -32767, 32767))
	buf.put_16(clampi(roundi(q.z * _QUAT_SCALE), -32767, 32767))
	buf.put_16(clampi(roundi(q.w * _QUAT_SCALE), -32767, 32767))


static func _get_xform(buf: StreamPeerBuffer) -> Transform3D:
	var p := Vector3(buf.get_16() / _POS_SCALE, buf.get_16() / _POS_SCALE, buf.get_16() / _POS_SCALE)
	var q := Quaternion(buf.get_16() / _QUAT_SCALE, buf.get_16() / _QUAT_SCALE, buf.get_16() / _QUAT_SCALE, buf.get_16() / _QUAT_SCALE)
	if q.length_squared() < 1e-6:
		q = Quaternion.IDENTITY
	else:
		q = q.normalized()
	return Transform3D(Basis(q), p)


static func _tech_to_byte(value: Variant) -> int:
	if value is int:
		return value
	if value is String:
		match (value as String).to_lower():
			"idle": return 1
			"double_pole", "double": return 2
			"diagonal_stride", "diagonal", "climb": return 3
			"skate": return 4
			"tuck": return 5
			"brake", "snowplow": return 6
			"walk": return 7
			"stand_shoot", "standing": return 8
			"prone_shoot", "prone": return 9
			_: return 0
	return 0


func interact(target: int, action: String, data: Dictionary = {}) -> void:
	if not _racing:
		return
	var owner := 1 if target < 0 else target
	if owner == local_id:
		_receive(local_id, target, action, data)
	elif owner in ids:
		_contact.rpc_id(owner, target, action, data)


@rpc("any_peer", "call_remote", "reliable")
func _contact(target: int, action: String, data: Dictionary) -> void:
	_receive(multiplayer.get_remote_sender_id(), target, action, data)


func _receive(sender: int, target: int, action: String, data: Dictionary) -> void:
	if not _racing or sender not in ids or action not in ACTIONS:
		return
	if target == local_id or (is_host and target >= -_bot_count and target < 0):
		interaction.emit(sender, target, action, data)
