extends Node
class_name RadioController


signal reset_requested
signal mode_changed
signal arm_input
signal disarm_input


@export var target_path: NodePath = ^""
var target: Drone = null

## Switches that hold a mode while they are on, the first one that is on wins. With all of
## them off the drone is back in Acro, like the mode switch of a real radio.
const MODE_SWITCHES: Dictionary[StringName, FlightMode.Type] = {
	&"mode_cine": FlightMode.Type.CINE,
	&"mode_position": FlightMode.Type.TRACK,
	&"mode_speed": FlightMode.Type.SPEED,
	&"mode_horizon": FlightMode.Type.HORIZON,
	# This project's Horizon implements a bounded angle controller.
	&"mode_angle": FlightMode.Type.HORIZON,
}

var input := FlightCommand.new()
## The keyboard can serve as a radio while actually looking through the local FPV.
var keyboard_fpv := false :
	set(on):
		if keyboard_fpv and not on:
			_hand_over_keyboard()
		keyboard_fpv = on
var _keys := Vector3.ZERO
var _key_power := 0.5
var _throttle_held := false

var axis_bindings: Array[ControllerAction] = []


func _ready() -> void:
	target = get_node(target_path)

	var action_list := Controls.action_list
	for controller_action in action_list:
		if controller_action.type == ControllerAction.Type.AXIS:
			axis_bindings.append(controller_action)

	var _discard := reset_requested.connect(target._on_reset)
	_discard = mode_changed.connect(target.flight_controller._on_cycle_flight_modes)
	_discard = arm_input.connect(target.flight_controller._on_arm_input)
	_discard = disarm_input.connect(target.flight_controller._on_disarm_input)


func _unhandled_input(event: InputEvent) -> void:
	# Axis bindings are turned into actions first, so they stay in step with the sticks
	if event is InputEventJoypadMotion:
		var controller_action: ControllerAction = null
		for i in axis_bindings.size():
			if event.axis == axis_bindings[i].axis:
				controller_action = axis_bindings[i]
				var action: String = controller_action.action_name
				var bound_low: float = controller_action.axis_min
				var bound_high: float = controller_action.axis_max
				var axis_value: float = event.axis_value
				if !Input.is_action_pressed(action) and axis_value >= bound_low and axis_value <= bound_high:
					Input.parse_input_event(simulate_action_event(action, true))
				elif Input.is_action_pressed(action) and (axis_value < bound_low or axis_value > bound_high):
					Input.parse_input_event(simulate_action_event(action, false))
	elif target.stowed:
		# In the pilot's hands or recharging: it cannot be armed, given up or change mode
		return
	# The event, not `Input.is_action_just_pressed()`: a switch of the radio left on counts as a
	# button held down, and with it the action never becomes "just pressed" from the keyboard
	elif event.is_action_pressed("respawn"):
		reset_requested.emit()
	elif event.is_action_pressed("cycle_flight_modes"):
		mode_changed.emit()
	elif _mode_switch(event):
		pass
	elif event.is_action_pressed("toggle_arm"):
		if target.flight_controller.state_armed == false:
			arm_input.emit()
		else:
			disarm_input.emit()
	elif event.is_action_pressed("arm"):
		arm_input.emit()
	elif event.is_action_released("arm"):
		disarm_input.emit()


func _physics_process(delta: float) -> void:
	read_input()
	_read_keyboard(delta)

	if target is Drone:
		target.flight_controller.input = input
		target.flight_controller.hold_altitude(Input.is_action_pressed(&"altitude_hold"))


func read_input() -> void:
	var power := (Controls.get_channel(&"throttle") + 1) / 2
	# The pitch stick up is negative pitch: nose down
	var pitch := -Controls.get_channel(&"pitch")
	var roll := Controls.get_channel(&"roll")
	var yaw := Controls.get_channel(&"yaw")
	input.power = power
	input.yaw = yaw
	input.roll = roll
	input.pitch = pitch


## Follows a mode switch that was moved. Returns whether the event was one of them.
## The mode only depends on where the switches are, not on the order they were moved in.
func _mode_switch(event: InputEvent) -> bool:
	for moved: StringName in MODE_SWITCHES:
		var on := event.is_action_pressed(moved)
		if not on and not event.is_action_released(moved):
			continue
		var mode := FlightMode.Type.ACRO
		for action: StringName in MODE_SWITCHES:
			var held := on if action == moved else Input.is_action_pressed(action)
			if held:
				mode = MODE_SWITCHES[action]
				break
		target.flight_controller.select_mode(mode)
		return true
	return false


func _keyboard_is_radio() -> bool:
	return Controls.flight_device < 0 and Input.get_connected_joypads().is_empty()


## Leaving the FPV gives the keys back to the player and the throttle rests at half. In Acro
## and Horizon that is power, and the drone would climb away with nobody flying it. Position
## reads the same sticks as "stay here".
func _hand_over_keyboard() -> void:
	if target == null or not _keyboard_is_radio() or not target.is_flying():
		return
	var controller := target.flight_controller
	if controller.flight_mode_idx in [FlightMode.Type.ACRO, FlightMode.Type.HORIZON]:
		controller.select_mode(FlightMode.Type.TRACK)


func _read_keyboard(delta: float) -> void:
	if not keyboard_fpv or not _keyboard_is_radio():
		_keys = Vector3.ZERO
		_throttle_held = false
		_key_power = input.power
		return
	# Lowering throttle must reach zero to arm. The other three axes have a short
	# ramp so taps can make fine corrections without limiting a sustained roll.
	var throttle := _axis(KEY_W, KEY_S)
	var acro := target.is_flying() and target.flight_controller.flight_mode is FlightModeAcro
	# Sólo para teclas en Acro armado. Una pulsación corta dosifica el empuje.
	# Las emisoras conservan su curva calibrada y para armar S sigue siendo cero.
	if acro and (throttle != 0.0 or _throttle_held):
		var wanted := (1.0 + throttle) * 0.5 if throttle != 0.0 else input.power
		_key_power = move_toward(_key_power, wanted, (5.0 if wanted > _key_power else 8.0) * delta)
		_throttle_held = throttle != 0.0 or not is_equal_approx(_key_power, wanted)
		input.power = _key_power
	else:
		if throttle != 0.0:
			input.power = (1.0 + throttle) * 0.5
		_key_power = input.power
		_throttle_held = false
	var sticks := Vector3(_axis(KEY_DOWN, KEY_UP), _axis(KEY_D, KEY_A), _axis(KEY_RIGHT, KEY_LEFT))
	for axis in 3:
		var reversing := acro and _keys[axis] * sticks[axis] < 0.0
		var rate := 18.0 if reversing else (10.0 if sticks[axis] else 16.0)
		_keys[axis] = move_toward(_keys[axis], sticks[axis], delta * rate)
	input.pitch = clampf(input.pitch + _keys.x, -1.0, 1.0)
	input.yaw = clampf(input.yaw + _keys.y, -1.0, 1.0)
	input.roll = clampf(input.roll + _keys.z, -1.0, 1.0)


func _axis(positive: Key, negative: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))


func simulate_action_event(action_name: String, action_pressed: bool) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action_name
	event.pressed = action_pressed
	return event
