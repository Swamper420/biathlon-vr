extends SceneTree
## Two complete game scenes with independent viewports and multiplayer APIs.
var host: BiathlonGame
var guest: BiathlonGame


func _initialize() -> void:
	_run.call_deferred()


func _player(branch: String) -> BiathlonGame:
	var viewport := SubViewport.new()
	viewport.name = branch
	viewport.own_world_3d = true
	root.add_child(viewport)
	set_multiplayer(SceneMultiplayer.new(),viewport.get_path())
	var player: BiathlonGame = load("res://scenes/main.tscn").instantiate()
	viewport.add_child(player)
	return player


func _wait(message: String, condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 4000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			push_error(message)
			quit(1)
			return false
		await process_frame
	print("PASS ",message)
	return true


func _run() -> void:
	host = _player("Host")
	guest = _player("Guest")
	host._on_menu_action("host")
	guest._on_menu_action("join")
	if not await _wait("Joined lobby",func(): return guest.lan.connected and guest.lan.ids.size() == 2):
		return
	host.bot_count = 4
	host.start_race()
	if not await _wait("All six racers visible",func():
		return guest.field.racers.size() == 6 and host.field.racers.size() == 6):
		return
	guest.field.contact("tackle")
	if not await _wait("Tackle reaches host",func(): return host.stun > 0):
		return
	for player in [guest,host]:
		player._set_state(BiathlonGame.GameState.SHOOTING)
		player.position = host._course.lane_position(host.lane)
	host._pole_action()
	host._rifle.desktop_key(KEY_G)
	if not await _wait("Shared range",func():
		return guest.field.racers[1].drawn and not host.field.racers[guest.lan.local_id].ski):
		return
	await create_timer(1.25).timeout
	for action in ["windage","elevation","slap","throw"]:
		guest.field.contact(action)
		if not await _wait(action,func(): return host.notice_time > 1.25):
			return
		host.notice_time = 0
		await create_timer(.4).timeout
	if not await _wait("Sight and pole changes replicated",func():
		return host._rifle.windage == 4 and host._rifle.elevation == 4 and guest.field.racers[1].poles.z > 3):
		return
	host.return_to_menu()
	if not await _wait("Host exit ends race",func(): return guest.state == guest.GameState.MENU):
		return
	quit(0)
