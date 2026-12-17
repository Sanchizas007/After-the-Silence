extends SceneTree

const Main = preload("res://main.gd")
const Trip = preload("res://expedition.gd")
var app: Main
var game: Main.Session
var failures := 0


func _initialize() -> void:
	preload("res://voice_player.gd").enabled = false
	_run.call_deferred()


func _run() -> void:
	app = preload("res://main.tscn").instantiate()
	app.saves = Main.Saves.new("user://fourth-test-%s-" % Time.get_ticks_usec())
	root.add_child(app)
	if "--previous" in OS.get_cmdline_user_args():
		var stem := OS.get_environment("ATS_TEST_DIR").path_join("v16-")
		var original := Main.Saves.new(stem).read(1)
		if original.is_empty():
			_check(false, "Provide a v16-1.cfg in ATS_TEST_DIR for --previous")
			await _finish()
			return
		app._start(original)
	else:
		app._start({})
		game = app.game
		game.trip.notes = {&"pantry":"Ужин", &"answer":"Соседи", &"album":"Арка", &"fourth":"Утро"}
		game.trip.day = 4
		game._enter_area(Trip.Place.FLAT, &"upstairs")
		game.maxim.place(Vector2(1238,705) * game.trip.scale_factor(), Vector2.LEFT)
		game.iryna.place(Vector2(1110,699) * game.trip.scale_factor(), Vector2.LEFT)
		game._trail.assign([game.maxim.position])
		game._objective.text = "День 4   ·   Продолжение следует"
		_check(app._save(1), "Save old apartment objective")
		app._start(app.saves.read(1))
	game = app.game
	await _wait(5)
	await _lines()
	_check(game.trip.place == Trip.Place.FLAT and game._objective.text.contains("окружную"), "New exit for v16 saves")
	await _point(Vector2(1387,232))
	await _lines()
	await _choose(1)
	_check(not game._passing and game.trip.place == Trip.Place.FLAT, "Postpone departure")
	await _point(Vector2(1387,232))
	await _lines()
	await _choose(0)
	_check(game._pending.get("destination",-1) == Trip.Place.CONVOY, "Leaving apartment")
	await _resume(1)
	await _wait(100)
	_check(game.trip.place == Trip.Place.CONVOY and game._trip_art.outside, "Resume a transition to the road")
	if failures:
		await _finish()
		return
	await _lines()
	await _point(Vector2(432,304))
	_check(game._journey._portrait.visible, "Manifest cutaway")
	await _resume(2)
	_check(game._journey._portrait.visible and game.trip.notes.has(&"bus"), "Restore manifest")
	await _lines()
	await _point(Vector2(1249,275))
	await _lines()
	_check(game.trip.notes.has(&"transfer"), "Follow the transfer")
	await _point(Vector2(1216,705))
	await _lines()
	_check(game.trip.notes.has(&"suitcase"), "Find mail")
	await _point(Vector2(1560,173))
	await _wait(100)
	_check(game.trip.place == Trip.Place.MOTEL and not game._trip_art.outside, "Enter the inn")
	if failures:
		await _finish()
		return
	await _lines()
	await _point(Vector2(71,817))
	await _lines()
	_check(game.trip.notes.has(&"mail"), "Link the two postcard finds")
	await _point(Vector2(360,406))
	await _lines()
	_check(game._journey.choosing() and game._journey._ids.size() == 3, "Read register before choosing")
	if failures:
		await _finish()
		return
	game._journey.cycle(1)
	await _resume(2)
	_check(game._journey._portrait.visible and game._journey._selected == 1, "Restore register choices")
	await _choose(1)
	await _lines()
	_check(game.trip.notes.has(&"register") and not game.trip.notes.has(&"route_public"), "Keep the route private")
	app._start(app.saves.read(2))
	game = app.game
	await _wait(4)
	await _choose(0)
	await _lines()
	_check(game.trip.notes.has(&"route_public"), "Share the route")
	await _point(Vector2(1236,192))
	await _lines()
	_check(game.trip.notes.has(&"rack"), "Take the key")
	await _point(Vector2(1423,203))
	await _lines()
	await _choose(1)
	_check(not game._passing and game.trip.day == 4, "Postpone sleep")
	await _point(Vector2(1423,203))
	await _lines()
	await _choose(0)
	await _wait(95)
	_check(game._pending.get("night",0) == 4, "Fourth night")
	await _resume(3)
	await _wait(425)
	_check(game.trip.day == 5 and game.trip.place == Trip.Place.MOTEL, "Dawn at the inn")
	app._start(app.saves.read(0))
	game = app.game
	await _wait(5)
	_check(game.trip.notes.has_all([&"fifth", &"mail", &"route_public"]), "Keep both choices at chapter end")
	_check(game._targets().has(&"river_door") and game._dialogue.visible, "End of chapter one")
	await _lines()
	_check(game.trip.interact(&"six").choices.is_empty(), "No repeated sleep")
	game._toggle_journal()
	_check(game._journey.journal.visible, "Notebook available after dawn")
	_branches()
	await _finish()


func _resume(slot: int) -> void:
	_check(app._save(slot), "Write slot %d" % slot)
	app._start(app.saves.read(slot))
	game = app.game
	await _wait(5)


func _branches() -> void:
	var trip := Trip.new()
	trip.day = 4
	trip.place = Trip.Place.CONVOY
	trip.interact(&"transfer")
	_check(not trip.notes.has(&"transfer") and not trip.interact(&"sign").has("travel"), "Need the bus first")
	trip.interact(&"bus")
	trip.interact(&"transfer")
	_check(trip.interact(&"sign").travel == Trip.Place.MOTEL, "Suitcase is optional")
	trip.place = Trip.Place.MOTEL
	trip.interact(&"postcards")
	trip.interact(&"rack")
	_check(not trip.notes.has(&"mail") and not trip.notes.has(&"rack"), "No mail clue and no key yet")
	_check(trip.interact(&"six").choices.is_empty(), "Cannot sleep before registering")
	trip.interact(&"register")
	trip.interact(&"blank")
	trip.interact(&"write_route")
	_check(not trip.notes.has(&"route_public"), "Answer cannot be overwritten")
	trip.interact(&"rack")
	_check(trip.interact(&"six").choices.size() == 2, "No optional objects required")


func _lines() -> void:
	for i in 10:
		if not game._dialogue.visible or game._journey.choosing():
			break
		await _wait(3)
		game._interact()
	await _wait(4)


func _choose(index: int) -> void:
	if index >= game._journey._choices.get_child_count():
		_check(false, "Missing response %d" % index)
		return
	await _wait(1)
	var button := game._journey._choices.get_child(index) as Button
	await _click(button.get_global_rect().get_center())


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
		print("Fourth day, convoy, register, night and chapter end passed.")
	quit(failures)
