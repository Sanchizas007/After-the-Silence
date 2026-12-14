extends Node2D

const Art = preload("res://bunker_art.gd")
const Person = preload("res://person.gd")
const TouchControls = preload("res://touch_controls.gd")
const Backpack = preload("res://backpack.gd")
const ItemCatalog = preload("res://item_catalog.gd")
const QUICK_ITEMS := [&"lantern", &"bandage", &"thermos", &"map"]
const TARGET_DISTANCE := 112.0
const WALK_SPEED := 1.46
const IRYNA_WALK_SPEED := 1.32
const PAPER := Color("#eee5d5")
const AMBER := Color("#e4bb85")
const MAXIM_START := Vector2(448, 568)
const IRYNA_START := Vector2(822, 460)
const IRYNA_TURN := Vector2(IRYNA_START.x, 370)
const STAIR_X := 650.0
const IRYNA_PATH := [
	IRYNA_TURN,
	Vector2(STAIR_X, IRYNA_TURN.y - (IRYNA_START.x - STAIR_X) * Person.DIAGONAL_SLOPE),
	Vector2(STAIR_X, 86)
]

@onready var art: Art = $Art

var maxim: Person
var iryna: Person
var hatch_open := false
var reached_surface := false

var _hatch_body: StaticBody2D
var _touch: TouchControls
var _touch_mode := false
var _backpack: Backpack
var _backpack_button: Button
var _quick_slots: Array[Button] = []
var _lantern: PointLight2D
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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_build_room()
	art.add_furniture_layers(self)
	maxim = _spawn_person(MAXIM_START)
	iryna = _spawn_person(IRYNA_START)
	iryna.iryna = true
	maxim.facing = Person.HEADINGS[Person.Compass.NORTHEAST].normalized()
	iryna.facing = Person.HEADINGS[Person.Compass.SOUTHWEST].normalized()
	_grade_characters()
	_add_lantern()
	_create_hud()
	_update_prompt()


func _physics_process(delta: float) -> void:
	var direction := Vector2.ZERO
	var paused := _dialogue.visible or _backpack.visible
	if not paused:
		direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if _touch.movement != Vector2.ZERO:
			direction = _touch.movement
	maxim.walk(direction, WALK_SPEED, delta, paused)
	_touch.sector = maxim.walk_direction if _touch.movement != Vector2.ZERO else -1
	_walk_iryna(delta, paused)
	_grade_characters()
	if hatch_open and maxim.position.y <= 60.0 and not reached_surface:
		reached_surface = true
		_objective.text = "Вы вышли из укрытия"
	_update_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("backpack") or (_backpack.visible and event.is_action_pressed("ui_cancel")):
		_toggle_backpack()
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_4:
		_open_quick_slot(QUICK_ITEMS[key.physical_keycode - KEY_1])
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact"):
		_interact()
		get_viewport().set_input_as_handled()


func _walk_iryna(delta: float, paused: bool) -> void:
	var direction := Vector2.ZERO
	var remaining := INF
	var available_points := IRYNA_PATH.size() if reached_surface else IRYNA_PATH.size() - 1
	if hatch_open and not paused and _iryna_waypoint < available_points:
		var destination: Vector2 = IRYNA_PATH[_iryna_waypoint]
		remaining = iryna.position.distance_to(destination)
		if remaining < 0.75:
			_iryna_waypoint += 1
			iryna.walk(Vector2.ZERO, IRYNA_WALK_SPEED, delta, true)
			return
		else:
			direction = iryna.position.direction_to(destination)
			var to_maxim := maxim.position - iryna.position
			if not reached_surface and to_maxim.dot(direction) > 0.0 and to_maxim.length() < 88:
				direction = Vector2.ZERO
	iryna.walk(direction, IRYNA_WALK_SPEED, delta, paused, remaining)


func _grade_characters() -> void:
	for actor: Person in [maxim, iryna]:
		actor.illuminate(art.nearest_light(actor.position), art.character_grade(actor.position))
		# The landing is outside the painted cutaway. Let the light swallow
		# both silhouettes before only their boots are left on screen.
		actor.modulate.a = smoothstep(90, 212, actor.position.y)


