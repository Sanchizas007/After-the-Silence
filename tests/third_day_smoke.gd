extends SceneTree

const Main = preload("res://main.gd")
const Trip = preload("res://expedition.gd")
const Day = Trip.DayThree
# Optional test fixtures live outside of the exported game.
var artifacts := OS.get_environment("ATS_TEST_DIR")
var app: Main
var game: Main.Session
var failures := 0
var recording := false


func _initialize() -> void:
	preload("res://voice_player.gd").enabled = false
	_run.call_deferred()


func _run() -> void:
	recording = "--film" in OS.get_cmdline_user_args()
	app = preload("res://main.tscn").instantiate()
	app.saves = Main.Saves.new("user://third-test-%s-" % Time.get_ticks_usec())
	root.add_child(app)
	if "--previous" in OS.get_cmdline_user_args():
		var original := Main.Saves.new(artifacts.path_join("v15-")).read(1)
		if original.is_empty():
			_check(false, "Provide a v15-1.cfg in ATS_TEST_DIR for --previous")
			await _finish()
			return
		app._start(original)
	else:
		app._start({})
		app.game.trip.notes = {&"photos":"Фотографии", &"dawn":"День 3", &"sheltered":"Ночь"}
		app.game.trip.day = 3
		app.game._enter_area(Trip.Place.TRACKS,&"crossing")
		app.game._objective.text = "Утро третьего дня · Конец демоверсии"
		app._start(app.game.snapshot())
	game = app.game
	await _wait(5)
	_check(game.trip.place == Trip.Place.TRACKS and game._objective.text.contains("домам"), "Offer real exit on a v15 tram save")
	if game.maxim.position.x > 1400:
		await _point(Vector2(621,568))
	await _point(Vector2(93,477))
	await _wait(96)
	_check(game.trip.place == Trip.Place.DISTRICT, "Tram to district")
	if failures:
		await _finish()
		return
	await _shot("district")
	await _point(Vector2(422,283))
	await _lines()
	_check(game.trip.notes.has(&"baker"), "Bakery")
	await _point(Vector2(1041,217))
	await _lines()
	_check(game.trip.notes.has(&"boxes"), "Read a warning")
	await _shot("boxes")
	await _point(Vector2(1530,705))
	await _lines()
	await _shot("encounter")
	_check(game._journey.choosing() and game._journey._ids.size() == 3, "Three responses after warning")
	if failures:
		await _finish()
		return
	if not recording:
		game._journey.cycle(2)
		_check(app._save(1), "Save a choice")
		app._start(app.saves.read(1))
		game = app.game
		await _wait(4)
		_check(game._journey._portrait.visible and game._journey._selected == 2, "Restore cinematic and highlighted answer")
	await _choose(2)
	await _lines()
	_check(game.trip.notes.has(&"kept"), "Keep food after calling for help")
	await _point(Vector2(1450,224))
	await _wait(95)
	_check(game.trip.place == Trip.Place.FLAT, "Climb stairs")
	if failures:
		await _finish()
		return
	await _lines()
	await _shot("flat")
	await _point(Vector2(289,313))
	await _shot("kitchen")
	await _lines()
	_check(game.trip.notes.has(&"pantry"), "Kitchen behind furniture")
	await _point(Vector2(830,285))
	await _lines()
	_check(game._journey.choosing(), "Voices in the pipes")
	if failures:
		await _finish()
		return
	await _choose(0)
	await _lines()
	_check(game.trip.notes.has(&"answer"), "Reply to neighbors")
	await _point(Vector2(620,503))
	await _lines()
	_check(game.trip.notes.has(&"album"), "Album adds a route")
	await _point(Vector2(1361,546))
	await _lines()
	await _shot("sofa")
	_check(game._journey.choosing(), "Sleep on the couch")
	if failures:
		await _finish()
		return
	if not recording:
		await _choose(1)
		_check(not game._passing and game.trip.day == 3, "Can postpone sleep")
		game._trip_action(&"sofa")
		await _lines()
	await _choose(0)
	await _wait(125)
	await _shot("night")
	if not recording:
		_check(app._save(2),"Save during the night")
		app._start(app.saves.read(2))
		game = app.game
	await _wait(428 if not recording else 287)
	_check(game.trip.day == 4 and game.trip.place == Trip.Place.FLAT and game.trip.notes.has(&"fourth"), "Wake up in apartment")
	await _shot("dawn")
	if not recording:
		app._start(app.saves.read(0))
		game = app.game
		await _wait(3)
		_check(game.trip.day == 4 and game._dialogue.visible, "Dawn autosave")
		_check(game.trip.notes.has_all([&"album",&"kept",&"answer"]), "Preserve decisions")
		_branches()
	await _finish()


func _branches() -> void:
	for choice in [&"spill", &"give_bread"]:
		var notes := {&"baker":"Ящик"}
		var scene := Day.interact(&"van",notes,false)
		_check(scene.choices.size() == 2, "No Lida option without reading warning")
		Day.interact(choice,notes,false)
		_check(notes.has(&"van") and notes.has(&"crumbs") == (choice == &"spill"), "Distinct meal outcome")
		_check(Day.interact(&"sofa",notes,true).choices.is_empty(), "No sleep without dinner")
		Day.interact(&"pantry",notes,true)
		Day.interact(&"silent",notes,true)
		_check(notes.has(&"silent") and Day.interact(&"sofa",notes,true).choices.size()==2, "Silence is a valid branch")


func _lines() -> void:
	for i in 10:
		if not game._dialogue.visible or game._journey.choosing():
			break
		await _wait(117 if recording else 3)
		game._interact()
	await _wait(32 if recording else 4)


func _choose(index: int) -> void:
	await _wait(63 if recording else 1)
	var button := game._journey._choices.get_child(index) as Button
	await _click(button.get_global_rect().get_center())


func _point(pos: Vector2) -> void:
	var screen := game.get_canvas_transform() * (pos*game.trip.scale_factor())
	_check(Rect2(0,0,1280,720).has_point(screen),"Point visible %s at %s" % [pos,screen])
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


func _shot(label: String) -> void:
	if recording:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(artifacts.path_join(label + ".png"))
		await _wait(40)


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
		print("Third day, story choices, apartment and dawn passed.")
	quit(failures)
