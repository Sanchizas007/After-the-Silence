extends Node2D

const Checkpoint = preload("res://checkpoint.gd")
const LevelStream = preload("res://level_stream.gd")
const Trip = preload("res://expedition.gd")
const TripArt = preload("res://expedition_art.gd")
const JourneyUI = preload("res://journey_ui.gd")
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

var trip: Trip
var _save := Checkpoint.new()
var _levels := LevelStream.new()
var _journey := JourneyUI.new()
var _hud := CanvasLayer.new()
var _shelter := Node2D.new()
var _street: Node2D
var _trip_art: TripArt
var _camera := Camera2D.new()
var _passing := false
var _options := {}
var _scene_title := ""
var _trail: Array[Vector2] = []
var _wind := AudioStreamPlayer.new()
var _knock := AudioStreamPlayer.new()
var _hatch_body: StaticBody2D
var _touch: TouchControls
var _touch_mode := false
var _backpack: Backpack
var _backpack_button: Button
var _quick_slots: Array[Button] = []
var _quick_bar := HBoxContainer.new()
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
	_shelter.y_sort_enabled = true
	add_child(_shelter)
	art.reparent(_shelter)
	_build_room()
	art.add_furniture_layers(_shelter)
	maxim = _spawn_person(MAXIM_START)
	iryna = _spawn_person(IRYNA_START)
	iryna.iryna = true
	maxim.facing = Person.HEADINGS[Person.Compass.NORTHEAST].normalized()
	iryna.facing = Person.HEADINGS[Person.Compass.SOUTHWEST].normalized()
	_grade_characters()
	_add_lantern()
	_create_hud()
	trip = Trip.new(_backpack)
	add_child(_levels)
	add_child(_journey)
	_journey.setup(_hud, _dialogue, _touch_mode)
	_journey.journal_toggled.connect(_toggle_journal)
	_journey.choice_selected.connect(_choose)
	_camera.position = Vector2(640, 360)
	add_child(_camera)
	_wind.stream = preload("res://sound/wind.wav")
	_knock.volume_db = -10
	add_child(_wind)
	add_child(_knock)
	if OS.has_feature("web") and _save.available():
		var name_day := "Утро второго дня" if _save.morning() else "Вечер первого дня"
		_show_lines("После тишины", [name_day + ". Продолжить с последней ночёвки в бункере?" if _save.morning() else name_day + ". Продолжить с возвращения из аптеки?"], {"Продолжить": &"resume", "С начала": &"restart"})
	_update_prompt()


func _physics_process(delta: float) -> void:
	if _passing:
		return
	var direction := Vector2.ZERO
	var paused := _dialogue.visible or _backpack.visible or _journey.journal.visible or reached_surface
	if not paused:
		direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if _touch.movement != Vector2.ZERO:
			direction = _touch.movement
	maxim.walk(direction, WALK_SPEED, delta, paused)
	_touch.sector = maxim.walk_direction if _touch.movement != Vector2.ZERO else -1
	if trip.place == Trip.Place.BUNKER:
		_walk_iryna(delta, paused and not reached_surface)
		_grade_characters()
		if hatch_open and maxim.position.y <= 60.0:
			reached_surface = true
		if reached_surface and (iryna.position.y < 100 or _iryna_waypoint == IRYNA_PATH.size()):
			_travel(Trip.Place.COURT, &"home")
	else:
		_follow(delta, paused)
		_trip_art.update_actor(maxim, 0)
		_trip_art.update_actor(iryna, 1)
		_track_camera()
	_update_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if _passing or reached_surface:
		return
	var pressed := event as InputEventKey
	if pressed and pressed.pressed and not pressed.echo:
		if pressed.physical_keycode == KEY_J:
			_toggle_journal()
			return
		if _journey.choosing() and pressed.physical_keycode >= KEY_1 and pressed.physical_keycode <= KEY_3:
			_journey.select_choice(pressed.physical_keycode - KEY_1)
			return
	if _journey.choosing():
		if event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"):
			_journey.cycle(-1)
			return
		if event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"):
			_journey.cycle(1)
			return
	if _journey.journal.visible:
		if event.is_action_pressed("ui_cancel"):
			_toggle_journal()
		return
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
		_add_wall(wall, _shelter)
	_hatch_body = _add_wall(Art.HATCH, _shelter)


