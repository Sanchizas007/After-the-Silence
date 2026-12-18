extends CanvasLayer

signal journal_toggled
signal choice_selected(id: StringName)

const Palette = preload("res://ui_theme.gd")
const PAPER := Color("#eee5d5")
const AMBER := Color("#e4bb85")
var journal: Panel
var journal_button: Button
var _journal_title: Label
var _list: VBoxContainer
var _scroll: ScrollContainer
var _choices: HBoxContainer
var _portrait: TextureRect
var _portrait_fade: Tween
# Reads the night captions aloud; set by the scene that owns this UI.
var voice: Node
var _fade: ColorRect
var _title: Label
var _progress: Label
var _retry := Button.new()
var _touch_mode: bool
var _ids: Array = []
var _selected := 0
var _shade := ColorRect.new()


func setup(hud: CanvasLayer, dialogue: PanelContainer, touch_mode: bool) -> void:
	_touch_mode = touch_mode
	journal_button = Button.new()
	journal_button.position = Vector2(904, 17)
	journal_button.size = Vector2(169, 57)
	journal_button.focus_mode = Control.FOCUS_NONE
	journal_button.text = "Тетрадь" if touch_mode else "J   Тетрадь"
	Palette.style_button(journal_button)
	journal_button.pressed.connect(func(): journal_toggled.emit())
	hud.add_child(journal_button)
	journal_button.hide()

	_portrait = TextureRect.new()
	_portrait.size = Vector2(1280,720)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(_portrait)
	hud.move_child(journal_button, dialogue.get_index())
	hud.move_child(_portrait, dialogue.get_index())
	_portrait.hide()
	for y in [0, 676]:
		var edge := ColorRect.new()
		edge.color = Color("#090b0f")
		edge.size = Vector2(1280,44)
		edge.position.y = y
		_portrait.add_child(edge)
	_choices = HBoxContainer.new()
	_choices.add_theme_constant_override("separation", 10)
	dialogue.get_child(0).add_child(_choices)
	_choices.hide()

	_shade.size = Vector2(1280, 720)
	_shade.color = Color("#080b109c")
	add_child(_shade)
	_shade.hide()
	journal = Panel.new()
	journal.visibility_changed.connect(func(): _shade.visible = journal.visible)
	journal.position = Vector2(210, 53)
	journal.size = Vector2(860,614)
	journal.add_theme_stylebox_override("panel", Palette.plate(Color("#191b1efc"), Color("#aa8d65"), 7))
	add_child(journal)
	_journal_title = _label("Тетрадь Ирины", 33, PAPER)
	_journal_title.position = Vector2(32,22)
	journal.add_child(_journal_title)
	var close := Button.new()
	close.position = Vector2(675,17)
	close.size = Vector2(158,60)
	close.text = "Закрыть"
	close.focus_mode = Control.FOCUS_NONE
	Palette.style_button(close)
	close.pressed.connect(func(): journal_toggled.emit())
	journal.add_child(close)
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(32,100)
	_scroll.size = Vector2(796,482)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list = VBoxContainer.new()
	_list.custom_minimum_size.x = 757
	_list.add_theme_constant_override("separation", 15)
	_scroll.add_child(_list)
	journal.add_child(_scroll)
	journal.hide()

	_fade = ColorRect.new()
	_fade.color = Color("#0e141d")
	_fade.size = Vector2(1280,720)
	_title = _label("", 34, PAPER)
	_title.size = _fade.size
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fade.add_child(_title)
	add_child(_fade)
	_progress = _label("", 22, AMBER)
	_progress.size = Vector2(1280, 48)
	_progress.position.y = 390
	_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade.add_child(_progress)
	_retry.text = "Повторить"
	_retry.position = Vector2(535,470)
	_retry.size = Vector2(210,64)
	Palette.style_button(_retry, true)
	_retry.hide()
	_fade.add_child(_retry)
	_fade.hide()


