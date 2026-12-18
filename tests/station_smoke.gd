extends SceneTree

const Main = preload("res://main.gd")
const Trip = preload("res://expedition.gd")
const Station = Trip.Station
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
	_data()
	_branches()
	app = preload("res://main.tscn").instantiate()
	app.saves = Main.Saves.new("user://station-test-%d-" % Time.get_ticks_usec())
	root.add_child(app)
	app._set_language("en" if english else "ru")
	await _wait(5)
	await _menu("Выбор главы")
	await _menu("Глава IV   ·   Последняя станция")
	await _menu("Начать главу IV")
	if not app.game:
		_check(false, "Cannot start via menu")
		await _finish()
		return
	game = app.game
	await _travel(Trip.Place.RAILS)
	_check(game.trip.day == 9 and game.trip.separated() and not game.iryna.visible, "Chapter IV starts on day nine with Maxim alone")
	_check(game.trip.notes.has_all([&"loss", &"west", &"oksana", &"bogdan", &"cart", &"west3"]), "Earlier decisions are seeded")
	_check(game.trip.notes.has(&"rails"), "The walk is in the journal")

	# Day 9: the rails. Nothing past the semaphore opens until the scheme is read.
	await _visit(&"joints")
	_check(not game.trip.notes.has(&"joints"), "The joints need the scheme")
	await _visit(&"culvert")
	_check(not game.trip.notes.has(&"camp"), "No camp before the joints")
	await _visit(&"semaphore")
	_check(game.trip.notes.has(&"scheme"), "Iryna's scheme")
	await _visit(&"rag")
	await _visit(&"handcar")
	_check(game.trip.notes.has(&"crowbar"), "The crowbar")
	await _visit(&"joints")
	_check(game.trip.notes.has(&"joints"), "Counting the joints")
	await _resume(1)
	await _visit(&"culvert")
	_check(game._journey.choosing() and _painting() == "st_camp.png", "The camp is an illustrated scene with a choice %s" % [game._journey._ids])
	await _resume(2)
	_check(game._journey.choosing() and game._journey._ids.has(&"bread_even"), "Restore the bread choice")
	await _pick(&"bread_even" if english else &"bread_give")
	await _lines()
	_check(game.trip.notes.has(&"ration_even" if english else &"ration_less"), "The ration is recorded")
	_check(game._journey.choosing() and game._journey._ids == [&"to_village"], "One way on: to the village")
	await _pick(&"to_village")
	await _wait(100)
	_check(game.trip.place == Trip.Place.VILLAGE and not game._passing, "Travel to the village")
	_check(game.trip.day == 10 and _painting() == "st_collapse.png", "Arrival in the village is the collapse scene")
	await _lines()
	if failures:
		await _finish()
		return

	# Day 10: the village. The house stays closed without the chalk and the boards.
	await _visit(&"house")
	_check(not game._journey.choosing(), "The house needs the chalk sign and boards")
	await _visit(&"gatepost")
	_check(game.trip.notes.has(&"chalk"), "Chalk arrow")
	await _visit(&"house")
	_check(not game._journey.choosing(), "The house still needs boards")
	await _visit(&"well")
	await _visit(&"barn")
	_check(game.trip.notes.has(&"boards"), "Boards from the barn")
	await _resume(1)
	await _visit(&"house")
	_check(game._journey.choosing(), "Stay the night")
	await _pick(&"night_house")
	await _lines()
	_check(game.trip.notes.has(&"night10") and game._journey._ids == [&"to_platform"], "Night in the house, then on")
	await _resume(2)
	_check(game._journey.choosing(), "Restore the morning choice")
	await _pick(&"to_platform")
	await _travel(Trip.Place.PLATFORM)
	_check(game.trip.day == 11, "The station is day eleven")
	if failures:
		await _finish()
		return

	# Day 11: the platform and the iced padlock.
	await _visit(&"platform_bench")
	await _visit(&"chalk_arrow")
	await _visit(&"water_crane")
	await _visit(&"station_door")
	_check(game._journey.choosing() and game._journey._ids.has(&"break_in"), "The lock can be broken")
	await _pick(&"cancel")
	await _visit(&"station_door")
	await _pick(&"break_in")
	await _lines()
	_check(game.trip.notes.has(&"station_in") and game._journey._ids == [&"enter_duty"], "Door open")
	await _pick(&"enter_duty")
	await _travel(Trip.Place.DUTY)
	_check(game.trip.day == 11 and game.trip.place == Trip.Place.DUTY, "Night in the duty room")
	if failures:
		await _finish()
		return

	# Night 11: the stove, the log, the people, the desk.
	await _visit(&"desk")
	_check(not game._journey.choosing(), "The desk waits for the log and the hall")
	await _visit(&"duty_stove")
	await _visit(&"tally")
	await _visit(&"wall_clock")
	await _visit(&"duty_cot")
	await _visit(&"ledger")
	_check(game.trip.notes.has(&"st_log"), "The log is read")
	await _visit(&"desk")
	_check(not game._journey.choosing(), "The desk waits for the people in the hall")
	await _visit(&"hall_door")
	_check(game.trip.notes.has(&"st_hall"), "Looked in on the hall")
	await _visit(&"desk")
	_check(game._journey.choosing() and _painting() == "st_lastnight.png", "The last night at the desk")
	_check(game._journey._ids == [&"page_shelters", &"page_river", &"page_names"], "Three pages %s" % [game._journey._ids])
	await _resume(3)
	_check(game._journey.choosing() and game._journey._ids.size() == 3, "Restore the page choice")
	await _pick(&"page_names")
	await _lines()
	_check(game._journey.choosing() and game._journey._ids == [&"the_end"], "The finale ends on one button")
	_check(_painting() == "st_empty.png", "The last frame is the empty room")
	await _resume(1)
	_check(game._journey.choosing() and game._journey._ids == [&"the_end"], "Restore the finale")
	await _pick(&"the_end")
	await _wait(8)
	_check(app.game == null and app._page == "confirm", "The end screen")
	var saved: Dictionary = app.saves.read(Main.Saves.AUTO)
	_check(saved.is_empty() or saved.place == Trip.Place.DUTY, "Nothing after the desk is autosaved")
	await _finish()


