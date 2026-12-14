extends Control

signal close_requested
signal lantern_toggled(enabled: bool)
signal changed

const Catalog = preload("res://item_catalog.gd")
const IVORY := Color("#eee3d0")
const MUTED := Color("#aeab9c")
const AMBER := Color("#d2a670")
const EMPTY := &""

var contents := {&"lantern": 1, &"bandage": 1, &"thermos": 1}
var selected := EMPTY
var lantern_lit := false
var _slots: VBoxContainer
var _title: Label
var _description: Label
var _illustration: TextureRect
var _use: Button


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var veil := ColorRect.new()
	veil.color = Color("#0c0f15d9")
	veil.size = size
	add_child(veil)

	var panel := Panel.new()
	panel.position = Vector2(212, 53)
	panel.size = Vector2(856, 614)
	panel.add_theme_stylebox_override("panel", plate(Color("#1b1b1e"), Color("#6b6155"), 9))
	add_child(panel)

	panel.add_child(_label("Рюкзак", 35, IVORY, Vector2(29, 22)))
	var close := Button.new()
	close.text = "Закрыть"
	close.position = Vector2(680, 19)
	close.size = Vector2(149, 63)
	close.focus_mode = Control.FOCUS_NONE
	style_button(close)
	close.pressed.connect(func(): close_requested.emit())
	panel.add_child(close)

	var divider := ColorRect.new()
	divider.color = Color("#534b41")
	divider.position = Vector2(29, 95)
	divider.size = Vector2(800, 1)
	panel.add_child(divider)

	_slots = VBoxContainer.new()
	_slots.position = Vector2(29, 121)
	_slots.size.x = 368
	_slots.add_theme_constant_override("separation", 7)
	panel.add_child(_slots)

	var item_panel := Panel.new()
	item_panel.position = Vector2(420, 121)
	item_panel.size = Vector2(408, 463)
	item_panel.add_theme_stylebox_override("panel", plate(Color("#242327"), Color("#4b443d"), 6))
	panel.add_child(item_panel)

	_illustration = TextureRect.new()
	_illustration.position = Vector2(124, 26)
	_illustration.size = Vector2(160, 158)
	_illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_panel.add_child(_illustration)

	_title = _label("", 27, AMBER, Vector2(22, 202))
	item_panel.add_child(_title)
	_description = _label("", 22, IVORY, Vector2(22, 254))
	_description.size.x = 358
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item_panel.add_child(_description)

	_use = Button.new()
	_use.position = Vector2(22, 368)
	_use.size = Vector2(364, 63)
	_use.focus_mode = Control.FOCUS_NONE
	style_button(_use)
	_use.pressed.connect(_toggle_lantern)
	item_panel.add_child(_use)
	select(&"lantern")
	hide()


func grant(id: StringName) -> void:
	contents[id] = int(contents.get(id, 0)) + 1
	_render()
	changed.emit()


func take_one(id: StringName) -> void:
	if not contains(id):
		return
	contents[id] -= 1
	if contents[id] == 0:
		contents.erase(id)
		if selected == id:
			selected = &"lantern"
	_render()
	changed.emit()


func contains(id: StringName) -> bool:
	return contents.has(id)


func select(id: StringName) -> void:
	if not contains(id):
		return
	selected = id
	_render()


func _render() -> void:
	for row in _slots.get_children():
		_slots.remove_child(row)
		row.queue_free()
	for id: StringName in contents:
		var row := Button.new()
		row.text = Catalog.title(id) + "   ×" + str(contents[id])
		row.icon = Catalog.icon(id)
		row.expand_icon = true
		row.add_theme_constant_override("icon_max_width", 51)
		row.custom_minimum_size = Vector2(368, 68)
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.focus_mode = Control.FOCUS_NONE
		style_button(row, id == selected)
		row.pressed.connect(select.bind(id))
		_slots.add_child(row)

	_title.text = Catalog.title(selected)
	_description.text = Catalog.description(selected)
	_illustration.texture = Catalog.icon(selected)
	_use.visible = selected == &"lantern"
	_use.text = "Погасить фонарь" if lantern_lit else "Зажечь фонарь"


func _toggle_lantern() -> void:
	lantern_lit = not lantern_lit
	_use.text = "Погасить фонарь" if lantern_lit else "Зажечь фонарь"
	lantern_toggled.emit(lantern_lit)


func _label(value: String, font_size: int, color: Color, at: Vector2) -> Label:
	var label := Label.new()
	label.text = value
	label.position = at
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


static func style_button(button: Button, highlighted: bool = false) -> void:
	button.add_theme_font_size_override("font_size", 22)
	button.add_theme_color_override("font_color", IVORY)
	button.add_theme_stylebox_override("normal", plate(Color("#45372b") if highlighted else Color("#29282b"), AMBER if highlighted else Color("#655b4f"), 5))
	button.add_theme_stylebox_override("hover", plate(Color("#423930"), AMBER, 5))
	button.add_theme_stylebox_override("pressed", plate(Color("#5a4533"), AMBER, 5))
	button.add_theme_stylebox_override("disabled", plate(Color("#1e1d2090"), Color("#4d4945"), 5))


static func plate(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.set_content_margin(SIDE_LEFT, 13)
	box.set_content_margin(SIDE_RIGHT, 13)
	return box
