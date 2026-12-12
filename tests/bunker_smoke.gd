extends SceneTree

const Bunker = preload("res://bunker.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bunker: Bunker = preload("res://bunker.tscn").instantiate()
	root.add_child(bunker)
	await _frames(2)
	_check(not bunker.hatch_open, "Hatch starts closed")
	_check_arrow_keys()
	_check_walk_directions(bunker)
	var start := bunker.maxim.position
	var poses := {}
	var grounded := true
	var last_swing := -1
	var last_contact := Vector2.ZERO
	var support_sides := {}
	Input.action_press(&"move_right")
	for frame in 75:
		await physics_frame
		if bunker.maxim.walk_frame >= 0:
			poses[bunker.maxim.walk_frame] = true
		var rig := bunker.maxim.step
		if rig.swing >= 0 and not rig.recovery:
			var support := 1 - rig.swing
			if last_swing == rig.swing:
				grounded = grounded and rig.feet[support].is_equal_approx(last_contact)
			last_swing = rig.swing
			last_contact = rig.feet[support]
			support_sides[support] = true
	Input.action_release(&"move_right")
	await _frames(2)
	_check(bunker.maxim.position.x > start.x + 120, "Keyboard moves Maxim freely")
	_check(poses.size() == 8, "The torso follows all walk phases as weight transfers")
	_check(grounded and support_sides.size() == 2, "Each alternating support foot stays fixed in world coordinates")
	_check(bunker.maxim.step.recovery, "Releasing movement completes the airborne step")
	await _frames(21)
	_check(bunker.maxim.step.swing == -1 and bunker.maxim.step.lift == [0.0, 0.0], "Both boots settle on the ground")
	await _walk("move_up", 22)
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

	# Check the door barrier and the finale from the stairs using actual movement.
	bunker.maxim.position = Vector2(640, 231)
	Input.action_press(&"move_up")
	await _frames(38)
	_check(bunker.maxim.position.y > 163.0, "Closed hatch blocks the stairs")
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
	await _walk("move_up", 92)
	_check(bunker.reached_surface, "Maxim can walk through the open hatch to the surface")
	await _frames(320)
	_check(bunker.iryna.position.y < 100.0, "Iryna follows without blocking Maxim")

	if _failures == 0:
		print("Bunker smoke tests passed.")
	quit(_failures)


func _check_walk_directions(bunker: Bunker) -> void:
	var headings := [
		Vector2.UP, Vector2(1, -1), Vector2(1, 1),
		Vector2.DOWN, Vector2(-1, 1), Vector2(-1, -1)
	]
	for index in headings.size():
		var heading: Vector2 = headings[index]
		bunker.maxim._select_direction(heading.normalized())
		_check(bunker.maxim.walk_direction == index, "Each of the six headings selects a distinct pose set")
	bunker.maxim._select_direction(Vector2.UP)
	var shadow := bunker.art.character_grade(Vector2(453, 500))
	var lamp := bunker.art.character_grade(Vector2(284, 221))
	_check(lamp.r > shadow.r and lamp.b < shadow.b, "Painted lamps warm the character grade as they approach")


func _check_touch(bunker: Bunker) -> void:
	var action_position: Vector2 = bunker._touch.ACTION_CENTER
	var origin: Vector2 = bunker._touch.STICK_CENTER
	bunker.maxim.position = Vector2(597, 475)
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
	_finger(0, origin, true)
	root.push_input(drag, true)
	var before := bunker.maxim.position
	await _frames(8)
	_check(bunker.maxim.position.y < before.y - 8, "Touch joystick drives movement in the scene")
	_check(bunker.maxim.walk_frame >= 0, "Touch movement plays the same walk animation")
	_finger(0, drag.position, false)
	await _frames(2)
	_check(bunker.maxim.walk_frame == -1, "Releasing the touch joystick returns to idle")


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

	bunker.maxim.position = Vector2(351, 340)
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
	var expected := {KEY_LEFT: &"move_left", KEY_RIGHT: &"move_right", KEY_UP: &"move_up", KEY_DOWN: &"move_down"}
	for key in expected:
		var event := InputEventKey.new()
		event.physical_keycode = key
		_check(InputMap.event_is_action(event, expected[key]), "Arrow maps to " + String(expected[key]))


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
	Input.action_press(action)
	await _frames(frames)
	Input.action_release(action)
	await _frames(2)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		push_error(description)
