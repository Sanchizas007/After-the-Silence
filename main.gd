extends Node

const Session = preload("res://bunker.gd")
const GAME = preload("res://bunker.tscn")
const Saves = preload("res://checkpoint.gd")
const Intro = preload("res://intro.gd")
const Palette = preload("res://ui_theme.gd")
const SERIF := preload("res://art/LiberationSerif-Regular.ttf")
const TITLE := preload("res://art/title.png")
const PAPER := Color("#eee7d7")
const GOLD := Color("#e5b77b")
const DIM := Color("#b3bac1")

var saves := Saves.new()
var game: Session
var _layer := CanvasLayer.new()
var _panel := Control.new()
var _menu := Button.new()
var _language := Button.new()
var _page := ""
var _hint := Label.new()
var _rows := VBoxContainer.new()
var _cover := TextureRect.new()
var _shade := ColorRect.new()
var _snow := Node2D.new()
var _large := false
var preferences_path := "user://reading.cfg"
var _loaded := {}
# The film that opens a new game, while it is on screen.
var _intro: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer.layer = 20
	add_child(_layer)
	_menu.position = Vector2(1088,17)
	_menu.size = Vector2(165,57)
	_menu.text = "Меню"
	_menu.focus_mode = Control.FOCUS_NONE
	Palette.style_button(_menu)
	_menu.pressed.connect(_home)
	_layer.add_child(_menu)
	_panel.size = Vector2(1280,720)
	_layer.add_child(_panel)
	_cover.texture = TITLE
	_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cover.size = _panel.size
	_panel.add_child(_cover)
	_snow.draw.connect(_draw_snow)
	_panel.add_child(_snow)
	_shade.size = _panel.size
	_panel.add_child(_shade)
	_panel.add_child(_rows)
	_rows.add_theme_constant_override("separation", 5)
	_hint.position = Vector2(94,644)
	_hint.size = Vector2(1050,56)
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_color", DIM)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_hint)
	_language.position = Vector2(1060,32)
	_language.size = Vector2(176,57)
	_language.focus_mode = Control.FOCUS_ALL
	_language.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	Palette.style_button(_language)
	_language.pressed.connect(_toggle.bind("language"))
	_panel.add_child(_language)
	var prefs := ConfigFile.new()
	if prefs.load(preferences_path) == OK:
		_large = prefs.get_value("options","large",false)
		AudioServer.set_bus_mute(0,prefs.get_value("options","mute",false))
	var locale: String = prefs.get_value("options","language","ru")
	if OS.has_feature("web"):
		var window := JavaScriptBridge.get_interface("window")
		if window.storyLanguage in ["ru","en"]:
			locale = window.storyLanguage
	_set_language(locale)
	_home()


func _set_language(locale: String) -> void:
	var lang := "en" if locale == "en" else "ru"
	TranslationServer.set_locale(lang)
	_language.text = "Русский" if lang == "en" else "English"
	if OS.has_feature("web"):
		var window := JavaScriptBridge.get_interface("window")
		if window.setStoryLanguage != null:
			window.setStoryLanguage(lang)
	if game:
		game.refresh_language()



func _process(_delta: float) -> void:
	if _panel.visible and not game:
		_snow.queue_redraw()


func _draw_snow() -> void:
	var time := Time.get_ticks_msec() * 0.001
	for i in 164:
		var depth := 0.4 + (i % 11) * 0.09
		var x := fposmod(231.71*i - time*depth*27, 1290.0)
		var y := fposmod(93.31*i + time*depth*31, 730.0)
		_snow.draw_line(Vector2(x,y),Vector2(x-2*depth,y+2*depth),Color(.84,.87,.94,.15 * depth),1.2*depth,true)


func _input(event: InputEvent) -> void:
	if _intro:
		return
	if _panel.visible and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):
		if not get_viewport().gui_get_focus_owner():
			for node in _rows.get_children():
				if node is Button and not node.disabled:
					node.grab_focus()
					get_viewport().set_input_as_handled()
					return
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START):
		if not _panel.visible:
			if game._journey.journal.visible and event.is_action_pressed("ui_cancel"):
				return
			_home()
		elif _page != "home":
			_home()
		elif game:
			_play()
		get_viewport().set_input_as_handled()


func _text(value: String, font_size: int, tint: Color, serif := false) -> Label:
	var label := Label.new()
	label.text = value
	if serif:
		label.add_theme_font_override("font", SERIF)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_shadow_color", Color("#090e13bd"))
	label.add_theme_constant_override("shadow_outline_size", 2)
	_rows.add_child(label)
	return label


