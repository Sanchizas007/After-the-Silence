extends Node2D

const ROOM := preload("res://art/bunker.png")
const DOOR := preload("res://art/hatch.png")
const ROOM_SIZE := Vector2(1280, 720)
# Floor contacts in game coordinates. Visible edges above them use the
# original illustration's pixel coordinates in add_furniture_layers().
const TABLE := Rect2(495, 411, 242, 102)
const SHELF := Rect2(263, 260, 147, 77)
const WORKBENCH := Rect2(76, 260, 187, 79)
const COTS := Rect2(947, 259, 226, 190)
const NIGHTSTAND := Rect2(874, 282, 57, 51)
const CHEST := Rect2(914, 572, 198, 59)
const WATER := Rect2(81, 580, 227, 48)
const HATCH := Rect2(584, 234, 112, 22)
const CAN_POSITIONS := [Vector2(295, 226), Vector2(322, 226), Vector2(349, 226)]
const LAMPS := [Vector2(248, 150), Vector2(975, 183), Vector2(667, 356)]
const FLOOR_GRADE := Color("#9698a2")
const LAMP_GRADE := Color("#eaae78")
const STAIR_GRADE := Color("#aacdf6")

var hatch_open := false:
	set(value):
		if hatch_open == value:
			return
		hatch_open = value
		var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(self, "_open_amount", 1.0 if value else 0.0, 0.58)
var cans_remaining := 3:
	set(value):
		cans_remaining = value
		if _shelf_items:
			_shelf_items.queue_redraw()
var _shelf_items: Node2D
var _open_amount := 0.0
var _time := 0.0
var _glow := GradientTexture2D.new()


func _ready() -> void:
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 128
	_glow.height = 128
	_glow.gradient = Gradient.new()
	_glow.gradient.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	_glow.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func add_furniture_layers(room: Node2D) -> void:
	# Align every outline with the painted edges. Leave empty space under
	# the tabletop and between cot legs transparent instead of clipping feet.
	_add_furniture(room, TABLE, [
		[644, 584], [648, 448], [848, 448], [849, 434], [858, 430],
		[858, 423], [867, 418], [878, 418], [886, 423], [886, 430],
		[895, 434], [896, 448], [959, 448], [965, 584],
		[953, 585], [952, 671], [938, 671], [935, 594], [670, 594],
		[670, 671], [655, 671], [652, 584]
	])
	# Keep the gap inside the thin wire handle open.
	_add_furniture(room, TABLE, [
		[851, 433], [852, 421], [856, 413], [865, 408], [879, 408],
		[888, 412], [892, 421], [893, 433], [891, 433], [890, 421],
		[887, 414], [879, 410], [865, 410], [858, 414], [854, 422], [853, 433]
	])
	var shelf := _add_furniture(room, SHELF, [
		[342, 441], [341, 176], [366, 176], [370, 140], [431, 141],
		[435, 159], [447, 159], [449, 144], [504, 144], [505, 173],
		[527, 173], [530, 141], [538, 141], [537, 441]
	])
	_shelf_items = Node2D.new()
	_shelf_items.position = -shelf.position
	_shelf_items.draw.connect(_draw_cans)
	shelf.add_child(_shelf_items)
	_add_furniture(room, WORKBENCH, [
		[98, 438], [96, 341], [115, 300], [147, 298], [141, 283],
		[197, 266], [207, 299], [263, 299], [263, 272], [280, 272],
		[280, 300], [288, 300], [295, 282], [334, 286], [342, 304], [339, 443]
	])
	_add_furniture(room, COTS, [
		[1233, 304], [1241, 282], [1343, 282], [1382, 534], [1372, 589],
		[1254, 589], [1250, 533]
	])
	_add_furniture(room, COTS, [
		[1376, 291], [1397, 283], [1489, 284], [1537, 532], [1526, 588],
		[1406, 588], [1400, 544]
	])
	_add_furniture(room, NIGHTSTAND, [
		[1140, 319], [1205, 319], [1217, 371], [1215, 435], [1144, 435]
	])
	_add_furniture(room, CHEST, [
		[1190, 735], [1201, 701], [1358, 700], [1375, 755], [1385, 746],
		[1431, 738], [1463, 810], [1439, 821], [1396, 825], [1382, 795],
		[1364, 824], [1202, 823]
	])
	_add_furniture(room, WATER, [
		[103, 734], [128, 712], [195, 723], [201, 766], [217, 769],
		[215, 739], [236, 710], [236, 695], [255, 695], [256, 710],
		[280, 732], [302, 715], [302, 700], [321, 700], [321, 715],
		[344, 730], [365, 712], [365, 699], [381, 699], [381, 712],
		[402, 732], [403, 803], [393, 817], [217, 817], [198, 829], [104, 812]
	])


