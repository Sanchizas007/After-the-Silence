extends SceneTree

const Main = preload("res://main.gd")
const Trip = preload("res://expedition.gd")
var app: Main
var failures := 0
var prefix := "user://locale-test-%s-" % Time.get_ticks_usec()


func _initialize() -> void:
	preload("res://voice_player.gd").enabled = false
	_run.call_deferred()


func _boot() -> void:
	app = preload("res://main.tscn").instantiate()
	app.preferences_path = prefix + "reading.cfg"
	app.saves = Main.Saves.new(prefix)
	root.add_child(app)
	await _frames()


func _run() -> void:
	await _boot()
	_check(tr("Меню") == "Меню" and app._language.text == "English", "Russian first launch")
	await _click(app._language)
	_check(tr("Меню") == "Menu" and app._language.text == "Русский", "English title switch")
	_check(tr("ПОСЛЕ\nТИШИНЫ") == "AFTER THE\nSILENCE", "Title")
	await _capture("title")
	app._settings()
	await _frames()
	await _capture("settings")
	app._toggle("type")
	app._home()
	app.queue_free()
	await _frames()
	await _boot()
	_check(app._large and tr("Меню") == "Menu", "Reading settings survive a restart")
	app._start({})
	var game := app.game
	await _frames()
	_check(game._objective.tr(game._objective.text) == "Leave the shelter", "Initial objective")
	game._trip_action(&"iryna")
	await _frames()
	_check(game._speaker.tr(game._speaker.text) == "Iryna", "Speaker name")
	game._close_dialogue()
	game.trip.day = 4
	game.trip.notes = {&"fourth":"День 4. В первый раз за год мы спали в обычной квартире. Дальше пойдём к окружной."}
	game._enter_area(Trip.Place.MOTEL, &"sign")
	game._trip_action(&"register")
	for i in 3:
		game._advance_dialogue()
	await _frames()
	var ui := game._journey
	_check(ui.choosing(), "Inn has choices")
	if ui.choosing():
		ui.cycle(1)
		var answer: Button = ui._choices.get_child(1)
		_check(answer.tr(answer.text).contains("Leave it as it is"), "Translated answer")
		await _capture("choice")
		app._home()
		app._settings()
		app._toggle("language")
		app._play()
		await _frames()
		_check(tr("Меню") == "Меню" and ui._selected == 1, "Switch back without changing answer")
		_check(app._save(1), "Save a Russian choice")
		var original := app.saves.read(1)
		app._home()
		await _click(app._language)
		app._slots(false)
		await _frames()
		var found := false
		for child in app._rows.get_children():
			if child is Button and child.text.contains("Day 4") and child.text.contains("Roadside Inn"):
				found = true
		_check(found, "Translated slot list")
		await _capture("slots")
		app._start(original)
		game = app.game
		await _frames()
		_check(game._journey._selected == 1 and game._speaker.tr(game._speaker.text) == "Maxim", "Resume in English")
		_check(game._line.tr(game._line.text).begins_with("We could write down"), "Restored Russian dialogue")
		game._journey.confirm()
		_check(game.trip.notes.has(&"register") and not game.trip.notes.has(&"route_public"), "Answer still maps to its original ID")
		game._close_dialogue()
		game._toggle_journal()
		await _frames()
		await _capture("notebook")
		_check(game._journey._list.get_child(0).text.ends_with("DAY 4"), "Journal day")
		_check(app._save(2), "Save in English")
		_check(app.saves.read(2).notes[&"register"].begins_with("Гостевую книгу"), "English save retains the canonical note")
		app._home()
		await _click(app._language)
		app._play()
		await _frames()
		_check(game._journey.journal.visible and game._journey._list.get_child(0).text.ends_with("ДЕНЬ 4"), "Open journal refreshes")
		_check(app.saves.read(1) == original, "Language changes never rewrite manual slots")
	app._dispose()
	await _frames()
	for suffix in ["reading", "0", "1", "2", "3"]:
		var path: String = prefix + suffix + ".cfg"
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	OS.delay_msec(120)
	if not failures:
		print("Localization, menu, notebook and cross-language saves passed.")
	quit(failures)


func _click(button: Button) -> void:
	await _frames()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)
		await _frames()


func _capture(label: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var folder := OS.get_environment("ATS_TEST_DIR")
		root.get_texture().get_image().save_png(folder.path_join(label + ".png"))


func _frames() -> void:
	for i in 4:
		await physics_frame


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