func _space(height: int) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	_rows.add_child(gap)


func _heading(page: String, heading: String, info := "") -> void:
	_page = page
	_language.visible = page == "home"
	if game:
		game._touch._reset_stick()
	get_tree().paused = game != null
	_menu.hide()
	_panel.show()
	_cover.visible = not game
	_snow.visible = not game
	_shade.color = Color("#080f18eb") if game else (Color("#080f1814") if heading.is_empty() else Color("#070f1ac6"))
	for node in _rows.get_children():
		_rows.remove_child(node)
		node.queue_free()
	_rows.position = Vector2(94, 75)
	_rows.custom_minimum_size.x = 460 if page == "home" else 745
	_rows.reset_size()
	_hint.text = info
	if heading.is_empty():
		_text("Х А Р Ь К О В     /     З И М А   2 0 3 0", 16, GOLD)
		_space(13)
		var title := _text("ПОСЛЕ\nТИШИНЫ", 82, PAPER, true)
		title.add_theme_constant_override("line_spacing", -17)
	else:
		_text("П О С Л Е   Т И Ш И Н Ы", 17, GOLD)
		_space(4)
		_text(heading, 56, PAPER, true)
	_space(10)
	var rule := ColorRect.new()
	rule.color = Color("#cfa775a0")
	rule.custom_minimum_size = Vector2(104,2)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_rows.add_child(rule)
	_space(17)


func _button(value: String, action: Callable, disabled := false, primary := false) -> Button:
	var button := Button.new()
	button.text = value
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.disabled = disabled
	button.custom_minimum_size.y = 65 if _page != "home" else 62
	button.add_theme_font_size_override("font_size", 26 if _page == "home" else 24)
	button.add_theme_color_override("font_color", GOLD if primary else PAPER)
	button.add_theme_color_override("font_disabled_color", Color("#8e959e"))
	for kind in ["normal", "hover", "pressed", "focus", "disabled"]:
		var active: bool = kind in ["hover","pressed","focus"]
		var box := StyleBoxFlat.new()
		box.bg_color = Color("#ad814437") if active else Color("#0b131c42")
		box.border_width_left = 3
		box.border_color = GOLD if active or primary else Color("#8994a050")
		box.content_margin_left = 21
		button.add_theme_stylebox_override(kind,box)
	button.pressed.connect(action)
	_rows.add_child(button)
	return button


func _home() -> void:
	if game:
		_heading("home","Пауза", tr("День %d    /    %s") % [game.trip.day, tr(Saves.PLACES[game.trip.place])])
		_button("Продолжить", _play, false, true)
		_button("Сохранить игру", _slots.bind(true))
		_button("Загрузить игру", _slots.bind(false), saves.latest().is_empty())
		_button("Настройки", _settings)
		_button("В главное меню", _leave)
	else:
		var last := saves.latest()
		_heading("home","", "Главы I–IV    /    Люк, Переправа, Санаторий и Станция" if last.is_empty() else tr("День %d    /    %s") % [last.day,tr(Saves.PLACES[last.place])])
		if not last.is_empty():
			# Leave the day and location below the fifth menu row.
			_rows.position.y = 31
			_button("Продолжить", _start.bind(last), false, true)
		_button("Новая игра", _new_game, false, last.is_empty())
		_button("Выбор главы", _chapters)
		_button("Загрузить игру", _slots.bind(false), last.is_empty())
		_button("Настройки", _settings)


func _chapters() -> void:
	_heading("confirm","Выбор главы")
	_button("Глава II   ·   Переправа", _select_crossing)
	_button("Глава III   ·   Санаторий", _select_sanatorium)
	_button("Глава IV   ·   Последняя станция", _select_station)
	_space(9)
	_button("Назад", _home)


func _select_crossing() -> void:
	_heading("confirm","Сразу к переправе?")
	_text("День 5. Максим и Ирина ищут троих из больницы.",23,PAPER)
	if not saves.latest().is_empty():
		_text("Решения из главы I переносятся через «Продолжить».",23,PAPER)
		_text("В начале новой истории обновится автосохранение.",23,DIM)
		_text("Три ручных слота останутся на месте.",23,DIM)
	_space(12)
	_button("Начать главу II", _start.bind({}, 2), false, true)
	_button("Назад", _chapters)


