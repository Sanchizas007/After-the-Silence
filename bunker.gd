extends Node2D

signal autosave
signal story_ended

const WorldScale = preload("res://world_scale.gd")
const WalkMap = preload("res://walk_map.gd")
const LevelStream = preload("res://level_stream.gd")
const Trip = preload("res://expedition.gd")
const TripArt = preload("res://expedition_art.gd")
const JourneyUI = preload("res://journey_ui.gd")
const Art = preload("res://bunker_art.gd")
const Person = preload("res://person.gd")
const TouchControls = preload("res://touch_controls.gd")
const VoicePlayer = preload("res://voice_player.gd")
# Each ambience bed is levelled to the same loudness. The numbers the scenes set
# were written for a wind loop about 4 dB louder; indoor beds (stove, boiler,
# drips) are raised further, because the old values meant wind heard through walls.
const BED_TRIM := {
	"bunker": 8.0, "wind": 4.4, "court": 4.4, "shop": 10.0, "tracks": 4.4, "district": 4.4, "flat": 12.0, "convoy": 4.4,
	"motel": 18.0, "landing": 4.4, "shelter": 18.0, "cellar": 16.0, "galley": 17.0, "jetty": 4.4, "bank": 4.4,
	"gate": 4.4, "hall": 18.0, "sickroom": 18.0, "ward": 17.0, "yard": 4.4,
	"rails": 4.4, "village": 4.4, "platform": 4.4, "duty": 18.0,
}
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
var _route: Array[Vector2] = []
var _destination := &""
var _marker := Node2D.new()
var _pending := {}
var _stall := 0.0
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
var _foley := AudioStreamPlayer.new()
var _voice := VoicePlayer.new()
var _bed := ""
var _bed_level := -80.0
var _hatch_body: StaticBody2D
var _touch: TouchControls
var _touch_mode := false
var _objective: Label
var _prompt_panel: PanelContainer
var _prompt: Label
var _dialogue: PanelContainer
var _speaker: Label
var _line: Label
var _continue: Button
var _target: StringName = &""
var _lines: Array[String] = []
# One painting per line of the current scene; the last one stays up.
var _stills: Array[String] = []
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
	_marker.z_index = 5
	_marker.scale.y = 0.62
	_marker.draw.connect(func():
		_marker.draw_circle(Vector2.ZERO, 16, Color("#10151b66"))
		_marker.draw_arc(Vector2.ZERO, 16, 0, TAU, 32, AMBER, 2, true)
		_marker.draw_circle(Vector2.ZERO, 3, AMBER)
	)
	_marker.hide()
	add_child(_marker)
	_create_hud()
	trip = Trip.new()
	add_child(_levels)
	add_child(_journey)
	_journey.setup(_hud, _dialogue, _touch_mode)
	_journey.journal_toggled.connect(_toggle_journal)
	_journey.choice_selected.connect(_choose)
	_camera.position = Vector2(640, 360)
	add_child(_camera)
	_knock.volume_db = -10
	add_child(_voice)
	_journey.voice = _voice
	_voice.duck_changed.connect(_apply_bed)
	add_child(_wind)
	add_child(_knock)
	add_child(_foley)
	_set_ambience("bunker", -26)
	_update_prompt()


func _physics_process(delta: float) -> void:
	if _passing:
		return
	var direction := Vector2.ZERO
	var paused := _dialogue.visible or _journey.journal.visible or reached_surface
	if not paused:
		direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if _touch.movement != Vector2.ZERO:
			direction = _touch.movement
	if not direction.is_zero_approx():
		_cancel_walk()
	if not paused and not _route.is_empty():
		_follow_click(delta)
	else:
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
		if not trip.separated():
			_follow(delta, paused)
			_trip_art.update_actor(iryna, 1)
		_trip_art.update_actor(maxim, 0)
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
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and not _dialogue.visible:
		_point(click.position)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact"):
		_interact()
		get_viewport().set_input_as_handled()


func _point(screen: Vector2) -> void:
	if not Rect2(0,0,1280,720).has_point(screen):
		return
	if _touch.visible and (screen.distance_to(_touch.STICK_CENTER) < 74 or screen.distance_to(_touch.ACTION_CENTER) < 47):
		return
	if _prompt_panel.visible and _prompt_panel.get_global_rect().has_point(screen):
		_interact()
		return
	var point := get_canvas_transform().affine_inverse() * screen
	var targets := _targets()
	var id := WalkMap.pick(point, targets, trip.scale_factor())
	if trip.place == Trip.Place.BUNKER and hatch_open and WalkMap.AREAS[&"hatch"].has_point(point):
		point = Vector2(640,44)
		id = &""
	if targets.has(id):
		point = targets[id][0]
		if maxim.position.distance_to(point) <= TARGET_DISTANCE:
			_act_on(id, point)
			return
		if id == &"iryna":
			point += point.direction_to(maxim.position) * 74
	_move_to(point, id)


func _move_to(goal: Vector2, id: StringName) -> void:
	var inside := trip.place == Trip.Place.BUNKER
	_route = WalkMap.route(_shelter if inside else _street, Art.ROOM_SIZE if inside else _trip_art.extent, maxim.position, goal)
	_destination = id
	_stall = 0.0
	_marker.visible = not _route.is_empty()
	if _marker.visible:
		_marker.position = _route.back()


