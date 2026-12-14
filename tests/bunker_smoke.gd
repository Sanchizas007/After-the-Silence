extends SceneTree

const Bunker = preload("res://bunker.gd")
const Person = preload("res://person.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bunker: Bunker = preload("res://bunker.tscn").instantiate()
	root.add_child(bunker)
	await _frames(2)
	_check(not bunker.hatch_open, "Hatch starts closed")
	_check_arrow_keys()
	_check_scale(bunker)
	await _check_furniture(bunker)
	await _check_walk_directions(bunker)
	await _check_horizontal_walk(bunker)
	bunker.maxim.position = Bunker.MAXIM_START
	var start := bunker.maxim.position
	var poses := {}
	Input.action_press(&"move_up")
	for frame in 96:
		await physics_frame
		if bunker.maxim.walk_frame >= 0 and bunker.maxim.walk_frame < 32:
			poses[bunker.maxim.walk_frame] = true
	Input.action_release(&"move_up")
	await _frames(16)
	_check(bunker.maxim.position.y < start.y - 120, "Keyboard moves Maxim up the side of the table")
	_check(poses.size() == 32, "A complete stride uses all thirty-two full-paced poses")
	_check(bunker.maxim.walk_frame == -1, "Releasing movement returns to idle")
	bunker.maxim.position = Bunker.MAXIM_START
	await _walk_keys([&"move_up", &"move_right"], 70)
	_check(bunker._target == &"map", "Facing the nearby table selects the map")
	await _interact()
	_check(bunker._dialogue.visible and bunker._line.text.contains("аптеку"), "Interaction opens map observation")
	var paused_at := bunker.maxim.position
	await _walk("move_right", 12)
	_check(bunker.maxim.position.distance_to(paused_at) < 0.1, "Movement pauses during observation")
	await _interact()
	_check(not bunker._dialogue.visible, "Same action closes observation")
	await _check_backpack(bunker)

	if "--touch-ui" in OS.get_cmdline_user_args():
		await _check_touch(bunker)

	bunker.maxim.position = bunker.iryna.position + Vector2(42, 37)
	bunker.maxim.facing = Vector2(-1, -1).normalized()
	await _frames(2)
	_check(bunker._target == &"iryna", "Facing Iryna selects the conversation")
	await _interact()
	_check(bunker._line.text.contains("До сумерек"), "Action starts the conversation with Iryna")
	await _interact()
	await _interact()
	_check(bunker._line.text.contains("Вместе"), "Action can advance to the last line")
	await _interact()
	_check(not bunker._dialogue.visible, "Conversation closes after the last line")

	# Replay the full approach. Only the start is set here. A relocated
	# obstacle must not invalidate the path from the entrance of the scene.
	bunker.maxim.position = Bunker.MAXIM_START
	await _walk_keys([&"move_up", &"move_right"], 43)
	_check(bunker._target == &"map", "The map is reachable from spawn")
	await _hold_keys([&"move_down", &"move_left"], 34)
	await _hold_keys([&"move_up"], 107)
	_check(bunker.maxim.position.y < Bunker.Art.TABLE.position.y, "Maxim walks through the aisle by the shelf")
	await _hold_keys([&"move_up", &"move_right"], 41)
	await _hold_keys([&"move_down", &"move_right"], 40)
	await _frames(9)
	_check(absf(bunker.maxim.position.x - 640) < 28, "The route behind the table leads to the hatch")
	Input.action_press(&"move_up")
	await _frames(118)
	_check(bunker.maxim.position.y > Bunker.Art.HATCH.end.y, "Closed hatch blocks the stairs")
	_check(bunker.maxim.walk_frame == -1, "Holding movement into the hatch does not play footsteps")
	Input.action_release(&"move_up")
	await _frames(2)
	_check(bunker._target == &"hatch", "The stairs offer the hatch action")
	var stair := Vector2(640, 52)
	var closed_grade := bunker.art.character_grade(stair)
	await _interact()
	_check(bunker.hatch_open and bunker.art.hatch_open, "Interaction opens hatch and changes lighting")
	var open_grade := bunker.art.character_grade(stair)
	_check(open_grade.b > closed_grade.b, "The open hatch gives character sprites a cooler light")
	await _frames(16)
	_check(bunker.iryna.walk_frame >= 0, "Iryna uses her walk animation when following")
	await _frames(179)
	_check(bunker.iryna.position.distance_to(bunker.maxim.position) > 70, "Iryna waits behind Maxim at the doorway")
	await _walk("move_up", 140)
	_check(bunker.reached_surface, "Maxim can walk through the open hatch to the surface")
	for frame in 300:
		if bunker._passing:
			break
		await physics_frame
	_check(bunker._passing and bunker.iryna.position.y < 100, "Both actors climb before the cut")
	await _frames(95)
	_check(bunker.trip.place == Bunker.Trip.Place.COURT and not bunker._passing, "The landing opens into the courtyard")
	_check(bunker.iryna.modulate.a == 1 and bunker.maxim.modulate.a == 1, "Both actors are visible outside")
	_check(bunker._backpack.contains(&"food") and bunker._backpack.contains(&"map"), "Supplies survive the cut")
	_check(bunker._lantern.enabled and bunker._backpack.lantern_lit, "The portable lantern survives the cut")
	bunker.queue_free()
	await process_frame
	OS.delay_msec(120)  # Let the audio thread retire the active playbacks.
	await _frames(5)

	if _failures == 0:
		print("Bunker smoke tests passed.")
	quit(_failures)


func _check_scale(bunker: Bunker) -> void:
	var scale := Person.PIXELS_PER_METER
	_check(Bunker.Art.TABLE.size.x / scale > 1.65 and Bunker.Art.TABLE.size.x / scale < 1.95, "Dining table width in metres")
	var cot_width := Bunker.Art.COTS.size.x / (2.0 * scale)
	_check(cot_width > 0.72 and cot_width < 0.94, "Two adult sleeping places fit across the beds")
	_check(Bunker.Art.HATCH.size.x / scale > 0.78, "Door clears a loaded backpack")
	_check(Person.BootContacts.SOLES.size() == 4 * (Person.POSES_PER_PERSON + 1), "Each pose has two boot contacts")
	for sheet: Texture2D in Person.WALK_SHEETS:
		_check(sheet.get_size() == Person.CELL_SIZE * Vector2(Person.SHEET_COLUMNS, 10), "All poses fit their atlas")
	_check(bunker.maxim.position.x < Bunker.Art.TABLE.position.x, "Maxim starts in the clear aisle")


func _check_furniture(bunker: Bunker) -> void:
	bunker.maxim.position = Vector2(902, 390)
	await _walk("move_up", 42)
	_check(bunker.maxim.position.y > Bunker.Art.NIGHTSTAND.end.y, "The bedside crate blocks movement")
	_check(bunker._target == &"phone", "The phone is reachable in front of the cots")
	await _interact()
	_check(bunker._line.text.contains("пропуск"), "Iryna's phone opens its observation")
	await _interact()
	for furnishing: Rect2 in [Bunker.Art.COTS, Bunker.Art.TABLE, Bunker.Art.SHELF]:
		bunker.maxim.position = Vector2(furnishing.get_center().x, furnishing.end.y + 48)
		await _walk("move_up", 45)
		var distance := bunker.maxim.position.y - furnishing.end.y
		_check(distance > 13 and distance < 17, "Boots stop at the painted furniture base")


func _check_walk_directions(bunker: Bunker) -> void:
	var keys := [
		[&"move_up"], [&"move_up", &"move_right"], [&"move_right"], [&"move_down", &"move_right"],
		[&"move_down"], [&"move_down", &"move_left"], [&"move_left"], [&"move_up", &"move_left"]
	]
	_check(Person.WALK_SHEETS.size() == keys.size() and Person.HEADINGS.size() == keys.size(),
			"Every input direction has an animation and a movement vector")
	for index in keys.size():
		var start := Vector2(842, 512)
		bunker.maxim.position = start
		for key in keys[index]:
			Input.action_press(key)
		await _frames(12)
		var movement := bunker.maxim.position - start
		_check(movement.length() > 8.0, "Each of the eight game inputs moves Maxim")
		_check(movement.normalized().dot(Person.HEADINGS[index].normalized()) > 0.9999,
			"The displacement follows the selected heading")
		_check(bunker.maxim.walk_direction == index and bunker.maxim.walk_frame >= 0,
			"The matching sprite animates while Maxim moves")
		for key in keys[index]:
			Input.action_release(key)
		await _frames(16)
	var wall_start := Vector2(570, 559)
	bunker.maxim.position = wall_start
	Input.action_press(&"move_up")
	Input.action_press(&"move_right")
	await _frames(38)
	var approach := bunker.maxim.position - wall_start
	_check(approach.normalized().dot(Person.HEADINGS[Person.Compass.NORTHEAST].normalized()) > 0.9999,
		"An oblique collision with the table cannot turn the approach into a horizontal slide")
	_check(bunker.maxim.walk_frame == -1, "Holding against the table settles into the stance")
	Input.action_release(&"move_up")
	Input.action_release(&"move_right")
	await _frames(16)
	var shadow := bunker.art.character_grade(Vector2(453, 500))
	var lamp := bunker.art.character_grade(Vector2(248, 234))
	_check(lamp.r > shadow.r and lamp.b < shadow.b, "Painted lamps warm the character grade as they approach")


func _check_horizontal_walk(bunker: Bunker) -> void:
	# Start below the table, walk past its full width and return. Check the
	# actual floor coordinates, independently of the game's heading table.
	bunker.maxim.position = Bunker.MAXIM_START
	for side in [Person.Compass.EAST, Person.Compass.WEST]:
		var east: bool = side == Person.Compass.EAST
		var action := &"move_right" if east else &"move_left"
		var sign_x := 1.0 if east else -1.0
		var start := bunker.maxim.position
		var poses := {}
		var max_drift := 0.0
		Input.action_press(action)
		for frame in 96:
			await physics_frame
			max_drift = maxf(max_drift, absf(bunker.maxim.position.y - start.y))
			if bunker.maxim.walk_frame >= 0 and bunker.maxim.walk_frame < 32:
				poses[bunker.maxim.walk_frame] = true
		Input.action_release(action)
		await _frames(16)
		var travel := bunker.maxim.position - start
		_check(travel.x * sign_x > 280 and max_drift < 0.001 and absf(travel.y) < 0.001,
				"Sideways movement stays level throughout walking and braking")
		_check(poses.size() == 32, "Both profiles have a full stride")
		_check(bunker.maxim.walk_direction == side and bunker.maxim.walk_frame == -1,
				"The idle pose keeps its side view")
	# Let go of W during a diagonal without releasing D.
	bunker.maxim.position = Vector2(455, 600)
	Input.action_press(&"move_right")
	Input.action_press(&"move_up")
	await _frames(14)
	Input.action_release(&"move_up")
	await _frames(2)
	var turn := bunker.maxim.position
	await _frames(26)
	Input.action_release(&"move_right")
	await _frames(16)
	_check(bunker.maxim.position.x > turn.x + 65 and is_equal_approx(bunker.maxim.position.y, turn.y),
			"Releasing the vertical key immediately straightens a diagonal")
	bunker.maxim.position = Vector2(449, 469)
	await _walk("move_right", 32)
	_check(bunker.maxim.position.x < Bunker.Art.TABLE.position.x and bunker.maxim.position.y == 469,
			"Horizontal movement stops at the table without sliding")

	# Touch players often hold the stick against the wall, then turn
	# toward the hatch without first backing away.
	bunker.maxim.place(Bunker.MAXIM_START, Vector2.UP)
	await _walk("move_up", 252)
	var wall := bunker.maxim.position
	_check(wall.y >= 275 and wall.y < 276, "A prolonged push against the wall stops at its face")
	await _walk("move_right", 60)
	_check(bunker.maxim.position.x > 620 and is_equal_approx(bunker.maxim.position.y, wall.y),
			"Turning along the wall reaches the hatch at walking speed")
	await _walk("move_left", 60)
	_check(bunker.maxim.position.distance_to(wall) < 2, "The return along the wall is equally clear")


func _check_touch(bunker: Bunker) -> void:
	var action_position: Vector2 = bunker._touch.ACTION_CENTER
	var origin: Vector2 = bunker._touch.STICK_CENTER
	bunker.maxim.position = Vector2(597, 555)
	bunker.maxim.facing = Vector2.UP
	await _frames(2)
	_finger(0, origin, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = origin + Vector2(0, -36)
	root.push_input(drag, true)
	_finger(1, action_position, true)
	await _frames(2)
	_check(bunker._dialogue.visible and bunker._line.text.contains("аптеку"), "Action responds to a second touch while stick is held")
	_finger(1, action_position, false)
	_finger(0, drag.position, false)
	await _frames(2)
	_check(bunker._touch.movement == Vector2.ZERO, "Releasing the joystick clears movement")
	_finger(1, action_position, true)
	_finger(1, action_position, false)
	await _frames(2)
	_check(not bunker._dialogue.visible, "Touch action can close an observation")
	bunker.maxim.position = Vector2(597, 572)
	_finger(0, origin, true)
	root.push_input(drag, true)
	var before := bunker.maxim.position
	await _frames(24)
	_check(bunker.maxim.position.y < before.y - 8, "Touch joystick drives movement in the scene")
	_check(bunker.maxim.walk_frame >= 0, "Touch movement plays the same walk animation")
	_finger(0, drag.position, false)
	await _frames(16)
	_check(bunker.maxim.walk_frame == -1, "Releasing the touch joystick returns to idle")
	bunker.maxim.position = Vector2(844, 509)
	_finger(0, origin, true)
	drag.position = origin + Vector2(37, 26)
	root.push_input(drag, true)
	before = bunker.maxim.position
	await _frames(18)
	var motion := bunker.maxim.position - before
	_check(motion.length() > 10 and motion.normalized().dot(Person.HEADINGS[Person.Compass.SOUTHEAST].normalized()) > 0.9999,
		"The touch stick snaps displacement to a movement heading")
	_check(bunker._touch.sector == Person.Compass.SOUTHEAST, "The stick highlights the actual heading")
	# Rotate a held stick out of a diagonal, allowing small finger drift.
	bunker.maxim.position = Vector2(600, 567)
	for side in [Person.Compass.EAST, Person.Compass.WEST]:
		var sign_x := 1.0 if side == Person.Compass.EAST else -1.0
		drag.position = origin + Vector2(42 * sign_x, 6)
		root.push_input(drag, true)
		await _frames(2)
		before = bunker.maxim.position
		await _frames(20)
		motion = bunker.maxim.position - before
		_check(motion.x * sign_x > 40 and absf(motion.y) < 0.001, "Touch input can move exactly sideways")
		_check(bunker._touch.sector == side and bunker.maxim.walk_direction == side,
				"The stick and the character agree on the side view")
	_finger(0, drag.position, false)
	await _frames(16)


func _check_backpack(bunker: Bunker) -> void:
	_check(bunker._backpack.contents.get(&"map", 0) == 1, "Inspecting the map adds it to the backpack")
	await _fire_action(&"backpack")
	_check(bunker._backpack.visible, "Backpack opens separately")
	_check(not bunker._touch.visible, "World touch controls are hidden while browsing items")
	var before := bunker.maxim.position
	await _walk("move_right", 10)
	_check(bunker.maxim.position.distance_to(before) < 0.1, "Backpack pauses movement")
	bunker._backpack.select(&"lantern")
	bunker._backpack._use.pressed.emit()
	_check(bunker._lantern.enabled, "Lighting the lantern enables light in the scene")
	bunker._backpack.close_requested.emit()
	await _frames(2)
	_check(not bunker._backpack.visible, "Backpack closes without changing the scene")

	bunker.maxim.position = Vector2(325, 370)
	bunker.maxim.facing = Vector2.UP
	await _frames(2)
	await _interact()
	_check(bunker._backpack.contents.get(&"food", 0) == 1, "Taking a can adds it to the backpack")
	_check(bunker.art.cans_remaining == 2, "Taking a can updates the visible shelf")
	await _interact()
	await _interact()
	_check(bunker._backpack.contents.get(&"food", 0) == 1, "Repeated inspection does not duplicate the can")
	await _interact()


func _check_arrow_keys() -> void:
	var expected := {
		KEY_LEFT: &"move_left", KEY_RIGHT: &"move_right", KEY_UP: &"move_up", KEY_DOWN: &"move_down",
		KEY_A: &"move_left", KEY_D: &"move_right"
	}
	for key in expected:
		var event := InputEventKey.new()
		event.physical_keycode = key
		_check(InputMap.event_is_action(event, expected[key]), "Physical key maps to " + String(expected[key]))


func _finger(index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func _interact() -> void:
	await _fire_action(&"interact")


func _fire_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _frames(1)
	event = InputEventAction.new()
	event.action = action
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _frames(2)


func _walk(action: StringName, frames: int) -> void:
	await _walk_keys([action], frames)


func _walk_keys(actions: Array, frames: int) -> void:
	await _hold_keys(actions, frames)
	await _frames(16)


func _hold_keys(actions: Array, frames: int) -> void:
	for action in actions:
		Input.action_press(action)
	await _frames(frames)
	for action in actions:
		Input.action_release(action)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		push_error(description)
