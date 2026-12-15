extends CharacterBody2D

const WorldScale = preload("res://world_scale.gd")
enum Compass { NORTH, NORTHEAST, EAST, SOUTHEAST, SOUTH, SOUTHWEST, WEST, NORTHWEST }

const HeadPivots = preload("res://art/head_pivots.gd")
const FACES := preload("res://art/faces.png")
const REAR_VIEWS := preload("res://art/portraits.png")
# Frontal through rear. The reverse profiles use the same painted features
# on a separately rendered body, with the braid on its original shoulder.
const FACE_RECTS := [
	Rect2(101,2,334,505), Rect2(563,2,372,504), Rect2(1055,5,425,488),
	Rect2(1247,6,301,352), Rect2(1665,6,262,345),
	Rect2(95,508,353,492), Rect2(555,506,379,480), Rect2(1034,511,433,466),
	Rect2(1247,404,291,337), Rect2(1666,404,261,335)
]
# Offsets from the Blender head joint in world pixels, before camera zoom.
const HEAD_RECTS := [
	Rect2(-15,-25,30,45), Rect2(-17,-25,34,44), Rect2(-19,-25,36,41),
	Rect2(-19,-24,36,40), Rect2(-15,-23,30,39),
	Rect2(-15,-26,30,44), Rect2(-17,-26,33,43), Rect2(-19,-26,35,41),
	Rect2(-19,-25,35,39), Rect2(-15,-25,30,38)
]
const BootContacts = preload("res://art/boot_contacts.gd")
const GRADE := preload("res://art/character_grade.gdshader")
const Sheet = preload("res://walk_sheet.gd")
const WALK_SHEETS: Array[Sheet] = [
	preload("res://art/footsteps_north.res"),
	preload("res://art/footsteps_northeast.res"),
	preload("res://art/footsteps_east.res"),
	preload("res://art/footsteps_southeast.res"),
	preload("res://art/footsteps_south.res"),
	preload("res://art/footsteps_southwest.res"),
	preload("res://art/footsteps_west.res"),
	preload("res://art/footsteps_northwest.res"),
]
const DIAGONAL_SLOPE := 0.566388
const HEADINGS: Array[Vector2] = [
	Vector2.UP, Vector2(1.0, -DIAGONAL_SLOPE), Vector2.RIGHT, Vector2(1.0, DIAGONAL_SLOPE),
	Vector2.DOWN, Vector2(-1.0, DIAGONAL_SLOPE), Vector2.LEFT, Vector2(-1.0, -DIAGONAL_SLOPE)
]
const SWITCH_MARGIN := 0.065
const CONTACT_GAP := 0.20

# The new 242 px table is 1.83 m wide. Its 70 px front edge stands
# 0.68 m above the floor at 39 degrees. The clear door is 0.83 m wide.
const PIXELS_PER_METER := WorldScale.WIDTH
# Match the camera and sprite framing in tools/render_walk.py.
const DRAW_SIZE := 2.28 * PIXELS_PER_METER
const FLOOR_PROJECTION := Vector2(1.0, WorldScale.DEPTH / PIXELS_PER_METER)
const FOOT_ORIGIN := Vector2(DRAW_SIZE * 0.5, DRAW_SIZE * 0.793)
const MAXIM_STRIDE := 1.43
const IRYNA_STRIDE := MAXIM_STRIDE * 0.91
const ACCELERATION := 8.5
const BRAKING := 12.5
const FIRST_PHASE := 0.24

const RENDER_SIZE := 448.0
const CACHE_LIMIT := 65
const SPRITE_SCALE := DRAW_SIZE / RENDER_SIZE
const POSE_COUNTS := [32, 16, 16]
const POSE_OFFSETS := [0, 32, 48]
const POSES_PER_PERSON := 64
const FIRST_IDLE := 128

var _textures := {}
var iryna := false
var facing := Vector2.UP
var walk_frame := -1
var walk_direction := Compass.NORTH
var ambient_grade := Color.WHITE
var _shadow: Node2D
var _soft_spot := GradientTexture2D.new()
var _away := Vector2.ZERO

var _ground_speed := 0.0
var _walk_strength := 0.0
var _phase := FIRST_PHASE


