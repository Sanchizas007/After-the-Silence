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
const HEADINGS := [
	Vector2.UP, Vector2(0.87, -0.493), Vector2(0.87, 0.493),
	Vector2.DOWN, Vector2(-0.87, 0.493), Vector2(-0.87, -0.493)
]
const SWITCH_MARGIN := 0.065

# Match the orthographic camera in tools/render_walk.py. A meter of floor
# projects to fewer pixels up the screen than it does across the screen.
const DRAW_SIZE := 104.0
const PIXELS_PER_METER := DRAW_SIZE / 2.28
const FLOOR_PROJECTION := Vector2(1.0, 0.62932)
const FOOT_ORIGIN := Vector2(DRAW_SIZE * 0.5, DRAW_SIZE * 0.793)
const MAXIM_STRIDE := 1.43
const IRYNA_STRIDE := MAXIM_STRIDE * 0.91
const ACCELERATION := 8.5
const BRAKING := 12.5
const FIRST_PHASE := 0.24

const CELL_SIZE := Vector2(80, 120)
const CELL_IN_RENDER := Vector2(32, 20)
const SPRITE_SCALE := DRAW_SIZE / 144.0
const SHEET_COLUMNS := 10
const POSE_COUNTS := [32, 16, 16]
const POSE_OFFSETS := [0, 32, 48]
const POSES_PER_PERSON := 64
const FIRST_IDLE := 128

var iryna := false
var facing := Vector2.UP
var walk_frame := -1
var walk_direction := Compass.NORTH
var ambient_grade := Color("#aca49b")

var _ground_velocity := Vector2.ZERO
var _walk_strength := 0.0
var _phase := FIRST_PHASE


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var graded := ShaderMaterial.new()
	graded.shader = GRADE
	material = graded

	var shape := CircleShape2D.new()
	shape.radius = 11.0
	var collider := CollisionShape2D.new()
	collider.shape = shape
	add_child(collider)


func walk(direction: Vector2, speed: float, delta: float, paused := false) -> void:
	if direction.length_squared() > 0.0225:
		facing = direction.normalized()

	var target_velocity := (direction / FLOOR_PROJECTION).limit_length(direction.length()) * speed
	var rate := BRAKING if direction.is_zero_approx() else ACCELERATION
	_ground_velocity = Vector2.ZERO if paused else _ground_velocity.move_toward(target_velocity, rate * delta)
	velocity = _ground_velocity * FLOOR_PROJECTION * PIXELS_PER_METER
	move_and_slide()

	var displacement := get_position_delta()
	var meters := (displacement / FLOOR_PROJECTION).length() / PIXELS_PER_METER
	var strength := clampf(meters / (delta * speed), 0.0, 1.0)
	_walk_strength = move_toward(_walk_strength, strength, 9.0 * delta)
	if meters > 0.001:
		_select_direction(displacement.normalized())
	else:
		_select_direction(facing)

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
	var best_match := walk_direction
	var best_score := heading.dot(HEADINGS[walk_direction]) + SWITCH_MARGIN
	for index in HEADINGS.size():
		var score := heading.dot(HEADINGS[index])
		if score > best_score:
			best_match = index as Compass
			best_score = score
	walk_direction = best_match


func _draw() -> void:
	draw_set_transform(Vector2(1, 0), 0.0, Vector2(1.6, 0.53))
	draw_circle(Vector2.ZERO, 11, Color("#14101454"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)

	var pose := FIRST_IDLE + int(iryna) if walk_frame < 0 else walk_frame + POSES_PER_PERSON * int(iryna)
	@warning_ignore("integer_division")
	var tile := Vector2(pose % SHEET_COLUMNS, pose / SHEET_COLUMNS)
	var cell := Rect2(tile * CELL_SIZE, CELL_SIZE)
	var art_bounds := Rect2(CELL_IN_RENDER * SPRITE_SCALE - FOOT_ORIGIN, CELL_SIZE * SPRITE_SCALE)
	draw_texture_rect_region(WALK_SHEETS[walk_direction], art_bounds, cell, ambient_grade)