func _build_room() -> void:
	for wall in [
		Rect2(52, 224, 534, 36), Rect2(696, 224, 515, 36),
		Rect2(32, 220, 32, 442), Rect2(1205, 220, 35, 442),
		Rect2(48, 646, 1176, 30), Rect2(550, 0, 36, 232),
		Rect2(696, 0, 36, 232), Rect2(555, -6, 168, 17),
		Art.TABLE, Art.SHELF, Art.COTS, Art.CHEST, Art.NIGHTSTAND,
		Art.WATER, Art.WORKBENCH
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
	# Characters collide with the room, so a companion cannot block the only exit.
	person.collision_layer = 2
	person.collision_mask = 1
	add_child(person)
	return person


func _targets() -> Dictionary:
	var targets := {
		&"map": [Vector2(578, 475), "Осмотреть карту"],
		&"shelf": [Vector2(325, 328), "Взять консервы" if art.cans_remaining == 3 else "Осмотреть полку"],
		&"phone": [Vector2(900, 315), "Осмотреть телефон"],
		&"iryna": [iryna.position, "Поговорить с Ириной"],
	}
	if iryna.modulate.a < 0.5:
		targets.erase(&"iryna")
	if not hatch_open:
		targets[&"hatch"] = [Vector2(640, 251), "Открыть люк"]
	return targets


func _update_prompt() -> void:
	var targets := _targets()
	var previous := _target
	var best := -INF
	_target = &""
	if not _dialogue.visible and not _backpack.visible:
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
		var width := _prompt_panel.get_combined_minimum_size().x
		# Keep the action above both the artwork and the player's head.
		var lifts := {&"iryna": 222, &"map": 184, &"shelf": 256, &"phone": 130, &"hatch": 226}
		var y := minf(anchor.y - lifts[_target], maxim.position.y - 238)
		_prompt_panel.position = Vector2(clampf(anchor.x - width * 0.5, 12, 1268 - width), maxf(12, y))


func _interact() -> void:
	if _backpack.visible:
		return
	if _dialogue.visible:
		_advance_dialogue()
		return
	match _target:
		&"map":
			if not _backpack.contains(&"map"):
				_backpack.grant(&"map")
			_show_lines("Карта", ["На бумажной схеме эвакуации Ирина обвела аптеку. До неё один двор."])
		&"shelf":
			if art.cans_remaining == 3:
				art.cans_remaining = 2
				_backpack.grant(&"food")
				_show_lines("Ирина", ["Одну банку возьмём. Две оставим здесь."])
			else:
				_show_lines("Полка", ["Две банки. Ирина оставила их на случай возвращения."])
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
	_backpack_button.disabled = true


func _advance_dialogue() -> void:
	_line_index += 1
	if _line_index >= _lines.size():
		_dialogue.hide()
		_backpack_button.disabled = false
	else:
		_line.text = _lines[_line_index]
		_continue.text = "Закрыть" if _line_index == _lines.size() - 1 else "Далее"
	_update_prompt()


func _create_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	_objective = _new_label("Выйдите из укрытия", 23)
	var objective_panel := PanelContainer.new()
	objective_panel.position = Vector2(23, 17)
	objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _panel_style()
	style.set_border_width_all(0)
	style.border_width_left = 3
	style.border_color = AMBER
	style.bg_color = Color("#10151bc9")
	style.content_margin_left = 16
	style.content_margin_right = 19
	objective_panel.add_theme_stylebox_override("panel", style)
	objective_panel.add_child(_objective)
	layer.add_child(objective_panel)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel", _panel_style())
	_prompt = _new_label("", 19)
	_prompt_panel.add_child(_prompt)
	layer.add_child(_prompt_panel)

	_touch = TouchControls.new()
	_touch_mode = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or "--touch-ui" in OS.get_cmdline_user_args()
	_touch.visible = _touch_mode
	_touch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch.action_pressed.connect(_interact)
	layer.add_child(_touch)

	if not _touch_mode:
		var hint := _new_label("WASD / стрелки   Движение     E   Действие", 17, Color("#aaa5a0"))
		hint.position = Vector2(33, 684)
		layer.add_child(hint)

	_backpack_button = Button.new()
	_backpack_button.text = "Рюкзак" if _touch_mode else "I   Рюкзак"
	_backpack_button.position = Vector2(1088, 17)
	_backpack_button.size = Vector2(165, 57)
	_backpack_button.focus_mode = Control.FOCUS_NONE
	Backpack.style_button(_backpack_button)
	_backpack_button.pressed.connect(_toggle_backpack)
	layer.add_child(_backpack_button)
	_create_quick_slots(layer)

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

	_backpack = Backpack.new()
	_backpack.close_requested.connect(_toggle_backpack)
	_backpack.lantern_toggled.connect(func(enabled: bool): _lantern.enabled = enabled)
	_backpack.changed.connect(_refresh_quick_slots)
	layer.add_child(_backpack)
	_refresh_quick_slots()


func _create_quick_slots(layer: CanvasLayer) -> void:
	var bar := HBoxContainer.new()
	bar.position = Vector2(505, 654)
	bar.add_theme_constant_override("separation", 5)
	for index in QUICK_ITEMS.size():
		var slot := Button.new()
		slot.text = str(index + 1)
		slot.custom_minimum_size = Vector2(64, 59)
		slot.focus_mode = Control.FOCUS_NONE
		slot.expand_icon = true
		slot.add_theme_constant_override("icon_max_width", 36)
		Backpack.style_button(slot)
		slot.pressed.connect(_open_quick_slot.bind(QUICK_ITEMS[index]))
		_quick_slots.append(slot)
		bar.add_child(slot)
	layer.add_child(bar)


func _refresh_quick_slots() -> void:
	for index in QUICK_ITEMS.size():
		var id: StringName = QUICK_ITEMS[index]
		var slot := _quick_slots[index]
		slot.disabled = not _backpack.contains(id)
		slot.icon = ItemCatalog.icon(id) if not slot.disabled else null
		slot.tooltip_text = ItemCatalog.title(id) if not slot.disabled else ""


func _toggle_backpack() -> void:
	if _dialogue.visible:
		return
	_backpack.visible = not _backpack.visible
	_touch.visible = _touch_mode and not _backpack.visible
	_update_prompt()


func _open_quick_slot(id: StringName) -> void:
	if _dialogue.visible or not _backpack.contains(id):
		return
	_backpack.select(id)
	if not _backpack.visible:
		_toggle_backpack()


func _add_lantern() -> void:
	var fade := Gradient.new()
	fade.set_color(0, Color("#fed493"))
	fade.set_color(1, Color("#fff0ba00"))
	var glow := GradientTexture2D.new()
	glow.gradient = fade
	glow.width = 240
	glow.height = 240
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	_lantern = PointLight2D.new()
	_lantern.texture = glow
	_lantern.energy = 0.65
	_lantern.position = Vector2(10, -61)
	_lantern.texture_scale = 1.5
	_lantern.enabled = false
	maxim.add_child(_lantern)


func _new_label(value: String, font_size: int, color: Color = PAPER) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color("#060a0ee6"))
	label.add_theme_constant_override("shadow_outline_size", 3)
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