func _follow_click(delta: float) -> void:
	while not _route.is_empty() and maxim.position.distance_to(_route.front()) < 0.5:
		_route.pop_front()
	if _route.is_empty():
		var id := _destination
		_cancel_walk()
		maxim.walk(Vector2.ZERO, WALK_SPEED, delta, true)
		var targets := _targets()
		if targets.has(id) and maxim.position.distance_to(targets[id][0]) <= (TARGET_DISTANCE if trip.place == Trip.Place.BUNKER else 154.0):
			_act_on(id, targets[id][0])
		return
	var offset: Vector2 = _route.front() - maxim.position
	maxim.walk(offset.normalized(), WALK_SPEED, delta, false, offset.length(), true)
	_stall = _stall + delta if maxim.velocity.length() < 0.5 else 0.0
	if _stall > 0.3:
		_cancel_walk()


func _act_on(id: StringName, point: Vector2) -> void:
	if maxim.position.distance_to(point) > 1:
		maxim.facing = maxim.position.direction_to(point)
	_target = id
	_interact()


func _cancel_walk() -> void:
	_route.clear()
	_destination = &""
	_marker.hide()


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
		&"shelf": [Vector2(325,328), "Взять консервы" if art.cans_remaining == 3 else "Осмотреть полку"],
		&"phone": [Vector2(900, 315), "Осмотреть телефон"],
		&"iryna": [iryna.position, "Поговорить с Ириной"],
	}
	if trip.can_sleep():
		targets[&"bed"] = [Vector2(1012,443), "Лечь спать"]
		targets[&"other_bed"] = [Vector2(1116,443), "Лечь спать"]
	if trip.day == 2:
		targets[&"map"][1] = "Сверить маршрут"
		targets[&"shelf"][1] = "Проверить запасы"
		targets[&"photos"] = [Vector2(456,304), "Осмотреть фотографии" if trip.notes.has(&"photos") else "Снять фотографии"]
	if iryna.modulate.a < 0.5:
		targets.erase(&"iryna")
	if not hatch_open:
		targets[&"hatch"] = [Vector2(640, 251), "Попрощаться с домом" if trip.day == 2 else "Открыть люк"]
	return targets


func _update_prompt() -> void:
	var targets := _targets()
	var previous := _target
	var best := -INF
	_target = &""
	if not _dialogue.visible and not _journey.journal.visible and not _passing and not reached_surface:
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
		var caption := ("" if _touch.visible else "E   ") + tr(targets[_target][1])
		if _prompt.text != caption:
			_prompt.text = caption
			_prompt_panel.reset_size()
		var anchor: Vector2 = targets[_target][0]
		var width := _prompt_panel.get_combined_minimum_size().x
		if trip.place >= Trip.Place.LANDING:
			# The prison vent, valve and door are close together. Keep their
			# tap areas clear, even when a different prompt is active.
			_prompt_panel.position = Vector2(640 - width * 0.5, 628)
			return
		# Keep the action above both the artwork and the player's head.
		var lifts := {&"iryna": 222, &"map": 184, &"shelf": 256, &"phone": 130, &"hatch": 226}
		var screen := get_canvas_transform()
		anchor = screen * anchor
		var clearance := 238 if trip.place == Trip.Place.BUNKER else 268
		var y := minf(anchor.y - float(lifts.get(_target, 138)), (screen * maxim.position).y - clearance * _camera.zoom.y)
		var top := 12 if trip.place == Trip.Place.BUNKER else 88
		if _target == &"register":
			# The NPC stands directly above the book. Leave her face unobscured.
			anchor.x = (screen * (Vector2(610,0) * trip.scale_factor())).x + width * 0.5
			y = (screen * (Vector2(0,344) * trip.scale_factor())).y
		elif y < top and trip.place != Trip.Place.BUNKER:
			# At the back wall there may be no space above a standing figure.
			y = (screen * maxim.position).y + 24
		_prompt_panel.position = Vector2(clampf(anchor.x - width * 0.5, 12, 1268 - width), maxf(top, y))