func _select_sanatorium() -> void:
	_heading("confirm","Сразу к санаторию?")
	_text("День 7. Максим один. Тетрадь Иры ждёт за решёткой.",23,PAPER)
	if not saves.latest().is_empty():
		_text("Решения из глав I и II переносятся через «Продолжить».",23,PAPER)
		_text("В начале новой истории обновится автосохранение.",23,DIM)
		_text("Три ручных слота останутся на месте.",23,DIM)
	_space(12)
	_button("Начать главу III", _start.bind({}, 3), false, true)
	_button("Назад", _chapters)


func _select_station() -> void:
	_heading("confirm","Сразу к станции?")
	_text("День 9. Максим один ведёт людей по рельсам на запад.",23,PAPER)
	if not saves.latest().is_empty():
		_text("Решения из глав I–III переносятся через «Продолжить».",23,PAPER)
		_text("В начале новой истории обновится автосохранение.",23,DIM)
		_text("Три ручных слота останутся на месте.",23,DIM)
	_space(12)
	_button("Начать главу IV", _start.bind({}, 4), false, true)
	_button("Назад", _chapters)


func _new_game() -> void:
	if saves.latest().is_empty():
		_begin()
		return
	_heading("confirm","Начать заново?")
	_text("В начале новой истории обновится автосохранение.",23,PAPER)
	_text("Три ручных слота останутся на месте.",23,DIM)
	_space(12)
	_button("Начать новую игру", _begin, false, true)
	_button("Назад", _home)


# A new story opens with the film about the war, which the player may skip.
func _begin() -> void:
	_panel.hide()
	_menu.hide()
	_intro = Intro.new()
	_intro.finished.connect(_after_intro, CONNECT_ONE_SHOT)
	add_child(_intro)


func _after_intro() -> void:
	_intro = null
	_start({})


func _leave() -> void:
	if not _save(Saves.AUTO):
		_hint.text = "Не удалось сохранить игру. Проверьте место на устройстве."
		return
	_dispose()
	_home()


# The last choice of the story. Nothing is saved here: the autosave from the
# night at the desk stays, so "Продолжить" returns to the morning and the game
# can be finished again with another page.
func _the_end() -> void:
	_dispose()
	_heading("confirm","Конец")
	_text("Максим дошёл до станции. Тетрадь Иры осталась на столе, раскрытая для тех, кто придёт следом.",23,PAPER)
	_text("Спасибо, что прошли этот путь вместе с ним.",23,DIM)
	_space(14)
	_button("В главное меню", _home, false, true)


func _dispose() -> void:
	if game:
		remove_child(game)
		game.queue_free()
		game = null
	_loaded = {}


func _start(state: Dictionary, chapter := 0) -> void:
	_dispose()
	game = GAME.instantiate()
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(game)
	game.autosave.connect(_auto)
	game.story_ended.connect(_the_end)
	_apply_text_size()
	_play()
	if chapter == 4:
		game.trip.day = 8
		game.trip.finished = true
		game.trip.notes[&"loss"] = "Иры больше нет. Шапку её я сохранил."
		game.trip.notes[&"rescue"] = "Лев и Тамара ушли на лодке."
		game.trip.notes[&"sailed"] = "Перешёл реку на последнем пароме."
		game.trip.notes[&"west"] = "Шапку Иры сунул под лямку. Иду за её тетрадью к санаторию."
		game.trip.notes[&"notebook"] = "Вера вернула мне тетрадь Иры."
		game.trip.notes[&"oksana"] = "Оксана и Маричка уйдут со мной. Нужна тележка."
		game.trip.notes[&"bogdan"] = "Богдан с Сашей уйдут со мной. Он помнит западную станцию и дежурного там."
		game.trip.notes[&"axe"] = "Топор из колоды я взял."
		game.trip.notes[&"cart"] = "Взял тележку из сарая. Колёса смазаны: Вера готовилась заранее."
		game.trip.notes[&"no_dot"] = "Оставил в Книге пустое место у её имени. Дописать он сможет в любой день."
		game.trip.notes[&"west3"] = "Ушли ночью через задний двор. Хлеб на три дня, станция на западе."
		game._travel(Session.Trip.Place.RAILS, &"to_rails")
	elif chapter == 3:
		game.trip.day = 7
		game.trip.finished = true
		game.trip.notes[&"loss"] = "Иры больше нет. Шапку её я сохранил."
		game.trip.notes[&"rescue"] = "Лев и Тамара ушли на лодке."
		game.trip.notes[&"sailed"] = "Перешёл реку на последнем пароме."
		game.trip.notes[&"west"] = "Шапку Иры сунул под лямку. Иду за её тетрадью к санаторию."
		game._travel(Session.Trip.Place.GATE, &"to_sanatorium")
	elif chapter == 2:
		game.trip.day = 5
		game.trip.finished = true
		game.trip.notes[&"fifth"] = "День 5. Мы ушли из гостиницы. С нами тетрадь и номер рейса 3072."
		game._travel(Session.Trip.Place.LANDING, &"to_bridge")
	elif state.is_empty():
		_auto()
	else:
		_loaded = state
		game.restore(state)


