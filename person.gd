extends CharacterBody2D

const SPRITES := preload("res://art/characters.png")
const CELL_SIZE := Vector2(384, 512)
const DISPLAY_SIZE := Vector2(53, 71)

var iryna := false
var facing := Vector2.UP
var stride := 0.0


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
	if get_real_velocity().length_squared() > 1.0:
		stride += delta * 13.0
	else:
		stride = 0.0
	queue_redraw()


func _draw() -> void:
	var column := 0
	if absf(facing.x) > absf(facing.y):
		column = 1 if facing.x > 0.0 else 3
	elif facing.y < 0.0:
		column = 2
	var cell := Rect2(Vector2(column, int(iryna)) * CELL_SIZE, CELL_SIZE)
	draw_set_transform(Vector2(2, 0), 0.0, Vector2(1.65, 0.62))
	draw_circle(Vector2.ZERO, 12, Color("#101013a6"), true, -1.0, true)
	var bob := -absf(sin(stride)) * 2.25
	var lean := sin(stride) * 0.02
	draw_set_transform(Vector2(0, bob), lean)
	draw_texture_rect_region(SPRITES, Rect2(Vector2(-DISPLAY_SIZE.x / 2.0, -DISPLAY_SIZE.y + 6), DISPLAY_SIZE), cell)
