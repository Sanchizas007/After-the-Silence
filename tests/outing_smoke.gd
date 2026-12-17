extends SceneTree

const Bunker = preload("res://bunker.gd")
const Trip = Bunker.Trip
var game: Bunker
var failures := 0


func _initialize() -> void:
	preload("res://voice_player.gd").enabled = false
	_run.call_deferred()


func _run() -> void:
	for quiet in [false, true]:
		game = preload("res://bunker.tscn").instantiate()
		root.add_child(game)
		await _wait(2)
		# bunker_smoke exercises the stairs. Start here at the same landing.
		game.hatch_open = true
		game.art.hatch_open = true
		_check(not game._targets().has(&"bed"), "Cannot skip the first outing")
		game._hatch_body.queue_free()
		if not quiet:
			game.trip.notes[&"shelf"] = "Взяли консервы."
			game.art.cans_remaining = 2
		game._travel(Trip.Place.COURT, &"home")
		await _wait(92)
		_check(game.trip.place == Trip.Place.COURT, "Outside after the cut")
		await _go(&"move_up", 562)
		await _inspect(&"bench")
		await _click(game._journey.journal_button)
		var before := game.maxim.position
		Input.action_press(&"move_right")
		await _wait(10)
		Input.action_release(&"move_right")
		_check(game._journey.journal.visible and game.maxim.position == before, "Journal pauses play")
		game._toggle_journal()
		await _go(&"move_right", 704)
		await _go(&"move_up", 478)
		await _inspect(&"prints")
		_check(game._trip_art._prints.size() > 4, "Both walkers leave a trail")
		await _go(&"move_right", 1360 if quiet else 995)
		await _go(&"move_up", 357)
		_check(game.iryna.position.distance_to(game.maxim.position) < 310, "Iryna kept up to the entrance")
		if not quiet:
			# Inspect both entrances without committing to a route.
			await _choose_door(2)
			_check(not game.trip.entered and not game._dialogue.visible, "Backing away keeps both choices")
		await _inspect(&"side" if quiet else &"front")
		await _wait(94)
		_check(game.trip.place == Trip.Place.SHOP and game.trip.signalled != quiet, "Entrance controls the encounter")
		if game.trip.place != Trip.Place.SHOP:
			quit(1)
			return
		if quiet:
			await _go(&"move_left", 776)
		await _go(&"move_up", 560)
		await _inspect(&"book")
		if quiet:
			await _inspect(&"book")
		await _go(&"move_right", 1368)
		await _go(&"move_up", 363)
		await _inspect(&"stock")
		_check(game.trip.notes.has(&"message"), "The message reaches Nina or her ledger")
		if not quiet:
			_check(game.trip.notes.has(&"food"), "Nina receives only the chosen can")
		_check(game.iryna.position.distance_to(game.maxim.position) < 310, "Iryna follows around the cashier desk")
		await _go(&"move_right", 1510)
		await _inspect(&"water")
		await _inspect(&"water")
		_check(game.trip.has_water(), "Water is granted once")
		_check(game.trip.ready_to_return(), "Both routes can return")
		await _go(&"move_left", 1432)
		await _go(&"move_down", 805)
		await _inspect(&"out_side")
		await _wait(93)
		_check(game.trip.place == Trip.Place.COURT, "The side exit leads back outside")
		await _go(&"move_down", 700)
		await _go(&"move_left", 276)
		await _inspect(&"home")
		await _wait(93)
		_check(game.trip.place == Trip.Place.BUNKER and game.trip.finished, "First outing ends at home")
		_check(game._dialogue.visible and game.trip.has_water(), "Water and the closing scene reach the bunker")
		for line in 3:
			game._interact()
			await _wait(3)
		_check(not game._dialogue.visible, "The ending leaves the player in control")
		if quiet:
			await _revisit()
		else:
			await _second_day()
		game.queue_free()
		await process_frame
		OS.delay_msec(120)  # Let the audio thread retire the active playbacks.
		await _wait(4)
	if failures == 0:
		print("Both pharmacy routes, checkpoints and day two passed.")
	quit(failures)