func _add_furniture(room: Node2D, footprint: Rect2, outline: Array) -> Polygon2D:
	var layer := Polygon2D.new()
	layer.position.y = footprint.end.y
	layer.texture = ROOM
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	for point in outline:
		var pixel := Vector2(point[0], point[1])
		points.append(pixel * ROOM_SIZE / ROOM.get_size() - layer.position)
		uv.append(pixel)
	layer.polygon = points
	layer.uv = uv
	room.add_child(layer)
	return layer


func nearest_light(foot: Vector2) -> Vector2:
	var nearest: Vector2 = LAMPS[2]
	for lamp: Vector2 in LAMPS:
		if foot.distance_squared_to(lamp) < foot.distance_squared_to(nearest):
			nearest = lamp
	if hatch_open and foot.distance_to(Vector2(640, 170)) < 185.0:
		return Vector2(640, 170)
	return nearest


func character_grade(foot: Vector2) -> Color:
	var amber := 0.0
	for lamp: Vector2 in LAMPS:
		var distance := (foot - Vector2(0, 84) - lamp).length()
		amber = maxf(amber, 1.0 - smoothstep(18, 233, distance))
	var grade := FLOOR_GRADE.lerp(LAMP_GRADE, amber)
	if hatch_open:
		var stair_light := (1.0 - smoothstep(160, 398, foot.y)) * (1.0 - smoothstep(46, 165, absf(foot.x - 640)))
		grade = grade.lerp(STAIR_GRADE, stair_light)
	return grade


func _draw() -> void:
	draw_texture_rect(ROOM, Rect2(Vector2.ZERO, ROOM_SIZE), false)
	_draw_hatch()
	for index in LAMPS.size():
		var lamp: Vector2 = LAMPS[index]
		var t := 9.0 * _time + index * 2.7
		var pulse := 0.082 + 0.025 * sin(t) + 0.016 * sin(1.81 * t)
		draw_texture_rect(_glow, Rect2(lamp - Vector2(103, 96), Vector2(206, 192)), false, Color(1, 0.57, 0.19, pulse))


func _draw_cans() -> void:
	var can := AtlasTexture.new()
	can.atlas = preload("res://art/items.png")
	can.region = Rect2(1245,389,265,306)
	can.filter_clip = true
	for index in cans_remaining:
		var location: Vector2 = CAN_POSITIONS[index]
		_shelf_items.draw_circle(location + Vector2(0, 6), 6, Color("#1b151899"))
		_shelf_items.draw_texture_rect(can, Rect2(location - Vector2(10, 12), Vector2(20, 23)), false, Color("#bba48b"))


func _draw_hatch() -> void:
	# The painted stairs are the open state. The steel door is hinged at
	# the right jamb, so the room and the floor stay registered as it opens.
	var closed := 1.0 - _open_amount
	if closed > 0.0:
		draw_rect(Rect2(584, 0, 112, 254), Color(0.047, 0.064, 0.081, 0.96 * closed))
		draw_texture_rect(_glow, Rect2(483, 138, 314, 227), false, Color(0.06, 0.07, 0.08, 0.66 * closed))
		var width := 134 * closed
		var swing := 30 * sin(PI * _open_amount)
		var door := Rect2(702 - width * 0.95, 22 + swing, width, 235)
		draw_texture_rect(DOOR, door, false, Color("#b1b1ae").lerp(Color("#4b5054"), _open_amount))
	if _open_amount <= 0.0:
		return
	draw_texture_rect(_glow, Rect2(472, 60, 336, 388), false, Color(0.55, 0.72, 1, 0.22 * _open_amount))
	for i in 35:
		var y := fposmod(i * 87.3 + _time * (9 + i % 6), 303)
		var x := 640 + sin(i * 3.61 + _time * 0.52) * (34.0 + i % 19)
		var alpha := (1.0 - y / 303) * _open_amount * 0.59
		draw_line(Vector2(x, y), Vector2(x - 1, y - 2), Color(0.84, 0.92, 1, alpha), 1.15, true)