func _interact() -> void:
	_cancel_walk()
	if _passing or reached_surface or _journey.journal.visible:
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
			if trip.day == 2:
				trip.notes[&"route"] = "От перехода справа за аптекой выходим к трамвайной остановке. Здесь собирали пациентов перед рейсом на запад."
				var clue := "Ирина: Нина говорила про трамвайные пути. Вот они. На этой остановке мы собирали больных." if trip.notes.has(&"food") else "Ирина: Я вспомнила. Первую машину отправили от трамвайной остановки. Вот, смотри."
				_objective.text = trip.objective()
				_show_lines("Карта", [clue, "Максим: Перейдём дорогу справа от аптеки. Если задует, держимся вместе."])
			else:
				trip.notes[&"map"] = "На схеме нашли аптеку за соседним двором."
				_show_lines("Ирина", ["Обвела аптеку. До неё один двор. Оставь карту здесь, а то размокнет."])
		&"shelf":
			if trip.day == 2:
				if trip.notes.has(&"supplies"):
					_show_lines("Максим", ["Пусто. Даже соль высыпали."])
				else:
					var count := "Две банки на двоих. Дальше что?" if trip.notes.has(&"food") else "Осталось три банки. Дальше что?"
					trip.notes[&"supplies"] = "Забрали последние консервы. Даже если экономить, надолго не хватит."
					art.cans_remaining = 0
					_show_lines("Ирина", [count, "Максим: Забираю всё. Если останемся, через пару дней выйти уже сил не хватит."])
			elif art.cans_remaining == 3:
				art.cans_remaining = 2
				trip.notes[&"shelf"] = "Взяли одну банку на дорогу. Две оставили дома."
				_show_lines("Ирина", ["Одну банку возьмём. Две оставим здесь."])
			else:
				_show_lines("Ирина", ["Эти две оставим до утра."])
		&"photos":
			if trip.notes.has(&"photos"):
				_show_lines("Ирина", ["Здесь на стене остались светлые прямоугольники."])
			else:
				trip.notes[&"photos"] = "Сняли полоску фотографий. Ира спрятала её между страниц тетради."
				_show_lines("На стене", ["Ирина: Смотри, на третьей ты уже смеёшься. А я ещё не поняла, что автомат нас снимает.", "Максим: Возьми все четыре.", "Ирина: Вложу в тетрадь. Рамку оставим."])
		&"phone":
			_show_lines("Телефон Ирины", ["Экран так и не загорелся. На чехле остался пропуск в больницу."])
		&"iryna":
			if trip.day == 2:
				var line := "На столе осталась схема. Вчера я не могла вспомнить, откуда отправились машины. Пойдём покажу."
				if trip.notes.has(&"route"):
					line = "Проверь полку. Сколько там ещё осталось?"
					if trip.notes.has(&"supplies"):
						line = "Давай снимем со стены наши фотографии." if not trip.notes.has(&"photos") else "Всё. Больше здесь ничего нашего. Пойдём к люку."
				_show_lines("Ирина", [line])
			elif trip.finished:
				_show_lines("Ирина", ["С утра проверим трамвайные пути. А пока дай мне немного посидеть у лампы."] if trip.notes.has(&"food") else ["Можно я ещё немного посижу у лампы? Хочу вспомнить имена тех, кто уехал в последней машине."])
			elif hatch_open:
				_show_lines("Ирина", ["Я рядом. Пойдём."])
			else:
				_show_lines("", ["Ирина: До сумерек вернёмся.", "Максим: Если дорогу заметёт?", "Ирина: Тогда переждём. Вместе."])
		&"hatch":
			if trip.day == 2:
				if not trip.notes.has_all([&"route", &"supplies", &"photos"]):
					var reminder := "Подожди. Сначала сверим дорогу по карте."
					if trip.notes.has(&"route"):
						reminder = "Подожди. С полки надо забрать еду." if not trip.notes.has(&"supplies") else "Подожди. Фотографии. Чуть не забыла."
					_show_lines("Ирина", [reminder])
				else:
					_show_lines("", ["Максим: Я всё думаю, кто этот свет увидит, если мы его оставим.", "Ирина: Никто, Макс. Гаси. Я закрою люк снаружи.", "Дальше они пойдут на запад. Вернуться в бункер уже не получится."], {"Погасить лампы и уйти": &"leave", "Ещё побыть здесь": &"cancel"})
			else:
				_open_hatch()
	if trip.day == 2 and not hatch_open:
		_objective.text = trip.objective()
	_update_prompt()


func _open_hatch() -> void:
	hatch_open = true
	art.hatch_open = true
	_set_ambience("wind", -26)
	_hatch_body.queue_free()
	_objective.text = "Поднимитесь на поверхность"
	if trip.day == 2:
		create_tween().tween_property(_shelter, "modulate", Color("#555e70"), 0.8)


func _show_lines(speaker: String, lines: Array, options := {}, portrait := false, stills := []) -> void:
	_lines.assign(lines)
	_options = options
	_stills.assign(stills)
	var paintings := {Trip.Place.SHOP: "nina", Trip.Place.TRACKS: "booth", Trip.Place.DISTRICT: "strangers", Trip.Place.CONVOY: "manifest", Trip.Place.MOTEL: "keeper",
		Trip.Place.CELLAR: "handover", Trip.Place.GALLEY: "scarf", Trip.Place.JETTY: "ferry" if trip.notes.has(&"sailed") else "boathouse"}
	_journey.set_portrait(portrait, _stills[0] if not _stills.is_empty() else paintings.get(trip.place, ""))
	_journey.journal_button.disabled = true
	_line_index = 0
	_scene_title = speaker
	_dialogue.show()
	_refresh_dialogue()


# Keep the Russian source in snapshots. Godot translates the visible controls.
# Rebuild labels containing numbers and preserve the active answer and scroll.
func refresh_language() -> void:
	if _dialogue.visible:
		var selected := _journey._selected
		_refresh_dialogue()
		if _journey.choosing():
			_journey.cycle(selected)
	if _journey.journal.visible:
		var scroll := _journey._scroll.scroll_vertical
		_journey.open_journal(trip.notes, _objective.text)
		_journey._scroll.set_deferred("scroll_vertical", scroll)
	_update_prompt()


func _refresh_dialogue() -> void:
	_speaker.text = _scene_title
	_line.text = _lines[_line_index]
	for name_tag in ["Ирина", "Максим", "Нина", "Дежурная", "Семён", "Вера", "Лев", "Матвей", "Остап", "Раиса", "Назар", "Галина", "Оксана", "Богдан", "Тамара", "Повар"]:
		if _line.text.begins_with(name_tag + ": "):
			_speaker.text = name_tag
			_line.text = _line.text.trim_prefix(name_tag + ": ")
			break
	_speaker.visible = not _speaker.text.is_empty()
	# Voice-over only in the illustrated scenes; walking and talking stay text.
	if _journey._portrait.visible:
		if not _stills.is_empty():
			_journey.set_portrait(true, _stills[mini(_line_index, _stills.size() - 1)])
		_voice.say(_lines[_line_index])
	else:
		_voice.stop()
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
			_sleep()
		&"leave":
			_open_hatch()
			_move_to(Vector2(640,44), &"")
		&"cancel":
			_update_prompt()
		_:
			_trip_action(id)


