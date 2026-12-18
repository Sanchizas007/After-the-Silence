extends SceneTree

const Main = preload("res://main.gd")
const Trip = preload("res://expedition.gd")
const Sanatorium = Trip.Sanatorium
var app: Main
var game: Main.Session
var failures := 0
var args := OS.get_cmdline_user_args()
var english := "--english" in args


func _initialize() -> void:
	preload("res://voice_player.gd").enabled = false
	_run.call_deferred()


func _run() -> void:
	if "--packs" in args:
		for pack in Main.Session.LevelStream.PACKS:
			_check(ProjectSettings.load_resource_pack(args[0].path_join(pack + ".pck"), false), "Mount " + pack)
	app = preload("res://main.tscn").instantiate()
	app.saves = Main.Saves.new("user://sanatorium-test-%d-" % Time.get_ticks_usec())
	root.add_child(app)
	app._set_language("en" if english else "ru")
	await _wait(5)
	await _menu("Выбор главы")
	await _menu("Глава III   ·   Санаторий")
	await _menu("Начать главу III")
	if not app.game:
		_check(false, "Cannot start via menu")
		await _finish()
		return
	game = app.game
	await _travel(Trip.Place.GATE)
	_check(game.trip.day == 7 and game.trip.separated() and not game.iryna.visible, "Direct chapter start: Maxim alone on day 7")
	_check(game.trip.notes.has_all([&"loss", &"sailed", &"west"]), "Chapter II decisions are seeded")

	# Day 7: the gate. The path stays closed until Maxim has spoken to the watchman.
	await _visit(&"path")
	_check(game.trip.place == Trip.Place.GATE, "Gate path needs the watchman")
	await _visit(&"watch")
	await _visit(&"knot")
	_check(not game.trip.notes.has(&"ribbon_ira"), "Ribbons first")
	await _visit(&"ribbons")
	await _visit(&"gong")
	if not english:
		await _visit(&"knot")
		await _pick(&"tie")
		await _lines()
		_check(game.trip.notes.has(&"ribbon_ira"), "Ribbon for Iryna")
	await _visit(&"path")
	await _pick(&"enter_hall")
	await _travel(Trip.Place.HALL)
	if failures:
		await _finish()
		return

	# Day 7: the hall. The lower wing and the sickroom are closed for the night.
	await _visit(&"to_ward")
	await _visit(&"to_sickroom")
	_check(game.trip.place == Trip.Place.HALL, "Wings stay closed on day 7")
	await _visit(&"council")
	_check(not game.trip.notes.has(&"order"), "The council says nothing on day 7")
	await _visit(&"warm_stove")
	_check(not game._journey.choosing(), "No bed before the notebook and the meal")
	await _visit(&"vera")
	await _wait(3)
	_check(game.trip.notes.has(&"notebook"), "Vera returns the notebook")
	await _resume(1)
	await _lines()
	await _visit(&"kitchen")
	await _visit(&"board")
	await _visit(&"store")
	await _visit(&"warm_stove")
	await _pick(&"sleep")
	await _wait(98)
	await _resume(2)
	await _wait(440)
	_check(game.trip.day == 8 and game.trip.place == Trip.Place.HALL and game.trip.notes.has(&"eighth"), "Overnight restore at the stove")
	await _lines()
	_check(not game.iryna.visible, "No companion in the hall")

	# Day 8: broth, valve, order, key, warning.
	await _visit(&"to_ward")
	_check(game.trip.place == Trip.Place.HALL, "The stairs need Halyna's broth")
	await _visit(&"to_sickroom")
	await _travel(Trip.Place.SICKROOM)
	await _visit(&"galina")
	await _visit(&"romka")
	await _visit(&"cabinet")
	await _visit(&"list")
	await _visit(&"broth_pot")
	_check(game.trip.notes.has(&"broth"), "Broth taken")
	await _visit(&"door_hall")
	await _travel(Trip.Place.HALL)
	await _visit(&"council")
	_check(not game.trip.notes.has(&"order"), "The council waits until Maxim has seen the lower wing")
	await _visit(&"to_ward")
	await _travel(Trip.Place.WARD)
	await _visit(&"oksana")
	await _visit(&"bogdan")
	await _visit(&"doors")
	await _visit(&"chain_door")
	await _visit(&"sleeper")
	await _visit(&"heat_wheel")
	_check(game.trip.notes.has(&"valve"), "Valve found")
	await _visit(&"stairs_up")
	await _travel(Trip.Place.HALL)
	await _visit(&"council")
	_check(game.trip.notes.has(&"order"), "Council scene sets the order")
	await _resume(1)
	await _lines()
	await _visit(&"council")
	await _visit(&"to_sickroom")
	await _travel(Trip.Place.SICKROOM)
	await _visit(&"galina")
	await _pick(&"take_key")
	await _lines()
	_check(game.trip.notes.has(&"key"), "Back-door key")
	await _visit(&"door_hall")
	await _travel(Trip.Place.HALL)
	await _visit(&"to_ward")
	await _travel(Trip.Place.WARD)
	await _visit(&"oksana")
	await _pick(&"tell_oksana")
	await _lines()
	if english:
		await _visit(&"bogdan")
		await _pick(&"cancel")
	else:
		await _visit(&"bogdan")
		await _pick(&"tell_bogdan")
		await _lines()
	await _visit(&"chain_door")
	_check(not game._journey.choosing(), "The chain cannot be opened before the calling")
	await _resume(2)
	await _visit(&"stairs_up")
	await _travel(Trip.Place.HALL)

	# Day 8 dusk: the calling at the gate.
	await _visit(&"to_gate")
	await _travel(Trip.Place.GATE)
	_check(game._journey.choosing() and game._journey._portrait.visible, "The calling is a picture with a choice")
	_check(_painting() == "calling.png", "The calling shows its still")
	await _resume(3)
	_check(game._journey.choosing() and _painting() == "calling.png", "Restore the calling")
	await _pick(&"dot" if english else &"no_dot")
	await _lines()
	_check(game.trip.notes.has(&"rite") and game.trip.notes.has(&"dot" if english else &"no_dot"), "The call is recorded")
	await _visit(&"path")
	await _travel(Trip.Place.HALL)
	await _visit(&"warm_stove")
	_check(not game._journey.choosing(), "No rest during the calling")
	await _visit(&"to_ward")
	await _travel(Trip.Place.WARD)
	await _visit(&"chain_door")
	await _pick(&"unlock")
	await _lines()
	_check(game.trip.notes.has(&"door_open"), "Chain unlocked")
	await _visit(&"chain_door")
	await _travel(Trip.Place.YARD)
	if failures:
		await _finish()
		return

	# Night 8: the yard and the way out.
	await _visit(&"gate_west")
	_check(game.trip.place == Trip.Place.YARD and not game.trip.notes.has(&"west3"), "No leaving without the cart")
	await _visit(&"boiler")
	await _visit(&"axe")
	await _visit(&"back_door")
	await _visit(&"cart")
	await _visit(&"gate_west")
	_check(game._journey.choosing() and _painting() == "departure.png", "Departure still")
	await _pick(&"leave_yard")
	await _travel(Trip.Place.RAILS)
	_check(game.trip.notes.has(&"west3") and game.trip.day == 9, "Chapter III ends with the walk west onto the rails")
	game._toggle_journal()
	await _resume(1)
	_check(game._journey.journal.visible and game._journey._list.get_child(0).text.ends_with("9"), "Day nine memories")
	_check(game.trip.notes.has_all([&"notebook", &"order", &"key", &"oksana", &"rite", &"door_open", &"cart"]), "Full run %s" % [game.trip.notes.keys()])
	_branches()
	await _finish()