# Static tables: ids, geometry, titles.
func _data() -> void:
	var others := {}
	for source in [Trip.Crossing.POINTS, Trip.Sanatorium.POINTS]:
		for id in source:
			others[id] = true
	for id in Station.POINTS:
		_check(not others.has(id), "Point id %s is also used in chapter II or III" % id)
	for room in Station.ROOMS:
		_check(Trip.PACK_KEYS.has(room), "Place for " + room)
		var data: Dictionary = Station.ROOMS[room]
		var scale: float = data.scale
		var start: Vector2 = data.start
		for wall in data.walls:
			_check(not wall.has_point(start), "Start outside walls in " + room)
		for key in Station.OBJECTS[room]:
			_check(Station.POINTS.has(key), "Object %s has a point" % key)
			var anchor: Vector2 = Station.POINTS[key][0]
			for wall in data.walls:
				_check(not wall.has_point(anchor), "Anchor %s outside walls in %s" % [key, room])
			var tap: Rect2 = Station.POINTS[key][1]
			_check(Rect2(0, 0, 1672, 941).encloses(tap), "Tap area %s inside the painting" % key)
		_check(scale > 0.4 and scale < 1.4, "Scale of " + room)
		_check(not Trip.title(room, 9).is_empty(), "Title of " + room)
	for id in Station.POINTS:
		var found := 0
		for room in Station.OBJECTS:
			if Station.OBJECTS[room].has(id):
				found += 1
		_check(found == 1, "Point %s belongs to exactly one room" % id)
	_check(Trip.Place.DUTY == Trip.PACK_KEYS.find("duty") and Trip.PACK_KEYS.size() == Trip.Place.DUTY + 1, "Place enum and pack keys line up")
	_check(Trip.point(&"ledger") == Station.POINTS[&"ledger"] and Trip.room("rails") == Station.ROOMS["rails"], "Trip lookups reach chapter IV")
	for stem in ["rails", "village", "platform", "duty", "st_walk", "st_camp", "st_collapse", "st_log", "st_lastnight", "st_dawn", "st_empty"]:
		_check(ResourceLoader.exists("res://art/%s.png" % stem) or "--packs" in args, "Painting " + stem)
	for stem in ["rails", "village", "platform", "duty"]:
		_check(Main.Session.BED_TRIM.has(stem), "Bed trim for " + stem)


