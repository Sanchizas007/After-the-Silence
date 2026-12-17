extends SceneTree

const Main = preload("res://main.gd")
const Trip = preload("res://expedition.gd")
const Crossing = Trip.Crossing
var app: Main
var game: Main.Session
var failures := 0
var args := OS.get_cmdline_user_args()
var folder := OS.get_environment("ATS_TEST_DIR")


func _initialize() -> void:
	preload("res://voice_player.gd").enabled = false
	_run.call_deferred()


func _run() -> void:
	if "--packs" in args:
		for pack in Main.Session.LevelStream.PACKS:
			_check(ProjectSettings.load_resource_pack(args[0].path_join(pack + ".pck"), false), "Mount " + pack)
	app = preload("res://main.tscn").instantiate()
	app.saves = Main.Saves.new("user://crossing-test-%d-" % Time.get_ticks_usec())
	root.add_child(app)
	app._set_language("en" if "--english" in args else "ru")
	await _wait(5)
	if "--previous" in args:
		var saved := Main.Saves.new(folder.path_join("v20-")).read(2)
		_check(not saved.is_empty() and app.saves.write(3,saved), "Seed earlier manual save")
		app._home()
		await _wait(4)
		_check(app._rows.get_global_rect().end.y < app._hint.position.y, "Settings clear of save details")
	await _menu("Глава II   ·   Переправа")
	await _menu("Начать главу II")
	if not app.game:
		_check(false,"Cannot start via menu")
		await _finish()
		return
	game = app.game
	await _wait(100)
	_check(game._voiced and not game._journey._portrait.visible, "The chapter opens with narration read aloud")
	await _travel(Trip.Place.LANDING)
	_check(not game._voiced, "Narration ends with its scene")
	_check(game.trip.day == 5 and game.iryna.visible, "Direct chapter start")
	if "--previous" in args:
		_check(app.saves.read(3).get("place") == Trip.Place.MOTEL, "Direct start keeps manual slots")
		var old := Main.Saves.new(folder.path_join("v20-"))
		for slot in [1,2]:
			var state := old.read(slot)
			if state.is_empty():
				_check(false,"Missing v20-%d.cfg" % slot)
				await _finish()
				return
			_check(app.saves.write(1,state), "Import inn slot")
			app._dispose()
			app._home()
			await _wait(4)
			await _menu("Продолжить")
			game = app.game
			await _wait(7)
			_check(game._dialogue.visible == (slot == 1), "Resume dawn")
			await _lines()
			await _point(Vector2(219,196))
			await _lines()
			await _pick(&"cancel" if slot == 1 else &"to_bridge")
		await _resume(1)
		await _travel(Trip.Place.LANDING)
		_check(game.trip.notes.has_all([&"route_public",&"mail"]), "Previous choices")
	if failures:
		await _finish()
		return
	await _visit(&"warm_door", Vector2(1428,277))
	_check(game.trip.place == Trip.Place.LANDING, "Bridge clues required")
	await _visit(&"gap")
	await _visit(&"blue_rope")
	await _visit(&"sled", Vector2(231,733))
	await _pick(&"cancel" if "--english" in args else &"fix_sled")
	await _lines()
	await _visit(&"notices")
	await _visit(&"warm_door")
	await _pick(&"enter_shelter")
	await _travel(Trip.Place.SHELTER)
	if failures:
		await _finish()
		return
	await _visit(&"kettle")
	await _visit(&"coats")
	await _visit(&"keeper", Vector2(1435,441))
	await _visit(&"mitten")
	await _pick(&"send_word")
	await _lines()
	await _visit(&"cot")
	await _pick(&"sleep")
	await _wait(98)
	await _resume(1)
	await _wait(440)
	_check(game.trip.day == 6 and game.iryna.visible and game.trip.notes.has(&"sent"), "Overnight restore")
	await _lines()
	await _visit(&"corridor")
	_check(_painting() == "stairwell.png", "Stepping out of the shelter is shown, not just told")
	await _pick(&"downstairs")
	await _wait(3)
	# The abduction is a film strip: the picture changes with the line, and a save
	# in the middle of it comes back to the same picture.
	var strip := ["stairwell.png","stairwell.png","stairs_men.png","stairs_men.png","seized.png","seized.png","sleeve.png","mug.png","mug.png"]
	var seen: Array[String] = []
	for i in strip.size():
		seen.append(_painting())
		if i == 4:
			await _resume(2)
			_check(game._line_index == 4 and _painting() == "seized.png", "Restore the grab mid-scene")
		if i < strip.size() - 1:
			game._interact()
			await _wait(3)
	_check(seen == strip, "Abduction pictures %s" % [seen])
	_check(game._journey.choosing(), "Only one way out of the stairwell")
	await _pick(&"taken")
	await _wait(100)
	_check(_painting() == "waking.png", "Waking up in the pump room is shown")
	await _travel(Trip.Place.CELLAR)
	if failures:
		await _finish()
		return
	_check(not game.iryna.visible and not game._targets().has(&"iryna"),"No companion after capture")
	await _point(Vector2(286,344))
	_check(game._journey._portrait.visible and game.trip.notes.has(&"handover"),"Notebook cutaway")
	game._advance_dialogue()
	await _resume(2)
	_check(game._journey._portrait.visible and game._line_index == 1,"Restore cutaway in basement")
	await _lines()
	await _visit(&"mattress", Vector2(176,584))
	await _visit(&"bars")
	await _visit(&"valve")
	await _pick(&"once")
	await _lines()
	_check(not game.trip.notes.has(&"quiet"),"One knock leaves the guard in place")
	await _visit(&"valve")
	await _pick(&"twice")
	await _lines()
	await _visit(&"slider")
	await _travel(Trip.Place.GALLEY)
	if failures:
		await _finish()
		return
	await _visit(&"cap")
	await _visit(&"scale_book")
	await _visit(&"drain")
	await _visit(&"tap_keys")
	await _point(Vector2(1164,231))
	_check(game.trip.notes.has(&"loss") and game._journey._portrait.visible, "Identification")
	await _resume(2)
	await _lines()
	await _visit(&"back_down")
	await _travel(Trip.Place.CELLAR)
	await _visit(&"ladder")
	await _pick(&"cancel")
	await _visit(&"bars")
	await _pick(&"open_cell")
	await _lines()
	await _visit(&"ladder")
	await _pick(&"climb")
	await _travel(Trip.Place.JETTY)
	if failures:
		await _finish()
		return
	await _visit(&"crank")
	await _visit(&"cleat")
	await _visit(&"skiff")
	if "--english" in args:
		await _pick(&"cancel")
		await _visit(&"float")
		await _visit(&"skiff")
	game._journey.cycle(1)
	await _resume(3)
	_check(game._journey._portrait.visible and game._journey._portrait.texture.resource_path.ends_with("boathouse.png"),"Restore Lev and Tamara")
	_check(game._journey._selected == 1 and not game.iryna.visible,"Restored shelter choice")
	app._set_language("ru" if "--english" in args else "en")
	_check(game._journey._selected == 1,"Language keeps the selected option")
	await _pick(&"together")
	_check(game.trip.notes.has(&"aboard"),"Choice puts both aboard")
	await _lines()
	await _visit(&"gangway")
	await _pick(&"cast_off")
	await _lines()
	await _resume(1)
	_check(game._journey._portrait.visible and game._journey._portrait.texture.resource_path.ends_with("ferry.png"), "On ferry with a working choice")
	await _pick(&"other_bank")
	await _wait(100)
	_check(game._voiced, "The seventh morning is narrated")
	await _travel(Trip.Place.BANK)
	if failures:
		await _finish()
		return
	await _visit(&"bench_fire")
	await _visit(&"chime")
	await _pick(&"name_ira")
	await _lines()
	await _visit(&"trail_sign")
	await _pick(&"head_west")
	await _lines()
	game._toggle_journal()
	await _resume(2)
	var notes := game.trip.notes
	_check(notes.has_all([&"float" if "--english" in args else &"runner",&"loss",&"rescue",&"aboard",&"called",&"west"]), "Full rescue %s" % [notes.keys()])
	_check(game._journey.journal.visible and game._journey._list.get_child(0).text.ends_with("7"),"Day seven memories")
	_check(game.trip.day == 7 and not game.iryna.visible, "Maxim on the west bank with no follower")
	_branches()
	await _finish()


