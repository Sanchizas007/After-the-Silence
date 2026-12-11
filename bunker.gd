extends Node2D

const Art = preload("res://bunker_art.gd")
const Person = preload("res://person.gd")
const TouchControls = preload("res://touch_controls.gd")
const TARGET_DISTANCE := 71.0
const WALK_SPEED := 168.0
const PAPER := Color("#eee5d5")
const AMBER := Color("#e4bb85")
const IRYNA_PATH := [Vector2(737, 268), Vector2(653, 231), Vector2(653, 86)]

@onready var art: Art = $Art

var maxim: Person
var iryna: Person
var hatch_open := false
var reached_surface := false

var _hatch_body: StaticBody2D
var _touch: TouchControls
var _objective: Label
var _prompt_panel: PanelContainer
var _prompt: Label
var _dialogue: PanelContainer
var _speaker: Label
var _line: Label
var _continue: Button
var _target: StringName = &""
var _lines: Array[String] = []
var _line_index := 0
var _iryna_waypoint := 0


func _ready() -> void:
	_build_room()
	maxim = _spawn_person(Vector2(452, 447))
	iryna = _spawn_person(Vector2(719, 402))
	iryna.hat = Color("#ad854c")
	iryna.coat = Color("#394958")
	iryna.backpack = Color("#34383b")
	iryna.facing = Vector2.UP
	_create_hud()
	_update_prompt()


func _physics_process(delta: float) -> void:
	var direction := Vector2.ZERO
	if not _dialogue.visible:
		direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if _touch.movement != Vector2.ZERO:
			direction = _touch.movement
	maxim.walk(direction, WALK_SPEED, delta)
	_walk_iryna(delta)
	if hatch_open and maxim.position.y <= 60.0 and not reached_surface:
		reached_surface = true
		_objective.text = "Вы вышли из укрытия"
	_update_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		_interact()
		get_viewport().set_input_as_handled()


func _walk_iryna(delta: float) -> void:
	var direction := Vector2.ZERO
	var available_points := IRYNA_PATH.size() if reached_surface else IRYNA_PATH.size() - 1
	if hatch_open and not _dialogue.visible and _iryna_waypoint < available_points:
		var destination: Vector2 = IRYNA_PATH[_iryna_waypoint]
		if iryna.position.distance_to(destination) < 8.0:
			_iryna_waypoint += 1
		else:
			direction = iryna.position.direction_to(destination)
	iryna.walk(direction, 116.0, delta)


func _build_room() -> void:
	for wall in [
		Rect2(166, 134, 428, 23), Rect2(686, 134, 428, 23),
		Rect2(166, 153, 18, 480), Rect2(1096, 153, 18, 480),
		Rect2(166, 625, 948, 23), Rect2(393, 156, 13, 93),
		Rect2(852, 155, 13, 166), Rect2(580, 38, 14, 116),
		Rect2(686, 38, 14, 116), Rect2(580, 19, 120, 19),
		Art.TABLE, Art.SHELF, Art.COT, Art.CHEST, Rect2(917, 214, 37, 46),
		Rect2(264, 506, 124, 54)
	]:
		_add_wall(wall)
	_hatch_body = _add_wall(Art.HATCH)