# Whole runs on dictionaries: every combination of the choices must reach the end.
func _branches() -> void:
	var seeds := {
		"oksana": {&"oksana": "", &"axe": ""},
		"bogdan": {&"bogdan": "", &"axe": ""},
		"both": {&"oksana": "", &"bogdan": "", &"axe": "", &"rescue": "", &"aboard": "", &"dot": ""},
		"no axe": {&"oksana": "", &"bogdan": ""},
	}
	for name in seeds:
		for ration in [&"bread_even", &"bread_give"]:
			for page in [&"page_shelters", &"page_river", &"page_names"]:
				var notes: Dictionary = seeds[name].duplicate()
				var text := _bot(notes, ration, page)
				_check(text.ends_with("END"), "A full run ends (%s, %s, %s): %s" % [name, ration, page, text.right(160)])
				_check(notes.has(page) and notes.has_all([&"st_log", &"st_hall", &"joints", &"camp"]), "Run leaves its marks (%s)" % name)
	# Text that depends on what happened before.
	var both := {&"oksana": "", &"bogdan": ""}
	var rails := " ".join(Station.arrive("rails", both.duplicate()).lines)
	_check(rails.contains("Оксана") and rails.contains("Богдан"), "Both walk behind the cart")
	rails = " ".join(Station.arrive("rails", {&"oksana": ""}).lines)
	_check(rails.contains("Оксана") and not rails.contains("Богдан"), "Only Oksana")
	rails = " ".join(Station.arrive("rails", {&"bogdan": "", &"rescue": "", &"aboard": ""}).lines)
	_check(rails.contains("Богдан") and rails.contains("Тамара") and rails.contains("Лев"), "Tamara rides and Lev pulls")
	var village := Station.arrive("village", {&"bogdan": ""})
	_check(" ".join(village.lines).contains("Богдан:") and village.stills == ["st_collapse"], "Bogdan catches him when Oksana is not there")
	_check(" ".join(Station.arrive("village", {&"oksana": "", &"bogdan": ""}).lines).contains("Оксана:"), "Oksana first when both are there")
	for ration in [&"ration_even", &"ration_less"]:
		var notes := {&"oksana": "", ration: "", &"st_log": "", &"st_hall": ""}
		var morning := " ".join(Station.interact("duty", &"page_names", notes).lines)
		_check(morning.contains("тайком убрали в мешок") == (ration == &"ration_less"), "The reserve bread reaches the depot only if it was kept: " + str(ration))
		_check(morning.contains("голодными") == (ration == &"ration_even"), "Otherwise they walk hungry: " + str(ration))
	var pages := {}
	for page in [&"page_shelters", &"page_river", &"page_names"]:
		var notes := {&"oksana": "", &"st_log": "", &"st_hall": ""}
		var outcome := Station.interact("duty", page, notes)
		_check(notes.has(page) and outcome.choices == {"Конец": &"the_end"}, "Page %s is recorded and ends the story" % page)
		pages[" ".join(outcome.lines)] = true
		_check(outcome.stills.size() == outcome.lines.size(), "One still for each line of the finale: " + str(page))
	_check(pages.size() == 3, "The three pages end differently")
	# Every scene that is played over a painting names paintings that exist and no more than one per line.
	var scenes := [Station.interact("rails", &"semaphore", {}), Station._walk({}), Station._camp({&"oksana": ""}), Station._camp_after(&"bread_even"),
		Station._collapse({&"oksana": ""}), Station._ledger({&"oksana": ""}), Station._last_night({&"oksana": ""})]
	for scene: Dictionary in scenes:
		_check(scene.get("stills", []).size() <= scene.lines.size(), "No more stills than lines in " + scene.who)
		for still: String in scene.get("stills", []):
			_check(ResourceLoader.exists("res://art/%s.png" % still) or "--packs" in args, "Still " + still)
		if scene.who in ["Сорок два стыка", "Привал в трубе", "Посёлок", "Журнал станции", "Последняя ночь"]:
			_check(scene.portrait and not scene.get("stills", []).is_empty(), "%s is illustrated" % scene.who)
	# Gates.
	var fresh := {&"oksana": ""}
	_check(Station.interact("duty", &"page_river", fresh).is_empty() and not fresh.has(&"page_river"), "A page cannot be chosen before the log and the hall")
	_check(Station.interact("duty", &"the_end", {&"oksana": ""}).is_empty(), "The story does not end before a page is chosen")
	_check(Station.interact("duty", &"the_end", {&"page_river": ""}).get("end", false), "The end")
	_check(Station.interact("rails", &"to_village", {}).is_empty(), "No walking on before the camp")
	_check(Station.interact("rails", &"culvert", {&"scheme": "", &"joints": ""}).get("who", "") == "Максим", "The camp needs a tool")
	_check(Station.interact("platform", &"break_in", {&"door": ""}).is_empty(), "The lock needs a tool")
	_check(not Station.interact("platform", &"station_door", {&"axe": ""}).choices.is_empty(), "The axe breaks the lock")
	_check(not Station.interact("platform", &"station_door", {&"crowbar": ""}).choices.is_empty(), "The crowbar breaks the lock")
	_check(Station.interact("platform", &"station_door", {}).choices.is_empty(), "Nothing to break the lock with")
	_check(Station.interact("village", &"to_platform", {&"chalk": "", &"boards": ""}).is_empty(), "No leaving the village before the night")
	_check(Station.interact("duty", &"hall_door", {&"oksana": ""}).lines.size() >= 5, "The hall scene")
	_check(Station.page_choice({&"page_river": ""}) == &"page_river" and Station.page_choice({}) == &"", "Page choice lookup")


