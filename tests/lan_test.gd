extends SceneTree
## Each subtree has an independent network stack. Requires free UDP 28501/28502.
## Run with godot --headless --xr-mode off --script res://tests/lan_test.gd
const LAN := preload("res://scripts/lan_session.gd")

var starts := []
var contacts := []


func _initialize() -> void:
	_run.call_deferred()


func _session(branch: String) -> LAN:
	var world := Node.new()
	world.name = branch
	root.add_child(world)
	set_multiplayer(SceneMultiplayer.new(), world.get_path())
	var session := LAN.new()
	session.name = "LAN"
	world.add_child(session)
	session.race_started.connect(func(mode, bots, ids): starts.append([mode, bots, ids]))
	session.interaction.connect(func(sender, target, action, data):
		contacts.append([session.local_id, sender, target, action, data]))
	return session


func _wait_until(message: String, test: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 4000
	while not test.call():
		if Time.get_ticks_msec() > deadline:
			push_error(message)
			quit(1)
			return false
		await process_frame
	print("PASS ", message)
	return true


func _run() -> void:
	var host := _session("Host")
	var a := _session("Alice")
	var b := _session("Bob")
	host.host()
	a.join_first()
	if not a.busy:
		push_error("Discovery should mark the client busy")
		quit(1)
		return
	if not await _wait_until("UDP discovery and ENet join", func():
		return a.connected and not a.busy and a.ids == host.ids):
		return

	b.join("127.0.0.1")
	if not await _wait_until("shared grid", func():
		return host.ids.size() == 3 and host.ids == b.ids and host.ids == a.ids):
		return

	a.start_race("sprint", 1)
	host.start_race("individual", 6)
	var expected := ["individual", 3, host.ids.duplicate()]
	if not await _wait_until("host starts everyone and caps bots", func():
		return starts == [expected, expected, expected]):
		return

	var pose := {"position": Vector3(5, 0, 0)}
	a.publish(pose)
	if not await _wait_until("relayed pose", func():
		return host.states.get(a.local_id) == pose and b.states.get(a.local_id) == pose):
		return

	var bots := {}
	for i in 3:
		bots[-i - 1] = {"gun": Transform3D.IDENTITY, "pos": Vector3(i, 0, 0)}
	host.publish({"bots": bots})
	if not await _wait_until("hosted bot poses", func():
		return a.states.get(1, {}).get("bots") == bots and b.states.get(1, {}).get("bots") == bots):
		return

	a.interact(b.local_id, "tackle", {"force": 5})
	b.interact(-1, "slap")
	var tackle := [b.local_id, a.local_id, b.local_id, "tackle", {"force": 5}]
	var slap := [1, b.local_id, -1, "slap", {}]
	if not await _wait_until("peer contact and bot contact", func():
		return contacts.size() == 2 and tackle in contacts and slap in contacts):
		return

	var departed := a.local_id
	a.leave()
	if not await _wait_until("departures clean up remote state", func():
		return departed not in host.ids and departed not in b.ids \
			and host.states.is_empty() and b.states.keys() == [1]):
		return
	host.leave()
	if not await _wait_until("returns offline on host departure", func():
		return not b.connected and b.ids == [1] and b.states.is_empty()):
		return
	quit(0)
