extends Node2D

const WorldScale = preload("res://world_scale.gd")
const Trip = preload("res://expedition.gd")
const Person = preload("res://person.gd")
# Bounds and occlusion contours are measured in source pixels.
const CONVOY_SOLIDS := [
	Rect2(0,0,1672,403), Rect2(1155,705,170,53),
	Rect2(0,758,181,183), Rect2(181,785,224,156), Rect2(405,831,363,110)
]
const MOTEL_SOLIDS := [
	Rect2(0,0,1672,415), Rect2(104,415,480,210),
	Rect2(1319,491,300,188), Rect2(1513,571,120,170)
]
const STOVE := Vector2(1590,593)
const DISTRICT_SOLIDS := [
	Rect2(0,0,1672,388), Rect2(482,370,127,35), Rect2(1332,370,237,45),
	Rect2(81,752,189,80), Rect2(1370,706,302,156), Rect2(1481,627,191,107)
]
const FLAT_SOLIDS := [
	Rect2(0,0,1672,348), Rect2(54,340,638,55), Rect2(929,337,105,65),
	Rect2(1499,336,131,32), Rect2(435,539,418,127), Rect2(1074,513,518,117),
	Rect2(336,806,360,80)
]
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
var _takes: Array[AudioStream] = []
var _strikes := 0


func build(room: Node2D, trip: Trip, add_wall: Callable) -> void:
	_trip = trip
	var tracks := trip.place == Trip.Place.TRACKS
	var district := trip.place == Trip.Place.DISTRICT
	var flat := trip.place == Trip.Place.FLAT
	var convoy := trip.place == Trip.Place.CONVOY
	var motel := trip.place == Trip.Place.MOTEL
	outside = trip.place != Trip.Place.SHOP and not flat and not motel
	var crossing := trip.place >= Trip.Place.LANDING
	var scene: Dictionary = Trip.room(Trip.PACK_KEYS[trip.place]) if crossing else {}
	if crossing:
		outside = scene.outside
	factor = trip.scale_factor()
	var paintings := ["", "courtyard", "pharmacy", "tracks", "district", "flat", "convoy", "motel"]
	var name_key: String = Trip.PACK_KEYS[trip.place] if crossing else paintings[trip.place]
	_painting = load("res://art/" + name_key + ".png")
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
	if crossing:
		solids = scene.walls.duplicate()
		lamp = scene.light * factor
		bottom = 880
	elif convoy:
		solids = CONVOY_SOLIDS.duplicate()
		lamp = Vector2(434,335) * factor
	elif motel:
		solids = MOTEL_SOLIDS.duplicate()
		lamp = Vector2(217,378) * factor
	elif district:
		solids = DISTRICT_SOLIDS.duplicate()
		lamp = Vector2(1416,323) * factor
	elif flat:
		solids = FLAT_SOLIDS.duplicate()
		lamp = Vector2(1542,506) * factor
	elif tracks:
		solids = TRACKS_SOLIDS.duplicate()
	solids.append_array([Rect2(0, 0, left, 941), Rect2(right, 0, 90, 941), Rect2(0, bottom, 1672, 125)])
	for rect: Rect2 in solids:
		add_wall.call(Rect2(rect.position * factor, rect.size * factor), room)
	if crossing:
		for layer in scene.layers:
			_layer(room, layer[0], layer[1])
	elif convoy:
		_layer(room, 760, [[1159,697],[1269,662],[1318,692],[1321,727],[1211,761],[1158,732]])
		_layer(room, 941, [[0,720],[330,781],[346,772],[388,781],[392,802],[733,859],[775,855],[787,906],[753,941],[0,941]])
	elif motel:
		_add_keeper(room)
		_layer(room, 625, [[105,625],[109,456],[100,455],[122,361],[194,361],[197,330],[203,310],[230,310],[238,330],[240,361],[578,361],[588,456],[581,457],[585,625]])
		_layer(room, 686, [[1319,381],[1327,371],[1435,370],[1453,344],[1482,346],[1549,387],[1578,435],[1578,654],[1541,665],[1422,661],[1417,685],[1402,685],[1372,609],[1351,566],[1319,489]])
		_layer(room, 747, [[1550,458],[1613,436],[1615,105],[1667,105],[1672,454],[1672,744],[1635,744],[1625,701],[1558,696],[1549,716],[1538,714],[1550,671]])
	elif district:
		_layer(room, 834, [[79,777],[101,720],[127,723],[138,742],[181,736],[182,755],[210,747],[226,708],[252,708],[263,736],[260,779],[211,789],[190,799],[198,831],[157,838],[153,802],[91,803]])
		_layer(room, 866, [[1362,790],[1381,704],[1467,648],[1466,609],[1492,614],[1524,561],[1573,514],[1672,485],[1672,857],[1526,866],[1475,830],[1414,846]])
	elif flat:
		_layer(room, 669, [[429,462],[460,448],[483,535],[500,533],[510,445],[775,445],[784,533],[801,533],[801,447],[834,454],[854,475],[844,621],[816,642],[790,646],[779,673],[761,674],[755,569],[531,569],[527,674],[510,675],[506,637],[452,645]])
		_layer(room, 635, [[1073,582],[1076,450],[1101,444],[1109,408],[1461,406],[1496,440],[1505,509],[1528,506],[1533,484],[1556,484],[1556,508],[1584,510],[1591,631],[1483,631],[1481,615],[1114,615],[1102,626],[1096,608],[1080,603]])
		_layer(room, 865, [[323,859],[345,815],[364,811],[378,786],[416,795],[443,828],[495,816],[618,834],[699,834],[700,906],[324,900]])
	elif tracks:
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
	# Every surface has a few recorded footfalls that take turns, so the steps
	# do not repeat one sample.
	var surface := "snow" if outside else ("wood" if flat or motel or trip.place in [Trip.Place.SHELTER, Trip.Place.HALL, Trip.Place.SICKROOM, Trip.Place.WARD] else "concrete")
	if trip.place == Trip.Place.JETTY:
		surface = "planks"
	for number in range(1, 9):
		var path := "res://sound/%s_%d.wav" % [surface, number]
		if not ResourceLoader.exists(path):
			break
		_takes.append(load(path))
	for i in 2:
		var step := AudioStreamPlayer.new()
		step.stream = _takes[0]
		step.volume_db = (-14 if outside else -17) - i * 5
		add_child(step)
		_steps.append(step)