func _branches() -> void:
	for route in ["alone", "shed", "stretcher"]:
		var notes := {&"loss":"", &"handover":"", &"bars":"", &"quiet":""}
		if route != "alone":
			Crossing.interact("galley",&"tap_keys",notes)
			Crossing.interact("cellar",&"open_cell",notes)
		_check(Crossing.interact("cellar",&"climb",notes).to == "jetty",route)
		for id in [&"crank",&"cleat",&"skiff"]:
			Crossing.interact("jetty",id,notes)
		if route == "stretcher":
			_check(not notes.has(&"safe"), "Find a way to carry Tamara")
			Crossing.interact("jetty",&"float",notes)
			Crossing.interact("jetty",&"together",notes)
		if route == "shed":
			Crossing.interact("jetty",&"hide_pair",notes)
		_check(notes.has(&"safe") and notes.has(&"aboard") == (route == "stretcher"),route)
		Crossing.interact("bank",&"bench_fire",notes)
		var outcome: String = notes[&"bench_fire"]
		_check(outcome.contains({"alone":"Никто","shed":"умер","stretcher":"Оба живы"}[route]),route)


func _menu(label: String) -> void:
	for node in app._rows.get_children():
		if node is Button and node.text == label:
			await _click(node.get_global_rect().get_center())
			return
	_check(false, "Missing menu button " + label)