# The texts and gates that depend on how chapter II ended, checked without the UI.
func _branches() -> void:
	for outcome in ["left", "rescue", "aboard"]:
		var notes := {&"loss": "", &"west": "", &"sailed": ""}
		if outcome != "left":
			notes[&"rescue"] = ""
		if outcome == "aboard":
			notes[&"aboard"] = ""
		var yard := Sanatorium.interact("ward", &"sleeper", notes)
		_check(notes.has(&"tamara") == (outcome != "left"), "Tamara joins only if she was rescued: " + outcome)
		var text: String = " ".join(yard.lines)
		_check(text.contains("Лев умер") == (outcome == "rescue"), "Lev's fate shows in the ward: " + outcome)
		_check(text.contains("Лев пошёл за водой") == (outcome == "aboard"), "Lev is alive when aboard: " + outcome)
		notes.merge({&"order": "", &"key": "", &"rite": ""})
		Sanatorium.interact("ward", &"unlock", notes)
		_check(notes.has(&"door_open"), "Unlock with the key after the calling: " + outcome)
		notes[&"cart"] = ""
		var leave := Sanatorium.interact("yard", &"gate_west", notes)
		_check(" ".join(leave.lines).contains("Лев тянет рядом") == (outcome == "aboard"), "Lev helps with the cart only when aboard: " + outcome)
		_check(" ".join(leave.lines).contains("Тамара") == (outcome != "left"), "Tamara rides the cart: " + outcome)
	# Gates that must hold whatever the player does first.
	var fresh := {}
	_check(Sanatorium.interact("ward", &"unlock", fresh).is_empty() and not fresh.has(&"door_open"), "No unlocking without the key")
	fresh = {&"order": "", &"key": ""}
	_check(Sanatorium.interact("ward", &"unlock", fresh).is_empty(), "No unlocking before the calling")
	_check(not Sanatorium.ready_for_call(fresh), "The calling needs someone warned")
	fresh[&"bogdan"] = ""
	_check(Sanatorium.ready_for_call(fresh), "The calling after the warning")
	fresh[&"rite"] = ""
	_check(not Sanatorium.ready_for_call(fresh), "The calling happens once")
	for flag in [&"oksana", &"bogdan"]:
		var party := {&"cart": ""}
		party[flag] = ""
		var group := " ".join(Sanatorium.interact("yard", &"gate_west", party).lines)
		_check(group.contains("девочку") == (flag == &"oksana") and group.contains("мальчика") == (flag == &"bogdan"), "Group size shows in the yard: " + str(flag))
	_check(Sanatorium.interact("yard", &"leave_yard", {}).is_empty(), "The yard exit needs the cart")
	_check(Sanatorium.interact("yard", &"leave_yard", {&"cart": ""}).get("to", "") == "rails", "The yard exit leads onto the rails")
	for room in Sanatorium.ROOMS:
		var data: Dictionary = Sanatorium.ROOMS[room]
		var scale: float = data.scale
		var start: Vector2 = data.start * scale
		for wall in data.walls:
			_check(not Rect2(wall.position * scale, wall.size * scale).has_point(start), "Start outside walls in " + room)
		for key in Sanatorium.OBJECTS[room]:
			var anchor: Vector2 = Sanatorium.POINTS[key][0]
			for wall in data.walls:
				_check(not wall.has_point(anchor), "Anchor %s outside walls in %s" % [key, room])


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


