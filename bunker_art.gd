extends Node2D

const ROOM := preload("res://art/bunker.png")
const TABLE := Rect2(522, 360, 168, 89)
const SHELF := Rect2(286, 217, 132, 94)
const COT := Rect2(932, 257, 86, 211)
const NIGHTSTAND := Rect2(873, 318, 52, 67)
const CHEST := Rect2(794, 516, 107, 75)
const HATCH := Rect2(580, 140, 121, 29)
const CAN_POSITIONS := [Vector2(315, 262), Vector2(348, 262), Vector2(381, 262)]
const ItemCatalog = preload("res://item_catalog.gd")
const LAMPS := [
	Vector2(284, 221), Vector2(901, 220), Vector2(664, 396),
	Vector2(178, 552), Vector2(1101, 552)
]
const FLOOR_GRADE := Color("#a29d94")
const LAMP_GRADE := Color("#c2ab8d")
const STAIR_GRADE := Color("#adb7c2")

var hatch_open := false:
	set(value):
		hatch_open = value
		queue_redraw()
var cans_remaining := 3:
	set(value):
		cans_remaining = value
		queue_redraw()


func character_grade(foot: Vector2) -> Color:
	var amber := 0.0
	for lamp: Vector2 in LAMPS:
		amber = maxf(amber, 1.0 - smoothstep(16.0, 166.0, foot.distance_to(lamp)))
	var grade := FLOOR_GRADE.lerp(LAMP_GRADE, amber)
	if hatch_open:
		var stair_light := (1.0 - smoothstep(0.0, 305.0, foot.y)) * (1.0 - smoothstep(47.0, 114.0, absf(foot.x - 640.0)))
		grade = grade.lerp(STAIR_GRADE, stair_light)
	return grade


func _draw() -> void:
	draw_texture_rect(ROOM, Rect2(0, 0, 1280, 720), false)
	_draw_stair_light()
	for index in cans_remaining:
		var location: Vector2 = CAN_POSITIONS[index]
		draw_circle(location + Vector2(1, 6), 6, Color("#1b151899"), true, -1, true)
		var can := ItemCatalog.icon(&"food")
		draw_texture_rect(can, Rect2(location - Vector2(12, 18), Vector2(24, 28)), false)
	if not hatch_open:
		_draw_hatch()


func _draw_hatch() -> void:
	const PLATE := Rect2(1046, 676, 125, 47)
	draw_rect(HATCH.grow(4), Color("#1c1d1d"))
	draw_texture_rect_region(ROOM, HATCH, PLATE, Color("#888d89"))
	draw_rect(HATCH, Color("#8c9083"), false, 1.1)
	draw_rect(Rect2(630, 150, 20, 8), Color("#a7a596"), false, 1.6)
	for edge in [585, 693]:
		for y in [144, 165]:
			draw_circle(Vector2(edge, y), 2, Color("#323736"))
			draw_circle(Vector2(edge - 0.5, y - 0.5), 0.85, Color("#a49c86"))


func _draw_stair_light() -> void:
	if not hatch_open:
		draw_rect(Rect2(582, 0, 117, 141), Color("#1318209e"))
		return

	var vertices := PackedVector2Array([Vector2(572, 0), Vector2(706, 0), Vector2(764, 305), Vector2(527, 305)])
	var light_colors := PackedColorArray([Color("#c3daef70"), Color("#b4cde95c"), Color("#a7c2df00"), Color("#a7c2df00")])
	draw_polygon(vertices, light_colors)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2030
	for index in range(120):
		var x := rng.randf_range(587, 694)
		var y := rng.randf_range(3, 62)
		draw_line(Vector2(x, y), Vector2(x + rng.randf_range(1, 5), y), Color(0.78, 0.87, 0.95, (1.0 - y / 72.0) * 0.42), 1, true)