func _add_wall(rect: Rect2, room: Node2D) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = rect.get_center()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	body.add_child(collider)
	room.add_child(body)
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
	if trip.place != Trip.Place.BUNKER:
		return trip.targets(iryna.position)
	var targets := {
		&"map": [Vector2(578, 475), "Осмотреть карту"],
		&"shelf": [Vector2(325, 328), "Взять консервы" if art.cans_remaining == 3 else "Осмотреть полку"],
		&"phone": [Vector2(900, 315), "Осмотреть телефон"],
		&"iryna": [iryna.position, "Поговорить с Ириной"],
	}
	if trip.can_sleep():
		targets[&"bed"] = [Vector2(1012,443), "Лечь спать"]
		targets[&"other_bed"] = [Vector2(1116,443), "Лечь спать"]
	if trip.day == 2:
		targets[&"map"][1] = "Сверить маршрут"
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
	if not _dialogue.visible and not _backpack.visible and not _journey.journal.visible and not _passing and not reached_surface:
		for id in targets:
			var offset: Vector2 = targets[id][0] - maxim.position
			var distance := offset.length()
			var reach := TARGET_DISTANCE
			if trip.place != Trip.Place.BUNKER:
				reach = 153 if id == &"iryna" else 142
			if distance > reach:
				continue
			var facing := maxim.facing.dot(offset.normalized())
			if trip.place != Trip.Place.BUNKER and id == &"iryna" and facing < 0.36 and distance > 50:
				continue
			if facing < -0.2 and distance > (24.0 if trip.place == Trip.Place.BUNKER else 62.0):
				continue
			var score := facing * 36.0 - distance
			if id == &"iryna" and trip.place != Trip.Place.BUNKER:
				score -= 46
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
		var screen := get_canvas_transform()
		anchor = screen * anchor
		var clearance := 238 if trip.place == Trip.Place.BUNKER else 268
		var y := minf(anchor.y - float(lifts.get(_target, 138)), (screen * maxim.position).y - clearance * _camera.zoom.y)
		var top := 12 if trip.place == Trip.Place.BUNKER else 88
		_prompt_panel.position = Vector2(clampf(anchor.x - width * 0.5, 12, 1268 - width), maxf(top, y))


func _interact() -> void:
	if _passing or reached_surface or _journey.journal.visible or _backpack.visible:
		return
	if _dialogue.visible:
		_advance_dialogue()
		return
	if trip.place != Trip.Place.BUNKER:
		_trip_action(_target)
		return
	match _target:
		&"bed", &"other_bed":
			if trip.can_sleep():
				_show_lines("Первая вылазка завершена", ["Ирина: Я проверю засов. Ложимся? Утром надо выйти, пока не поднялся ветер."], {"Спать до утра": &"sleep", "Ещё нет": &"cancel"})
		&"map":
			if not _backpack.contains(&"map"):
				_backpack.grant(&"map")
			if trip.day == 2:
				trip.notes[&"route"] = "От перехода справа за аптекой выходим к трамвайной остановке. Здесь собирали пациентов перед рейсом на запад."
				var clue := "Ирина: Нина говорила про трамвайные пути. Вот они. На этой остановке мы собирали больных." if trip.notes.has(&"food") else "Ирина: Я вспомнила. Первую машину отправили от трамвайной остановки. Вот, смотри."
				_objective.text = trip.objective()
				_show_lines("Карта", [clue, "Максим: Перейдём дорогу справа от аптеки. Если задует, держимся вместе."])
			else:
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
			if trip.day == 2:
				_show_lines("Ирина", [trip._hint() if trip.notes.has(&"route") else "На столе осталась схема. Вчера я не могла вспомнить, откуда отправились машины. Пойдём покажу."])
			elif trip.finished:
				_show_lines("Ирина", ["С утра проверим трамвайные пути. А пока дай мне немного посидеть у лампы."] if trip.notes.has(&"food") else ["Можно я ещё немного посижу у лампы? Хочу вспомнить имена тех, кто уехал в последней машине."])
			elif hatch_open:
				_show_lines("Ирина", ["Я рядом. Пойдём."])
			else:
				_show_lines("", ["Ирина: До сумерек вернёмся.", "Максим: Если дорогу заметёт?", "Ирина: Тогда переждём. Вместе."])
		&"hatch":
			if trip.day == 2 and not trip.notes.has(&"route"):
				_show_lines("Ирина", ["Погоди. Сначала сверим дорогу по карте на столе."])
				_update_prompt()
				return
			hatch_open = true
			art.hatch_open = true
			_wind.volume_db = -26
			_wind.play()
			_hatch_body.queue_free()
			_objective.text = "Поднимитесь на поверхность"
	_update_prompt()