func _add_keeper(room: Node2D) -> void:
	# The chair sits behind the register. Sort at the toes below the counter.
	var keeper := Sprite2D.new()
	keeper.name = "Innkeeper"
	keeper.texture = load("res://art/innkeeper.png")
	keeper.position = Trip.DayFour.KEEPER_FEET * factor
	keeper.offset.y = -keeper.texture.get_height() * 0.5 + 16.0
	keeper.scale = Vector2.ONE * WorldScale.SEATED_KEEPER / 1468.0
	keeper.self_modulate = Color("#c6c1bb")
	room.add_child(keeper)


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
	var squall := _trip.blizzard() or (_trip.place == Trip.Place.JETTY and not _trip.notes.has(&"safe")) or _trip.place == Trip.Place.YARD or (_trip.place == Trip.Place.GATE and _trip.notes.has(&"order"))
	_storm = move_toward(_storm, 1.0 if squall else 0.0, delta * 0.48)
	_wind_layer.queue_redraw()
	if outside and not _prints.is_empty():
		while not _prints.is_empty() and _clock - _prints.front()[2] > 38:
			_prints.pop_front()
		queue_redraw()


func update_actor(actor: Person, index: int) -> void:
	var source := lamp
	var chest := actor.position - Vector2(0, actor.standing_height() * 0.48)
	if _trip.place == Trip.Place.MOTEL and chest.distance_to(STOVE * factor) < chest.distance_to(source):
		source = STOVE * factor
	if _trip.place >= Trip.Place.LANDING:
		var second: Vector2 = Trip.room(Trip.PACK_KEYS[_trip.place]).get("fire", Vector2.ZERO) * factor
		if second != Vector2.ZERO and chest.distance_to(second) < chest.distance_to(source):
			source = second
	var light := 1.0 - smoothstep(45.0, 250.0, chest.distance_to(source))
	var grade := Color("#a7b4c9") if outside else Color("#a3a4ad")
	actor.illuminate(source, grade.lerp(Color("#edbe91"), light))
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
	_steps[index].stream = _takes[_strikes % _takes.size()]
	_strikes += 1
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
	if _trip.place == Trip.Place.MOTEL:
		_wind_layer.draw_texture_rect(_glow, Rect2(STOVE*factor - Vector2(153,120), Vector2(306,240)), false, Color(1,.41,.12,flame*1.5))
		for i in 63:
			var pane := 512 + (i % 3) * 170
			var point := Vector2(pane + fposmod(i*17-t*21,114), 26+fposmod(i*59+t*(24+i%19),216))
			_wind_layer.draw_line(point*factor, (point+Vector2(1,-2))*factor, Color(.85,.91,1,.32),1.2,true)
		if _trip.day == 5:
			_wind_layer.draw_texture_rect(_glow, Rect2(20,-490,1400,1510),false,Color(.69,.82,1,.24))
	if _trip.place == Trip.Place.FLAT:
		# Snow is visible through the two panes, not across the furniture.
		for i in 54:
			var pane := 754 if i % 2 == 0 else 928
			var point := Vector2(pane + fposmod(i*21.5-t*19,134), 61+fposmod(i*53+t*(21+i%17),146))
			_wind_layer.draw_line(point*factor, (point+Vector2(1,-2))*factor, Color(.83,.88,1,.43),1.3,true)
		if _trip.day == 4:
			_wind_layer.draw_texture_rect(_glow, Rect2(220,-390,1200,1280),false,Color(.64,.8,1,.125))
	if _trip.place == Trip.Place.MOTEL and _trip.day == 5:
		_exit_arrow(Vector2(218,196), t)
	if _trip.place >= Trip.Place.LANDING:
		_river_effects(t, flame)
	if not outside:
		return
	if _trip.place == Trip.Place.TRACKS and _trip.day == 3:
		_exit_arrow(Vector2(74,476), t)
	_snow(t)


