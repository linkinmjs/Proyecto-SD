class_name Drone
extends RigidBody3D


signal respawned
## Emitted when the pilot puts the drone away (true) or sets it down again (false)
signal stowed_changed(stowed: bool)


const HUD_SCENE := preload("res://drone/hud/hud.tscn")
## A drone called back with `respawn` lands this far in front of its pilot
const RECALL_DISTANCE := 2.5
## Radius of the area the pilot has to reach to pick the drone up
const PICK_UP_RADIUS := 0.3

var motors: Array[Motor] = []
@onready var flight_controller := $FlightController as FlightController
@onready var trick_chain := $TrickChain as TrickChain
## Off by default: whoever shows the drone on screen decides when it needs to stand out
@onready var outline := $Outline as Outline
var hud: HUD = null

## The player this drone belongs to: the only one who can pick it up, and where it lands
## when it is called back. Set by whoever pairs them (the level, for now). Without a pilot
## anybody can pick it up and it respawns where it started.
var pilot: Player = null
## True while the pilot carries it: hidden, out of the physics world, unable to arm.
var stowed := false
var interactable: Interactable = null

var drone_transform := Transform3D.IDENTITY
var drone_pos := Vector3.ZERO
var drone_basis := Basis.IDENTITY

@export var projected_area := Vector3(0.1, 0.1, 0.1)
@export var cd := Vector3(0.3, 1.3, 0.3)

var _start_transform := Transform3D.IDENTITY

## The motors are heard at full volume up to this distance (m) from the camera on screen.
## Beyond it the sound fades with the inverse of the distance (-6 dB every time it doubles),
## which is what makes the drone sound far away when it is watched from the ground.
const SOUND_FULL_VOLUME_DISTANCE := 2.0


func _ready() -> void:
	_start_transform = global_transform
	for shape: CollisionShape3D in $Frame.collision_shapes:
		$Frame.remove_child(shape)
		add_child(shape)
	motors = [$Motor1 as Motor, $Motor2 as Motor, $Motor3 as Motor, $Motor4 as Motor]
	flight_controller.set_motors(motors)

	# Ground effect parameters
	var rad := motors[0].propeller.diameter * 0.0254 * 0.5 as float
	var d := minf((motors[0].transform.origin - motors[1].transform.origin).length(),
			(motors[0].transform.origin - motors[3].transform.origin).length())
	var b := (motors[0].transform.origin - motors[2].transform.origin).length()
	for motor in motors:
		motor.propeller.set_ground_effect_parameters(rad, d, b, 1)
		# The ground effect ray must see what the drone collides with (the terrain layer)
		motor.propeller.ray.collision_mask = collision_mask

	_build_interactable()

	# Settings first: the HUD applies them as soon as it becomes ready
	QuadSettings.load_quad_settings()
	GameSettings.load_hud_config()

	hud = HUD_SCENE.instantiate() as HUD
	add_child(hud)
	var _discard := flight_controller.armed.connect(hud.status._on_armed)
	_discard = flight_controller.disarmed.connect(hud.status._on_disarmed)
	_discard = flight_controller.flight_mode_changed.connect(hud.status._on_mode_changed)
	_discard = flight_controller.arm_failed.connect(hud.status._on_arm_failed)

	_discard = QuadSettings.settings_updated.connect(_on_quad_settings_updated)
	_on_quad_settings_updated()


func _process(delta: float) -> void:
	update_hud_data(delta)


func _physics_process(_delta: float) -> void:
	drone_transform = global_transform
	drone_pos = drone_transform.origin
	drone_basis = drone_transform.basis
	_update_sound_distance()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var steps := 10
	if not flight_controller.state_armed:
		steps = 1
	var dt := state.step / (steps as float)

	# The state's transform, not `drone_transform`: Godot calls this before `_physics_process`,
	# so `drone_transform` still holds the pose of the previous tick
	var xform := state.transform.orthonormalized()
	var pos := xform.origin
	var bas := xform.basis
	var lin_vel := state.linear_velocity
	var ang_vel := state.angular_velocity

	for i in steps:
		flight_controller.integrate_loop(dt, pos, bas)

		var vec_force := Vector3.ZERO
		var vec_torque := Vector3.ZERO

		for motor in motors:
			motor.update_thrust(dt)
			var prop := motor.propeller
			var prop_pos := prop.global_transform.origin - global_transform.origin
			var prop_xform := motor.transform * prop.transform
			var prop_local_pos := prop_pos * prop_xform
			prop.velocity = lin_vel * bas + (ang_vel * bas).cross(prop_local_pos)
			prop.update_forces()
			var prop_forces: Array[Vector3] = prop.forces
			var prop_thrust := bas * prop_forces[0]
			if motor.rpm < 0:
				prop_thrust = -prop_thrust / 2
			var prop_drag := bas * prop_forces[1]
			vec_force += prop_thrust + prop_drag
			vec_torque += motor.torque * bas.y
			vec_torque -= prop_thrust.cross(bas * prop_xform.origin)

		var drag := get_drag(lin_vel, ang_vel, bas)
		vec_force += drag[0]
		vec_torque += drag[1]

		# Integrate forces and velocities
		var a := vec_force * state.inverse_mass + Vector3(0, -9.81, 0)
		lin_vel += a * dt
		pos += lin_vel * dt

		# The inertia is given in the drone's axes: the torque goes to them and the result back
		var ang_a := bas * ((vec_torque * bas) * state.inverse_inertia)
		ang_vel += ang_a * dt
		var delta_ang_vel := ang_vel * dt
		if not delta_ang_vel.is_zero_approx():
			bas = bas.rotated(delta_ang_vel.normalized(), delta_ang_vel.length())

		xform = Transform3D(bas, pos)

	xform = xform.orthonormalized()
	state.linear_velocity = lin_vel
	state.angular_velocity = ang_vel