# Plays the whole chapter on a notes dictionary the way a thorough player would,
# touching every object in each room, and returns a trace ending in END.
func _bot(notes: Dictionary, ration: StringName, page: StringName) -> String:
	var room := "rails"
	var trace := "rails"
	Station.arrive(room, notes)
	for step in 80:
		var moved := false
		for id: StringName in Station.OBJECTS[room]:
			var result := Station.interact(room, id, notes)
			for hops in 6:
				if result.get("end", false):
					return trace + " END"
				if result.has("to"):
					room = result.to
					trace += " > " + room
					Station.arrive(room, notes)
					moved = true
					break
				if not result.has("choices") or result.choices.is_empty():
					break
				var picks: Array = result.choices.values().filter(func(c): return c != &"cancel")
				var chosen: StringName = picks[0]
				for option in [ration, page]:
					if option in picks:
						chosen = option
				result = Station.interact(room, chosen, notes)
				if result.is_empty():
					break
			if moved:
				break
	return trace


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
		_check(screen.distance_to(game._touch.STICK_CENTER) >= 74, "Outside stick %s screen %s" % [pos, screen])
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
		if app and FileAccess.file_exists(app.saves.prefix + str(id) + ".cfg"):
			DirAccess.remove_absolute(app.saves.prefix + str(id) + ".cfg")
	if app and app.game:
		app._dispose()
	await _wait(5)
	OS.delay_msec(120)
	if not failures:
		print("Chapter IV, four locations, three endings and the walk to the end passed.")
	quit(failures)
