extends CharacterBody2D

var facing := Vector2.UP
var coat := Color("#4d5848")
var backpack := Color("#774533")
var hat := Color("#392b27")
var stride := 0.0


func _ready() -> void:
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
		stride += delta * 11.0
	else:
		stride = 0.0
	queue_redraw()


func _draw() -> void:
	var step := sin(stride) * 4.5
	var right := Vector2(-facing.y, facing.x)
	draw_set_transform(Vector2(4, 3), 0.0, Vector2(1.4, 0.66))
	draw_circle(Vector2.ZERO, 15, Color("#1b2027a0"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	for side in [-1.0, 1.0]:
		var foot: Vector2 = right * side * 5.0 + facing * side * step + Vector2(0, 4)
		draw_line(foot - Vector2(0, 4), foot + facing * 4.5, Color("#272b2c"), 5.0, true)
	var body := Vector2(0, -8)
	draw_line(body - right * 7.0, body + right * 7.0, coat.darkened(0.45), 14.0, true)
	draw_line(body - right * 6.5, body + right * 6.5, coat, 10.0, true)
	var pack := body - facing * 6.0 + Vector2(0, 3)
	draw_circle(pack, 7.0, backpack.darkened(0.35), true, -1.0, true)
	draw_circle(pack - Vector2(0, 1), 5.4, backpack, true, -1.0, true)
	var head := body + facing * 4.5 + Vector2(0, -6)
	draw_circle(head, 6.1, hat.darkened(0.35), true, -1.0, true)
	draw_circle(head - Vector2(1, 1), 4.8, hat, true, -1.0, true)
	draw_circle(head + facing * 3.2, 2.2, Color("#b38b76"), true, -1.0, true)
