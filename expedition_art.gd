extends Node2D

const Trip = preload("res://expedition.gd")
const Person = preload("res://person.gd")
# Bounds and occlusion contours are measured on the two source paintings.
const COURT_SOLIDS := [
	Rect2(0, 0, 1672, 333), Rect2(0, 310, 270, 45),
	Rect2(0, 468, 250, 89), Rect2(261, 455, 207, 94),
	Rect2(0, 742, 252, 199), Rect2(1447, 687, 225, 254),
	Rect2(935, 320, 133, 25)
]
const SHOP_SOLIDS := [
	Rect2(0, 0, 1672, 347), Rect2(482, 463, 495, 80),
	Rect2(58, 461, 200, 104)
]
const TRACKS_SOLIDS := [
	Rect2(0, 0, 1672, 389), Rect2(1275, 375, 345, 243),
	Rect2(194, 670, 25, 25), Rect2(1058, 782, 143, 46),
	Rect2(0, 805, 457, 112), Rect2(1277, 805, 395, 112),
]
var _trip: Trip
var _storm := 0.0
var outside := false
var factor := 1.0
var extent := Vector2.ZERO
var lamp: Vector2
var _painting: Texture2D
var _clock := 0.0
var _prints: Array = []
var _last_half := [-1, -1]
var _wind_layer: Node2D
var _glow := GradientTexture2D.new()
var _steps: Array[AudioStreamPlayer] = []


func build(room: Node2D, trip: Trip, add_wall: Callable) -> void:
	_trip = trip
	var tracks := trip.place == Trip.Place.TRACKS
	outside = trip.place != Trip.Place.SHOP
	factor = trip.scale_factor()
	var image := "res://art/courtyard.png" if outside else "res://art/pharmacy.png"
	_painting = load("res://art/tracks.png" if tracks else image)
	extent = _painting.get_size() * factor
	lamp = (Vector2(1050, 317) if outside else Vector2(910, 363)) * factor
	if tracks:
		lamp = Vector2(1446,485) * factor
	z_index = -2
	room.add_child(self)
	var left := 32 if outside else 60
	var bottom := 892 if outside else 821
	var right := 1624 if outside else 1600
	var solids: Array = (COURT_SOLIDS if outside else SHOP_SOLIDS).duplicate()
	if tracks:
		solids = TRACKS_SOLIDS.duplicate()
	solids.append_array([Rect2(0, 0, left, 941), Rect2(right, 0, 90, 941), Rect2(0, bottom, 1672, 125)])
	for rect: Rect2 in solids:
		add_wall.call(Rect2(rect.position * factor, rect.size * factor), room)
	if tracks:
		_layer(room, 696, [[171,386],[246,386],[246,490],[212,494],[212,539],[243,540],[243,605],[212,611],[211,694],[200,694],[200,494],[169,493]])
		_layer(room, 829, [[1058,782],[1068,764],[1157,746],[1201,766],[1198,807],[1106,832],[1056,811]])
		_layer(room, 860, [[0,746],[426,775],[470,815],[450,863],[0,889]])
		_layer(room, 860, [[1260,809],[1311,778],[1671,751],[1671,898],[1229,884]])
	elif outside:
		_layer(room, 549, [[263,442],[437,426],[446,430],[441,475],[461,493],
			[455,544],[447,544],[445,512],[303,531],[303,557],[291,557],[271,515]])
		_layer(room, 880, [[1441,698],[1459,647],[1501,625],[1573,625],[1607,643],
			[1636,799],[1630,867],[1611,882],[1490,881],[1451,834]])
		_layer(room, 941, [[61,750],[238,745],[262,755],[230,934],[37,933]])
		_layer(room, 560, [[197,482],[212,469],[237,470],[251,488],[246,551],[198,555]])
	else:
		_layer(room, 543, [[482,441],[486,366],[550,366],[546,330],[630,339],
			[634,366],[890,366],[896,332],[902,320],[921,320],[931,366],
			[975,366],[977,441],[972,543],[488,543]])
		_layer(room, 565, [[70,543],[79,448],[222,403],[242,414],[261,505],[127,551],[118,573]])
		_layer(room, 865, [[51,769],[708,784],[747,798],[748,860],[50,866]])
		_layer(room, 865, [[920,804],[1343,800],[1379,810],[1380,855],[918,857]])
		_layer(room, 865, [[1495,799],[1610,706],[1624,854],[1496,854]])
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 128
	_glow.height = 128
	_glow.gradient = Gradient.new()
	_glow.gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0)])
	_wind_layer = Node2D.new()
	_wind_layer.z_index = 4
	_wind_layer.draw.connect(_draw_weather)
	room.add_child(_wind_layer)
	for i in 2:
		var step := AudioStreamPlayer.new()
		step.stream = load("res://sound/snow.wav" if outside else "res://sound/step.wav")
		step.volume_db = (-14 if outside else -17) - i * 5
		add_child(step)
		_steps.append(step)


