class_name ManeuverDetector
extends Node
## Recognizes freestyle maneuvers from the motion of the drone alone (no stick input), and adds
## them to its feed. A crash clears the feed.
##
## Three independent trackers look at every physics tick:
## - Inversion: from upright to upside down and back. Which axis did each half tells flips,
##   rolls, split-S and Immelmann apart; a back flip that also climbed over the top and came
##   back down is a power loop.
## - Spin: a full turn in yaw while upright.
## - Path: an orbit is a round, closed path with the nose towards its center; a dive is a long
##   drop with the nose down.

signal maneuver_detected(maneuver: Trick)

enum Half {NONE, PITCH_UP, PITCH_DOWN, ROLL_LEFT, ROLL_RIGHT}

## `basis.y.y` above this is upright, below minus this is upside down (about 66° of tilt)
const UPRIGHT := 0.4
## Each half of an inversion must turn at least this much around one axis
const MIN_HALF_TURN := deg_to_rad(70.0)
## Longer than this upside down is inverted flight, not a maneuver
const INVERSION_MAX_TIME := 6.0
const POWER_LOOP_MIN_RISE := 2.5
const POWER_LOOP_MIN_DROP := 1.5
## Height a split-S loses or an Immelmann gains
const HALF_LOOP_MIN_HEIGHT := 2.0

## A flip or a roll dodges bullets and explosions while it turns at least this fast past the
## point where it stops being upright, and for a moment after
const EVADE_MIN_RATE := deg_to_rad(150.0)
const EVADE_GRACE := 0.25

const SPIN_MIN_RATE := deg_to_rad(90.0)
const SPIN_MAX_PAUSE := 0.25
## Pilots let go of the stick a little before the full turn
const SPIN_FULL_TURN := deg_to_rad(345.0)

const ORBIT_FULL_TURN := deg_to_rad(330.0)
const ORBIT_SAMPLE_TIME := 0.1
const ORBIT_MAX_SAMPLES := 400
const ORBIT_MIN_SPEED := 1.5
const ORBIT_MIN_RADIUS := 1.5
const ORBIT_MAX_RADIUS := 40.0
## Width over length of the path (1 = a perfect circle)
const ORBIT_MIN_ROUNDNESS := 0.5
## Average of nose direction · direction to the center (1 = looking right at it)
const ORBIT_MIN_FACING := 0.3

const DIVE_MIN_SPEED := 5.0
const DIVE_MIN_DROP := 10.0
const DIVE_MAX_PAUSE := 0.2

## A velocity change in one tick (m/s) that only a collision can cause: the motors at full
## throttle give about 0.7
const CRASH_DELTA_V := 3.0

@export var drone: Drone
@export var feed: TrickFeed

var _has_previous := false
var _previous_basis := Basis.IDENTITY
var _last_velocity := Vector3.ZERO

# Inversion in progress
var _inverting := false
var _turned := Vector3.ZERO
var _turned_at_lowest := Vector3.ZERO
var _lowest_up := 1.0
var _inversion_time := 0.0
var _start_height := 0.0
var _top_height := 0.0

var _evade_left := 0.0

# Yaw spin in progress
var _spin := 0.0
var _spin_pause := 0.0
var _spin_course_start := 0.0

# Horizontal path: how much the course has turned, and samples of the last seconds
var _course_turn := 0.0
var _last_course := NAN
var _sample_timer := 0.0
var _path: Array[PathSample] = []

# Dive in progress
var _diving := false
var _dive_start := 0.0
var _dive_bottom := 0.0
var _dive_pause := 0.0


class PathSample:
	var position: Vector3
	var course_turn: float
	## Nose direction · the left of the course
	var facing_left: float


func _ready() -> void:
	if drone:
		# The children of the drone are ready before it is
		await drone.ready
		var _discard := drone.flight_controller.disarmed.connect(_on_disarmed)


func _physics_process(delta: float) -> void:
	if drone == null:
		return
	var velocity := drone.linear_velocity
	var mode := drone.flight_controller.flight_mode
	if not drone.flight_controller.state_armed:
		reset()
	elif velocity.distance_to(_last_velocity) > CRASH_DELTA_V:
		reset()
		if feed:
			feed.clear()
	elif mode is FlightModeTurtle or mode is FlightModeRecover:
		reset()
	else:
		track(drone.global_transform.orthonormalized(), velocity, delta)
	_last_velocity = velocity