func _sleep() -> void:
	var booth := trip.day == 2 and trip.place == Trip.Place.TRACKS and trip.notes.has(&"sheltered")
	var flat := trip.day == 3 and trip.place == Trip.Place.FLAT and trip.notes.has_all([&"pantry", &"answer"])
	var motel := trip.day == 4 and trip.place == Trip.Place.MOTEL and trip.notes.has_all([&"register", &"rack"])
	var shelter := trip.day == 5 and trip.place == Trip.Place.SHELTER and trip.notes.has_all([&"kettle", &"keeper"])
	var hall := trip.day == 7 and trip.place == Trip.Place.HALL and trip.notes.has_all([&"notebook", &"soup"])
	if not trip.can_sleep() and not booth and not flat and not motel and not shelter and not hall:
		return
	_pending = {"night": trip.day}
	_passing = true
	_touch.hide()
	_prompt_panel.hide()
	_set_wind(-37)
	var titles := ["", "Бункер   ·   Ночь", "Диспетчерская   ·   Ночь", "Восьмой подъезд   ·   Ночь", "Номер шесть   ·   Ночь", "У реки   ·   Ночь", "", "Главный зал   ·   Ночь"]
	var packs := ["", "night", "tracks", "flat", "motel", "shelter", "", "hall"]
	_journey.transition(titles[trip.day], _wake_up, _morning_dialogue, _levels.ensure.bind(packs[trip.day], _journey), trip.day)


func _close_dialogue() -> void:
	if trip.place == Trip.Place.TRACKS:
		_set_wind(-8 if trip.blizzard() else -15)
	_dialogue.hide()
	_touch.visible = _touch_mode
	_journey.set_choices({})
	_journey.set_portrait(false)
	_stills.clear()
	_voice.stop()
	_journey.journal_button.disabled = false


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
		var hint := _new_label("Клик   Идти или осмотреть      WASD   Движение      E   Действие", 17, Color("#aaa5a0"))
		hint.position = Vector2(33, 684)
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
	_continue.custom_minimum_size = Vector2(144, 54)
	preload("res://ui_theme.gd").style_button(_continue, true)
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
	if not trip.travelled or _passing or _dialogue.visible or reached_surface:
		return
	if _journey.journal.visible:
		_journey.journal.hide()
	else:
		_journey.open_journal(trip.notes, _objective.text)
	_touch.visible = _touch_mode and not _journey.journal.visible
	_update_prompt()


func _trip_action(id: StringName) -> void:
	if trip.place >= Trip.Place.LANDING and not Trip.point(id).is_empty():
		var area: Rect2 = Trip.point(id)[1]
		maxim.facing = maxim.position.direction_to(area.get_center() * trip.scale_factor())
	if id == &"stock":
		_play_knock()
	var milestones := [&"sheltered", &"van", &"answer", &"transfer", &"register", &"mail",
		&"runner", &"sent", &"keeper", &"parted", &"handover", &"quiet", &"loss", &"keys", &"rescue", &"safe", &"sailed", &"west",
		&"notebook", &"order", &"key", &"rite", &"door_open", &"west3",
		&"scheme", &"joints", &"crowbar", &"ration_even", &"ration_less", &"chalk", &"boards", &"night10",
		&"station_in", &"st_stove", &"st_log", &"st_hall", &"page_shelters", &"page_river", &"page_names"]
	var reached := milestones.filter(func(key): return trip.notes.has(key))
	var result := trip.interact(id)
	if trip.place == Trip.Place.DISTRICT and id in [&"baker", &"van"]:
		_play_sound("hinge", -16)
	if trip.place == Trip.Place.FLAT and id in [&"pantry", &"pipe", &"reply", &"silent"] and not trip.notes.has(&"fourth"):
		if id == &"reply" or id == &"silent" or (trip.notes.has(&"pantry") and not trip.notes.has(&"answer")):
			_play_sound("radiator", -8 if id == &"reply" else -15)
	if trip.place == Trip.Place.TRACKS:
		_set_wind(-8 if trip.blizzard() else -15)
		if id == &"booth":
			_set_wind(-28)
	if result.has("sound"):
		_play_sound(result.sound, -10)
	if result.has("end"):
		story_ended.emit()
		return
	if result.has("travel"):
		_travel(result.travel, result.via)
		return
	_objective.text = trip.objective()
	if result.has("lines"):
		_show_lines(result.who, result.lines, result.choices, result.portrait, result.get("stills", []))
	for key in milestones:
		if trip.notes.has(key) and not reached.has(key):
			autosave.emit()
			break
	_update_prompt()


# The bed playing now: wind through the open hatch, the bunker's hum, or the
# ambience of the place. Volumes passed in use the old wind scale; see BED_TRIM.
func _set_ambience(key: String, volume_db: float) -> void:
	if key != _bed:
		_bed = key
		var path := "res://sound/%s.wav" % ("wind" if key == "wind" else "amb_" + key)
		_wind.stream = load(path) if ResourceLoader.exists(path) else null
	_set_wind(volume_db)
	if _wind.stream and not _wind.playing:
		_wind.play()