func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func set_companion(together: bool) -> void:
	# After the separation, the player can revisit the story from memory.
	_journal_title.text = "Тетрадь Ирины" if together else "Из памяти Максима"
	if together:
		journal_button.text = "Тетрадь" if _touch_mode else "J   Тетрадь"
	else:
		journal_button.text = "Память" if _touch_mode else "J   Память"


func open_journal(notes: Dictionary, objective: String) -> void:
	for item in _list.get_children():
		_list.remove_child(item)
		item.queue_free()
	var day := 3 if notes.has(&"dawn") else (2 if notes.has(&"morning") else 1)
	if notes.has(&"fourth"):
		day = 4
	if notes.has(&"fifth"):
		day = 5
	if notes.has(&"sixth"):
		day = 6
	if notes.has(&"bank") or notes.has(&"gate"):
		day = 7
	if notes.has(&"eighth"):
		day = 8
	if notes.has(&"rails"):
		day = 9
	if notes.has(&"village"):
		day = 10
	if notes.has(&"platform"):
		day = 11
	if notes.has(&"rails"):
		_list.add_child(_label(tr("ГЛАВА IV    /    ПОСЛЕДНЯЯ СТАНЦИЯ    /    ДЕНЬ %d") % day, 17, AMBER))
	elif notes.has(&"gate"):
		_list.add_child(_label(tr("ГЛАВА III    /    САНАТОРИЙ    /    ДЕНЬ %d") % day, 17, AMBER))
	elif notes.has(&"landing"):
		_list.add_child(_label(tr("ГЛАВА II    /    ПЕРЕПРАВА    /    ДЕНЬ %d") % day, 17, AMBER))
	else:
		_list.add_child(_label(tr("ХАРЬКОВ    /    ЗИМА 2030    /    ДЕНЬ %d") % day, 17, AMBER))
	if notes.has(&"home"):
		_list.add_child(_label("✓   Первая вылазка", 19, AMBER))
	if notes.has(&"sheltered"):
		_list.add_child(_label("✓   Вагон 3072", 19, AMBER))
	if notes.has(&"fourth"):
		_list.add_child(_label("✓   Восьмой подъезд", 19, AMBER))
	if notes.has(&"fifth"):
		_list.add_child(_label("✓   Номер шесть", 19, AMBER))
	_list.add_child(_label(objective, 24, PAPER))
	var keys := notes.keys()
	keys.reverse()
	for key in keys:
		var rule := HSeparator.new()
		_list.add_child(rule)
		var line := _label(notes[key], 21, Color("#d5d0c6"))
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(line)
	_scroll.scroll_vertical = 0
	journal.show()


func set_portrait(on: bool, painting := "") -> void:
	var texture: Texture2D = load("res://art/" + painting + ".png") if on else null
	if texture == _portrait.texture and _portrait.visible == on:
		return
	var changed := on and _portrait.visible
	_portrait.texture = texture
	_portrait.visible = on
	if _portrait_fade:
		_portrait_fade.kill()
	_portrait.modulate = Color.WHITE
	if on:
		# A new picture comes up out of the dark, so a change reads as a cut in the film.
		_portrait.modulate = Color(0.0, 0.0, 0.0) if changed else Color(0.35, 0.35, 0.35)
		_portrait_fade = create_tween()
		_portrait_fade.tween_property(_portrait, "modulate", Color.WHITE, 0.45)


func set_choices(options: Dictionary) -> void:
	_ids = options.values()
	_selected = 0
	for option in _choices.get_children():
		_choices.remove_child(option)
		option.queue_free()
	_choices.visible = not options.is_empty()
	for caption: String in options:
		var index := _choices.get_child_count()
		var button := Button.new()
		button.text = caption if _touch_mode else "%d   %s" % [index + 1, tr(caption)]
		button.custom_minimum_size.y = 56
		button.focus_mode = Control.FOCUS_NONE
		Palette.style_button(button, index == 0)
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(select_choice.bind(index))
		_choices.add_child(button)