func _layer(room: Node2D, y: int, outline: Array) -> void:
	var layer := Polygon2D.new()
	layer.position.y = y * factor
	layer.texture = _painting
	var uv := PackedVector2Array()
	var points := PackedVector2Array()
	for point in outline:
		var pixel := Vector2(point[0], point[1])
		uv.append(pixel)
		points.append(pixel * factor - layer.position)
	layer.uv = uv
	layer.polygon = points
	room.add_child(layer)


func weather() -> Dictionary:
	return {"clock": _clock, "storm": _storm, "prints": _prints.duplicate(true)}


func restore_weather(data: Dictionary) -> void:
	_clock = data.clock
	_storm = data.storm
	_prints.assign(data.prints)
	queue_redraw()


func _process(delta: float) -> void:
	_clock += delta
	var squall := _trip.place == Trip.Place.TRACKS and _trip.blizzard()
	_storm = move_toward(_storm, 1.0 if squall else 0.0, delta * 0.48)
	_wind_layer.queue_redraw()
	if outside and not _prints.is_empty():
		while not _prints.is_empty() and _clock - _prints.front()[2] > 38:
			_prints.pop_front()
		queue_redraw()


func update_actor(actor: Person, index: int) -> void:
	var light := 1.0 - smoothstep(45.0, 250.0, (actor.position - Vector2(0,86)).distance_to(lamp))
	var grade := Color("#a7b4c9") if outside else Color("#a3a4ad")
	actor.illuminate(lamp, grade.lerp(Color("#edbe91"), light))
	# The two poses at heel strike drive both the crunch and the trail.
	if actor.walk_frame < 0 or actor.walk_frame >= 32:
		if actor.walk_frame < 0:
			_last_half[index] = -1
		return
	var side := int(actor.walk_frame >= 16)
	if _last_half[index] == side:
		return
	_last_half[index] = side
	_steps[index].pitch_scale = 0.95 + 0.08 * side + index * 0.11
	_steps[index].play()
	if outside:
		var contact: Vector3 = Person.BootContacts.SOLES[2 * (actor.walk_frame + index * 65) + side]
		var forward := (actor.facing / Person.FLOOR_PROJECTION).normalized()
		var right := Vector2(-forward.y, forward.x)
		var at := actor.position + (right * contact.x + forward * contact.y) * Person.PIXELS_PER_METER * Person.FLOOR_PROJECTION
		_prints.append([at, forward, _clock])


func _draw() -> void:
	draw_texture_rect(_painting, Rect2(Vector2.ZERO, extent), false)
	for mark in _prints:
		var forward: Vector2 = mark[1]
		var right := Vector2(-forward.y, forward.x)
		var alpha := (1.0 - smoothstep(5, 38, _clock - mark[2])) * 0.44
		draw_set_transform_matrix(Transform2D(forward * Person.FLOOR_PROJECTION, right * Person.FLOOR_PROJECTION, mark[0]))
		draw_circle(Vector2(6, 1), 7, Color(.15,.18,.25,alpha), true, -1, true)
		draw_circle(Vector2(-8, 1), 5.5, Color(.15,.18,.25,alpha), true, -1, true)
		draw_line(Vector2(-11, -5), Vector2(7,-6), Color(.84,.89,1,alpha * .5), 1.7, true)


func _draw_weather() -> void:
	var t := _clock
	var flame := .085 + .016 * sin(t * 8.1) + .011 * sin(t * 13.9)
	_wind_layer.draw_texture_rect(_glow, Rect2(lamp - Vector2(106,94), Vector2(212,188)), false, Color(1,.57,.21,flame))
	if not outside:
		return
	var gust := 0.5 + 0.5 * sin(0.56*t)
	if _storm > 0:
		_wind_layer.draw_rect(Rect2(Vector2.ZERO,extent), Color(.72,.8,.88, _storm * (.18 + .12 * gust)))
		gust += 1.75 * _storm
	for i in 5:
		var x := fposmod(i*733.0 - t*138.0, extent.x + 990) - 495
		var y := 140 + i*231 + sin(t*.63+i)*60
		_wind_layer.draw_texture_rect(_glow, Rect2(x-580,y-121,1160,242), false, Color(.77,.84,.95,.045 + .064 * gust))
	# Three depths move at different speeds. Integrated drift avoids
	# jumps in particle positions when the strength of the gust changes.
	var drift := t * 245.0 - cos(.56*t) * 225.0
	for i in 510 + int(385 * _storm):
		var depth := .45 + (i % 11) * .113
		var x := fposmod(173.71*i - drift*depth*(2.1 if i >= 510 else 1.0) + sin(i*.9 + t)*28, extent.x + 38)
		var y := fposmod(357.13*i + t*(145.0*depth + i%33), extent.y + 30)
		var length := depth * depth
		_wind_layer.draw_line(Vector2(x,y), Vector2(x + (2.4 + 4.0 * gust)*length, y-3.3*length),
			Color(.9,.94,1,.095 + .17*depth), .54 + .68*depth, true)