func _revisit() -> void:
	Input.action_press(&"move_up")
	for frame in 180:
		if game.reached_surface:
			break
		await physics_frame
	Input.action_release(&"move_up")
	await _wait(94)
	_check(game.trip.place == Trip.Place.COURT, "The open hatch still works on a visit after the ending")
	await _go(&"move_right", 998)
	await _go(&"move_up", 357)
	await _inspect(&"front")
	await _wait(93)
	_check(game.trip.place == Trip.Place.SHOP and not game.trip.signalled, "Switching entrances does not reset Nina")
	if game.trip.place != Trip.Place.SHOP:
		return
	await _go(&"move_left", 261)
	await _go(&"move_up", 586)
	await _inspect(&"shelf_fall")
	await _inspect(&"shelf_fall")
	_check(game.trip.notes.has(&"shelf_fall"), "The second bandage can be collected only once")
	await _go(&"move_right", 834)
	await _go(&"move_down", 805)
	await _inspect(&"out")
	await _wait(95)
	_check(game.trip.place == Trip.Place.COURT and game.trip.finished, "The front exit preserves the ending")
	_check(game.maxim.position.distance_to(Vector2(995,470) * Trip.COURT_SCALE) < 5, "Right exit position")
	_check(game.trip.notes.has(&"home") and game.trip.has_water(), "Journal and supplies survive revisits")


func _choose_door(index: int) -> void:
	game._interact()
	await _wait(3)
	game._interact()
	await _wait(5)
	_check(game._journey.choosing(), "Door choices appear")
	if game._journey.choosing():
		await _click(game._journey._choices.get_child(index))