func _exit_arrow(anchor: Vector2, t: float) -> void:
	var exit := (anchor + Vector2(sin(t * 2.0) * 3,0)) * factor
	var tint := Color("#e9c99b")
	_wind_layer.draw_circle(exit, 26, Color("#0c1119ab"))
	_wind_layer.draw_arc(exit,26,0,TAU,44,tint,1.6,true)
	_wind_layer.draw_line(exit + Vector2(12,0),exit - Vector2(12,0),tint,2.5,true)
	_wind_layer.draw_polyline(PackedVector2Array([exit+Vector2(-2,-10),exit+Vector2(-12,0),exit+Vector2(-2,10)]),tint,2.5,true)


func _river_effects(t: float, flame: float) -> void:
	var scene: Dictionary = Trip.room(Trip.PACK_KEYS[_trip.place])
	if scene.has("fire"):
		var center: Vector2 = scene.fire * factor
		_wind_layer.draw_texture_rect(_glow, Rect2(center - Vector2(152,134), Vector2(304,268)), false, Color(1,.4,.08,flame*1.8))
	if scene.has("steam"):
		# Condensation rises in separate translucent wisps over the hot metal.
		for i in 9:
			var a := fposmod(t*0.38+i/9.0, 1.0)
			var size := Vector2(23,32) * (1.0+a)
			var pos: Vector2 = (scene.steam + Vector2(sin(i*4+t*2)*13*a, -a*109)) * factor
			_wind_layer.draw_texture_rect(_glow,Rect2(pos-size/2,size),false,Color(.91,.89,.86,.19*sin(a*PI)))
	if _trip.place == Trip.Place.SHELTER and _trip.day == 6:
		_wind_layer.draw_rect(Rect2(Vector2.ZERO,extent), Color(.06,.12,.23,.16))
	if _trip.place == Trip.Place.JETTY:
		for i in 18:
			var pos := Vector2(1236+sin(t*1.4+i)*i*0.65,78+i*3)
			_wind_layer.draw_line(pos*factor,(pos+Vector2(2+i*.42,0))*factor,Color(1,.66,.28,.25+.13*sin(t*3+i)),1.6,true)


func _snow(t: float) -> void:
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
