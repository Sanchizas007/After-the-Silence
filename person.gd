extends CharacterBody2D

enum Compass { SOUTH, EAST, NORTH, WEST }

const IDLE := preload("res://art/walk_idle.png")
const WALK_SOUTH := preload("res://art/walk_south.png")
const WALK_EAST := preload("res://art/walk_east.png")
const WALK_NORTH := preload("res://art/walk_north.png")
const CELL_SIZE := Vector2(384, 512)
const DISPLAY_SIZE := Vector2(53, 71)
const MAXIM_STRIDE := 143.0
const IRYNA_STRIDE := 124.0
const LEG_START := 344.0

var iryna := false
var facing := Vector2.UP
var walk_frame := -1

var _compass := Compass.NORTH
var _cycle_distance := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
		var stride_length := IRYNA_STRIDE if iryna else MAXIM_STRIDE
		_cycle_distance = fposmod(_cycle_distance + traveled, stride_length)
		var phase := _cycle_distance / stride_length
		walk_frame = (2 if phase >= 0.5 else 0) + (1 if fposmod(phase, 0.5) >= 0.29 else 0)
		_update_compass(displacement.normalized())
	else:
		walk_frame = -1
		_cycle_distance = 0.0
		_update_compass(facing)
	queue_redraw()


func _update_compass(heading: Vector2) -> void:
	var difference := absf(heading.x) - absf(heading.y)
	var horizontal := _compass == Compass.EAST or _compass == Compass.WEST
	if absf(difference) > 0.11:
		horizontal = difference > 0.0
	if horizontal:
		_compass = Compass.EAST if heading.x > 0.0 else Compass.WEST
	else:
		_compass = Compass.NORTH if heading.y < 0.0 else Compass.SOUTH


func _draw() -> void:
	draw_set_transform(Vector2(2, 0), 0.0, Vector2(1.65, 0.62))
	draw_circle(Vector2.ZERO, 12, Color("#10101385"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)

	var sheet: Texture2D = IDLE
	var column := int(_compass)
	var mirrored := false
	if walk_frame >= 0:
		sheet = _walking_sheet()
		column = walk_frame
		mirrored = _compass == Compass.WEST
	var cell := Rect2(Vector2(column, int(iryna)) * CELL_SIZE, CELL_SIZE)
	var body := Rect2(Vector2(-DISPLAY_SIZE.x / 2.0, -DISPLAY_SIZE.y + 6), DISPLAY_SIZE)
	if mirrored:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
	var flip_legs := walk_frame >= 2 and (_compass == Compass.NORTH or (_compass == Compass.SOUTH and not iryna))
	if not flip_legs:
		draw_texture_rect_region(sheet, body, cell)
		return

	# Match the opposite planting leg in forward and rear views while keeping Iryna's braid on the same side.
	var torso_height := DISPLAY_SIZE.y * LEG_START / CELL_SIZE.y
	draw_texture_rect_region(sheet, Rect2(body.position, Vector2(body.size.x, torso_height)), Rect2(cell.position, Vector2(cell.size.x, LEG_START)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
	draw_texture_rect_region(sheet, Rect2(body.position + Vector2(0, torso_height), Vector2(body.size.x, body.size.y - torso_height)), Rect2(cell.position + Vector2(0, LEG_START), Vector2(cell.size.x, cell.size.y - LEG_START)))


func _walking_sheet() -> Texture2D:
	match _compass:
		Compass.NORTH:
			return WALK_NORTH
		Compass.SOUTH:
			return WALK_SOUTH
		_:
			return WALK_EAST