func _show_lines(speaker: String, lines: Array, options := {}, portrait := false) -> void:
	_lines.assign(lines)
	_options = options
	_journey.set_portrait(portrait, trip.place == Trip.Place.TRACKS)
	_journey.journal_button.disabled = true
	_line_index = 0
	_scene_title = speaker
	_quick_bar.hide()
	_dialogue.show()
	_refresh_dialogue()
	_backpack_button.disabled = true


func _refresh_dialogue() -> void:
	_speaker.text = _scene_title
	_line.text = _lines[_line_index]
	for name_tag in ["Ирина", "Максим", "Нина"]:
		if _line.text.begins_with(name_tag + ": "):
			_speaker.text = name_tag
			_line.text = _line.text.trim_prefix(name_tag + ": ")
			break
	_speaker.visible = not _speaker.text.is_empty()
	_continue.text = "Закрыть" if _line_index == _lines.size() - 1 else "Далее"
	_journey.set_choices(_options if _line_index == _lines.size() - 1 else {})
	_continue.visible = not _journey.choosing()
	_touch.visible = _touch_mode and not _journey.choosing() and not _journey._portrait.visible
	_dialogue.reset_size()
	_dialogue.position.y = minf(520, 673 - _dialogue.get_combined_minimum_size().y)


func _choose(id: StringName) -> void:
	_close_dialogue()
	match id:
		&"sleep":
			if trip.can_sleep():
				_passing = true
				_touch.hide()
				_prompt_panel.hide()
				_wind.volume_db = -37
				_journey.transition("Бункер   ·   Ночь", _wake_up, _morning_dialogue, _levels.ensure.bind("night", _journey), true)
		&"resume":
			_restore_checkpoint()
		&"restart":
			_show_lines("Начать сначала?", ["Новая игра заменит сохранение, когда вы впервые вернётесь с водой."], {"Продолжить": &"resume", "Начать игру заново": &"fresh"})
		&"fresh":
			_update_prompt()
		_:
			_trip_action(id)


func _close_dialogue() -> void:
	if trip.place == Trip.Place.TRACKS:
		_wind.volume_db = -8 if trip.blizzard() else -15
	_dialogue.hide()
	_quick_bar.show()
	_touch.visible = _touch_mode
	_journey.set_choices({})
	_journey.set_portrait(false)
	_journey.journal_button.disabled = false
	_backpack_button.disabled = false


func _advance_dialogue() -> void:
	if _journey.choosing():
		_journey.confirm()
		return
	_line_index += 1
	if _line_index >= _lines.size():
		_close_dialogue()
	else:
		_refresh_dialogue()
	_update_prompt()


func _create_hud() -> void:
	var layer := _hud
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
	_continue.custom_minimum_size = Vector2(144, 54)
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
	var bar := _quick_bar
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
	if _dialogue.visible or _passing or reached_surface or _journey.journal.visible:
		return
	_backpack.visible = not _backpack.visible
	_touch.visible = _touch_mode and not _backpack.visible
	_journey.journal_button.visible = trip.travelled and not _backpack.visible
	_update_prompt()


func _open_quick_slot(id: StringName) -> void:
	if _passing or _journey.journal.visible or _dialogue.visible or not _backpack.contains(id):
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


