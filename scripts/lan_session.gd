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
	_snapshot.rpc(state)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _snapshot(state: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if _racing and sender in ids and var_to_bytes(state).size() <= 16384:
		states[sender] = state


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
