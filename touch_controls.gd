extends Control

signal action_pressed

const Person = preload("res://person.gd")
const STICK_CENTER := Vector2(92, 607)
const ACTION_CENTER := Vector2(1188, 607)
const STICK_RADIUS := 49.0

var movement := Vector2.ZERO
var sector := -1:
	set(value):
		if sector != value:
			sector = value
			queue_redraw()
var action_available := false:
	set(value):
		if action_available != value:
			action_available = value
			queue_redraw()
var _stick_finger := -1
var _stick_origin := STICK_CENTER


func _ready() -> void:
	visibility_changed.connect(_reset_stick)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var touch := event as InputEventScreenTouch
	if touch:
		if touch.index == _stick_finger and (not touch.pressed or touch.canceled):
			_reset_stick()
			get_viewport().set_input_as_handled()
		elif touch.pressed and not touch.canceled:
			if touch.position.distance_to(ACTION_CENTER) < 47.0:
				action_pressed.emit()
				get_viewport().set_input_as_handled()
			elif _stick_finger < 0 and touch.position.distance_to(STICK_CENTER) < 74.0:
				_stick_finger = touch.index
				_stick_origin = touch.position
				get_viewport().set_input_as_handled()
		return
	var drag := event as InputEventScreenDrag
	if drag and drag.index == _stick_finger:
		var input := (drag.position - _stick_origin) / STICK_RADIUS
		movement = input.limit_length() if input.length() > 0.16 else Vector2.ZERO
		queue_redraw()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_reset_stick()


func _reset_stick() -> void:
	_stick_finger = -1
	movement = Vector2.ZERO
	sector = -1
	queue_redraw()


func _draw() -> void:
	draw_circle(STICK_CENTER, 47, Color("#15191fe0"), true, -1.0, true)
	draw_arc(STICK_CENTER, 46, 0.0, TAU, 40, Color("#7c8289"), 1.3, true)
	for index in Person.HEADINGS.size():
		var heading: Vector2 = Person.HEADINGS[index].normalized()
		var mark := Color("#e4bb85") if index == sector else Color("#747d84")
		draw_line(STICK_CENTER + heading * 35.0, STICK_CENTER + heading * 42.0, mark, 2, true)
	var offset := Vector2.ZERO
	if sector >= 0:
		offset = Person.HEADINGS[sector].normalized() * movement.length() * 24.0
	draw_circle(STICK_CENTER + offset, 17, Color("#90969c"), true, -1.0, true)
	var action_color := Color("#e4bb85") if action_available else Color("#777b7e")
	draw_circle(ACTION_CENTER, 42, Color("#15191fe0"), true, -1.0, true)
	draw_arc(ACTION_CENTER, 41, 0.0, TAU, 40, action_color, 1.6, true)
	var diamond := PackedVector2Array([Vector2(0, -13), Vector2(13, 0), Vector2(0, 13), Vector2(-13, 0), Vector2(0, -13)])
	for index in diamond.size():
		diamond[index] += ACTION_CENTER
	draw_polyline(diamond, action_color, 2, true)