func _add_wall(rect: Rect2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = rect.get_center()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	return body


func _spawn_person(location: Vector2) -> Person:
	var person: Person = Person.new()
	person.position = location
	person.z_index = 1
	# Characters collide with the room, so a companion cannot block the only exit.
	person.collision_layer = 2
	person.collision_mask = 1
	add_child(person)
	return person


func _targets() -> Dictionary:
	var targets := {
		&"map": [Vector2(596, 366), "Осмотреть карту"],
		&"shelf": [Vector2(293, 222), "Проверить припасы"],
		&"phone": [Vector2(932, 248), "Осмотреть телефон"],
		&"iryna": [iryna.position, "Поговорить с Ириной"],
	}
	if not hatch_open:
		targets[&"hatch"] = [Vector2(640, 150), "Открыть люк"]
	return targets


func _update_prompt() -> void:
	var targets := _targets()
	var previous := _target
	var best := -INF
	_target = &""
	if not _dialogue.visible:
		for id in targets:
			var offset: Vector2 = targets[id][0] - maxim.position
			var distance := offset.length()
			if distance > TARGET_DISTANCE:
				continue
			var facing := maxim.facing.dot(offset.normalized())
			if facing < -0.2 and distance > 24.0:
				continue
			var score := facing * 36.0 - distance
			if id == previous:
				score += 8.0
			if score > best:
				best = score
				_target = id
	_prompt_panel.visible = _target != &""
	_touch.action_available = _dialogue.visible or _prompt_panel.visible
	if _prompt_panel.visible:
		var caption: String = targets[_target][1] if _touch.visible else "E   " + targets[_target][1]
		if _prompt.text != caption:
			_prompt.text = caption
			_prompt_panel.reset_size()
		var anchor: Vector2 = targets[_target][0]
		_prompt_panel.position = anchor + Vector2(-_prompt_panel.get_combined_minimum_size().x / 2.0, -52)


func _interact() -> void:
	if _dialogue.visible:
		_advance_dialogue()
		return
	match _target:
		&"map":
			_show_lines("Карта", ["На бумажной схеме эвакуации Ирина обвела аптеку. До неё один двор."])
		&"shelf":
			_show_lines("Ирина", ["Одну банку возьмём. Две оставим здесь."])
		&"phone":
			_show_lines("Телефон Ирины", ["Экран так и не загорелся. На чехле остался пропуск в больницу."])
		&"iryna":
			if hatch_open:
				_show_lines("Ирина", ["Я рядом. Пойдём."])
			else:
				_show_lines("", ["Ирина: До сумерек вернёмся.", "Максим: Если дорогу заметёт?", "Ирина: Тогда переждём. Вместе."])
		&"hatch":
			hatch_open = true
			art.hatch_open = true
			_hatch_body.queue_free()
			_objective.text = "Поднимитесь на поверхность"
	_update_prompt()


func _show_lines(speaker: String, lines: Array[String]) -> void:
	_lines = lines
	_line_index = 0
	_speaker.text = speaker
	_speaker.visible = not speaker.is_empty()
	_line.text = _lines[_line_index]
	_continue.text = "Закрыть" if _lines.size() == 1 else "Далее"
	_dialogue.show()


func _advance_dialogue() -> void:
	_line_index += 1
	if _line_index >= _lines.size():
		_dialogue.hide()
	else:
		_line.text = _lines[_line_index]
		_continue.text = "Закрыть" if _line_index == _lines.size() - 1 else "Далее"
	_update_prompt()


func _create_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	_objective = _new_label("Выйдите из укрытия", 23)
	_objective.position = Vector2(33, 27)
	layer.add_child(_objective)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel", _panel_style())
	_prompt = _new_label("", 19)
	_prompt_panel.add_child(_prompt)
	layer.add_child(_prompt_panel)

	_touch = TouchControls.new()
	_touch.visible = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or "--touch-ui" in OS.get_cmdline_user_args()
	_touch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch.action_pressed.connect(_interact)
	layer.add_child(_touch)

	if not _touch.visible:
		var hint := _new_label("WASD / стрелки   Движение     E   Действие", 17, Color("#aaa5a0"))
		hint.position = Vector2(33, 670)
		layer.add_child(hint)

	_dialogue = PanelContainer.new()
	_dialogue.position = Vector2(218, 520)
	_dialogue.custom_minimum_size = Vector2(844, 108)
	_dialogue.add_theme_stylebox_override("panel", _panel_style())
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 7)
	_speaker = _new_label("", 18, AMBER)
	_line = _new_label("", 22)
	_line.custom_minimum_size.x = 805
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_continue = Button.new()
	_continue.focus_mode = Control.FOCUS_NONE
	_continue.size_flags_horizontal = Control.SIZE_SHRINK_END
	_continue.custom_minimum_size = Vector2(116, 41)
	_continue.pressed.connect(_advance_dialogue)
	rows.add_child(_speaker)
	rows.add_child(_line)
	rows.add_child(_continue)
	_dialogue.add_child(rows)
	layer.add_child(_dialogue)
	_dialogue.hide()


func _new_label(value: String, font_size: int, color: Color = PAPER) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _panel_style() -> StyleBoxFlat:
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#181b21f0")
	panel.border_color = Color("#797167")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(5)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		panel.set_content_margin(side, 10)
	return panel
