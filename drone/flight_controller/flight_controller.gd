class_name FlightController
extends Node3D


signal armed(mode: FlightMode)
signal disarmed
signal arm_failed(reason: ArmFail)
signal flight_mode_changed(mode: FlightMode)

enum Controller {ROLL, PITCH, HOLD_ROLL, HOLD_PITCH, YAW_SPEED, ROLL_SPEED, PITCH_SPEED,
		VERTICAL_SPEED, FORWARD_SPEED, LATERAL_SPEED, LAUNCH}
enum ArmFail {THROTTLE_HIGH, CRASH_RECOVERY_MODE}

## The stabilized modes ask for up to 35° on each axis, 48° with both. Past this it was not them.
const MAX_TILT := deg_to_rad(55.0)
## If the recovery takes longer than this it is stuck, upside down on the ground for example
const RECOVERY_LIMIT := 2.0

var pid_roll_p := 50.0
var pid_roll_i := 30.0
var pid_roll_d := 30.0
var pid_pitch_p := 50.0
var pid_pitch_i := 30.0
var pid_pitch_d := 30.0
var pid_yaw_p := 70.0
var pid_yaw_i := 90.0
var pid_yaw_d := 40.0

var time := 0.0
var dt := 0.0
var pos := Vector3(0, 0, 0)
var angles := Vector3(0, 0, 0)
var lin_vel := Vector3(0, 0, 0)
var local_vel := Vector3(0, 0, 0)
var ang_vel := Vector3(0, 0, 0)
var basis_curr := Basis()
var flight_state := FlightState.new()

var motors: Array[Motor] = []
var input := FlightCommand.new()
var _sticks := FlightCommand.new()
var _pwm: Array[float] = [0.0, 0.0, 0.0, 0.0]

var control_profile: ControlProfile = null

var state_armed := false :
	set(arm):
		state_armed = arm
		for motor in motors:
			motor.powered = state_armed
		if state_armed:
			armed.emit(flight_mode)
		else:
			disarmed.emit()

var pid_controllers: Array[PID] = []

var flight_mode: FlightMode = null
var flight_modes: Array[FlightMode] = []
var flight_mode_idx := 0
var _locked_height := NAN
var _pressed_time := 0.0

var pid_scale_p := 0.004
var pid_scale_i := 0.002
var pid_scale_d := 0.0002


func _ready() -> void:
	setup_pids()
	setup_flight_modes()

	var _discard := flight_mode_changed.connect(get_parent()._on_flight_mode_changed)
	_start_mode.call_deferred()


func _start_mode() -> void:
	change_flight_mode(flight_mode_idx)


## Start on a real contact, never just because the quad is inverted.
func check_acro_contact(normal: Vector3, delta: float) -> bool:
	if not state_armed or not flight_mode is FlightModeAcro or normal.is_zero_approx():
		_pressed_time = 0.0
		return false
	_pressed_time += delta
	if _pressed_time < 0.016:
		return false
	_pressed_time = 0.0
	change_flight_mode(FlightMode.Type.RECOVER)
	var recovery := flight_mode as FlightModeRecover
	recovery.start_acro(normal)
	return true


func _physics_process(_delta: float) -> void:
	if state_armed and (flight_mode is FlightModeHorizon or flight_mode is FlightModeSpeed \
			or flight_mode is FlightModeTrack) and not is_flight_safe():
		change_flight_mode(FlightMode.Type.RECOVER)
	elif state_armed and flight_mode is FlightModeRecover:
		var recovery := flight_mode as FlightModeRecover
		if recovery.is_level():
			change_flight_mode(flight_mode_idx)
		elif recovery.elapsed > RECOVERY_LIMIT:
			_on_disarm_input()
	elif not state_armed and flight_mode is FlightModeRecover:
		# Recovery only makes sense in flight. A drone disarmed while still tilted used to
		# stay in recovery mode forever, which refuses to arm until a respawn.
		change_flight_mode(flight_mode_idx)
	elif flight_mode is FlightModeLaunch and (angles.x < deg_to_rad(-80) or angles.x > deg_to_rad(10)):
		_on_disarm_input()


func set_control_profile(profile: ControlProfile) -> void:
	control_profile = profile
	for mode in flight_modes:
		mode.control_profile = control_profile


