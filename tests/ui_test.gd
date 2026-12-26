extends SceneTree
## Menu pages, pointer targets, keyboard focus and painting of every panel state.
const Display = preload("res://scripts/race_display.gd")
const Menu = Display.Menu
var failures := 0
var game: BiathlonGame


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS ",message)
	else:
		push_error(message)
		failures += 1


func _active() -> Array:
	var ids := []
	for child in game._menu_root.get_children():
		if child is DiegeticButton and child.is_active():
			ids.append(child.page+":"+child.action_id)
	ids.sort()
	return ids


func _expected(page: String, missing: Array) -> Array:
	var ids := []
	for id: String in Menu.rects(page):
		if id not in missing:
			ids.append(page+":"+id)
	ids.sort()
	return ids


## Aim the right controller at every visible button and read what it hits.
func _point_at_all() -> Dictionary:
	var found := {}
	for i in 2:
		await physics_frame
	game.is_vr_active = true
	for child in game._menu_root.get_children():
		if child is DiegeticButton and child.is_active():
			game._right_hand.look_at_from_position(game.global_position+Vector3(.25,1.1,-.3),child.global_position)
			var hit := game._raycast_button()
			if hit == child:
				found[child.action_id] = true
	game.is_vr_active = false
	return found


func _reach_by_keys() -> Dictionary:
	var pages: Menu = game._menu_root.pages
	pages.focus = ""
	game._menu_root.navigate(KEY_DOWN)
	var seen := {pages.focus: true}
	var queue := [pages.focus]
	while not queue.is_empty():
		var from: String = queue.pop_back()
		for key: int in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:
			pages.focus = from
			game._menu_root.navigate(key)
			if not seen.has(pages.focus):
				seen[pages.focus] = true
				queue.append(pages.focus)
	return seen


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.score_path = ""
	root.add_child(game)
	await process_frame
	game.set_process(false)
	await _pages()
	_actions()
	await _painting()
	game.return_to_menu()
	await create_timer(.4).timeout
	quit(1 if failures else 0)


func _pages() -> void:
	var menu := game._menu_root
	_check(_active() == _expected("main",["leave"]),"Main page enables only its own colliders, without Leave")
	for page: String in Menu.PAGES:
		menu.open(page)
		var expected := _expected(page,["leave"])
		_check(_active() == expected,"Only %s colliders are active" % page)
		var found := await _point_at_all()
		_check(found.size() == expected.size(),"Pointer reaches every %s button" % page)
		var keys := _reach_by_keys()
		_check(keys.size() == expected.size(),"Arrow keys reach every %s button" % page)
		for id: String in Menu.rects(page):
			var r: Rect2 = Menu.rects(page)[id]
			if not Rect2(Vector2.ZERO,Menu.SIZE).encloses(r) or r.size.y*Menu.SCALE < .2:
				_check(false,"%s is on the panel and at least 20 cm tall" % id)
	for key: String in GameSettings.OPTIONS:
		_check(Menu.rects("settings").has("opt_"+key),"Settings offer "+key)
	menu.open("main")
	game.lan.busy = true
	game._update_hud()
	_check(_active() == _expected("main",["host","join"]),"A lobby search offers Cancel instead of Host and Join")
	_check(menu.is_locked("sprint") and menu.is_locked("bots") and not menu.is_locked("mic"),"Race choices lock while joining")
	game._on_menu_action("sprint")
	_check(game.state == game.GameState.MENU,"A locked button does nothing")
	game.lan.busy = false
	game._update_hud()


func _actions() -> void:
	var menu := game._menu_root
	game._on_menu_action("settings")
	_check(menu.pages.page == "settings","Settings opens")
	var before := GameSettings.value("conditions")
	game._on_menu_action("opt_conditions")
	_check(GameSettings.value("conditions") != before,"An option cycles")
	GameSettings.values.clear()
	game._on_menu_action("back")
	game._on_menu_action("help")
	_check(menu.pages.page == "help","Help opens")
	game._on_menu_action("sprint")
	_check(game.state == game.GameState.SKIING and _active().is_empty(),"No menu collider is active during a race")
	game.return_to_menu()
	_check(menu.pages.page == "main" and _active() == _expected("main",["leave"]),"The menu returns to its main page")
	game._on_menu_action("bots")
	_check(game.bot_count == 1 and menu.pages.pressed == "bots","Bots cycle with press feedback")
	game.bot_count = 0
	game.best_sprint_time = 95.44
	game._update_hud()
	_check(menu.content.best[0] == "1:35.4","Personal bests read as minutes and seconds")
	game.best_sprint_time = 0


