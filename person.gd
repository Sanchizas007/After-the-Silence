extends CharacterBody2D

const WorldScale = preload("res://world_scale.gd")
enum Compass { NORTH, NORTHEAST, EAST, SOUTHEAST, SOUTH, SOUTHWEST, WEST, NORTHWEST }

const BootContacts = preload("res://art/boot_contacts.gd")
const GRADE := preload("res://art/character_grade.gdshader")
const WALK_SHEETS := [
	preload("res://art/footsteps_north.webp"),
	preload("res://art/footsteps_northeast.webp"),
	preload("res://art/footsteps_east.webp"),
	preload("res://art/footsteps_southeast.webp"),
	preload("res://art/footsteps_south.webp"),
	preload("res://art/footsteps_southwest.webp"),
	preload("res://art/footsteps_west.webp"),
	preload("res://art/footsteps_northwest.webp"),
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

const CELL_SIZE := Vector2(144, 228)
const CELL_IN_RENDER := Vector2(56, 24)
const SPRITE_SCALE := DRAW_SIZE / 256.0
const SHEET_COLUMNS := 13
const POSE_COUNTS := [32, 16, 16]
const POSE_OFFSETS := [0, 32, 48]
const POSES_PER_PERSON := 64
const FIRST_IDLE := 128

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


func _draw() -> void:
	var pose := FIRST_IDLE + int(iryna) if walk_frame < 0 else walk_frame + POSES_PER_PERSON * int(iryna)
	@warning_ignore("integer_division")
	var tile := Vector2(pose % SHEET_COLUMNS, pose / SHEET_COLUMNS)
	var cell := Rect2(tile * CELL_SIZE, CELL_SIZE)
	var art_bounds := Rect2(CELL_IN_RENDER * SPRITE_SCALE - FOOT_ORIGIN, CELL_SIZE * SPRITE_SCALE)
	draw_texture_rect_region(WALK_SHEETS[walk_direction], art_bounds, cell, ambient_grade)