func setup_pids() -> void:
	for _i in Controller.size():
		pid_controllers.append(PID.new())

	pid_controllers[Controller.VERTICAL_SPEED].set_coefficients(
			200 * pid_scale_p, 600 * pid_scale_i, 200 * pid_scale_d)
	pid_controllers[Controller.VERTICAL_SPEED].set_clamp_limits(0.1, 1)
	pid_controllers[Controller.ROLL].set_coefficients(
			50 * pid_scale_p, 30 * pid_scale_i, 120 * pid_scale_d)
	pid_controllers[Controller.ROLL].set_clamp_limits(-0.025, 0.025)
	pid_controllers[Controller.PITCH].set_coefficients(
			50 * pid_scale_p, 30 * pid_scale_i, 120 * pid_scale_d)
	pid_controllers[Controller.PITCH].set_clamp_limits(-0.025, 0.025)

	# The same for position mode, but it can use more strength: with the one above it cannot
	# straighten up when it leans on a wall
	for controller: Controller in [Controller.HOLD_ROLL, Controller.HOLD_PITCH]:
		pid_controllers[controller].set_coefficients(
				50 * pid_scale_p, 30 * pid_scale_i, 120 * pid_scale_d)
		pid_controllers[controller].set_clamp_limits(-0.1, 0.1)

	# Clamp limits for speed controllers are equal to the maximum pitch/roll angle
	var max_angle := deg_to_rad(35)
	pid_controllers[Controller.FORWARD_SPEED].set_coefficients(
			50 * pid_scale_p, 50 * pid_scale_i, 1 * pid_scale_d)
	pid_controllers[Controller.FORWARD_SPEED].set_clamp_limits(-max_angle, max_angle)
	pid_controllers[Controller.LATERAL_SPEED].set_coefficients(
			50 * pid_scale_p, 50 * pid_scale_i, 1 * pid_scale_d)
	pid_controllers[Controller.LATERAL_SPEED].set_clamp_limits(-max_angle, max_angle)

	pid_controllers[Controller.YAW_SPEED].set_coefficients(
			pid_scale_p * pid_yaw_p, pid_scale_i * pid_yaw_i, pid_scale_d * pid_yaw_d)
	pid_controllers[Controller.YAW_SPEED].set_clamp_limits(-0.25, 0.25)
	pid_controllers[Controller.ROLL_SPEED].set_coefficients(
			pid_scale_p * pid_roll_p, pid_scale_i * pid_roll_i, pid_scale_d * pid_roll_d)
	pid_controllers[Controller.ROLL_SPEED].set_clamp_limits(-0.25, 0.25)
	pid_controllers[Controller.PITCH_SPEED].set_coefficients(
			pid_scale_p * pid_pitch_p, pid_scale_i * pid_pitch_i, pid_scale_d * pid_pitch_d)
	pid_controllers[Controller.PITCH_SPEED].set_clamp_limits(-0.25, 0.25)

	pid_controllers[Controller.LAUNCH].set_coefficients(
			300 * pid_scale_p, 30 * pid_scale_i, 500 * pid_scale_d)
	pid_controllers[Controller.LAUNCH].set_clamp_limits(-0.5, 0)


func setup_flight_modes() -> void:
	var flight_mode_acro := FlightModeAcro.new()
	flight_mode_acro.pid_pitch = pid_controllers[Controller.PITCH_SPEED]
	flight_mode_acro.pid_roll = pid_controllers[Controller.ROLL_SPEED]
	flight_mode_acro.pid_yaw = pid_controllers[Controller.YAW_SPEED]
	flight_modes.append(flight_mode_acro)
	var flight_mode_horizon := FlightModeHorizon.new()
	flight_mode_horizon.pid_pitch = pid_controllers[Controller.PITCH]
	flight_mode_horizon.pid_roll = pid_controllers[Controller.ROLL]
	flight_mode_horizon.pid_yaw = pid_controllers[Controller.YAW_SPEED]
	flight_modes.append(flight_mode_horizon)
	flight_modes.append(_create_speed_mode(Controller.PITCH, Controller.ROLL))
	for cinematic: bool in [false, true]:
		var mode := FlightModeTrack.new(cinematic)
		mode.speed_mode = _create_speed_mode(Controller.HOLD_PITCH, Controller.HOLD_ROLL)
		flight_modes.append(mode)
	var flight_mode_launch := FlightModeLaunch.new()
	flight_mode_launch.pid_launch = pid_controllers[Controller.LAUNCH]
	flight_modes.append(flight_mode_launch)
	var flight_mode_turtle := FlightModeTurtle.new()
	flight_modes.append(flight_mode_turtle)
	var flight_mode_recover := FlightModeRecover.new()
	flight_mode_recover.pid_pitch_speed = pid_controllers[Controller.PITCH_SPEED]
	flight_mode_recover.pid_roll_speed = pid_controllers[Controller.ROLL_SPEED]
	flight_mode_recover.pid_yaw = pid_controllers[Controller.YAW_SPEED]
	flight_mode_recover.pid_speed_vertical = pid_controllers[Controller.VERTICAL_SPEED]
	flight_modes.append(flight_mode_recover)

	for mode in flight_modes:
		mode.control_profile = control_profile
		mode.flight_state = flight_state