func _update_sound_distance() -> void:
	var gain := 0.0
	var camera := get_viewport().get_camera_3d()
	if camera:
		var distance := camera.global_position.distance_to(drone_pos)
		if distance > SOUND_FULL_VOLUME_DISTANCE:
			gain = linear_to_db(SOUND_FULL_VOLUME_DISTANCE / distance)
	for motor in motors:
		motor.sound_gain_db = gain


func update_hud_data(delta: float) -> void:
	var angles := flight_controller.angles
	var velocity := flight_controller.lin_vel
	var pos := flight_controller.pos
	var input := flight_controller.input
	var left_stick := Vector2(input.yaw, -2 * (input.power - 0.5))
	var right_stick := Vector2(input.roll, input.pitch)
	var mot := flight_controller.motors
	var rpm := [mot[0].rpm, mot[1].rpm, mot[2].rpm, mot[3].rpm]
	hud.update_data(delta, pos, angles, velocity, left_stick, right_stick, rpm)


## Calls the drone back: it lands in front of its pilot (where it started, without one),
## disarmed. A stowed drone is already with the pilot, so nothing happens.
func _on_reset() -> void:
	if stowed:
		return
	var respawn_transform := _start_transform
	if is_instance_valid(pilot):
		respawn_transform = pilot.get_drop_transform(RECALL_DISTANCE)

	await get_tree().physics_frame
	_place(respawn_transform)
	respawned.emit()


# --- Carried by the pilot -------------------------------------------------------------------

## Puts the drone away: it leaves the world until `deploy()`. Only a disarmed drone can be
## stowed. Returns false if it could not.
func stow() -> bool:
	if stowed or flight_controller.state_armed:
		return false
	stowed = true
	visible = false
	# With the default `disable_mode` (remove) a disabled body also leaves the physics world:
	# no collisions, no forces, and the pick up area disappears with it
	process_mode = Node.PROCESS_MODE_DISABLED
	stowed_changed.emit(true)
	return true


## Sets a stowed drone down at `at`, at rest and disarmed.
func deploy(at: Transform3D) -> void:
	if not stowed:
		return
	stowed = false
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	_place(at)
	stowed_changed.emit(false)


func _place(at: Transform3D) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = at
	drone_transform = at
	drone_pos = at.origin
	drone_basis = at.basis
	reset_physics_interpolation()
	flight_controller.reset()


func _build_interactable() -> void:
	var ball := SphereShape3D.new()
	ball.radius = PICK_UP_RADIUS
	var shape := CollisionShape3D.new()
	shape.shape = ball
	interactable = Interactable.new()
	interactable.name = "Interactable"
	interactable.prompt_key = &"PROMPT_DRONE_PICK_UP"
	interactable.blocked_prompt_key = &"PROMPT_DRONE_DISARM_FIRST"
	interactable.filter = func(by: Node3D) -> bool: return pilot == null or by == pilot
	interactable.condition = func(_by: Node3D) -> bool: return not flight_controller.state_armed
	interactable.add_child(shape)
	add_child(interactable)
	var _discard := interactable.interacted.connect(_on_interacted)


func _on_interacted(by: Node3D) -> void:
	if by is Player:
		var _picked := (by as Player).pick_up_drone(self)


func get_drag(lin_vel: Vector3, ang_vel: Vector3, orientation: Basis) -> Array[Vector3]:
	var drag: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var local_vel := lin_vel * orientation
	var local_ang := ang_vel * orientation
	var local_drag := [Vector3.ZERO, Vector3.ZERO]
	local_drag[0] = -local_vel.length() * local_vel * projected_area * cd / 2.0 * 1.225
	local_drag[1] = -local_ang.length() * local_ang * projected_area * cd / 200.0 * 1.225
	drag[0] = orientation * local_drag[0]
	drag[1] = orientation * local_drag[1]
	return drag


func _on_flight_mode_changed(flight_mode: FlightMode) -> void:
	var led := $LEDMode as ModeLED
	led.blink_pattern = []
	if flight_mode is FlightModeAcro:
		led.change_color(Color(1, 0, 0))
	elif flight_mode is FlightModeHorizon:
		led.change_color(Color(0.2, 0.2, 1))
	elif flight_mode is FlightModeSpeed:
		led.change_color(Color(1, 1, 0))
	elif flight_mode is FlightModeTrack:
		led.change_color(Color(0, 1, 0))
	elif flight_mode is FlightModeRecover:
		led.change_color(Color(1, 0, 0))
		led.blink_pattern = [Vector2(0.25, 0.25)]
	elif flight_mode is FlightModeTurtle:
		led.change_color(Color(1, 0, 0))
		led.blink_pattern = [Vector2(0.1, 0.1), Vector2(0.1, 0.7)]
	elif flight_mode is FlightModeLaunch:
		led.change_color(Color(1, 0, 0))
		led.blink_pattern = [Vector2(0.15, 0.15), Vector2(0.55, 0.15)]
	hud.update_flight_mode(flight_mode)


func _on_quad_settings_updated() -> void:
	mass = QuadSettings.dry_weight + QuadSettings.battery_weight
	($FPVCamera as FPVCamera).transform.basis = Basis.IDENTITY.rotated(
			Vector3.RIGHT, deg_to_rad(QuadSettings.angle))
	flight_controller.set_control_profile(QuadSettings.control_profile)