func _travel(where: int) -> void:
	await _wait(100)
	_check(game.trip.place == where and not game._passing, "Travel to " + Trip.PACK_KEYS[where])
	await _lines()


func _visit(id: StringName, point := Vector2.ZERO) -> void:
	if failures:
		return
	var region: Rect2 = Crossing.POINTS[id][1]
	await _point(region.get_center() if point == Vector2.ZERO else point)
	_check(game._dialogue.visible or game._passing, "Activate " + str(id))
	await _lines()


func _pick(id: StringName) -> void:
	await _wait(3)
	if failures:
		return
	var index := game._journey._ids.find(id)
	_check(index >= 0, "Option %s in %s" % [id,game._journey._ids])
	if index >= 0:
		var button := game._journey._choices.get_child(index) as Button
		await _click(button.get_global_rect().get_center())

func _resume(slot: int) -> void:
	_check(app._save(slot), "Write slot %d" % slot)
	app._start(app.saves.read(slot))
	game = app.game
	await _wait(5)


func _painting() -> String:
	var portrait: TextureRect = game._journey._portrait
	return portrait.texture.resource_path.get_file() if portrait.visible and portrait.texture else ""


func _lines() -> void:
	for i in 10:
		if not game._dialogue.visible or game._journey.choosing():
			break
		await _wait(3)
		game._interact()
	await _wait(4)


func _point(pos: Vector2) -> void:
	var screen := game.get_canvas_transform() * (pos*game.trip.scale_factor())
	_check(Rect2(0,0,1280,720).has_point(screen),"Point visible %s at %s" % [pos,screen])
	if game._touch.visible:
		_check(screen.distance_to(game._touch.STICK_CENTER) >= 74, "Outside stick")
		_check(screen.distance_to(game._touch.ACTION_CENTER) >= 47, "Outside action button")
	await _click(screen)
	for i in 850:
		if game._route.is_empty():
			break
		await physics_frame
	await _wait(5)
	print("Click ",pos," -> ", game.maxim.position / game.trip.scale_factor(), " ", game._scene_title)


func _click(point: Vector2) -> void:
	for down in [true,false]:
		if "--touch-ui" in args:
			var tap := InputEventScreenTouch.new()
			tap.position = root.get_screen_transform() * point
			tap.pressed = down
			Input.parse_input_event(tap)
			await _wait(4)
			continue
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)
		await _wait(4)


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		failures += 1


func _finish() -> void:
	for id in Main.Saves.COUNT:
		if FileAccess.file_exists(app.saves.prefix + str(id) + ".cfg"):
			DirAccess.remove_absolute(app.saves.prefix + str(id) + ".cfg")
	app._dispose()
	await _wait(5)
	OS.delay_msec(120)
	if not failures:
		print("Chapter II, all six locations and rescue outcomes passed.")
	quit(failures)
