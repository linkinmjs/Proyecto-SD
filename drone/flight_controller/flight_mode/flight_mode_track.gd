class_name FlightModeTrack
extends FlightMode
## Position mode: it stays where it is while nobody touches the sticks. They ask for a speed seen
## from the nose, like Speed mode but slower; letting go of them stops the drone and that is the
## point it holds. The height is held separately, with the throttle around the middle.


## Speed with the stick at the end of its travel (m/s)
const MAX_H_SPEED := 5.0
const MAX_V_SPEED := 2.5
## Cine shares position hold, recovery and survey assistance. Commands change,
## never the body's velocity or the pilot's Acro profile.
const CINE_SPEED := 2.2
const CINE_CLIMB := 1.2
const CINE_YAW := 0.38
const CINE_RESPONSE := 8.0
var _pan := 0.0
var _stick := Vector3.ZERO
## The sticks count as released below this. The throttle has more room: the one of a radio does
## not go back to the middle by itself.
const STICK_DEADBAND := 0.01
const THROTTLE_DEADBAND := 0.1
## Slower than this (m/s) it has stopped, and it holds the point where it did
const SETTLED_SPEED := 0.5
## Speed to go back with, per meter it was pushed away (1/s), and its limit (m/s)
const HOLD_GAIN := 1.5
const MAX_HOLD_SPEED := 2.5
## How much harder than Speed mode it brakes: without it, it swings around the point it holds
const HOLD_DAMPING := 1.0

## Does the flying: this mode only decides at what speed
var speed_mode: FlightModeSpeed = null

var _poi := Vector3.ZERO
var _poi_time := 0.0
var _radius := 0.0
var _hold := Vector3.ZERO
var _holding_place := false
var _holding_height := false


func _init(cinematic := false) -> void:
	type = Type.CINE if cinematic else Type.TRACK


func _to_string() -> String:
	return "CINE" if type == Type.CINE else "POSITION"


func start() -> void:
	_stick = Vector3.ZERO
	_pan = 0.0
	_poi_time = 0.0
	_radius = 0.0
	_holding_place = false
	_holding_height = false


func update_loop_dt(delta: float) -> void:
	super(delta)
	speed_mode.update_loop_dt(delta)


## Keep the same point relative to the drone when the room changes coordinates.
func shift_reference(offset: Vector3) -> void:
	_hold += offset
	_poi += offset


## A survey site may offer a point of interest. It expires unless it is still
## visible. The pilot owns the throttle, the direction of travel and the exit.
func offer_center(center: Vector3) -> void:
	_poi = center
	_poi_time = 0.04


func _get_command(input: FlightCommand) -> FlightCommand:
	var axes := Vector3(input.roll, input.power * 2.0 - 1.0, input.pitch)
	var pan := input.yaw
	if type == Type.CINE:
		# Fine movement near neutral. Releasing translation starts braking immediately.
		var t := 1.0 - exp(-CINE_RESPONSE * dt)
		for i in 3:
			var value := axes[i]
			var deadband := THROTTLE_DEADBAND if i == 1 else STICK_DEADBAND
			if absf(value) <= deadband:
				_stick[i] = 0.0
				continue
			var raw := inverse_lerp(deadband, 1.0, absf(value))
			var shaped := signf(value) * lerpf(deadband, 1.0, raw * lerpf(0.55, 1.0, raw * raw))
			_stick[i] = lerpf(_stick[i], shaped, t)
		_pan = lerpf(_pan, pan * CINE_YAW, t)
		axes = _stick
		pan = _pan
	var velocity := _get_place_velocity(Vector3(axes.x, 0.0, axes.z))
	velocity.y = _get_height_velocity(axes.y)
	_poi_time -= dt
	if _poi_time > 0.0 and absf(axes.x) > 0.06 and absf(input.pitch) < 0.04 and absf(input.yaw) < 0.04:
		var toward := (_poi - flight_state.position).slide(Vector3.UP)
		var distance := toward.length()
		var heading := speed_mode.get_heading()
		var angle := (-heading.z).signed_angle_to(toward, Vector3.UP)
		if distance > 1.0 and absf(angle) < 0.85:
			if _radius == 0.0:
				_radius = maxf(distance, 2.6)
			# Request centripetal acceleration through the velocity loop. No position
			# snapping: inertia, collisions and stick rates still apply.
			var tangent := toward.normalized().cross(Vector3.UP)
			var speed := axes.x * minf(CINE_SPEED if type == Type.CINE else 4.0, sqrt(2.2 * _radius))
			var actual := tangent.dot(flight_state.velocity)
			var inward := clampf((distance - _radius) * 1.35 + 0.48 * actual * actual / distance, -2.0, 2.5)
			velocity = (tangent * speed + toward.normalized() * inward + Vector3.UP * velocity.y) * heading
			var yaw := clampf(-0.5 * (actual / distance + 3.5 * angle), -1.0, 1.0)
			return speed_mode.fly_at(velocity, yaw)
	_radius = 0.0
	return speed_mode.fly_at(velocity, pan)


func _get_place_velocity(stick: Vector3) -> Vector3:
	if stick.length() > STICK_DEADBAND:
		_holding_place = false
		if type != Type.CINE:
			return stick.limit_length(1.0) * MAX_H_SPEED
		# Ease off the request as momentum takes the drone beyond the selected
		# tracking speed. Leave the full command available for reversing direction.
		var desired := stick.limit_length(1.0) * CINE_SPEED
		var along := flight_state.velocity.dot(speed_mode.get_heading() * desired.normalized())
		return desired.move_toward(Vector3.ZERO, maxf(along - desired.length(), 0.0))
	var pos := flight_state.position
	var drift := Vector3(flight_state.velocity.x, 0.0, flight_state.velocity.z)
	if not _holding_place and drift.length() < SETTLED_SPEED:
		_holding_place = true
		_hold.x = pos.x
		_hold.z = pos.z
	var back := Vector3.ZERO
	if _holding_place:
		back = (Vector3(_hold.x - pos.x, 0.0, _hold.z - pos.z) * HOLD_GAIN).limit_length(MAX_HOLD_SPEED)
	return (back - drift * HOLD_DAMPING) * speed_mode.get_heading()


func _get_height_velocity(stick: float) -> float:
	if absf(stick) > THROTTLE_DEADBAND:
		_holding_height = false
		return signf(stick) * inverse_lerp(THROTTLE_DEADBAND, 1.0, absf(stick)) * (CINE_CLIMB if type == Type.CINE else MAX_V_SPEED)
	if not _holding_height:
		if absf(flight_state.velocity.y) > SETTLED_SPEED:
			return 0.0
		_holding_height = true
		_hold.y = flight_state.position.y
	return clampf((_hold.y - flight_state.position.y) * HOLD_GAIN, -MAX_HOLD_SPEED, MAX_HOLD_SPEED)
