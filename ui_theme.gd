extends RefCounted

const IVORY := Color("#eee3d0")
const AMBER := Color("#d2a670")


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
