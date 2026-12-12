extends RefCounted

const STANCE_WIDTH := 5.2
const WALK_STEP_TIME := 0.35
const FIRST_STEP_TIME := 0.22
const RECOVERY_TIME := 0.15
const WALK_LIFT := 6.0

var heading := Vector2.UP
var feet: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var foot_angles: Array[float] = [0.0, 0.0]
var lift: Array[float] = [0.0, 0.0]
var swing := -1
var recovery := false
var progress := 0.0

var _ready := false
var _last_root := Vector2.ZERO
var _elapsed := 0.0
var _duration := 0.0
var _swing_from := Vector2.ZERO
var _swing_to := Vector2.ZERO
var _angle_from := 0.0
var _angle_to := 0.0
var _lift_from := 0.0
var _planned_heading := Vector2.UP


func advance(root: Vector2, movement: Vector2, facing: Vector2, delta: float) -> void:
	if not _ready or root.distance_squared_to(_last_root + movement) > 16.0:
		_reset(root, facing)
	_last_root = root
	var speed := movement.length() / delta
	var walking := speed > 4.0
	var direction := movement.normalized() if walking else facing
	heading = heading.rotated(heading.angle_to(direction) * minf(1.0, 16.0 * delta))

	if swing < 0:
		if walking:
			var first := 0 if (feet[0] - feet[1]).dot(direction) <= 0.0 else 1
			_begin_walk(first, root, direction, speed, FIRST_STEP_TIME)
		else:
			_recover_lagging_foot(root)
	elif walking and recovery:
		_begin_walk(swing, root, direction, speed, FIRST_STEP_TIME)
	elif not walking and not recovery:
		_begin_recovery(swing, root)
	elif walking and _planned_heading.dot(direction) < 0.997:
		# Allow a turn to redirect the moving foot. The weight-bearing foot remains in place.
		var remaining := maxf(0.0, _duration - _elapsed)
		var redirected := _step_target(root, swing, direction, speed, remaining)
		_swing_to = _swing_to.move_toward(redirected, (1.0 - progress) * 108.0 * delta)
		_angle_to = lerp_angle(_angle_to, direction.angle() + PI / 2.0, minf(1.0, 9.0 * delta))

	if swing < 0:
		return
	_elapsed = minf(_elapsed + delta, _duration)
	progress = _elapsed / _duration
	var ease := smoothstep(0.0, 1.0, progress)
	feet[swing] = _swing_from.lerp(_swing_to, ease)
	foot_angles[swing] = lerp_angle(_angle_from, _angle_to, ease)
	var crest := 1.2 if recovery else WALK_LIFT
	lift[swing] = _lift_from * (1.0 - ease) + sin(progress * PI) * crest

	if progress < 1.0:
		return
	lift[swing] = 0.0
	var landed := swing
	swing = -1
	if walking:
		_begin_walk(1 - landed, root, direction, speed, WALK_STEP_TIME)
	else:
		_recover_lagging_foot(root)


func _reset(root: Vector2, facing: Vector2) -> void:
	heading = facing
	for leg in 2:
		feet[leg] = _stance(root, leg, heading)
		foot_angles[leg] = heading.angle() + PI / 2.0
		lift[leg] = 0.0
	swing = -1
	recovery = false
	progress = 0.0
	_ready = true


func _begin_walk(leg: int, root: Vector2, direction: Vector2, speed: float, time: float) -> void:
	_planned_heading = direction
	var duration := time * lerpf(1.30, 1.0, clampf(speed / 78.0, 0.0, 1.0))
	_begin(leg, _step_target(root, leg, direction, speed, duration), direction, duration, false)


func _begin_recovery(leg: int, root: Vector2) -> void:
	_begin(leg, _stance(root, leg, heading), heading, RECOVERY_TIME, true)


func _recover_lagging_foot(root: Vector2) -> void:
	var left := feet[0].distance_squared_to(_stance(root, 0, heading))
	var right := feet[1].distance_squared_to(_stance(root, 1, heading))
	if maxf(left, right) > 30.25:
		_begin_recovery(0 if left > right else 1, root)
	else:
		recovery = false


func _begin(leg: int, target: Vector2, direction: Vector2, time: float, settling: bool) -> void:
	swing = leg
	recovery = settling
	_swing_from = feet[leg]
	_swing_to = target
	_lift_from = lift[leg]
	_angle_from = foot_angles[leg]
	_angle_to = direction.angle() + PI / 2.0
	_elapsed = 0.0
	_duration = time
	progress = 0.0


func _step_target(root: Vector2, leg: int, direction: Vector2, speed: float, time: float) -> Vector2:
	var lead := clampf(speed * 0.14, 3.0, 17.0)
	return _stance(root + direction * (speed * time + lead), leg, direction)


func _stance(root: Vector2, leg: int, direction: Vector2) -> Vector2:
	var lateral := Vector2(-direction.y, direction.x)
	return root + lateral * (-STANCE_WIDTH if leg == 0 else STANCE_WIDTH)
