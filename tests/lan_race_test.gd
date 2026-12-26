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
	if not host.held() or not guest.held():
		push_error("Both players should wait for the start signal")
		quit(1)
		return
	if not await _wait("Start signal",func(): return not host.held() and not guest.held()):
		return
	if absf(host.race_time-guest.race_time) > .15 or host.stun > 0:
		push_error("Clocks differ by %.2f s, or a tackle landed before GO" % absf(host.race_time-guest.race_time))
		quit(1)
		return
	if host.field.names[-1] != guest.field.names[-1] or guest.field.names[-1].begins_with("BOT"):
		push_error("Bot names were not shared")
		quit(1)
		return
	# A bot on the next lane starts exactly as close as the host. Send the bots
	# up the course so the host is the only skier within reach.
	for bot in host.field.bots.values():
		bot.distance = 30.0
	if not await _wait("Bots ski clear",func():
		return guest.field.racers.keys().all(func(id): return id > 0 or guest.field.racers[id].progress > 25)):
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
	# Pick the host's poles up, carry them and throw them somewhere else.
	var thief := guest.lan.local_id
	guest.position += host.poles-guest._feet()
	guest.mischief.victim = 1
	guest.mischief.loot = Transform3D(Basis.IDENTITY,host.poles+Vector3.UP)
	if not await _wait("Host sees who holds the poles",func(): return host.field.thief_of(1) == thief):
		return
	guest.field.act(1,"throw",{"landing": Vector3(-6,0,2)})
	guest.mischief.victim = 0
	if not await _wait("They land where they were thrown",func(): return host.poles.distance_to(Vector3(-6,0,2)) < .01 and host.field.thief_of(1) == 0):
		return
	guest.field.act(1,"shoot",{})
	if not await _wait("A shot host goes down for everyone",func(): return host.fallen > 0 and guest.field.racers[1].fallen):
		return
	if not await _wait("3rd-person avatar animates fallen pose",func(): return guest.field.views[1].is_fallen()):
		return
	guest.open_menu()
	await create_timer(.2).timeout
	if guest.paused or not guest.lan.connected or host.field.racers.size() < 6:
		push_error("The race menu must not end or stop a LAN race")
		quit(1)
		return
	host.return_to_menu()
	if not await _wait("Host exit ends race",func(): return guest.state == guest.GameState.MENU):
		return
	quit(0)