func _painting() -> void:
	var hud: Display = game._hud
	var wrist: Display = game._wrist_hud
	hud.source = Callable()
	wrist.source = Callable()
	game._set_state(game.GameState.SKIING)
	_check(wrist.get_parent() == game._left_hand and wrist.visible,"Left-wrist VR sports watch is mounted on the left controller")
	_check(hud.position.y < 0.0 and hud.position.z <= -1.8,"Minimal glance HUD sits comfortably below eye level, never high up")
	var ski := {"wrist": true,"place": "P3 / 6","title": "LAP   2 / 4","progress": .4,"prompt": "","hint": "","alert": false,
		"speed": 7.41,"bpm": 154.2,"time": 95.4,"stamina": 80.0,"grade": 4.0,"togo": 150.0}
	var spots := []
	for i in 6:
		spots.append({"at": i*.17,"penalty": i == 4,"range": i == 5,"color": Color.RED,"local": i == 0})
	var gaps := [{"label": "Maximiliana Konstantinopolous","gap": 123.4,"unit": "s","ahead": true,"color": Color.RED},
		{"label": "BOT 2","gap": 12.0,"unit": "m","ahead": false,"color": Color.BLUE}]
	var shoot := {"wrist": true,"place": "TRAINING","title": "MAT   03","progress": .4,"prompt": "Pull bolt   ← 12°   •   W +3","hint": "Miss   4 cm right","alert": true,
		"breath": .4,"settling": true,"phase": "Settled","practice": true,"impacts": [Vector2(.2,.4),Vector2(-9,3)],"rounds": [true,false],"mask": 1,"ammo": 3,"wind": -4.1}
	var lap := {"ski": 27.0,"range": 12.0,"penalty": 8.0,"hits": 4,"elapsed": 47.0}
	var done := {"title": "FINISH","caption": "1:35.4","rows": [lap,lap],"details": "11 m/s","results": "1   YOU   95.4 s","prompt": "Left Y for menu"}
	var ranking := []
	for i in 6:
		ranking.append({"rank": i+1,"name": "SKIER %d" % i,"time": 90.0+i if i < 5 else 0.0,"gap": float(i),"color": Color.RED,"local": i == 2})
	var states := {
		"bare skiing": {"wrist": true,"place": "P1 / 1","title": "","progress": 0.0,"prompt": "","hint": "","alert": false},
		"skiing": ski,
		"skate flow": ski.merged({"technique": "skate","flow": 0.85,"flow_combo": 5}),
		"snowplow brake": ski.merged({"technique": "brake"}),
		"map and gaps": ski.merged({"map": spots,"gaps": gaps,"drafting": true,"rhythm": 1.0}),
		"penalty": ski.merged({"penalties": 5,"title": "PENALTY ×5","map": spots},true),
		"countdown": {"wrist": false,"countdown": "3"},
		"go": {"wrist": false,"countdown": "GO"},
		"splash": {"wrist": false,"splash": {"title": "CLEAN 5/5!","sub": "5 / 5","good": true}},
		"empty splash": {"wrist": false,"splash": {"title": "MISSED"}},
		"practice range": shoot,
		"empty range": {"wrist": true,"place": "P1 / 2","title": "","progress": 0.0,"prompt": "","hint": "","alert": false,"breath": 0.0},
		"plain finish": done,
		"empty finish": {"title": "FINISH","rows": [],"results": ""},
		"ranked finish": done.merged({"results_rows": ranking,"medal": "bronze","time": 92.0,"previous_best": 91.0,"hits": 8,"shots": 10}),
		"record": done.merged({"title": "PERSONAL BEST","results_rows": ranking.slice(0,1),"rows": [lap,lap,lap,lap],"time": 90.0,"previous_best": 191.0},true),
	}
	for id: String in states:
		var target := wrist if states[id].get("wrist", false) else hud
		var count := target.repaints
		target.update_panel(states[id].duplicate(true))
		await process_frame
		await process_frame
		_check(target.repaints == count+1,"Paints "+id)
	wrist.update_panel(ski.duplicate())
	await process_frame
	var count := wrist.repaints
	wrist.update_panel(ski.merged({"speed": 7.42,"bpm": 154.3,"time": 95.8,"stamina": 80.3},true))
	await process_frame
	_check(wrist.repaints == count,"Changes too small to read do not repaint")
	# Minimal glance HUD ignores telemetry-only changes so it stays crisp and zero-overhead.
	hud.update_panel({"wrist": false,"prompt": "","hint": "","speed": 5.0,"bpm": 120.0})
	await process_frame
	count = hud.repaints
	hud.update_panel({"wrist": false,"prompt": "","hint": "","speed": 11.0,"bpm": 175.0})
	await process_frame
	_check(hud.repaints == count,"Minimal glance HUD ignores background telemetry ticks")
	game._menu()
	_check(not wrist.visible,"Wrist watch hides in menu")
	var menu := game._menu_root
	for page: String in Menu.PAGES:
		menu.open(page)
		for vr: bool in [false,true]:
			for online: bool in [false,true]:
				count = menu.repaints
				var values := menu.content.duplicate()
				values.merge({"vr": vr,"connected": online,"enabled": online,"mic_level": 4,"best": ["1:35.4"],"hover": "back" if vr else "",
					"locked": Menu.rects(page).keys() if online else [],"status": "Joining 192.168.100.200"},true)
				menu.update_panel(values)
				await process_frame
				await process_frame
				_check(menu.repaints == count+1,"Paints %s, vr %s, online %s" % [page,vr,online])
	menu.pointer.aim(Transform3D(Basis.IDENTITY,menu.global_transform*Vector3(.3,.2,2)).looking_at(menu.global_transform*Vector3(.3,.2,0)),menu.global_transform,Menu.SIZE*Menu.SCALE,true)
	var dot: Vector3 = menu.pointer._dot.global_position
	_check(dot.distance_to(menu.global_transform*Vector3(.3,.2,0)) < .01,"The pointer dot sits where the ray meets the panel")