## Feeds one tick of motion. Separate from `_physics_process` so that any path can be fed.
func track(xform: Transform3D, velocity: Vector3, delta: float) -> void:
	_evade_left = maxf(_evade_left - delta, 0.0)
	if _has_previous:
		var turn := _rotation_vector(_previous_basis.transposed() * xform.basis)
		_track_path(xform, velocity, delta)
		_track_inversion(xform, turn, delta)
		_track_spin(xform, turn.y, delta)
		_track_dive(xform, velocity, delta)
	_previous_basis = xform.basis
	_has_previous = true


## Whether it is in the middle of a flip or a roll: the moment when nothing can hit it.
func is_evading() -> bool:
	return _evade_left > 0.0


## Forgets everything in progress.
func reset() -> void:
	_has_previous = false
	_inverting = false
	_evade_left = 0.0
	_diving = false
	_reset_spin()
	_reset_path()


func _detected(maneuver: Trick) -> void:
	maneuver_detected.emit(maneuver)
	if feed:
		var _entry := feed.add(maneuver)


func _on_disarmed() -> void:
	reset()


## Rotation as axis * angle (radians), in the drone's axes: x nose up, y nose left, z roll left.
static func _rotation_vector(rotation: Basis) -> Vector3:
	var q := rotation.get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var angle := q.get_angle()
	return q.get_axis() * angle if angle > 1e-6 else Vector3.ZERO


# --- Flips, rolls, loops --------------------------------------------------------------------

func _track_inversion(xform: Transform3D, turn: Vector3, delta: float) -> void:
	var up := xform.basis.y.y
	var height := xform.origin.y
	if not _inverting:
		if up < UPRIGHT:
			_inverting = true
			_turned = Vector3.ZERO
			_turned_at_lowest = Vector3.ZERO
			_lowest_up = up
			_inversion_time = 0.0
			_start_height = height
			_top_height = height
		return
	_turned += turn
	_inversion_time += delta
	if Vector2(turn.x, turn.z).length() >= EVADE_MIN_RATE * delta:
		_evade_left = EVADE_GRACE
	_top_height = maxf(_top_height, height)
	if up < _lowest_up:
		_lowest_up = up
		_turned_at_lowest = _turned
	if up >= UPRIGHT:
		_inverting = false
		if _lowest_up < -UPRIGHT and _inversion_time <= INVERSION_MAX_TIME:
			_classify_inversion(height)


func _classify_inversion(end_height: float) -> void:
	# Coming down the far side of a big loop is not a dive
	_diving = false
	var entry := _get_half(_turned_at_lowest)
	var exit := _get_half(_turned - _turned_at_lowest)
	var climbed := end_height - _start_height
	if entry == Half.PITCH_UP and exit == Half.PITCH_UP:
		var is_loop := _top_height - _start_height >= POWER_LOOP_MIN_RISE \
				and _top_height - end_height >= POWER_LOOP_MIN_DROP
		_detected(DroneManeuvers.POWER_LOOP if is_loop else DroneManeuvers.BACK_FLIP)
	elif entry == Half.PITCH_DOWN and exit == Half.PITCH_DOWN:
		_detected(DroneManeuvers.FRONT_FLIP)
	elif entry == exit and entry != Half.NONE:
		_detected(DroneManeuvers.ROLL)
	elif _is_roll(entry) and exit == Half.PITCH_UP and climbed <= -HALF_LOOP_MIN_HEIGHT:
		_detected(DroneManeuvers.SPLIT_S)
	elif entry == Half.PITCH_UP and _is_roll(exit) and climbed >= HALF_LOOP_MIN_HEIGHT:
		_detected(DroneManeuvers.IMMELMANN)


static func _get_half(turned: Vector3) -> Half:
	if maxf(absf(turned.x), absf(turned.z)) < MIN_HALF_TURN:
		return Half.NONE
	if absf(turned.x) > absf(turned.z):
		return Half.PITCH_UP if turned.x > 0.0 else Half.PITCH_DOWN
	return Half.ROLL_LEFT if turned.z > 0.0 else Half.ROLL_RIGHT


