extends RefCounted

# Walking surfaces are the same rectangles used by the collision solver.
# Coordinates below are in the original, unscaled paintings.
const Person = preload("res://person.gd")
const DayThree = preload("res://day_three.gd")
const Crossing = preload("res://crossing.gd")
const Sanatorium = preload("res://sanatorium.gd")
const Station = preload("res://station.gd")
const DayFour = preload("res://day_four.gd")
const CELL := Vector2(16, 16 * Person.DIAGONAL_SLOPE)
const AREAS := {
	&"river_door": Rect2(142,22,284,268),
	&"photos": Rect2(414, 91, 113, 136),
	&"shelf": Rect2(257, 92, 154, 250),
	&"phone": Rect2(863, 213, 72, 118),
	&"hatch": Rect2(564, 6, 160, 255),
	&"map": Rect2(491, 337, 250, 169),
	&"bed": Rect2(944, 194, 124, 261),
	&"other_bed": Rect2(1068, 194, 115, 261),
	&"home": Rect2(43, 717, 231, 203),
	&"stairs": Rect2(63, 152, 201, 216),
	&"bench": Rect2(257, 409, 212, 146),
	&"front": Rect2(922, 155, 162, 209),
	&"side": Rect2(1279, 142, 169, 223),
	&"crossing": Rect2(1480, 132, 192, 310),
	&"car": Rect2(1438, 614, 234, 247),
	&"book": Rect2(478, 351, 499, 195),
	&"stock": Rect2(1261, 100, 186, 255),
	&"water": Rect2(1447, 262, 145, 114),
	&"fridge": Rect2(61, 103, 224, 268),
	&"out": Rect2(737, 765, 197, 140),
	&"out_side": Rect2(1300, 765, 217, 140),
	&"stop": Rect2(157, 363, 105, 325),
	&"tram": Rect2(310, 97, 832, 309),
	&"case": Rect2(1017, 718, 202, 126),
	&"booth": Rect2(1274, 196, 366, 430)
}


static func pick(point: Vector2, targets: Dictionary, scale_factor: float) -> StringName:
	if targets.has(&"register"):
		# Iryna's generous hit box can reach up over the book from the rug.
		if DayFour.OPEN_BOOK.has_point(point / scale_factor):
			return &"register"
		var head := DayFour.KEEPER_FEET * scale_factor - Vector2(0, Person.WorldScale.SEATED_KEEPER)
		if Rect2(head - Vector2(38,0), Vector2(76,DayFour.COUNTER_TOP * scale_factor - head.y)).has_point(point):
			return &"register"
	# A companion standing in front of the item must not block taps on it.
	for key in targets:
		var spot: Array = Crossing.POINTS.get(key, Sanatorium.POINTS.get(key, Station.POINTS.get(key, [])))
		if not spot.is_empty() and spot[1].has_point(point / scale_factor):
			return key
	if targets.has(&"iryna") and Rect2(targets[&"iryna"][0] - Vector2(46,198), Vector2(92,204)).has_point(point):
		return &"iryna"
	for id in targets:
		var area: Rect2 = AREAS.get(id, DayThree.AREAS.get(id, DayFour.AREAS.get(id, Rect2())))
		if area.has_point(point / scale_factor):
			return id
	var best := 55.0 * scale_factor
	var found := &""
	for id in targets:
		var distance := point.distance_to(targets[id][0])
		if distance < best:
			best = distance
			found = id
	return found


static func _grid(room: Node2D, extent: Vector2) -> AStarGrid2D:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, Vector2i((extent / CELL).ceil()))
	grid.cell_size = CELL
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for wall in room.get_children():
		if not wall is StaticBody2D or wall.is_queued_for_deletion():
			continue
		var size: Vector2 = wall.get_child(0).shape.size
		var rect := Rect2(wall.position - size / 2, size).grow_individual(27,17,27,17)
		var lo := Vector2i((rect.position / CELL).ceil())
		var hi := Vector2i((rect.end / CELL).floor())
		grid.fill_solid_region(grid.region.intersection(Rect2i(lo, hi - lo + Vector2i.ONE)))
	return grid


static func safe_position(room: Node2D, extent: Vector2, at: Vector2) -> Vector2:
	# Keep the original sub-pixel position unless the new walls overlap it.
	for wall in room.get_children():
		if wall is StaticBody2D and not wall.is_queued_for_deletion():
			var size: Vector2 = wall.get_child(0).shape.size
			if Rect2(wall.position - size / 2, size).grow_individual(25,15,25,15).has_point(at):
				return Vector2(_nearest(_grid(room, extent), at)) * CELL
	return at


static func route(room: Node2D, extent: Vector2, origin: Vector2, goal: Vector2) -> Array[Vector2]:
	var grid := _grid(room, extent)
	var start := _nearest(grid, origin)
	var end := _nearest(grid, goal.clamp(Vector2.ZERO, extent))
	var path := grid.get_id_path(start, end)
	var result: Array[Vector2] = []
	for i in path.size():
		if i > 0 and i + 1 < path.size() and path[i] - path[i-1] == path[i+1] - path[i]:
			continue
		result.append(Vector2(path[i]) * CELL)
	return result


static func _nearest(grid: AStarGrid2D, target: Vector2) -> Vector2i:
	var best := INF
	var nearest := Vector2i.ZERO
	for y in grid.region.size.y:
		for x in grid.region.size.x:
			var id := Vector2i(x,y)
			var cost := target.distance_squared_to(Vector2(id) * CELL)
			if cost < best and not grid.is_point_solid(id):
				nearest = id
				best = cost
	return nearest