func _set_wind(volume_db: float) -> void:
	_bed_level = volume_db + BED_TRIM.get(_bed, 0.0)
	_apply_bed()


# The bed steps back while somebody speaks. This lowers the player itself: a bus
# made for it at run time breaks the audio graph of the Web export.
func _apply_bed() -> void:
	_wind.volume_db = _bed_level + _voice.duck_db


func _bed_for(place: Trip.Place) -> String:
	if place == Trip.Place.BUNKER:
		return "wind" if hatch_open else "bunker"
	return Trip.PACK_KEYS[place]


func _play_sound(sound: String, volume: float) -> void:
	_foley.stream = load("res://sound/" + sound + ".wav")
	_foley.volume_db = volume
	_foley.play()


func _play_knock() -> void:
	if not _knock.stream:
		_knock.stream = load("res://sound/knock.wav")
	_knock.play()
	get_tree().create_timer(.27, false).timeout.connect(_knock.play.bind(0.0))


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
	iryna.walk(direction, IRYNA_WALK_SPEED if _trail.size() < 35 else WALK_SPEED * 1.18, delta, paused, remaining, true)


func _track_camera() -> void:
	var half := Vector2(640,360) / _camera.zoom
	# Frame each painting independently of its scale in the game world.
	var look_ahead := 132.0
	if trip.place >= Trip.Place.LANDING:
		look_ahead = Trip.room(Trip.PACK_KEYS[trip.place]).ahead
	elif trip.place == Trip.Place.COURT:
		look_ahead = 258.0 if not trip.entered or trip.day == 2 else 104.0
	elif trip.place == Trip.Place.TRACKS:
		look_ahead = 245.0
	elif trip.place == Trip.Place.CONVOY:
		look_ahead = 259.0
	elif trip.place == Trip.Place.MOTEL:
		# Keep the clerk visible above the visitors and the cards below the stick.
		look_ahead = 320.0
	elif trip.place == Trip.Place.DISTRICT:
		look_ahead = 158.0
	elif trip.place == Trip.Place.FLAT:
		look_ahead = 117.0
	var focus := maxim.position - Vector2(0,look_ahead * trip.scale_factor())
	_camera.position = focus.clamp(half, _trip_art.extent - half)
	_camera.force_update_scroll()


func _travel(destination: Trip.Place, via: StringName) -> void:
	_cancel_walk()
	_pending = {"destination": destination, "via": via}
	_passing = true
	_touch.hide()
	_prompt_panel.hide()
	var caption := "Харьков   ·   Первый снег"
	if destination >= Trip.Place.LANDING:
		caption = Trip.title(Trip.PACK_KEYS[destination], trip.day)
	elif destination == Trip.Place.CONVOY:
		caption = "День 4   ·   За окружной"
	elif destination == Trip.Place.MOTEL:
		caption = "Придорожная гостиница   ·   Сумерки"
	elif destination == Trip.Place.DISTRICT:
		caption = "День 3   ·   Восьмой подъезд"
	elif destination == Trip.Place.FLAT:
		caption = "Третий этаж   ·   В сумерках"
	elif destination == Trip.Place.SHOP:
		caption = "Аптека   ·   Служебный вход" if via == &"side" else "Аптека   ·   Главный вход"
	elif destination == Trip.Place.BUNKER:
		caption = "Бункер   ·   До сумерек" if trip.day == 1 else "Бункер   ·   День 2"
	elif destination == Trip.Place.TRACKS:
		caption = "День 2   ·   Вагон 3072"
	elif trip.day == 2:
		caption = "Харьков   ·   Утро"
	elif trip.travelled:
		caption = "Двор   ·   Метель"
	var pack: String = Trip.PACK_KEYS[destination]
	_journey.transition(caption, _enter_area.bind(destination, via), _finish_travel, _levels.ensure.bind(pack, _journey))