func standing_height() -> float:
	return (WorldScale.IRYNA_M if iryna else WorldScale.MAXIM_M) * WorldScale.VERTICAL


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var graded := ShaderMaterial.new()
	graded.shader = GRADE
	material = graded
	_shadow = Node2D.new()
	_shadow.show_behind_parent = true
	_shadow.draw.connect(_draw_shadow)
	add_child(_shadow)
	_soft_spot.fill = GradientTexture2D.FILL_RADIAL
	_soft_spot.fill_from = Vector2(0.5, 0.5)
	_soft_spot.fill_to = Vector2(1, 0.5)
	_soft_spot.width = 128
	_soft_spot.height = 128
	_soft_spot.gradient = Gradient.new()
	_soft_spot.gradient.offsets = PackedFloat32Array([0.0, 0.38, 0.72, 1.0])
	_soft_spot.gradient.colors = PackedColorArray([
		Color(0.03, 0.03, 0.05, 0.85), Color(0.03, 0.03, 0.05, 0.58),
		Color(0.03, 0.03, 0.05, 0.22), Color(0.03, 0.03, 0.05, 0)
	])

	var shape := ConvexPolygonShape2D.new()
	# Project a 38 cm stance onto the same floor as the furniture.
	shape.points = PackedVector2Array([
		Vector2(-25, 0), Vector2(-18, -11), Vector2(0, -15), Vector2(18, -11),
		Vector2(25, 0), Vector2(18, 11), Vector2(0, 15), Vector2(-18, 11)
	])
	var collider := CollisionShape2D.new()
	collider.shape = shape
	add_child(collider)


# Enter the next painting standing still, even if the preceding step
# ended mid-stride under the fade.
func place(at: Vector2, heading: Vector2) -> void:
	position = at
	velocity = Vector2.ZERO
	modulate.a = 1
	facing = heading
	_select_direction(heading)
	_ground_speed = 0.0
	_walk_strength = 0.0
	_phase = FIRST_PHASE
	walk_frame = -1
	queue_redraw()


func walk(direction: Vector2, speed: float, delta: float, paused := false, remaining := INF, guided := false) -> void:
	var input_strength := minf(direction.length(), 1.0)
	if input_strength > 0.0 and not paused:
		_select_direction(direction)
		facing = HEADINGS[walk_direction].normalized()
	elif is_zero_approx(_ground_speed):
		_select_direction(facing)

	var requested_speed := speed * input_strength
	var rate := BRAKING if requested_speed < _ground_speed else ACCELERATION
	_ground_speed = 0.0 if paused else move_toward(_ground_speed, requested_speed, rate * delta)
	var heading_vector: Vector2 = direction if guided else HEADINGS[walk_direction]
	var floor_heading := (heading_vector / FLOOR_PROJECTION).normalized()
	var motion := (floor_heading * FLOOR_PROJECTION * (PIXELS_PER_METER * _ground_speed * delta)).limit_length(remaining)
	if not motion.is_zero_approx():
		# Sweep the body and use only forward travel, including at an oblique contact.
		# Physics recovery can push sideways along the surface when applied directly.
		# Only a collision along this step should stop the walk. Contact
		# recovery alone would trap a turn parallel to a wall at slow speeds.
		var hit := move_and_collide(motion, true)
		if hit:
			var heading := motion.normalized()
			var allowed := clampf(hit.get_travel().dot(heading) - CONTACT_GAP, 0.0, motion.length())
			motion = heading * allowed
			_ground_speed = 0.0
		position += motion
	velocity = motion / delta
	var meters := (motion / FLOOR_PROJECTION).length() / PIXELS_PER_METER
	var strength := clampf(meters / (delta * speed), 0.0, 1.0)
	_walk_strength = move_toward(_walk_strength, strength, 9.0 * delta)

	if _walk_strength < 0.055:
		walk_frame = -1
		_phase = FIRST_PHASE
	else:
		var stride := IRYNA_STRIDE if iryna else MAXIM_STRIDE
		_phase = fposmod(_phase + meters / (stride * lerpf(0.31, 1.0, _walk_strength)), 1.0)
		var level := 0 if _walk_strength > 0.80 else (1 if _walk_strength > 0.48 else 2)
		var count: int = POSE_COUNTS[level]
		var sample := posmod(roundi(_phase * count), count)
		walk_frame = POSE_OFFSETS[level] + sample
	queue_redraw()


# Equal input sectors keep the horizontal directions easy to hold on a
# stick. Only the actual motion uses the camera-projected diagonals.
static func stick_direction(index: int) -> Vector2:
	return Vector2.UP.rotated(TAU * index / HEADINGS.size())


