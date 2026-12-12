extends CharacterBody2D

enum Compass { NORTH, NORTHEAST, SOUTHEAST, SOUTH, SOUTHWEST, NORTHWEST }

const IDLE := preload("res://art/gait_idle.png")
const GRADE := preload("res://art/character_grade.gdshader")
const Alignment = preload("res://art/gait_alignment.gd")
const Footwork = preload("res://footwork.gd")
const LIMBS := preload("res://art/leg_parts.png")
const LimbAtlas = preload("res://art/leg_parts.gd")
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
const SWITCH_MARGIN := 0.065
const WALKING_SIZE := Vector2(72, 72)
const TORSO_HEIGHT := 0.665
const LEG_TRIANGLES := [0, 1, 2, 0, 2, 5, 5, 2, 3, 5, 3, 4]

var iryna := false
var facing := Vector2.UP
var walk_frame := -1
var walk_direction := Compass.NORTH
var ambient_grade := Color("#aca49b")

var step: Footwork = Footwork.new()
var _body_shift := Vector2.ZERO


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
	step.advance(global_position, displacement, facing, delta)
	if displacement.length() > delta * 4.0:
		_select_direction(displacement.normalized())
		walk_frame = (4 if step.swing == 0 else 0) + mini(3, int(step.progress * 4.0))
	else:
		walk_frame = -1
		_select_direction(facing)

	var offset := Vector2.ZERO
	if step.swing >= 0 and not step.recovery:
		var across := Vector2(-step.heading.y, step.heading.x)
		offset = across * (1.05 if step.swing == 0 else -1.05) * sin(step.progress * PI)
		offset.y += 0.85 * sin(step.progress * TAU)
	_body_shift = _body_shift.lerp(offset, minf(1.0, delta * 11.0))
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
	draw_set_transform(Vector2(0, -6), 0.0, Vector2(1.60, 0.65))
	draw_circle(Vector2.ZERO, 10.0, Color("#100f1354"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)

	for leg in 2:
		var shoe := to_local(step.feet[leg])
		draw_set_transform(shoe, step.foot_angles[leg], Vector2(0.76, 1.28))
		draw_circle(Vector2.ZERO, 4.4, Color(0.08, 0.07, 0.08, 0.28 - step.lift[leg] * 0.018), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)

	var first := 0 if step.feet[0].y <= step.feet[1].y else 1
	_draw_leg(first)
	_draw_leg(1 - first)
	_draw_torso()


func _draw_torso() -> void:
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
	var top_left := Vector2(-draw_size.x / 2.0, -draw_size.y + 6.0) + pivot + _body_shift
	var local := Rect2(top_left, Vector2(draw_size.x, draw_size.y * TORSO_HEIGHT))
	var torso := Rect2(cell.position, Vector2(cell.size.x, cell.size.y * TORSO_HEIGHT))
	draw_texture_rect_region(sheet, local, torso, ambient_grade)


func _draw_leg(leg: int) -> void:
	var sign_side := -1.0 if leg == 0 else 1.0
	var across := Vector2(-step.heading.y, step.heading.x)
	var hip := Vector2(0, -25.5) + across * sign_side * 4.6 + _body_shift
	var boot := to_local(step.feet[leg]) - Vector2(0, step.lift[leg])
	var ankle := boot - Vector2(0, 3.0)
	var direction := hip.direction_to(ankle)
	var length := hip.distance_to(ankle)
	var normal := Vector2(-direction.y, direction.x)
	var knee_sign := sign_side
	var forward := normal.dot(step.heading)
	if absf(forward) > 0.22:
		knee_sign = signf(forward)
	var fold := sqrt(maxf(0.0, 16.5 * 16.5 - length * length * 0.25))
	var bend := minf(4.0 + step.lift[leg] * 0.66, minf(length * 0.28, fold)) * knee_sign
	var knee := hip.lerp(ankle, 0.51) + normal * bend
	if length > 1.0:
		_draw_trousers(hip, knee, ankle)

	var source: Rect2 = LimbAtlas.BOOTS[int(iryna)]
	draw_set_transform(boot, step.foot_angles[leg])
	draw_texture_rect_region(LIMBS, Rect2(-3.9, -7.2, 7.8, 14.4), source, ambient_grade)
	draw_set_transform(Vector2.ZERO)


func _draw_trousers(hip: Vector2, knee: Vector2, ankle: Vector2) -> void:
	var upper := hip.direction_to(knee)
	var lower := knee.direction_to(ankle)
	var mid := (upper + lower).normalized()
	var top_width := Vector2(-upper.y, upper.x) * 5.2
	var mid_width := Vector2(-mid.y, mid.x) * 4.65
	var cuff_width := Vector2(-lower.y, lower.x) * 3.6
	var vertices := PackedVector2Array([
		hip - top_width, hip + top_width, knee + mid_width,
		ankle + cuff_width, ankle - cuff_width, knee - mid_width,
	])
	var region: Rect2 = LimbAtlas.TROUSERS[int(iryna)]
	var tex_size := LIMBS.get_size()
	var start := region.position / tex_size
	var end := region.end / tex_size
	var middle := (start.y + end.y) * 0.5
	var uv := PackedVector2Array([
		start, Vector2(end.x, start.y), Vector2(end.x, middle),
		end, Vector2(start.x, end.y), Vector2(start.x, middle),
	])
	# Explicit triangles keep the knee textured even when the outline folds in the overhead projection.
	RenderingServer.canvas_item_add_triangle_array(
		get_canvas_item(), PackedInt32Array(LEG_TRIANGLES), vertices, PackedColorArray([ambient_grade]),
		uv, PackedInt32Array(), PackedFloat32Array(), LIMBS.get_rid()
	)