func _play() -> void:
	_panel.hide()
	_menu.show()
	get_tree().paused = false


func _save(slot: int) -> bool:
	# A slot selected while its location is still downloading remains valid.
	var restoring := not _loaded.is_empty() and game._passing and game._pending.is_empty()
	return saves.write(slot, _loaded if restoring else game.snapshot())


func _auto() -> void:
	if not _save(Saves.AUTO):
		game.trip.notes[&"storage"] = "Не удалось записать автосохранение. Проверьте свободное место."


func _slots(writing: bool) -> void:
	_heading("save" if writing else "load", "Сохранить игру" if writing else "Загрузить игру", "Записи хранятся в этом браузере на этом устройстве.")
	if OS.has_feature("web") and not OS.is_userfs_persistent():
		_hint.text = "Этот браузер не дал доступ к хранилищу. Записи могут исчезнуть при закрытии вкладки."
	for id in range(1 if writing else 0, Saves.COUNT):
		var data := saves.read(id)
		var name_slot := tr("Авто") if id == Saves.AUTO else "0%d" % id
		var detail := tr("Свободно") if data.is_empty() else _slot_detail(data)
		var caption := "%s      %s" % [name_slot, detail]
		_button(caption, _pick_slot.bind(id,writing), not writing and data.is_empty())
	_space(9)
	_button("Назад", _home)


func _slot_detail(data: Dictionary) -> String:
	return tr("День %d   ·   %s      %s") % [data.day, tr(Saves.PLACES[data.place]), tr(data.date)]


func _pick_slot(slot: int, writing: bool) -> void:
	var previous := saves.read(slot)
	if not writing:
		if previous.is_empty():
			return
		if not game:
			_start(previous)
			return
		_heading("confirm","Загрузить запись?")
		_text("Несохранённый прогресс будет потерян.",23,DIM)
		_space(14)
		_button("Загрузить", _start.bind(previous), false, true)
		_button("Отмена", _slots.bind(false))
	elif previous.is_empty():
		_write_slot(slot)
	else:
		_heading("confirm",tr("Перезаписать слот 0%d?") % slot)
		_text(_slot_detail(previous),23,DIM)
		_space(14)
		_button("Перезаписать", _write_slot.bind(slot), false, true)
		_button("Отмена", _slots.bind(true))


func _write_slot(slot: int) -> void:
	if _save(slot):
		_home()
		_hint.text = tr("Игра сохранена   ·   Слот 0%d") % slot
	else:
		_hint.text = "Не удалось сохранить. Проверьте свободное место и доступ к данным сайта."


func _settings() -> void:
	_heading("options","Настройки")
	_button("Язык     Русский", _toggle.bind("language"))
	_button("Звук     Выключен" if AudioServer.is_bus_mute(0) else "Звук     Включён", _toggle.bind("audio"))
	_button("Текст диалогов     Крупный" if _large else "Текст диалогов     Обычный", _toggle.bind("type"))
	_space(10)
	_text("Коснитесь предмета, чтобы подойти и осмотреть его.",22,PAPER)
	_text("Можно идти стиком или клавишами WASD.",22,DIM)
	_text("E — действие      J — тетрадь      Esc — меню",22,DIM)
	_space(15)
	_button("Назад", _home)


func _toggle(option: String) -> void:
	if option == "language":
		_set_language("ru" if TranslationServer.get_locale() == "en" else "en")
	elif option == "type":
		_large = not _large
		_apply_text_size()
	else:
		AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
	var config := ConfigFile.new()
	config.set_value("options","large",_large)
	config.set_value("options","mute",AudioServer.is_bus_mute(0))
	config.set_value("options","language",TranslationServer.get_locale())
	var stored := config.save(preferences_path)
	if _page == "home":
		_home()
	else:
		_settings()
	if stored != OK:
		_hint.text = "Настройки применены до закрытия игры."


func _apply_text_size() -> void:
	if game:
		game._line.add_theme_font_size_override("font_size", 28 if _large else 22)
		if game._dialogue.visible:
			var selected := game._journey._selected
			game._refresh_dialogue()
			if game._journey.choosing():
				game._journey.cycle(selected)