func _enter_area(destination: Trip.Place, via: StringName, restoring := false) -> void:
	if _street:
		_street.queue_free()
		_street = null
	if not restoring and destination == Trip.Place.SHOP and trip.signalled and not _knock.stream:
		_play_knock()
	trip.place = destination
	if destination == Trip.Place.BANK:
		trip.day = 7
	elif destination == Trip.Place.GATE:
		trip.day = maxi(trip.day, 7)
	elif destination == Trip.Place.RAILS:
		trip.day = maxi(trip.day, 9)
	elif destination == Trip.Place.VILLAGE:
		trip.day = maxi(trip.day, 10)
	elif destination in [Trip.Place.PLATFORM, Trip.Place.DUTY]:
		trip.day = maxi(trip.day, 11)
	iryna.visible = not trip.separated()
	iryna.collision_layer = 2 if iryna.visible else 0
	_journey.set_companion(not trip.separated())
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
		_set_ambience(_bed_for(destination), -26)
	else:
		_street = Node2D.new()
		_street.y_sort_enabled = true
		add_child(_street)
		_trip_art = TripArt.new()
		_trip_art.build(_street, trip, _add_wall)
		var framing: float
		var start: Vector2
		var face := Vector2.UP
		if destination >= Trip.Place.LANDING:
			var room: Dictionary = Trip.room(Trip.PACK_KEYS[destination])
			framing = room.zoom
			_set_ambience(Trip.PACK_KEYS[destination], room.wind)
			start = room.start
			face = room.face
			# A room with several doors puts Maxim by the one he came through.
			var entry: Array = room.get("starts", {}).get(via, [])
			if not entry.is_empty():
				start = entry[0]
				face = entry[1]
			if destination == Trip.Place.CELLAR and via == &"back_down":
				start = Vector2(1084,505)
				face = Vector2.LEFT
		elif destination == Trip.Place.CONVOY:
			framing = 0.951
			_set_ambience(Trip.PACK_KEYS[destination], -14)
			start = Vector2(253,601)
			face = Vector2.RIGHT
		elif destination == Trip.Place.MOTEL:
			framing = 0.834
			_set_ambience(Trip.PACK_KEYS[destination], -28)
			start = Vector2(449,719)
		elif destination == Trip.Place.DISTRICT:
			framing = 0.93
			_set_ambience(Trip.PACK_KEYS[destination], -15)
			start = Vector2(309,611)
			if not restoring:
				_play_sound("hinge", -18)
		elif destination == Trip.Place.FLAT:
			framing = 0.882
			_set_ambience(Trip.PACK_KEYS[destination], -28)
			start = Vector2(1384,425)
			face = Vector2.LEFT
		elif destination == Trip.Place.COURT:
			framing = 1.03
			_set_ambience(Trip.PACK_KEYS[destination], -13)
			if via == &"return":
				start = Vector2(1540, 475)
				face = Vector2.DOWN
			elif via == &"home":
				start = Vector2(364, 643)
			else:
				start = Vector2(1360 if via == &"out_side" else 995, 470)
				face = Vector2.DOWN
			if not trip.notes.has(&"first"):
				trip.notes[&"first"] = "Первый раз на улице за год. На крыльце аптеки горит фонарь. Вернуться надо до сумерек."
		elif destination == Trip.Place.TRACKS:
			framing = 1.013
			_set_ambience(Trip.PACK_KEYS[destination], -15)
			start = Vector2(300,709)
			face = Vector2.LEFT
		else:
			framing = 0.947
			_set_ambience(Trip.PACK_KEYS[destination], -22)
			start = Vector2(1410 if via == &"side" else 808, 698)
		_camera.zoom = Vector2.ONE * (framing / trip.scale_factor())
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
	_pending = {}
	_passing = false
	_touch.visible = _touch_mode
	if trip.place >= Trip.Place.LANDING:
		var welcome := trip.arrive()
		_objective.text = trip.objective()
		if welcome.has("lines"):
			_show_lines(welcome.who, welcome.lines, welcome.choices, welcome.portrait, welcome.get("stills", []))
		if welcome.has("sound"):
			_play_sound(welcome.sound, -11)
	elif trip.place == Trip.Place.CONVOY and not trip.notes.has(&"convoy"):
		var crossing := "Под аркой, которую Максим узнал на снимке, снег едва доходит до щиколоток." if trip.notes.has(&"album") else "До полудня пришлось идти вдоль ограды. Только у самой насыпи нашёлся проход."
		trip.notes[&"convoy"] = "Вышли за город. Целая колонна стоит на обочине. У первой машины горит фонарь."
		_show_lines("За окружной", [crossing, "Дальше до самого поворота тянется цепочка занесённых машин. Ирина останавливается у первой.", "Ирина: Вот на таких у нас возили больных. У водителя всегда была папка под сиденьем."])
	elif trip.place == Trip.Place.MOTEL and not trip.notes.has(&"motel"):
		trip.notes[&"motel"] = "За поворотом нашли гостиницу. В холле тепло. Здесь до сих пор дежурят."
		_show_lines("За стойкой", ["Дежурная: Дверь потяните на себя. А то я всю ночь улицу отапливать буду.", "Максим: У вас можно переночевать?", "Дежурная: Документы не спрашиваю. Имя, если хотите, впишите сами. Книгу я оставила на стойке."])
	elif trip.place == Trip.Place.FLAT and not trip.notes.has(&"flat"):
		trip.notes[&"flat"] = "Поднялись на третий этаж восьмого подъезда. На двери записка для тех, кому негде ночевать."
		var arrival := "Пока соседи спорят во дворе, Ирина и Максим находят квартиру, которую показала Лида." if trip.notes.has(&"kept") else "На третьем этаже приоткрыта одна дверь. Из щели тянет воском."
		_show_lines("На двери", [arrival, "«Кому ніде спати, заходьте. Двері на ніч замкніть. Ліда».", "Ирина: На столе две миски. Будто нас ждали."])
	elif trip.place == Trip.Place.BUNKER and trip.ready_to_return() and not trip.finished:
		trip.finished = true
		var ending := "До сумерек успели. Ирина обводит в тетради старую переправу. Под ней пишет первое имя. Соня Коваль."
		if trip.notes.has(&"message"):
			ending = "Ирина рисует в тетради мост и выводит рядом два имени. Нина Коваль. Соня Коваль."
		trip.notes[&"home"] = ending
		_objective.text = trip.objective()
		_show_lines("До сумерек", ["Максим ставит бутылку между двумя кружками. Лёд внутри тихо трескается.", ending, "Ирина: Завтра пойдём на запад. Я хочу знать, доехала ли хоть одна машина."])
	elif trip.place == Trip.Place.COURT and trip.day == 2 and not trip.notes.has(&"departed"):
		trip.notes[&"departed"] = "Ирина опустила крышку люка. Последний свет внизу погас. Идём на запад."
		hatch_open = false
		art.hatch_open = false
		_show_lines("У спуска", ["Ирина обеими руками опускает крышку. Снизу ещё раз отзывается эхо.", "Ирина: Я вчера всё думала, не забыла ли что-нибудь дома. А сейчас не знаю, где это."])
	_update_prompt()
	autosave.emit()