func _select_direction(heading: Vector2) -> void:
	heading = heading.normalized()
	var best_match := walk_direction
	var best_score := heading.dot(stick_direction(walk_direction)) + SWITCH_MARGIN
	for index in HEADINGS.size():
		var score := heading.dot(stick_direction(index))
		if score > best_score:
			best_match = index as Compass
			best_score = score
	walk_direction = best_match


func illuminate(source: Vector2, grade: Color) -> void:
	ambient_grade = grade
	var ray := position - source
	_away = ray / maxf(67.0, ray.length())
	material.set_shader_parameter("light_side", -_away.x)
	_shadow.queue_redraw()


func _draw_shadow() -> void:
	# A soft cast shadow points away from the nearest lamp. Contact shadows
	# move independently under each boot and disperse as the foot lifts.
	var center := _away * Vector2(37, 27)
	_shadow.draw_set_transform(center, center.angle())
	_shadow.draw_texture_rect(_soft_spot, Rect2(-93, -45, 186, 90), false, Color(1, 1, 1, 0.55))
	_shadow.draw_set_transform(Vector2.ZERO)
	_shadow.draw_texture_rect(_soft_spot, Rect2(-64, -30, 128, 60), false, Color(1, 1, 1, 0.56))
	var forward := (HEADINGS[walk_direction] / FLOOR_PROJECTION).normalized()
	var right := Vector2(-forward.y, forward.x)
	var frame := walk_frame if walk_frame >= 0 else POSES_PER_PERSON
	var offset := (frame + int(iryna) * (POSES_PER_PERSON + 1)) * 2
	for side in 2:
		var foot: Vector3 = BootContacts.SOLES[offset + side]
		var at := (right * foot.x + forward * foot.y) * PIXELS_PER_METER * FLOOR_PROJECTION
		var weight := 1.0 - smoothstep(0.0, 0.17, foot.z)
		_shadow.draw_set_transform_matrix(Transform2D(forward * FLOOR_PROJECTION, right * FLOOR_PROJECTION, at))
		_shadow.draw_texture_rect(_soft_spot, Rect2(-28, -16, 56, 32), false, Color(1, 1, 1, weight * 0.89))


func _body_texture(pose: int) -> Texture2D:
	var key := Vector2i(walk_direction, pose)
	if not _textures.has(key):
		if _textures.size() >= CACHE_LIMIT:
			_textures.erase(_textures.keys()[0])
		_textures[key] = ImageTexture.create_from_image(WALK_SHEETS[walk_direction].decode(pose))
	return _textures[key]


func head_rect() -> Rect2:
	var frame := walk_frame if walk_frame >= 0 else POSES_PER_PERSON
	var joint: Vector3 = HeadPivots.HEADS[frame + int(iryna) * (POSES_PER_PERSON + 1)]
	var forward := (HEADINGS[walk_direction] / FLOOR_PROJECTION).normalized()
	var right := Vector2(-forward.y, forward.x)
	var horizontal := Vector2(joint.x, joint.y)
	var pivot := Vector2(right.dot(horizontal) * WorldScale.WIDTH,
			forward.dot(horizontal) * WorldScale.DEPTH - joint.z * WorldScale.VERTICAL)
	var bounds: Rect2 = HEAD_RECTS[absi(walk_direction - Compass.SOUTH) + int(iryna) * 5]
	if walk_direction > Compass.SOUTH:
		bounds.position.x = -bounds.end.x
	bounds.position += pivot
	return bounds


func _draw() -> void:
	var pose := FIRST_IDLE + int(iryna) if walk_frame < 0 else walk_frame + POSES_PER_PERSON * int(iryna)
	var body := _body_texture(pose)
	var origin: Vector2 = WALK_SHEETS[walk_direction].origins[pose]
	var art_bounds := Rect2(origin * SPRITE_SCALE - FOOT_ORIGIN, body.get_size() * SPRITE_SCALE)
	draw_texture_rect(body, art_bounds, false, ambient_grade)
	var face := head_rect()
	if walk_direction > Compass.SOUTH:
		face.size.x *= -1
	var angle := absi(walk_direction - Compass.SOUTH)
	var sheet := FACES if angle <= 2 else REAR_VIEWS
	draw_texture_rect_region(sheet, face, FACE_RECTS[angle + int(iryna) * 5], ambient_grade)
