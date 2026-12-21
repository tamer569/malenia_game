class_name SoulsCamera
extends Node3D

@export var mouse_sensitivity: float = 0.0024
@export var follow_speed: float = 11.0
@export var arm_length: float = 5.4

var player: Node3D
var lock_target: Node3D
var is_locked_on: bool = false

var _yaw: float = 0.0
var _pitch: float = -0.26
var _shake_strength: float = 0.0
var _spring_arm: SpringArm3D
var _camera: Camera3D

func _ready() -> void:
	_spring_arm = SpringArm3D.new()
	_spring_arm.spring_length = arm_length
	_spring_arm.collision_mask = 1
	_spring_arm.margin = 0.35
	add_child(_spring_arm)

	_camera = Camera3D.new()
	_camera.fov = 58.0
	_camera.near = 0.1
	_camera.far = 220.0
	_spring_arm.add_child(_camera)
	_camera.current = true

func get_camera() -> Camera3D:
	return _camera

func add_shake(amount: float) -> void:
	_shake_strength = max(_shake_strength, amount)

func toggle_lock_on(target: Node3D) -> void:
	if is_locked_on:
		is_locked_on = false
		lock_target = null
	elif target != null and is_instance_valid(target):
		is_locked_on = true
		lock_target = target

func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion and not is_locked_on:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * mouse_sensitivity
		_pitch = clamp(_pitch - mm.relative.y * mouse_sensitivity, -0.85, 0.62)

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return

	# Поворот правым стиком геймпада
	if not is_locked_on:
		var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
		var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if abs(rx) > 0.15:
			_yaw -= rx * 2.4 * delta
		if abs(ry) > 0.15:
			_pitch = clamp(_pitch - ry * 1.9 * delta, -0.85, 0.62)

	var anchor := player.global_position + Vector3(0.0, 1.65, 0.0)
	global_position = global_position.lerp(anchor, clamp(follow_speed * delta, 0.0, 1.0))

	if is_locked_on and lock_target != null and is_instance_valid(lock_target):
		var to_boss := (lock_target.global_position + Vector3(0.0, 1.45, 0.0)) - global_position
		var desired_yaw := atan2(-to_boss.x, -to_boss.z)
		var flat_dist := Vector2(to_boss.x, to_boss.z).length()
		var desired_pitch := clamp(atan2(to_boss.y, max(flat_dist, 1.0)) - 0.18, -0.58, 0.25)
		_yaw = lerp_angle(_yaw, desired_yaw, clamp(9.5 * delta, 0.0, 1.0))
		_pitch = lerpf(_pitch, desired_pitch, clamp(7.5 * delta, 0.0, 1.0))

	rotation = Vector3(_pitch, _yaw, 0.0)

	# Кинематографичная тряска камеры
	if _shake_strength > 0.001:
		_camera.h_offset = randf_range(-_shake_strength, _shake_strength)
		_camera.v_offset = randf_range(-_shake_strength, _shake_strength)
		_shake_strength = lerpf(_shake_strength, 0.0, clamp(10.0 * delta, 0.0, 1.0))
	else:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0

func get_flat_forward() -> Vector3:
	var f := -global_transform.basis.z
	f.y = 0.0
	return f.normalized()

func get_flat_right() -> Vector3:
	var r := global_transform.basis.x
	r.y = 0.0
	return r.normalized()