func _click(button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
		await _wait(3)


func _inspect(expected: StringName) -> void:
	_check(game._target == expected, "Reach %s, got %s" % [expected, game._target])
	game._interact()
	await _wait(3)
	if expected == &"stock":
		_check(game._journey._portrait.visible == game.trip.signalled, "The right encounter plays")
	for i in 9:
		if not game._dialogue.visible:
			break
		if expected == &"stock" and game._journey.choosing():
			game._journey.cycle(1)
		game._interact()
		await _wait(3)


func _go(key: StringName, goal: float) -> void:
	var axis := 0 if key in [&"move_left", &"move_right"] else 1
	var sign_axis := -1 if key in [&"move_up", &"move_left"] else 1
	var scale := game.trip.scale_factor()
	var brake := 11.0 if axis == 0 else 7.0
	Input.action_press(key)
	for frame in 730:
		if sign_axis * (goal * scale - game.maxim.position[axis]) <= brake:
			break
		await physics_frame
	Input.action_release(key)
	await _wait(17)
	_check(absf(goal * scale - game.maxim.position[axis]) < 12, "Walk %s to %s" % [key, goal])


func _wait(count: int) -> void:
	for i in count:
		await physics_frame


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("%s. Maxim %s, Iryna %s, trail %d" % [label, game.maxim.position / game.trip.scale_factor(), game.iryna.position / game.trip.scale_factor(), game._trail.size()])


func _second_day() -> void:
	_check(game.trip.can_sleep(), "A complete trip unlocks the cots")
	await _checkpoint(1)
	await _go(&"move_right", 818)
	await _go(&"move_down", 495)
	await _go(&"move_right", 1008)
	_check(game._target == &"bed", "Walk to the foot of the cot")
	game._interact()
	await _wait(5)
	if not game._journey.choosing():
		_check(false, "Sleep must be a choice")
		return
	await _click(game._journey._choices.get_child(1))
	_check(game.trip.day == 1 and not game._passing, "Declining sleep preserves the evening")
	await _inspect(&"bed")
	await _wait(416)
	_check(game.trip.day == 2 and not game.trip.can_sleep(), "One night advances exactly one day")
	_check(not game.hatch_open and game._dialogue.visible, "The hatch was shut for the night")
	_check(game._voiced and not game._journey._portrait.visible, "A new day opens with narration read aloud")
	_check(game.trip.notes.has(&"food") and game.trip.has_water(), "Preserve decisions and supplies")
	await _checkpoint(2)
	game._interact()
	game._interact()
	await _wait(5)
	await _go(&"move_left", 811)
	await _go(&"move_up", 362)
	await _go(&"move_left", 641)
	await _go(&"move_up", 280)
	await _inspect(&"hatch")
	_check(not game.hatch_open, "Do not leave without checking the evacuation map")
	await _go(&"move_right", 803)
	await _go(&"move_down", 552)
	await _go(&"move_left", 578)
	await _go(&"move_up", 531)
	await _inspect(&"map")
	_check(game.trip.notes.has(&"route"), "The morning map is a new interaction")
	for pos in [Vector2(320,220), Vector2(462,154), Vector2(636,170)]:
		game._point(pos)
		await _wait(300)
		_check(game._dialogue.visible, "Click on painted prop %s" % pos)
		while game._dialogue.visible:
			game._interact()
			await _wait(2)
	_check(game.trip.notes.has_all([&"photos", &"supplies"]) and game.art.cans_remaining == 0, "Final preparations")
	await _wait(440)
	_check(game.trip.place == Trip.Place.COURT, "Both spouses emerge on day 2")
	if game.trip.place != Trip.Place.COURT:
		return
	while game._dialogue.visible:
		game._interact()
	_check(not game.trip.interact(&"home").has("travel"), "The couple shut the hatch for good")
	await _go(&"move_right", 1552)
	await _go(&"move_up", 379)
	await _inspect(&"crossing")
	await _wait(94)
	_check(game.trip.place == Trip.Place.TRACKS, "The crossing leads to the tram")
	if game.trip.place != Trip.Place.TRACKS:
		return
	await _go(&"move_left", 263)
	await _inspect(&"stop")
	await _go(&"move_right", 580)
	await _go(&"move_up", 409)
	await _inspect(&"tram")
	_check(game.trip.blizzard(), "The whiteout begins at the carriage")
	await _go(&"move_down", 705)
	await _go(&"move_right", 1120)
	await _go(&"move_down", 765)
	await _inspect(&"case")
	await _go(&"move_up", 702)
	await _go(&"move_right", 1505)
	await _go(&"move_up", 639)
	await _inspect(&"booth")
	_check(not game.trip.blizzard() and game.trip.notes.has(&"sheltered"), "Shelter closes the tram objective")
	_check(game.iryna.position.distance_to(game.maxim.position) < 310, "Iryna arrives with Maxim")
	_check(game.trip.day == 2, "Wait for a second interaction to sleep")
	await _inspect(&"booth")
	await _wait(444)
	_check(game.trip.day == 3 and game.trip.place == Trip.Place.TRACKS, "Wake at the tram on day three")
	_check(not game.trip.targets(game.iryna.position).has(&"return"), "No return to the bunker")


func _checkpoint(day: int) -> void:
	var save := preload("res://checkpoint.gd").new("user://test-checkpoint-")
	_check(save.write(1, game.snapshot()), "Save at home")
	var state := save.read(1)
	_check(not state.is_empty() and state.day == day, "Load the right checkpoint")
	var other: Bunker = preload("res://bunker.tscn").instantiate()
	root.add_child(other)
	other.restore(state)
	await _wait(4)
	_check(other.trip.notes == game.trip.notes and other.trip.day == day, "Journal survives a reload")
	_check(other.trip.has_water() and other.trip.signalled, "Knock and water survive a reload")
	_check(other.hatch_open == (day == 1), "The hatch matches the time of day")
	other.queue_free()
	await _wait(5)