func _create_speed_mode(pitch: Controller, roll: Controller) -> FlightModeSpeed:
	var mode := FlightModeSpeed.new()
	mode.flight_state = flight_state
	mode.pid_pitch = pid_controllers[pitch]
	mode.pid_roll = pid_controllers[roll]
	mode.pid_yaw = pid_controllers[Controller.YAW_SPEED]
	mode.pid_speed_forward = pid_controllers[Controller.FORWARD_SPEED]
	mode.pid_speed_side = pid_controllers[Controller.LATERAL_SPEED]
	mode.pid_speed_vertical = pid_controllers[Controller.VERTICAL_SPEED]
	return mode


func _on_arm_input() -> void:
	if state_armed:
		return
	if input.power <= 0.01 and not flight_mode is FlightModeRecover:
		if Input.is_action_pressed("mode_turtle"):
			change_flight_mode(FlightMode.Type.TURTLE)
		elif Input.is_action_pressed("mode_launch"):
			change_flight_mode(FlightMode.Type.LAUNCH)
		for controller in pid_controllers:
			controller.disabled = false
		flight_mode.start()
		(get_parent() as RigidBody3D).sleeping = false
		state_armed = true
	else:
		if input.power > 0.01:
			arm_failed.emit(ArmFail.THROTTLE_HIGH)
		elif flight_mode is FlightModeRecover:
			arm_failed.emit(ArmFail.CRASH_RECOVERY_MODE)


func _on_disarm_input() -> void:
	_pressed_time = 0.0
	_locked_height = NAN
	state_armed = false
	if flight_mode is FlightModeTurtle or flight_mode is FlightModeLaunch or flight_mode is FlightModeRecover:
		# Back to the mode the pilot had selected before the special mode kicked in
		change_flight_mode(flight_mode_idx)
	for controller in pid_controllers:
		controller.disabled = true
		controller.reset()


## Velocities come directly from the rigid body, including the impulse of a collision.
## Differencing world positions at the inner loop rate loses precision away from the origin.
func integrate_loop(delta: float, at: Vector3, attitude: Basis, velocity: Vector3, body_rates: Vector3) -> void:
	dt = delta
	time += dt
	_sample(at, attitude, velocity, body_rates)
	if state_armed:
		update_control(dt)


func _sample(at: Vector3, attitude: Basis, velocity: Vector3, body_rates: Vector3) -> void:
	pos = at
	basis_curr = attitude
	angles = attitude.get_euler()
	lin_vel = velocity
	local_vel = velocity * attitude
	ang_vel = body_rates
	flight_state.position = pos
	flight_state.orientation = angles
	flight_state.basis = attitude
	flight_state.velocity = velocity
	flight_state.angular_velocity = body_rates


## A switch may choose a normal mode. Launch and Turtle keep the motors until disarmed.
func select_mode(mode: FlightMode.Type) -> void:
	if mode > FlightMode.Type.CINE or flight_mode is FlightModeTurtle or flight_mode is FlightModeLaunch:
		return
	if flight_mode_idx != mode:
		change_flight_mode(mode)


func change_flight_mode(mode_idx: int) -> void:
	if mode_idx <= FlightMode.Type.CINE:
		flight_mode_idx = mode_idx
	_locked_height = NAN
	# Never re-use a stale gyro sample when changing the meaning of the sticks.
	for controller in pid_controllers:
		if controller != pid_controllers[Controller.VERTICAL_SPEED]:
			controller.reset()
	flight_mode = flight_modes[mode_idx]
	flight_mode.start()
	flight_mode_changed.emit(flight_mode)


func _on_cycle_flight_modes() -> void:
	var next := (flight_mode_idx + 1) % (FlightMode.Type.CINE + 1)
	select_mode(next as FlightMode.Type)


## Hold the current altitude while the radio switch is on. Position already holds it,
## Acro keeps manual throttle in open flight.
func hold_altitude(active: bool) -> void:
	if not active or not state_armed or not (flight_mode is FlightModeHorizon or flight_mode is FlightModeSpeed):
		_locked_height = NAN
	elif is_nan(_locked_height):
		_locked_height = flight_state.position.y
		if flight_mode is FlightModeHorizon:
			var vertical := pid_controllers[Controller.VERTICAL_SPEED]
			vertical.reset()
			vertical.reset_integral(input.power)


