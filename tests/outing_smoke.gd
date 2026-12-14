extends SceneTree

const Bunker = preload("res://bunker.gd")
const Trip = Bunker.Trip
var game: Bunker
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for quiet in [false, true]:
		game = preload("res://bunker.tscn").instantiate()
		root.add_child(game)
		await _wait(2)
		# bunker_smoke exercises the stairs. Start here at the same landing.
		game.hatch_open = true
		game.art.hatch_open = true
		game._hatch_body.queue_free()
		if not quiet:
			game._backpack.grant(&"food")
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
			_check(not game._backpack.contains(&"food") and game.trip.notes.has(&"food"), "Nina receives only the chosen can")
		_check(game.iryna.position.distance_to(game.maxim.position) < 310, "Iryna follows around the cashier desk")
		await _go(&"move_right", 1510)
		await _inspect(&"water")
		await _inspect(&"water")
		_check(game._backpack.contents.get(&"water", 0) == 1, "Water is granted once")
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
		_check(game._dialogue.visible and game._backpack.contains(&"water"), "Water and the closing scene reach the bunker")
		for line in 3:
			game._interact()
			await _wait(3)
		_check(not game._dialogue.visible, "The ending leaves the player in control")
		if quiet:
			await _revisit()
		game.queue_free()
		await process_frame
		OS.delay_msec(120)  # Let the audio thread retire the active playbacks.
		await _wait(4)
	if failures == 0:
		print("Both pharmacy routes passed.")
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
	_check(game._backpack.contents.get(&"bandage", 0) == 2, "The second bandage can be collected only once")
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
