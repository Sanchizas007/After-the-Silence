extends CharacterBody2D

enum Compass { NORTH, NORTHEAST, SOUTHEAST, SOUTH, SOUTHWEST, NORTHWEST }

const IDLE := preload("res://art/gait_idle.png")
const GRADE := preload("res://art/character_grade.gdshader")
const Alignment = preload("res://art/gait_alignment.gd")
const WALK_SHEETS := [
	preload("res://art/gait_north.png"),
	preload("res://art/gait_northeast.png"),
	preload("res://art/gait_southeast.png"),
	preload("res://art/gait_south.png"),
	preload("res://art/gait_southwest.png"),
	preload("res://art/gait_northwest.png"),
]
const HEADINGS := [
	Vector2.UP, Vector2(0.866, -0.5), Vector2(0.866, 0.5),
	Vector2.DOWN, Vector2(-0.866, 0.5), Vector2(-0.866, -0.5)
]
const IDLE_POSES := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(2, 0), Vector2(2, 1)]
const PHASE_ENDS := [0.11, 0.24, 0.37, 0.50, 0.61, 0.74, 0.87, 1.0]
const MAXIM_STRIDE := 134.0
const IRYNA_STRIDE := 114.0
const SWITCH_MARGIN := 0.065
const WALKING_SIZE := Vector2(72, 72)

var iryna := false
var facing := Vector2.UP
var walk_frame := -1
var walk_direction := Compass.NORTH
var ambient_grade := Color("#aca49b")

var _cycle_distance := 0.0
var _weight_shift := 0.0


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


func walk(direction: Vector2, speed: float, delta: float) -> void:
	if direction.length_squared() > 0.0225:
		facing = direction.normalized()
	velocity = direction * speed
	move_and_slide()

	var displacement := get_position_delta()
	var traveled := displacement.length()
	if traveled > delta * 4.0:
		_select_direction(displacement.normalized())
		var stride_length := IRYNA_STRIDE if iryna else MAXIM_STRIDE
		_cycle_distance = fposmod(_cycle_distance + traveled, stride_length)
		var progress := _cycle_distance / stride_length
		_weight_shift = sin(progress * TAU * 2.0) * 0.8
		for pose in PHASE_ENDS.size():
			if progress < PHASE_ENDS[pose]:
				walk_frame = pose
				break
	else:
		walk_frame = -1
		_cycle_distance = 0.0
		_weight_shift = move_toward(_weight_shift, 0.0, 12.0 * delta)
		_select_direction(facing)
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
	draw_set_transform(Vector2(1, 0), 0.0, Vector2(1.65, 0.52))
	draw_circle(Vector2.ZERO, 11, Color("#14101470"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)

	if walk_frame < 0:
		var cell_size := IDLE.get_size() / Vector2(3, 4)
		var pose: Vector2 = IDLE_POSES[walk_direction]
		pose.y += int(iryna) * 2
		var cell := Rect2(pose * cell_size, cell_size)
		_draw_pose(IDLE, cell, Vector2(96, 72), Alignment.IDLES[int(iryna)][walk_direction])
		return

	var sheet: Texture2D = WALK_SHEETS[walk_direction]
	var cell_size := sheet.get_size() / Vector2(4, 4)
	var row := int(iryna) * 2 + (1 if walk_frame >= 4 else 0)
	var cell := Rect2(Vector2(walk_frame % 4, row) * cell_size, cell_size)
	_draw_pose(sheet, cell, WALKING_SIZE, Alignment.WALKS[walk_direction][int(iryna)][walk_frame])


func _draw_pose(sheet: Texture2D, cell: Rect2, draw_size: Vector2, pivot: Vector2) -> void:
	var local := Rect2(Vector2(-draw_size.x / 2.0, -draw_size.y + 6.0 + _weight_shift) + pivot, draw_size)
	draw_texture_rect_region(sheet, local, cell, ambient_grade)
