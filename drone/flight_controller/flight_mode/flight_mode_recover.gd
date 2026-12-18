class_name FlightModeRecover
extends FlightMode
## Takes over when a stabilized mode tilts too much, usually from hitting something. It levels the
## drone with all the strength of the motors, and then the pilot gets it back (see
## FlightController._physics_process()).


## Turning speed it asks for, per radian of tilt (1/s), and its limit (rad/s)
const LEVEL_GAIN := 8.0
const MAX_RATE := 12.0
## Below this tilt and this turning speed it is level again
const LEVEL_ANGLE := deg_to_rad(15.0)
const LEVEL_RATE := 2.0
## Tilted more than this the motors only turn it: the thrust would carry it sideways
const THRUST_ANGLE := deg_to_rad(30.0)
## Leaning on a wall, the motors themselves press it there and it cannot turn. If it is not level
## after TRY_SECONDS they rest for REST_SECONDS: it slips off and tries again.
const TRY_SECONDS := 0.5
const REST_SECONDS := 0.2

var pid_pitch_speed: PID = null
var pid_roll_speed: PID = null
var pid_yaw: PID = null
var pid_speed_vertical: PID = null

## How long it has been trying (s)
var elapsed := 0.0
var _acro := false
var _away := Vector3.ZERO


func _init() -> void:
	type = Type.RECOVER


func _to_string() -> String:
	return "RECOVER"


func start() -> void:
	elapsed = 0.0
	_acro = false
	_away = Vector3.ZERO
	# What is left of the last time they were used
	pid_pitch_speed.reset_integral()
	pid_roll_speed.reset_integral()


func start_acro(normal: Vector3) -> void:
	_acro = true
	if absf(normal.y) < 0.45:
		_away = normal.slide(Vector3.UP).normalized()
	pid_speed_vertical.reset()
	pid_speed_vertical.reset_integral(0.32)


func get_tilt() -> float:
	return flight_state.basis.y.angle_to(Vector3.UP)


func is_level() -> bool:
	var turning := Vector2(flight_state.angular_velocity.x, flight_state.angular_velocity.z)
	if _acro:
		return _away.is_zero_approx() and get_tilt() < deg_to_rad(4.0) and turning.length() < 0.6
	return get_tilt() < LEVEL_ANGLE and turning.length() < LEVEL_RATE


func _get_command(_input: FlightCommand) -> FlightCommand:
	var flight_command := output
	flight_command.power = 0.0
	flight_command.pitch = 0.0
	flight_command.roll = 0.0
	flight_command.yaw = 0.0
	var ang_vel := flight_state.angular_velocity
	elapsed += dt
	if not _acro and fmod(elapsed, TRY_SECONDS + REST_SECONDS) > TRY_SECONDS:
		return flight_command

	# The shortest way back, in the drone's axes: around the line at right angles to both "up"s
	if flight_state.velocity.dot(_away) > 0.95 or elapsed > 0.75:
		_away = Vector3.ZERO
	var up := (Vector3.UP + _away * 0.38).normalized() * flight_state.basis
	var axis := Vector3.UP.cross(up)
	axis = axis.normalized() if axis.length() > 0.001 else Vector3.RIGHT
	var rate := axis * minf(Vector3.UP.angle_to(up) * LEVEL_GAIN, 10.0 if _acro else MAX_RATE)

	pid_pitch_speed.target = rate.x
	flight_command.pitch = pid_pitch_speed.get_output(ang_vel.x, dt)
	pid_roll_speed.target = -rate.z
	flight_command.roll = pid_roll_speed.get_output(-ang_vel.z, dt)
	pid_yaw.target = 0.0
	flight_command.yaw = pid_yaw.get_output(ang_vel.y, dt)

	if get_tilt() < THRUST_ANGLE:
		pid_speed_vertical.target = 0.0
		flight_command.power = pid_speed_vertical.get_output(flight_state.velocity.y, dt)
	return flight_command