func _toggle_journal() -> void:
	if not trip.travelled or _passing or _backpack.visible or _dialogue.visible or reached_surface:
		return
	if _journey.journal.visible:
		_journey.journal.hide()
	else:
		_journey.open_journal(trip.notes, _objective.text)
	_touch.visible = _touch_mode and not _journey.journal.visible
	_backpack_button.disabled = _journey.journal.visible
	_update_prompt()


func _trip_action(id: StringName) -> void:
	if id == &"stock":
		_play_knock()
	var result := trip.interact(id)
	if trip.place == Trip.Place.TRACKS:
		_wind.volume_db = -8 if trip.blizzard() else -15
		if id == &"booth":
			_wind.volume_db = -28
	if result.has("travel"):
		_travel(result.travel, result.via)
		return
	_objective.text = trip.objective()
	if result.has("lines"):
		_show_lines(result.who, result.lines, result.choices, result.portrait)
	_update_prompt()


func _play_knock() -> void:
	if not _knock.stream:
		_knock.stream = load("res://sound/knock.wav")
	_knock.play()
	get_tree().create_timer(.27).timeout.connect(_knock.play.bind(0.0))


func _follow(delta: float, paused: bool) -> void:
	# Follow a delayed copy of the player's path, preserving turn points
	# around the bench and the counter instead of steering through them.
	if not paused and maxim.position.distance_to(_trail.back()) > 5:
		_trail.append(maxim.position)
	var direction := Vector2.ZERO
	var remaining := INF
	while _trail.size() > 1 and iryna.position.distance_to(_trail.front()) < 1.2:
		_trail.pop_front()
	if _trail.size() > 20 or iryna.position.distance_to(maxim.position) > 129:
		direction = iryna.position.direction_to(_trail.front())
		remaining = iryna.position.distance_to(_trail.front())
	iryna.walk(direction, IRYNA_WALK_SPEED if _trail.size() < 35 else WALK_SPEED * 1.18, delta, paused, remaining)


func _track_camera() -> void:
	var half := Vector2(640,360) / _camera.zoom
	var offset := 137
	if trip.place == Trip.Place.COURT and (not trip.entered or trip.day == 2):
		offset = 341
	elif trip.place == Trip.Place.TRACKS:
		offset = 306
	_camera.position = (maxim.position - Vector2(0,offset)).clamp(half, _trip_art.extent - half)
	_camera.force_update_scroll()


func _travel(destination: Trip.Place, via: StringName) -> void:
	_passing = true
	_touch.hide()
	_prompt_panel.hide()
	var caption := "Харьков   ·   Первый снег"
	if destination == Trip.Place.SHOP:
		caption = "Аптека   ·   Служебный вход" if via == &"side" else "Аптека   ·   Главный вход"
	elif destination == Trip.Place.BUNKER:
		caption = "Бункер   ·   До сумерек" if trip.day == 1 else "Бункер   ·   День 2"
	elif destination == Trip.Place.TRACKS:
		caption = "День 2   ·   Вагон 3072"
	elif trip.day == 2:
		caption = "Харьков   ·   Утро"
	elif trip.travelled:
		caption = "Двор   ·   Метель"
	var pack: String = ["", "court", "shop", "tracks"][destination]
	_journey.transition(caption, _enter_area.bind(destination, via), _finish_travel, _levels.ensure.bind(pack, _journey))