func _wake_up() -> void:
	if trip.day == 7:
		trip.day = 8
		trip.notes[&"eighth"] = "День 8. Проснулся в зале у печки. Вера оставила записку: Галина просит зайти. Красная дверь слева."
		_set_ambience("hall", Trip.room("hall").wind)
		maxim.place(Vector2(880,545) * trip.scale_factor(), Vector2.LEFT)
		_trail.assign([maxim.position])
		_objective.text = trip.objective()
		_track_camera()
		return
	if trip.day == 5:
		trip.day = 6
		trip.notes[&"sixth"] = "На рассвете Семён собирался за дровами. За дверью кто-то просит о помощи."
		maxim.place(Vector2(511,531) * trip.scale_factor(), Vector2.RIGHT)
		iryna.place(Vector2(305,537) * trip.scale_factor(), Vector2.RIGHT)
		_trail.assign([maxim.position])
		_objective.text = trip.objective()
		_track_camera()
		return
	if trip.day == 4:
		trip.day = 5
		trip.notes[&"fifth"] = "Пятая заря. Вернули ключ. Последнее утро в гостинице, за окном дорога к переправе."
		_set_wind(-26)
		maxim.place(Vector2(840,588) * trip.scale_factor(), Vector2.LEFT)
		iryna.place(Vector2(969,579) * trip.scale_factor(), Vector2.LEFT)
		_trail.assign([maxim.position])
		_track_camera()
		_objective.text = trip.objective()
		return
	if trip.day == 3:
		trip.day = 4
		trip.notes[&"fourth"] = "День 4. В первый раз за год мы спали в обычной квартире. Дальше пойдём к окружной."
		_set_wind(-25)
		maxim.place(Vector2(1238,705) * trip.scale_factor(), Vector2.LEFT)
		iryna.place(Vector2(1110,699) * trip.scale_factor(), Vector2.LEFT)
		_trail.assign([maxim.position])
		_track_camera()
		_objective.text = trip.objective()
		return
	if trip.day == 2:
		trip.day = 3
		trip.notes[&"dawn"] = "День 3. Первая ночь вне бункера. За поворотом путей видны жилые дома. Нужно искать еду."
		_set_wind(-15)
		_objective.text = trip.objective()
		return
	trip.day = 2
	trip.notes[&"morning"] = "День 2. Разделили воду. Ирина достала схему эвакуации и попросила сверить маршрут перед выходом."
	_position_morning()


func _position_morning() -> void:
	hatch_open = false
	art.hatch_open = false
	if not is_instance_valid(_hatch_body):
		_hatch_body = _add_wall(Art.HATCH, _shelter)
	_iryna_waypoint = 0
	_set_ambience("bunker", -26)
	maxim.place(Vector2(1010,503), Vector2.LEFT)
	iryna.place(IRYNA_START, Vector2.LEFT)
	_grade_characters()
	_objective.text = trip.objective()


func _morning_dialogue() -> void:
	_passing = false
	_pending = {}
	_touch.visible = _touch_mode
	if trip.day == 8:
		_show_lines("День 8", ["В зале пахнет хлебом и мокрой шерстью. Платок сполз с плеч на скамью. Рядом стоит кружка, ещё тёплая.", "На скамье под кружкой записка рукой Веры: «Галина просит зайти. Красная дверь слева».", "Максим кладёт тетрадь под рубашку. Шапку Иры осторожно вправляет под лямку, на прежнее место."])
	elif trip.day == 6:
		_show_lines("День 6", ["Под утро стук повторяется. Из-за железной двери слышно, как женщина просит принести воды.", "Ирина: Слышишь, как она дышит? Подержи кружку. Я только зашнуруюсь.", "Максим: Пойдём вместе."])
	elif trip.day == 5:
		var book := "Дежурная: Про ваш вагон уже спрашивали. Я им показала, где вы написали. Плакали оба." if trip.notes.has(&"route_public") else "Дежурная: Ночью двое из города про больницу спрашивали. Я им сказала, что в книге только номер комнаты."
		var mail := "В дверях брат дежурной стряхивает с чемодана снег. Уже под крышкой видны сухие уголки открыток." if trip.notes.has(&"mail") else "Дежурная вешает ключ на крючок и тянется за керосином."
		_show_lines("Глава I   ·   Люк", [book, mail, "Ирина: Макс, я ночью записала наш адрес.", "Максим: Харьков?", "Ирина: Нет. Шестой номер. На одну ночь у нас опять был адрес."])
	elif trip.day == 4:
		var wake := "Утром по батарее снова стучат. На этот раз Ирина отвечает первой." if not trip.notes.has(&"silent") else "Утром Максим нащупывает на подоконнике ложку. После долгой паузы кладёт её обратно."
		var road := "Максим: Пойдём под аркой с фотографии. За ней уже окружная." if trip.notes.has(&"album") else "Максим: Дойдём до края квартала. Оттуда должна быть видна окружная."
		_show_lines("День 4", [wake, "Максим: Вспомнил. По утрам нас будил фургон. Внизу у магазина разгружали хлеб.", "Ирина: А я всё злилась на них. Хоть бы раз приехали попозже.", road])
	elif trip.day == 3:
		_show_lines("День 3", ["Со двора доносится скрип. Где-то за поворотом открывают и закрывают дверь.", "Ирина: Слышал? В тех домах есть люди.", "Максим: Сначала найдём, что поесть. А потом решим, стоит ли к ним идти."])
	else:
		_show_lines("День 2", ["В кружках ещё осталась вода. У двери стоят две пары сухих ботинок.", "Ирина: Мне всю ночь снился звонок трамвая. Я вспомнила, где была первая остановка. Давай посмотрим на карту."])
	_update_prompt()
	autosave.emit()


