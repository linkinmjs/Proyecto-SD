class_name FlightModeSpeed
extends FlightMode


var pid_pitch: PID = null
var pid_roll: PID = null
var pid_yaw: PID = null
var pid_speed_forward: PID = null
var pid_speed_side: PID = null
var pid_speed_vertical: PID = null

var max_angle := 35.0
var max_h_speed := 10.0
var max_v_speed := 10.0


func _init() -> void:
	type = Type.SPEED


func _to_string() -> String:
	return "SPEED"


func _get_command(input: FlightCommand) -> FlightCommand:
	var velocity := Vector3(input.roll, 0.0, input.pitch).limit_length(1.0) * max_h_speed
	velocity.y = (input.power - 0.5) * max_v_speed
	return fly_at(velocity, input.yaw)


## Where the nose points, level with the ground.
func get_heading() -> Basis:
	return Basis(Vector3.UP, flight_state.orientation.y)


## What it takes to fly at `velocity` (m/s, in the axes of `get_heading()`: x to the right, z
## backwards). `yaw` is the stick, from -1 to 1.
func fly_at(velocity: Vector3, yaw: float) -> FlightCommand:
	var flight_command := output
	var lin_vel := flight_state.velocity
	var angles := flight_state.orientation
	var ang_vel := flight_state.angular_velocity

	pid_speed_vertical.target = velocity.y
	flight_command.power = pid_speed_vertical.get_output(lin_vel.y, dt)

	pid_yaw.target = -yaw * 2
	flight_command.yaw = pid_yaw.get_output(ang_vel.y, dt)

	var bank_limit := deg_to_rad(max_angle)
	var heading := get_heading()
	var flat_vel := lin_vel * heading
	# Give the props room to level after a scrape. Only correct the component into
	# the wall, so a lateral input can still slide along it.
	if flight_state.wall_left > 0.0:
		var normal := flight_state.wall * heading
		velocity += normal * maxf(0.0, 0.9 - velocity.dot(normal))
		pid_speed_side.reset_integral()
		pid_speed_forward.reset_integral()
	pid_speed_side.target = velocity.x
	var roll_change := pid_speed_side.get_output(flat_vel.x, dt)
	pid_roll.target = clampf(roll_change, -bank_limit, bank_limit)
	flight_command.roll = pid_roll.get_output(-angles.z, dt)

	pid_speed_forward.target = velocity.z
	var pitch_change := pid_speed_forward.get_output(flat_vel.z, dt)
	pid_pitch.target = clampf(pitch_change, -bank_limit, bank_limit)
	flight_command.pitch = pid_pitch.get_output(angles.x, dt)

	return flight_command
