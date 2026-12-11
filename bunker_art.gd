extends Node2D

const FLOOR := Rect2(178, 140, 924, 494)
const TABLE := Rect2(512, 311, 187, 77)
const SHELF := Rect2(231, 172, 133, 53)
const COT := Rect2(970, 206, 74, 154)
const CHEST := Rect2(814, 498, 102, 49)
const HATCH := Rect2(594, 124, 92, 30)

var hatch_open := false:
	set(value):
		hatch_open = value
		queue_redraw()


func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2030
	draw_rect(Rect2(164, 125, 952, 529), Color("#0d1014"))
	draw_rect(FLOOR, Color("#393936"))
	for x in range(179, 1102, 39):
		draw_line(Vector2(x, 157), Vector2(x, 632), Color("#2f3030"), 1.0)
	for y in range(157, 632, 39):
		draw_line(Vector2(178, y), Vector2(1102, y), Color("#2b2e2d"), 1.0)
	for index in range(2600):
		var position_on_floor := Vector2(rng.randf_range(180, 1099), rng.randf_range(158, 630))
		var fleck := Color(0.64, 0.57, 0.43, rng.randf_range(0.035, 0.17))
		draw_rect(Rect2(position_on_floor, Vector2(rng.randf_range(1, 6), 1)), fleck)

	_draw_exit()
	_wall(Rect2(166, 134, 428, 23))
	_wall(Rect2(686, 134, 428, 23))
	_wall(Rect2(166, 153, 18, 480))
	_wall(Rect2(1096, 153, 18, 480))
	_wall(Rect2(166, 625, 948, 23))
	_wall(Rect2(393, 156, 13, 93))
	_wall(Rect2(852, 155, 13, 166))

	var rug := Rect2(484, 289, 242, 143)
	draw_rect(rug, Color("#463b37"))
	draw_rect(rug.grow(-5), Color("#6c5044"), false, 1.0)
	draw_rect(rug.grow(-10), Color("#574740"), false, 2.0)
	_wood(TABLE, Color("#695345"), 4)
	draw_rect(Rect2(545, 329, 90, 45), Color("#b3a386"))
	draw_line(Vector2(574, 330), Vector2(574, 373), Color("#8a7b64"), 1)
	draw_line(Vector2(605, 331), Vector2(605, 372), Color("#8a7b64"), 1)
	draw_polyline(PackedVector2Array([Vector2(550, 353), Vector2(570, 344), Vector2(591, 348), Vector2(622, 338)]), Color("#657785"), 2, true)
	draw_line(Vector2(568, 365), Vector2(622, 350), Color("#987d65"), 1)

	_wood(SHELF, Color("#59483e"), 3)
	for x in [254, 284, 315]:
		draw_rect(Rect2(x - 7, 188, 14, 15), Color("#786249"))
		draw_rect(Rect2(x - 6, 191, 12, 7), Color("#aa8d5b"))
		draw_circle(Vector2(x, 188), 6.7, Color("#aaa493"), true, -1, true)

	_wood(COT, Color("#585753"), 2)
	draw_rect(Rect2(979, 214, 56, 128), Color("#6c6963"))
	draw_rect(Rect2(986, 221, 41, 27), Color("#a39b8c"))
	draw_rect(Rect2(979, 264, 56, 77), Color("#4b565d"))
	for y in range(271, 339, 8):
		draw_line(Vector2(982, y), Vector2(1032, y), Color("#57626a"), 1)
	_wood(Rect2(917, 214, 37, 46), Color("#55473c"), 2)
	draw_rect(Rect2(926, 222, 14, 24), Color("#161f24"))
	draw_rect(Rect2(928, 224, 10, 17), Color("#273138"))

	_wood(CHEST, Color("#424c49"), 3)
	draw_rect(Rect2(856, 507, 16, 7), Color("#a19378"))
	for x in [264, 314, 359]:
		draw_rect(Rect2(x, 506, 29, 54), Color("#3c4f58"))
		draw_rect(Rect2(x, 506, 29, 54), Color("#58616a"), false, 2)
		draw_rect(Rect2(x + 8, 498, 12, 8), Color("#777a75"))

	if hatch_open:
		draw_colored_polygon(PackedVector2Array([Vector2(600, 135), Vector2(680, 135), Vector2(768, 292), Vector2(547, 292)]), Color("#aaccef17"))
	_lamp(Vector2(656, 341))
	_lamp(Vector2(315, 440))


func _draw_exit() -> void:
	draw_rect(Rect2(580, 32, 120, 119), Color("#121922"))
	if hatch_open:
		draw_rect(Rect2(579, 26, 122, 38), Color("#778c9d"))
		draw_rect(Rect2(588, 32, 102, 25), Color("#9dafb9"))
		draw_line(Vector2(593, 44), Vector2(677, 38), Color("#c1cbd1"), 3)
	for step in range(7):
		var y := 63 + step * 11
		draw_rect(Rect2(598, y, 84, 10), Color("#566471") if hatch_open else Color("#353c42"))
		draw_line(Vector2(602, y + 1), Vector2(678, y + 1), Color("#8a9aa6") if hatch_open else Color("#494e50"), 1.0)
	_wall(Rect2(580, 51, 14, 105))
	_wall(Rect2(686, 51, 14, 105))
	if hatch_open:
		_wood(Rect2(687, 100, 36, 41), Color("#46525a"), 3)
	else:
		_wood(HATCH, Color("#505755"), 3)
		draw_rect(Rect2(629, 134, 22, 10), Color("#838475"), false, 2)


func _wall(rect: Rect2) -> void:
	draw_rect(Rect2(rect.position + Vector2(5, 5), rect.size), Color("#202426"))
	draw_rect(rect, Color("#555653"))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, minf(rect.size.y, 5))), Color("#77756c"))


func _wood(rect: Rect2, shade: Color, boards: int) -> void:
	draw_rect(Rect2(rect.position + Vector2(5, 6), rect.size), Color("#292827"))
	draw_rect(rect, shade)
	for board in range(1, boards):
		var y := rect.position.y + float(board) * rect.size.y / boards
		draw_line(Vector2(rect.position.x + 2, y), Vector2(rect.end.x - 2, y), shade.darkened(0.25), 1)
	draw_rect(rect, shade.lightened(0.2), false, 1)


func _lamp(origin: Vector2) -> void:
	for radius in range(125, 3, -4):
		var alpha := 0.028 * (1.0 - float(radius) / 140.0)
		draw_circle(origin, radius, Color(0.97, 0.59, 0.23, alpha))
	draw_rect(Rect2(origin - Vector2(4, 6), Vector2(8, 11)), Color("#f1ac54"))
	draw_circle(origin - Vector2(0, 1), 3, Color("#ffe8ac"), true, -1, true)
	draw_line(origin + Vector2(-5, 5), origin + Vector2(5, 5), Color("#5e4a36"), 2)