func snapshot() -> Dictionary:
	return {
		"place": trip.place, "world_scale": trip.scale_factor(), "day": trip.day, "notes": trip.notes.duplicate(), "signalled": trip.signalled,
		"entered": trip.entered, "finished": trip.finished, "travelled": trip.travelled,
		"maxim": maxim.position, "facing": maxim.facing, "iryna": iryna.position, "look": iryna.facing,
		"waypoint": _iryna_waypoint, "trail": _trail.duplicate(), "hatch": hatch_open,
		"surface": reached_surface, "cans": art.cans_remaining, "objective": _objective.text,
		"journal": _journey.journal.visible, "scroll": _journey._scroll.scroll_vertical,
		"portrait": _journey._portrait.visible, "speaker": _scene_title, "line": _line_index,
		"lines": _lines.duplicate() if _dialogue.visible else [], "options": _options.duplicate(), "stills": _stills.duplicate(),
		"selected": _journey._selected, "wind": _bed_level - BED_TRIM.get(_bed, 0.0), "pending": _pending.duplicate(),
		"route": _route.duplicate(), "target": _destination,
		"weather": _trip_art.weather() if trip.place != Trip.Place.BUNKER else {}
	}


# Always restored into a fresh scene. A save during a fade resumes with the
# destination pack or the overnight scene, without applying the choice twice.
func restore(data: Dictionary) -> void:
	trip.day = data.day
	trip.notes = data.notes.duplicate()
	trip.signalled = data.signalled
	art.cans_remaining = data.cans
	if data.get("legacy", false):
		trip.finished = true
		trip.travelled = true
		trip.entered = true
		_journey.journal_button.show()
		if trip.day == 2:
			_position_morning()
			_morning_dialogue()
		else:
			_open_hatch()
			_enter_area(Trip.Place.BUNKER, &"home", true)
		return
	trip.entered = data.entered
	trip.finished = data.finished
	trip.travelled = data.travelled
	_journey.journal_button.visible = trip.travelled
	if data.hatch:
		_open_hatch()
	if data.pending.has("destination"):
		_travel(data.pending.destination, data.pending.via)
		return
	if data.place == Trip.Place.BUNKER:
		_resume(data)
	else:
		_passing = true
		_touch.hide()
		var pack: String = Trip.PACK_KEYS[data.place]
		_journey.load_location(data.day, _levels.ensure.bind(pack, _journey), _resume.bind(data))


# Prior saves record everything in the old world coordinates. Reproject
# through the original painting, then route around the current obstacles.
func _rescale_save(original: Dictionary) -> Dictionary:
	var old: float = original.get("world_scale", trip.scale_factor())
	if not original.has("world_scale") and trip.place < WorldScale.LEGACY.size():
		old = WorldScale.LEGACY[trip.place]
	var ratio := trip.scale_factor() / old
	if is_equal_approx(ratio, 1.0):
		return original
	var data := original.duplicate(true)
	for actor in ["maxim", "iryna"]:
		data[actor] = WalkMap.safe_position(_street, _trip_art.extent, data[actor] * ratio)
	for mark in data.weather.prints:
		mark[0] *= ratio
	data.trail = WalkMap.route(_street, _trip_art.extent, data.iryna, data.maxim)
	if data.trail.is_empty():
		data.trail.append(data.maxim)
	if not data.route.is_empty():
		data.route = WalkMap.route(_street, _trip_art.extent, data.maxim, data.route.back() * ratio)
	data.world_scale = trip.scale_factor()
	return data


func _resume(data: Dictionary) -> void:
	if data.place != Trip.Place.BUNKER:
		_enter_area(data.place, &"", true)
		data = _rescale_save(data)
		_trip_art.restore_weather(data.weather)
	_passing = false
	_touch.visible = _touch_mode
	maxim.place(data.maxim, data.facing)
	iryna.place(data.iryna, data.look)
	_iryna_waypoint = data.waypoint
	_trail.assign(data.trail)
	reached_surface = data.surface
	# Recompute the way out for saves at the v15 tram and the v16 apartment.
	_objective.text = trip.objective() if trip.day >= 3 else data.objective
	_set_ambience(_bed_for(data.place), data.wind)
	if trip.place == Trip.Place.BUNKER:
		_grade_characters()
	else:
		_trip_art.update_actor(maxim,0)
		_trip_art.update_actor(iryna,1)
		_track_camera()
	if data.pending.has("night"):
		if data.pending.night == trip.day:
			_sleep()
		else:
			_morning_dialogue()
		return
	_route.assign(data.route)
	_destination = data.target
	if not _route.is_empty():
		_marker.position = _route.back()
		_marker.show()
	if not data.lines.is_empty():
		_show_lines(data.speaker, data.lines, data.options, data.portrait, data.get("stills", []))
		_line_index = data.line
		_refresh_dialogue()
		if _journey.choosing():
			_journey.cycle(data.selected)
	elif data.journal:
		_toggle_journal()
		_journey._scroll.set_deferred("scroll_vertical", data.scroll)
	_update_prompt()
