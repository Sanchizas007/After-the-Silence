extends SceneTree

const Main = preload("res://main.gd")
const Trip = preload("res://expedition.gd")
var app: Main
var failures := 0


func _initialize() -> void:
	preload("res://voice_player.gd").enabled = false
	_run.call_deferred()


func _run() -> void:
	app = preload("res://main.tscn").instantiate()
	app.saves = Main.Saves.new("user://smoke-%s-" % Time.get_ticks_usec())
	root.add_child(app)
	await _wait(5)
	await _button("Новая игра")
	_check(app._intro != null and app.game == null, "A new game opens with the intro film")
	await _wait(10)
	await _click(app._intro._skip.get_global_rect().get_center())
	await _wait(5)
	_check(app.game != null and not paused, "Skipping the film starts a game")
	_check(not InputMap.has_action("backpack"), "No inventory shortcut")
	await _click(Vector2(635,157))
	await _wait(23)
	var walking := app.game.maxim.position
	_check(app._save(3), "Save while walking")
	app._start(app.saves.read(3))
	_check(app.game.maxim.position.is_equal_approx(walking) and not app.game._route.is_empty(), "Resume movement to clicked prop")
	await _wait(215)
	_check(app.game.hatch_open, "Click approaches hatch around table and opens it")
	await _click(Vector2(643,143))
	await _wait(316)
	_check(app.game.trip.place == Trip.Place.COURT, "Climb to the street")
	var game := app.game
	var gate := Vector2(1000,285) * Trip.COURT_SCALE
	await _click(game.get_canvas_transform() * gate)
	await _wait(450)
	_check(game._dialogue.visible, "Approach pharmacy and start dialogue")
	game._interact()
	_check(game._journey.choosing(), "Dialogue branches")
	if not game._journey.choosing():
		quit(1)
		return
	game._journey.cycle(1)
	var marks := game._trip_art._prints.size()
	var location := game.maxim.position
	var iryna := game.iryna.position
	await _click(app._menu.get_global_rect().get_center())
	_check(paused and app._panel.visible, "Pause on choice")
	await _button("Сохранить игру")
	await _button("01")
	_check(app.saves.read(1).line == 1, "Manual save remembers current line")
	await _button("Сохранить игру")
	await _button("01")
	_check(app._page == "confirm", "Occupied slot requires confirmation")
	await _button("Отмена")
	await _button("Назад")
	await _button("Продолжить")
	game._journey.select_choice(0)
	await _wait(87)
	_check(game.trip.place == Trip.Place.SHOP and game.trip.signalled, "Knock before restoring alternative")
	app._home()
	await _wait(3)
	await _button("Загрузить игру")
	await _button("01")
	await _button("Загрузить")
	await _wait(95)
	game = app.game
	_check(game.trip.place == Trip.Place.COURT and not game.trip.entered, "Restore previous scene")
	_check(location.is_equal_approx(game.maxim.position) and iryna.is_equal_approx(game.iryna.position), "Restore both people")
	_check(marks > 0 and marks == game._trip_art._prints.size(), "Keep the footprint trail")
	_check(game._dialogue.visible and game._journey.choosing() and game._journey._selected == 1 and game._journey._ids[1] == &"quiet", "Selection restored")
	game._interact()
	_check(app._save(2), "Save in a transition")
	app._start(app.saves.read(2))
	await _wait(100)
	game = app.game
	_check(game.trip.place == Trip.Place.SHOP and not game.trip.signalled, "Transition resumes without changing choice")
	game._toggle_journal()
	app._home()
	await _wait(3)
	await _button("В главное меню")
	_check(app.game == null and not paused, "Return to title")
	await _button("Продолжить")
	await _wait(92)
	_check(app.game._journey.journal.visible, "Notebook can be restored")
	game = app.game
	game._toggle_journal()
	game.trip.day = 2
	game.trip.notes[&"route"] = "Маршрут"
	game._enter_area(Trip.Place.TRACKS,&"crossing")
	game.trip.interact(&"stop")
	game._trip_action(&"tram")
	game._interact()
	app._save(3)
	app._start(app.saves.read(3))
	await _wait(92)
	game = app.game
	_check(game.trip.blizzard() and game._dialogue.visible and game._line_index == 1, "Storm and mid-dialogue resume")
	game._close_dialogue()
	game._trip_action(&"booth")
	game._close_dialogue()
	game._trip_action(&"booth")
	game._interact()
	_check(game._journey.choosing() and game._journey._portrait.visible, "Overnight choice with booth art")
	game._interact()
	await _wait(92)
	app._save(3)
	app._start(app.saves.read(3))
	await _wait(535)
	_check(app.game.trip.day == 3 and app.game.trip.notes.has(&"dawn"), "Save during second night reaches dawn")
	_check(app.saves.read(1).place == Trip.Place.COURT, "Autosave never overwrites a manual slot")
	for id in Main.Saves.COUNT:
		DirAccess.remove_absolute(app.saves.prefix + str(id) + ".cfg")
	await _legacy()
	app._dispose()
	await _wait(5)
	OS.delay_msec(120) # Allow active wind playback to retire on the audio thread.
	if not failures:
		print("Menu, click-to-walk, choices, saves, transitions and overnight restore passed.")
	quit(failures)


func _legacy() -> void:
	var old := ConfigFile.new()
	var path := app.saves.prefix + "legacy.cfg"
	old.set_value("home","notes",{&"book":"Журнал", &"stock":"Дверь", &"home":"Дома"})
	old.set_value("home","bag",{&"water":1, &"food":1, &"thermos":1, &"map":1})
	old.set_value("home","cans",2)
	for day in [1,2]:
		old.set_value("home","day",day)
		_check(old.save(path) == OK, "Write legacy fixture")
		var state := Main.Saves.legacy(path)
		app._start(state)
		await _wait(4)
		_check(app.game.trip.day == day and app.game.trip.ready_to_return(), "Migrate a bunker checkpoint")
		_check(app.game.trip.notes.has_all([&"shelf",&"map"]) and app.game.art.cans_remaining == 2, "Translate old items to decisions")
	DirAccess.remove_absolute(path)


func _wait(count: int) -> void:
	for i in count:
		await physics_frame


func _click(position: Vector2) -> void:
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = position
		root.push_input(click, true)
		await _wait(4)


func _button(caption: String) -> void:
	for node in app._rows.get_children():
		if node is Button and node.text.begins_with(caption):
			await _click(node.get_global_rect().get_center())
			return
	_check(false, "Button not found: " + caption)


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		failures += 1