# Room coordinates (source pixels) currently on screen.
func _view() -> Rect2:
	var scale := game.trip.scale_factor()
	var seen := game.get_canvas_transform().affine_inverse() * Rect2(0, 0, 1280, 720)
	return Rect2(seen.position / scale, seen.size / scale)


# Walks the way a player would: a target off screen is approached over open floor
# until some of its tap area is in view, then tapped.
func _visit(id: StringName, point := Vector2.ZERO) -> void:
	if failures:
		return
	var region: Rect2 = Trip.point(id)[1]
	var target := point
	for step in 10:
		var view := _view().grow(-60)
		if point != Vector2.ZERO:
			if view.has_point(point):
				break
		else:
			var part := region.intersection(view)
			if part.has_area():
				target = part.get_center()
				break
		var here: Vector2 = game.maxim.position / game.trip.scale_factor()
		var goal: Vector2 = point if point != Vector2.ZERO else region.get_center()
		var next := here + Vector2(clampf(goal.x - here.x, -420.0, 420.0), 0.0)
		await _point(next)
		await _lines()
	await _point(target)
	_check(game._dialogue.visible or game._passing, "Activate " + str(id))
	await _lines()


func _pick(id: StringName) -> void:
	await _wait(3)
	if failures:
		return
	var index := game._journey._ids.find(id)
	_check(index >= 0, "Option %s in %s" % [id, game._journey._ids])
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
	for i in 14:
		if not game._dialogue.visible or game._journey.choosing():
			break
		await _wait(3)
		game._interact()
	await _wait(4)


func _point(pos: Vector2) -> void:
	var screen := game.get_canvas_transform() * (pos * game.trip.scale_factor())
	_check(Rect2(0, 0, 1280, 720).has_point(screen), "Point visible %s at %s" % [pos, screen])
	if game._touch.visible:
		_check(screen.distance_to(game._touch.STICK_CENTER) >= 74, "Outside stick")
		_check(screen.distance_to(game._touch.ACTION_CENTER) >= 47, "Outside action button")
	await _click(screen)
	for i in 850:
		if game._route.is_empty():
			break
		await physics_frame
	await _wait(5)
	print("Click ", pos, " -> ", game.maxim.position / game.trip.scale_factor(), " ", game._scene_title)


func _click(point: Vector2) -> void:
	for down in [true, false]:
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
		root.push_input(event, true)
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
		print("Chapter III, five locations and rescue variants passed.")
	quit(failures)
