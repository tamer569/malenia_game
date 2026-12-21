extends Node

# Автоматическая настройка всех клавиш (клавиатура + мышь + геймпад),
# чтобы проект работал сразу в Godot 4.2, 4.3, 4.4 и 4.5 без ручной настройки InputMap.

func _enter_tree() -> void:
	_add_key("move_forward", KEY_W)
	_add_key("move_forward", KEY_UP)
	_add_joy_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)

	_add_key("move_back", KEY_S)
	_add_key("move_back", KEY_DOWN)
	_add_joy_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)

	_add_key("move_left", KEY_A)
	_add_key("move_left", KEY_LEFT)
	_add_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0)

	_add_key("move_right", KEY_D)
	_add_key("move_right", KEY_RIGHT)
	_add_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0)

	_add_key("dodge", KEY_SPACE)
	_add_joy_btn("dodge", JOY_BUTTON_B)

	_add_key("sprint", KEY_SHIFT)
	_add_joy_btn("sprint", JOY_BUTTON_B)

	_add_mouse("light_attack", MOUSE_BUTTON_LEFT)
	_add_joy_btn("light_attack", JOY_BUTTON_RIGHT_SHOULDER)

	_add_mouse("heavy_attack", MOUSE_BUTTON_RIGHT)
	_add_key("heavy_attack", KEY_E)
	_add_joy_axis("heavy_attack", JOY_AXIS_TRIGGER_RIGHT, 1.0)

	_add_key("parry", KEY_F)
	_add_joy_btn("parry", JOY_BUTTON_LEFT_SHOULDER)

	_add_key("heal", KEY_R)
	_add_joy_btn("heal", JOY_BUTTON_X)

	_add_key("lock_on", KEY_Q)
	_add_mouse("lock_on", MOUSE_BUTTON_MIDDLE)
	_add_joy_btn("lock_on", JOY_BUTTON_RIGHT_STICK)

	_add_key("cycle_graphics", KEY_F1)
	_add_key("toggle_help", KEY_H)
	_add_key("toggle_calibration", KEY_F3)
	_add_key("restart_fight", KEY_ENTER)

func _ensure_action(action_name: String) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)

func _add_key(action_name: String, keycode: Key) -> void:
	_ensure_action(action_name)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action_name, ev)

func _add_mouse(action_name: String, button: MouseButton) -> void:
	_ensure_action(action_name)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action_name, ev)

func _add_joy_btn(action_name: String, btn: JoyButton) -> void:
	_ensure_action(action_name)
	var ev := InputEventJoypadButton.new()
	ev.button_index = btn
	InputMap.action_add_event(action_name, ev)

func _add_joy_axis(action_name: String, axis: JoyAxis, value: float) -> void:
	_ensure_action(action_name)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action_name, ev)