static func _is_roll(half: Half) -> bool:
	return half == Half.ROLL_LEFT or half == Half.ROLL_RIGHT


# --- Yaw spin -------------------------------------------------------------------------------

func _track_spin(xform: Transform3D, yaw: float, delta: float) -> void:
	if xform.basis.y.y < UPRIGHT:
		_reset_spin()
		return
	if absf(yaw) < SPIN_MIN_RATE * delta:
		_spin_pause += delta
		if _spin_pause > SPIN_MAX_PAUSE:
			_reset_spin()
		return
	if _spin * yaw < 0.0:
		_reset_spin()
	_spin_pause = 0.0
	_spin += yaw
	if absf(_spin) >= SPIN_FULL_TURN:
		# Flying in circles also turns the nose around: there the course turns with it
		if absf(_course_turn - _spin_course_start) < PI:
			_detected(DroneManeuvers.YAW_SPIN)
		_spin -= signf(_spin) * TAU
		_spin_course_start = _course_turn


func _reset_spin() -> void:
	_spin = 0.0
	_spin_pause = 0.0
	_spin_course_start = _course_turn


# --- Orbit ----------------------------------------------------------------------------------

func _track_path(xform: Transform3D, velocity: Vector3, delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < ORBIT_MIN_SPEED or xform.basis.y.y < 0.0:
		_reset_path()
		return
	var direction := flat.normalized()
	var course := atan2(-direction.x, -direction.z)
	if not is_nan(_last_course):
		_course_turn += angle_difference(_last_course, course)
	_last_course = course

	_sample_timer -= delta
	if _sample_timer > 0.0:
		return
	_sample_timer = ORBIT_SAMPLE_TIME
	var nose := Vector3(-xform.basis.z.x, 0.0, -xform.basis.z.z).normalized()
	var sample := PathSample.new()
	sample.position = xform.origin
	sample.course_turn = _course_turn
	sample.facing_left = nose.dot(Vector3.UP.cross(direction))
	_path.append(sample)
	if _path.size() > ORBIT_MAX_SAMPLES:
		_path.pop_front()
	if _is_orbit():
		_detected(DroneManeuvers.ORBIT)
		_path.clear()


## Looks back along the path for the latest full turn and checks its shape.
func _is_orbit() -> bool:
	var last := _path[-1]
	var low := last.position
	var high := last.position
	var facing := 0.0
	for i in range(_path.size() - 1, -1, -1):
		var sample := _path[i]
		low = low.min(sample.position)
		high = high.max(sample.position)
		facing += sample.facing_left
		var turned := last.course_turn - sample.course_turn
		if absf(turned) < ORBIT_FULL_TURN:
			continue
		var size := high - low
		var radius := (size.x + size.z) / 4.0
		var roundness := minf(size.x, size.z) / maxf(maxf(size.x, size.z), 0.01)
		# Turning left, the center is on the left
		var facing_center := signf(turned) * facing / (_path.size() - i)
		return radius >= ORBIT_MIN_RADIUS and radius <= ORBIT_MAX_RADIUS \
				and roundness >= ORBIT_MIN_ROUNDNESS and size.y <= radius * 2.0 \
				and last.position.distance_to(sample.position) <= radius * 1.5 \
				and facing_center >= ORBIT_MIN_FACING
	return false


func _reset_path() -> void:
	_path.clear()
	_last_course = NAN
	_sample_timer = 0.0


# --- Dive -----------------------------------------------------------------------------------

func _track_dive(xform: Transform3D, velocity: Vector3, delta: float) -> void:
	var speed := velocity.length()
	var nose_down := xform.basis.z.y  # 1 = the nose points straight down
	if -velocity.y > DIVE_MIN_SPEED and -velocity.y > speed * 0.7 and nose_down > 0.5:
		if not _diving:
			_diving = true
			_dive_start = xform.origin.y
		_dive_bottom = xform.origin.y
		_dive_pause = 0.0
	elif _diving:
		_dive_pause += delta
		if _dive_pause > DIVE_MAX_PAUSE:
			_diving = false
			if _dive_start - _dive_bottom >= DIVE_MIN_DROP:
				_detected(DroneManeuvers.DIVE)
