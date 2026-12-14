extends Node2D

const ROOM := preload("res://art/bunker.png")
const ROOM_SIZE := Vector2(1280, 720)
const TABLE := Rect2(521, 377, 168, 84)
const SHELF := Rect2(286, 245, 132, 68)
const COT := Rect2(937, 270, 82, 204)
const NIGHTSTAND := Rect2(874, 344, 50, 54)
const CHEST := Rect2(794, 543, 110, 51)
const WATER := Rect2(270, 554, 109, 41)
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
		if _shelf_items:
			_shelf_items.queue_redraw()
var _shelf_items: Node2D


func add_furniture_layers(room: Node2D) -> void:
	# Reuse the painted pixels and sort them by the line where the furniture
	# meets the floor. Characters use the same floor coordinate at their feet.
	_add_furniture(room, TABLE.end.y, PackedVector2Array([
		Vector2(517, 356), Vector2(654, 356), Vector2(654, 365), Vector2(689, 365),
		Vector2(690, 447), Vector2(685, 463), Vector2(671, 463), Vector2(670, 454),
		Vector2(537, 454), Vector2(535, 462), Vector2(523, 462), Vector2(520, 450)
	]))
	var shelf := _add_furniture(room, SHELF.end.y, PackedVector2Array([
		Vector2(285, 217), Vector2(418, 215), Vector2(419, 313), Vector2(287, 314)
	]))
	_shelf_items = Node2D.new()
	_shelf_items.position = -shelf.position
	_shelf_items.draw.connect(_draw_cans)
	shelf.add_child(_shelf_items)
	_add_furniture(room, COT.end.y, PackedVector2Array([
		Vector2(934, 269), Vector2(944, 254), Vector2(1010, 254), Vector2(1020, 269),
		Vector2(1025, 448), Vector2(1018, 478), Vector2(935, 478)
	]))
	_add_furniture(room, NIGHTSTAND.end.y, PackedVector2Array([
		Vector2(873, 317), Vector2(926, 317), Vector2(926, 367),
		Vector2(917, 400), Vector2(875, 400), Vector2(872, 365)
	]))
	_add_furniture(room, CHEST.end.y, PackedVector2Array([
		Vector2(794, 514), Vector2(905, 515), Vector2(905, 593), Vector2(794, 595)
	]))
	_add_furniture(room, WATER.end.y, PackedVector2Array([
		Vector2(268, 547), Vector2(284, 528), Vector2(369, 530), Vector2(382, 549),
		Vector2(382, 595), Vector2(270, 595)
	]))


func _add_furniture(room: Node2D, depth: float, outline: PackedVector2Array) -> Polygon2D:
	var layer := Polygon2D.new()
	layer.position.y = depth
	layer.texture = ROOM
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	for vertex in outline:
		points.append(vertex - layer.position)
		uv.append(vertex * ROOM.get_size() / ROOM_SIZE)
	layer.polygon = points
	layer.uv = uv
	room.add_child(layer)
	return layer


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
	draw_texture_rect(ROOM, Rect2(Vector2.ZERO, ROOM_SIZE), false)
	_draw_stair_light()
	if not hatch_open:
		_draw_hatch()


func _draw_cans() -> void:
	for index in cans_remaining:
		var location: Vector2 = CAN_POSITIONS[index]
		_shelf_items.draw_circle(location + Vector2(1, 6), 6, Color("#1b151899"), true, -1, true)
		var can := ItemCatalog.icon(&"food")
		_shelf_items.draw_texture_rect(can, Rect2(location - Vector2(12, 18), Vector2(24, 28)), false)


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