func choosing() -> bool:
	return not _ids.is_empty()


func cycle(step: int) -> void:
	_selected = posmod(_selected + step, _ids.size())
	for button: Button in _choices.get_children():
		Palette.style_button(button, button.get_index() == _selected)
		button.add_theme_font_size_override("font_size", 20)


func confirm() -> void:
	select_choice(_selected)


func select_choice(index: int) -> void:
	if index >= 0 and index < _ids.size():
		choice_selected.emit(_ids[index])


func load_status(message: String) -> void:
	_progress.text = message


func retry_download() -> void:
	load_status("Не удалось загрузить локацию. Проверьте соединение.")
	_retry.show()
	_retry.grab_focus()
	await _retry.pressed
	_retry.hide()


# A cold load should reveal the saved positions, never the arrival
# positions for a different door or the initial bunker.
func load_location(day: int, prepare: Callable, ready_to_play: Callable) -> void:
	_title.text = tr("День %d") % day
	_fade.modulate.a = 1.0
	_fade.show()
	await prepare.call()
	_fade.hide()
	ready_to_play.call()


func transition(caption: String, change: Callable, done: Callable, prepare := Callable(), overnight := 0) -> void:
	_title.text = caption
	_fade.modulate.a = 0
	_fade.show()
	await create_tween().tween_property(_fade, "modulate:a", 1.0, 0.33).finished
	if prepare.is_valid():
		await prepare.call()
	if overnight:
		await _sleep_scene(overnight)
	change.call()
	var tween := create_tween()
	tween.tween_interval(0.65)
	tween.tween_property(_fade, "modulate:a", 0.0, 0.40)
	tween.tween_callback(_fade.hide)
	tween.tween_callback(done)


func _sleep_scene(night: int) -> void:
	var still := TextureRect.new()
	still.size = Vector2(1280,720)
	var scenes := ["", "night", "night_tracks", "third_night", "night_motel", "night_shelter", "", "night_hall"]
	still.texture = load("res://art/" + scenes[night] + ".png")
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	still.modulate.a = 0
	_fade.add_child(still)
	var caption := "К утру ветер стих. Впервые за год им обоим снилась улица."
	if night == 2:
		caption = "Под утро Ирина уснула. Максим ещё долго считал удары ветки о стекло."
	elif night == 3:
		caption = "Перед сном Ирина попросила его вспомнить, какой звук раньше будил их по утрам."
	elif night == 4:
		caption = "Ирина впервые за год написала в тетради, где их самих можно найти."
	elif night == 5:
		caption = "Ирина задремала у него на плече. Внизу дважды стукнули по трубе."
	elif night == 7:
		caption = "Максим уснул у печки с тетрадью на колене. Кто-то накрыл его платком и не тронул шапку."
	var subtitle := _label(caption, 24, PAPER)
	subtitle.position = Vector2(0,607)
	subtitle.size = Vector2(1280,80)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var edge := ColorRect.new()
	edge.position.y = 603
	edge.size = Vector2(1280,117)
	edge.color = Color("#090e14cf")
	still.add_child(edge)
	still.add_child(subtitle)
	var fade := create_tween()
	fade.tween_property(still, "modulate:a", 1.0, 0.65)
	# The still stays up until the spoken caption ends, plus a breath.
	var spoken: float = voice.say(caption) if voice else 0.0
	fade.tween_interval(maxf(3.7, spoken + 0.15))
	var mornings := ["", "День 2   ·   Трамвайные пути", "День 3   ·   На рассвете", "День 4   ·   У окна", "Конец главы I   ·   Люк", "День 6   ·   До рассвета", "", "День 8   ·   Санаторий"]
	fade.tween_callback(func(): _title.text = mornings[night])
	fade.tween_property(still, "modulate:a", 0.0, 0.85)
	await fade.finished
	still.queue_free()
