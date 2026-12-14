extends CharacterBody2D

enum Compass { NORTH, NORTHEAST, SOUTHEAST, SOUTH, SOUTHWEST, NORTHWEST }

const GRADE := preload("res://art/character_grade.gdshader")
const WALK_SHEETS := [
	preload("res://art/footsteps_north.webp"),
	preload("res://art/footsteps_northeast.webp"),
	preload("res://art/footsteps_southeast.webp"),
	preload("res://art/footsteps_south.webp"),
	preload("res://art/footsteps_southwest.webp"),
	preload("res://art/footsteps_northwest.webp"),
]
const DIAGONAL_SLOPE := 0.566388
const HEADINGS: Array[Vector2] = [
	Vector2.UP, Vector2(1.0, -DIAGONAL_SLOPE), Vector2(1.0, DIAGONAL_SLOPE),
	Vector2.DOWN, Vector2(-1.0, DIAGONAL_SLOPE), Vector2(-1.0, -DIAGONAL_SLOPE)
]
const SWITCH_MARGIN := 0.065
const CONTACT_GAP := 0.20

# The painted tabletop is about 170 px wide and the cot is 86 px wide.
# At this scale they measure 1.77 m and 0.90 m across, respectively.
const PIXELS_PER_METER := 96.0
# Match the camera and sprite framing in tools/render_walk.py.
const DRAW_SIZE := 2.28 * PIXELS_PER_METER
const FLOOR_PROJECTION := Vector2(1.0, 0.62932)
const FOOT_ORIGIN := Vector2(DRAW_SIZE * 0.5, DRAW_SIZE * 0.793)
const MAXIM_STRIDE := 1.43
const IRYNA_STRIDE := MAXIM_STRIDE * 0.91
const ACCELERATION := 8.5
const BRAKING := 12.5
const FIRST_PHASE := 0.24

const CELL_SIZE := Vector2(108, 162)
const CELL_IN_RENDER := Vector2(42, 26)
const SPRITE_SCALE := DRAW_SIZE / 192.0
const SHEET_COLUMNS := 13
const POSE_COUNTS := [32, 16, 16]
const POSE_OFFSETS := [0, 32, 48]
const POSES_PER_PERSON := 64
const FIRST_IDLE := 128

var iryna := false
var facing := Vector2.UP
var walk_frame := -1
var walk_direction := Compass.NORTH
var ambient_grade := Color("#aca49b")

var _ground_speed := 0.0
var _walk_strength := 0.0
var _phase := FIRST_PHASE


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var graded := ShaderMaterial.new()
	graded.shader = GRADE
	material = graded

	var shape := ConvexPolygonShape2D.new()
	shape.points = PackedVector2Array([
		Vector2(-18, 0), Vector2(-13, -8), Vector2(0, -11), Vector2(13, -8),
		Vector2(18, 0), Vector2(13, 8), Vector2(0, 11), Vector2(-13, 8)
	])
	var collider := CollisionShape2D.new()
	collider.shape = shape
	add_child(collider)


func walk(direction: Vector2, speed: float, delta: float, paused := false, remaining := INF) -> void:
	var input_strength := minf(direction.length(), 1.0)
	if input_strength > 0.0 and not paused:
		_select_direction(direction)
		facing = HEADINGS[walk_direction].normalized()
	elif is_zero_approx(_ground_speed):
		_select_direction(facing)

	var requested_speed := speed * input_strength
	var rate := BRAKING if requested_speed < _ground_speed else ACCELERATION
	_ground_speed = 0.0 if paused else move_toward(_ground_speed, requested_speed, rate * delta)
	var floor_heading := (HEADINGS[walk_direction] / FLOOR_PROJECTION).normalized()
	var motion := (floor_heading * FLOOR_PROJECTION * (PIXELS_PER_METER * _ground_speed * delta)).limit_length(remaining)
	if not motion.is_zero_approx():
		# Sweep the body and use only forward travel, including at an oblique contact.
		# Physics recovery can push sideways along the surface when applied directly.
		var hit := move_and_collide(motion, true, 0.08, true)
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


func _select_direction(heading: Vector2) -> void:
	if absf(heading.y) < 0.02:
		heading.y = signf(HEADINGS[walk_direction].y) * 0.09
	heading = heading.normalized()
	var best_match := walk_direction
	var best_score := heading.dot(HEADINGS[walk_direction].normalized()) + SWITCH_MARGIN
	for index in HEADINGS.size():
		var score := heading.dot(HEADINGS[index].normalized())
		if score > best_score:
			best_match = index as Compass
			best_score = score
	walk_direction = best_match


func _draw() -> void:
	draw_set_transform(Vector2(1, 0), 0.0, Vector2(1.6, 0.53))
	draw_circle(Vector2.ZERO, 22, Color("#14101454"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)

	var pose := FIRST_IDLE + int(iryna) if walk_frame < 0 else walk_frame + POSES_PER_PERSON * int(iryna)
	@warning_ignore("integer_division")
	var tile := Vector2(pose % SHEET_COLUMNS, pose / SHEET_COLUMNS)
	var cell := Rect2(tile * CELL_SIZE, CELL_SIZE)
	var art_bounds := Rect2(CELL_IN_RENDER * SPRITE_SCALE - FOOT_ORIGIN, CELL_SIZE * SPRITE_SCALE)
	draw_texture_rect_region(WALK_SHEETS[walk_direction], art_bounds, cell, ambient_grade)