func _enter_area(destination: Trip.Place, via: StringName) -> void:
	if _street:
		_street.queue_free()
		_street = null
	if destination == Trip.Place.SHOP and trip.signalled and not _knock.stream:
		_play_knock()
	trip.place = destination
	trip.travelled = true
	reached_surface = false
	_shelter.visible = destination == Trip.Place.BUNKER
	for child in _shelter.get_children():
		if child is StaticBody2D:
			child.collision_layer = 1 if _shelter.visible else 0
	if _shelter.visible:
		_camera.zoom = Vector2.ONE
		_camera.position = Vector2(640,360)
		_camera.force_update_scroll()
		_iryna_waypoint = IRYNA_PATH.size()
		maxim.place(Vector2(638,317), Vector2.DOWN)
		iryna.place(Vector2(788,347), Vector2.LEFT)
		_grade_characters()
		_wind.volume_db = -26
	else:
		_street = Node2D.new()
		_street.y_sort_enabled = true
		add_child(_street)
		_trip_art = TripArt.new()
		_trip_art.build(_street, trip, _add_wall)
		var start: Vector2
		var face := Vector2.UP
		if destination == Trip.Place.COURT:
			_camera.zoom = Vector2.ONE * 0.78
			_wind.volume_db = -13
			if via == &"return":
				start = Vector2(1540, 475)
				face = Vector2.DOWN
			elif via == &"home":
				start = Vector2(364, 643)
			else:
				start = Vector2(1360 if via == &"out_side" else 995, 470)
				face = Vector2.DOWN
			if trip.notes.is_empty():
				trip.notes[&"first"] = "Первый раз на улице за год. На крыльце аптеки горит фонарь. Вернуться надо до сумерек."
		elif destination == Trip.Place.TRACKS:
			_camera.zoom = Vector2.ONE * 0.81
			_wind.volume_db = -15
			start = Vector2(300,709)
			face = Vector2.LEFT
		else:
			_camera.zoom = Vector2.ONE * 0.91
			_wind.volume_db = -22
			start = Vector2(1410 if via == &"side" else 808, 698)
		var origin := start * trip.scale_factor()
		maxim.place(origin, face)
		iryna.place(origin + Vector2(112 if destination == Trip.Place.TRACKS else -112,0), face)
		_trail.assign([origin])
		_trip_art.update_actor(maxim, 0)
		_trip_art.update_actor(iryna, 1)
		_track_camera()
	_objective.text = trip.objective()
	_journey.journal_button.show()


func _finish_travel() -> void:
	_passing = false
	_touch.visible = _touch_mode
	if trip.place == Trip.Place.BUNKER and trip.ready_to_return() and not trip.finished:
		trip.finished = true
		var ending := "До сумерек успели. Ирина обводит в тетради старую переправу. Под ней пишет первое имя. Соня Коваль."
		if trip.notes.has(&"message"):
			ending = "Ирина рисует в тетради мост и выводит рядом два имени. Нина Коваль. Соня Коваль."
		trip.notes[&"home"] = ending
		_save_checkpoint()
		_objective.text = trip.objective()
		_show_lines("До сумерек", ["Максим ставит бутылку между двумя кружками. Лёд внутри тихо трескается.", ending, "Ирина: Завтра пойдём на запад. Я хочу знать, доехала ли хоть одна машина."])
	_update_prompt()

func _wake_up() -> void:
	trip.day = 2
	trip.notes[&"morning"] = "День 2. Разделили воду. Ирина достала схему эвакуации и попросила сверить маршрут перед выходом."
	if _backpack.lantern_lit:
		_backpack._toggle_lantern()
	_position_morning()
	_save_checkpoint()


func _position_morning() -> void:
	hatch_open = false
	art.hatch_open = false
	if not is_instance_valid(_hatch_body):
		_hatch_body = _add_wall(Art.HATCH, _shelter)
	_iryna_waypoint = 0
	_wind.stop()
	maxim.place(Vector2(1010,503), Vector2.LEFT)
	iryna.place(IRYNA_START, Vector2.LEFT)
	_grade_characters()
	_objective.text = trip.objective()


func _morning_dialogue() -> void:
	_passing = false
	_touch.visible = _touch_mode
	_show_lines("День 2", ["В кружках ещё осталась вода. У двери стоят две пары сухих ботинок.", "Ирина: Мне всю ночь снился звонок трамвая. Я вспомнила, где была первая остановка. Давай посмотрим на карту."])
	_update_prompt()


func _save_checkpoint() -> void:
	if OS.has_feature("web") and not _save.write(trip, art.cans_remaining):
		trip.notes[&"storage"] = "Браузер не сохранил контрольную точку. До закрытия игры можно продолжать."


func _restore_checkpoint() -> void:
	art.cans_remaining = _save.restore(trip)
	_journey.journal_button.show()
	if trip.day == 2:
		_position_morning()
		_morning_dialogue()
	else:
		hatch_open = true
		art.hatch_open = true
		_hatch_body.queue_free()
		_wind.play()
		_enter_area(Trip.Place.BUNKER, &"home")
		_finish_travel()
	_update_prompt()