func is_flight_safe() -> bool:
	return basis_curr.y.angle_to(Vector3.UP) <= MAX_TILT


func set_motors(motor_array: Array) -> void:
	motors = motor_array


func update_control(delta: float) -> void:
	dt = delta
	flight_mode.update_loop_dt(dt)
	var motor_control := update_command()
	var power := motor_control.power
	var yaw := motor_control.yaw
	var roll := motor_control.roll
	var pitch := motor_control.pitch
	var motor_pwm := _pwm
	motor_pwm[0] = power + yaw + roll + pitch
	motor_pwm[1] = power - yaw - roll + pitch
	motor_pwm[2] = power + yaw - roll - pitch
	motor_pwm[3] = power - yaw + roll - pitch

	# Air Mode
	var pwm_min := motor_pwm.min() as float
	var pwm_max := motor_pwm.max() as float
	var idle_pwm := motors[0].MIN_POWER / 100.0 as float
	# Scale PWM to range [idle, 1] as needed
	if pwm_max - pwm_min > 1 - idle_pwm:
		var pwm_mid := (pwm_min + pwm_max) / 2.0
		for i in 4:
			motor_pwm[i] = pwm_mid + (motor_pwm[i] - pwm_mid) * (1 - idle_pwm) / (pwm_max - pwm_min)
	pwm_min = motor_pwm.min()
	pwm_max = motor_pwm.max()
	var offset := 0.0
	if pwm_min < idle_pwm:
		offset = idle_pwm - pwm_min
	if pwm_max > 1:
		offset = 1 - pwm_max
	for i in 4:
		motor_pwm[i] += offset

	if flight_mode is FlightModeTurtle:
		motor_pwm = [0.0, 0.0, 0.0, 0.0]
		if absf(roll) > absf(pitch):
			if absf(roll) > 0.2:
				if roll > 0:
					motor_pwm[1] = -roll
					motor_pwm[2] = -roll
				else:
					motor_pwm[0] = roll
					motor_pwm[3] = roll
		else:
			if absf(pitch) > 0.2:
				if pitch > 0:
					motor_pwm[2] = -pitch
					motor_pwm[3] = -pitch
				else:
					motor_pwm[0] = pitch
					motor_pwm[1] = pitch

	elif flight_mode is FlightModeLaunch:
		motor_pwm = [idle_pwm, idle_pwm, idle_pwm, idle_pwm]
		motor_pwm[2] = clampf(-pitch, idle_pwm, 1)
		motor_pwm[3] = clampf(-pitch, idle_pwm, 1)
		if power > 0.2:
			motor_pwm.fill(power)
			flight_mode_idx = FlightMode.Type.ACRO
			change_flight_mode(flight_mode_idx)

	motors[0].set_pwm(motor_pwm[0])
	motors[1].set_pwm(motor_pwm[1])
	motors[2].set_pwm(motor_pwm[2])
	motors[3].set_pwm(motor_pwm[3])


func update_command() -> FlightCommand:
	var command_input := _sticks
	command_input.power = input.power
	command_input.yaw = control_profile.get_normalized_axis_command(
			ControlProfile.Axis.YAW, input.yaw)
	command_input.roll = control_profile.get_normalized_axis_command(
			ControlProfile.Axis.ROLL, input.roll)
	command_input.pitch = control_profile.get_normalized_axis_command(
			ControlProfile.Axis.PITCH, input.pitch)
	if not is_nan(_locked_height):
		var climb := clampf((_locked_height - flight_state.position.y) * 1.5, -2.5, 2.5)
		if flight_mode is FlightModeSpeed:
			command_input.power = 0.5 + climb / (flight_mode as FlightModeSpeed).max_v_speed
		elif flight_mode is FlightModeHorizon:
			var vertical := pid_controllers[Controller.VERTICAL_SPEED]
			vertical.target = climb
			command_input.power = vertical.get_output(flight_state.velocity.y, dt)
	return flight_mode.get_command(command_input)


func reset() -> void:
	_pressed_time = 0.0
	_locked_height = NAN
	state_armed = false
	if flight_mode is FlightModeTurtle or flight_mode is FlightModeLaunch or flight_mode is FlightModeRecover:
		change_flight_mode(flight_mode_idx)

	flight_state.wall_left = 0.0
	_sample(global_position, global_basis.orthonormalized(), Vector3.ZERO, Vector3.ZERO)

	for controller in pid_controllers:
		controller.reset()

	for motor in motors:
		motor.rpm = 0
