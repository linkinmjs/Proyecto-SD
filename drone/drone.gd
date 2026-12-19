class_name Drone
extends RigidBody3D


## Emitted when the drone leaves the world (true: put away or lost) or comes back to it (false)
signal impacted(severity: float)
signal stowed_changed(stowed: bool)
## Something the pilot should read on screen (a translation key)
signal notice(key: StringName)


const HUD_SCENE := preload("res://drone/hud/hud.tscn")
## Radius of the area the pilot has to reach to pick the drone up
const PICK_UP_RADIUS := 0.3

var motors: Array[Motor] = []
@onready var flight_controller := $FlightController as FlightController
@onready var trick_feed := $TrickFeed as TrickFeed
## Off by default: whoever shows the drone on screen decides when it needs to stand out
@onready var outline := $Outline as Outline
var hud: HUD = null

## The player this drone belongs to: the only one who can pick it up, and where it lands
## when it is called back. Set by whoever pairs them (the level, for now). Without a pilot
## anybody can pick it up and it respawns where it started.
var pilot: Player = null
## True while it is not in the world: hidden, no physics, unable to arm. Either its pilot
## carries it or it was lost and `recharge` is running.
var stowed := false
## A lost drone (broken, shot, given up) comes back to its pilot's hands when this ends. Whoever
## owns the drone makes it run with `tick_recharge()`: the drone itself is stopped meanwhile.
var recharge := Cooldown.new()
## What it is searching by flying around it, while it does (see SearchSpot)
var scan: Node3D = null
var interactable: Interactable = null

var drone_transform := Transform3D.IDENTITY
var drone_pos := Vector3.ZERO
var drone_basis := Basis.IDENTITY

## Fraction of the airframe still intact. Stowing it does not restore it.
var health := 1.0
@export_group("Impactos")
## Asistencia de juego, sólo al empujar contra una superficie en Acro.
@export var assist_acro_contact := true
## Un vuelco requiere espacio para el giro de las hélices antes de volver a apoyar.
const ACRO_WALL_RELEASE := 2.0
const ACRO_ROLLOVER_RELEASE := 3.1
## Normal closing speed. A glancing pass and a soft landing are harmless.
@export_range(0.0, 10.0, 0.25, "suffix:m/s") var safe_speed := 3.0
@export_range(0.05, 0.8, 0.01) var max_impact_damage := 0.4
@export_range(0.0, 15.0, 0.25, "suffix:s") var repair_delay := 3.0
## Time to recover one full health bar, once repairs begin.
@export_range(1.0, 60.0, 0.5, "suffix:s") var repair_seconds := 10.0
@export_range(0.0, 120.0, 0.5, "suffix:s") var recharge_seconds := 12.0

@export_group("")
## Wind velocity in world space (m/s). Affects the airframe and each propeller.
@export var wind_velocity := Vector3.ZERO
@export var projected_area := Vector3(0.1, 0.1, 0.1)
@export var cd := Vector3(0.3, 1.3, 0.3)

var _start_transform := Transform3D.IDENTITY

## Continuous collision detection brakes the body one tick before it touches anything: the speed of
## an impact is the one it had a few ticks earlier
const IMPACT_TICKS := 4

## Velocity at the end of the last ticks, the newest at the end
var _recent_velocities: Array[Vector3] = []
var _pending_impact := 0.0
var _impact_cooldown := 0.0
var _repair_wait := 0.0
## One collision may report several prop guards, then the frame, over several ticks.
const IMPACT_INTERVAL := 0.24

@onready var maneuvers := $ManeuverDetector as ManeuverDetector


func _ready() -> void:
	_start_transform = global_transform
	add_to_group(&"drone")
	# Explosions reach it (see Blast)
	add_to_group(&"blast_target")
	contact_monitor = true
	max_contacts_reported = 4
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


func _physics_process(delta: float) -> void:
	drone_transform = global_transform
	drone_pos = drone_transform.origin
	drone_basis = drone_transform.basis
	_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	if _pending_impact > safe_speed and _impact_cooldown <= 0.0:
		var severity := clampf((_pending_impact - safe_speed) / 14.0, 0.0, 1.0)
		impacted.emit(severity)
		health = maxf(0.0, health - max_impact_damage * lerpf(0.06, 1.0, severity))
		_impact_cooldown = IMPACT_INTERVAL
		_repair_wait = repair_delay
		if is_zero_approx(health):
			break_down()
	elif _pending_impact > safe_speed:
		_repair_wait = repair_delay
	else:
		tick_repairs(delta)
	_pending_impact = 0.0


## PilotRig calls this while the packed drone's physics are off.
func tick_repairs(delta: float) -> void:
	if health >= 1.0 or recharge.is_running():
		return
	_repair_wait = maxf(_repair_wait - delta, 0.0)
	if _repair_wait == 0.0:
		health = move_toward(health, 1.0, delta / repair_seconds)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	# Godot integrates the final velocities and resolves contacts once per physics tick.
	# Predict the pose only inside the control loop, at about 1.2 kHz.
	var steps := clampi(roundi(state.step * 1200.0), 1, 24) if flight_controller.state_armed else 1
	var dt := state.step / steps
	var pos := state.transform.origin
	var bas := state.transform.basis.orthonormalized()
	var lin_vel := state.linear_velocity
	var ang_vel := state.angular_velocity
	var inv_inertia := state.inverse_inertia
	var inertia_local := Vector3.ONE / inv_inertia.max(Vector3.ONE * 0.0001)
	var gravity := state.total_gravity
	for motor in motors:
		motor.propeller.sample_ground()

	flight_controller.flight_state.wall_left = maxf(0.0, flight_controller.flight_state.wall_left - state.step)
	var acro_contact := Vector3.ZERO
	var deepest := 0.0
	for i in state.get_contact_count():
		var moving := state.get_contact_collider_velocity_at_position(i)
		var normal := state.get_contact_local_normal(i)
		if absf(normal.y) < 0.45:
			flight_controller.flight_state.wall = normal.slide(Vector3.UP).normalized()
			flight_controller.flight_state.wall_left = 0.32
		var closing := 0.0
		for velocity in _recent_velocities:
			closing = maxf(closing, (moving - velocity).dot(normal))
		_pending_impact = maxf(_pending_impact, closing)
		# Acro: only assist a machine driving into a surface. A near miss,
		# a brush while banking away or a flip in open air stays fully manual.
		var pressure := -bas.y.dot(normal)
		if normal.y > -0.45 and pressure > deepest and (pressure > 0.32 or closing > 2.0):
			acro_contact = normal
			deepest = pressure
	if assist_acro_contact and flight_controller.check_acro_contact(acro_contact, state.step):
		# One normal impulse frees the guards so the motors can right the frame.
		# Keep tangential speed, gravity and the full impact damage.
		var exit_speed := ACRO_ROLLOVER_RELEASE if acro_contact.y > 0.45 else ACRO_WALL_RELEASE
		lin_vel += acro_contact * maxf(0.0, exit_speed - lin_vel.dot(acro_contact))
		ang_vel = ang_vel.limit_length(5.0)
		for motor in motors:
			motor.rpm = 0.0

	for i in steps:
		var omega := ang_vel * bas
		flight_controller.integrate_loop(dt, pos, bas, lin_vel, omega)

		# Work in body coordinates throughout. Visual rotation of a blade must never
		# rotate the lever arm used to compute the velocity of the hub.
		var airspeed := (lin_vel - wind_velocity) * bas
		var force := -0.6125 * airspeed.length() * airspeed * projected_area * cd
		var torque := -0.006125 * omega.length() * omega * projected_area * cd
		for motor in motors:
			motor.update_thrust(dt)
			var prop := motor.propeller
			var arm := motor.transform * prop.position - state.center_of_mass_local
			prop.velocity = airspeed + omega.cross(arm)
			prop.update_forces()
			var rotor_force := prop.thrust + prop.drag
			force += rotor_force
			torque += arm.cross(rotor_force) + prop.moment

		lin_vel += (bas * force * state.inverse_mass + gravity) * dt
		pos += lin_vel * dt
		# Euler's rigid body equation in the principal axes of the symmetric X frame.
		var alpha := (torque - omega.cross(inertia_local * omega)) * inv_inertia
		omega += alpha * dt
		var speed := omega.length()
		if speed > 0.00001:
			bas = bas * Basis(omega / speed, speed * dt)
		ang_vel = bas * omega

	state.linear_velocity = lin_vel
	state.angular_velocity = ang_vel
	_recent_velocities.append(lin_vel)
	if _recent_velocities.size() > IMPACT_TICKS:
		_recent_velocities.remove_at(0)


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


## The pilot gives it up, wherever it is: the same as losing it.
func _on_reset() -> void:
	break_down()


# --- Losing it ------------------------------------------------------------------------------

func is_flying() -> bool:
	return flight_controller.state_armed and not stowed


## A bullet or an explosion reached it. In the middle of a flip it dodges. Returns whether it
## broke.
func take_hit() -> bool:
	if stowed:
		return false
	if maneuvers.is_evading():
		notice.emit(&"DRONE_EVADED")
		return false
	break_down()
	return true


func on_blast(_blast: Node3D) -> void:
	var _broke := take_hit()


## Loses it: it leaves the world and starts recharging.
func break_down() -> void:
	if stowed:
		return
	if flight_controller.state_armed:
		flight_controller._on_disarm_input()
	health = 0.0
	recharge.start(recharge_seconds)
	_leave_world()
	notice.emit(&"DRONE_LOST")
	if not recharge.is_running():
		_finish_recharge.call_deferred()


## Makes the recharge of a lost drone advance. At the end it is back in its pilot's hands (or
## where it started, without a pilot).
func tick_recharge(delta: float) -> void:
	if recharge.tick(delta):
		_finish_recharge()


func _finish_recharge() -> void:
	health = 1.0
	_repair_wait = 0.0
	if is_instance_valid(pilot):
		pilot.receive_drone(self)
	else:
		deploy(_start_transform)
	notice.emit(&"DRONE_READY")


## What an enemy has to see to aim at it.
func get_sight_points() -> Array[Vector3]:
	return [global_position]


# --- Carried by the pilot -------------------------------------------------------------------

## Puts the drone away: it leaves the world until `deploy()`. Only a disarmed drone can be
## stowed. Returns false if it could not.
func stow() -> bool:
	if stowed or flight_controller.state_armed:
		return false
	_leave_world()
	return true


func _leave_world() -> void:
	stowed = true
	for motor in motors:
		motor.stop_sound()
	scan = null
	# Its feed stops with it and would stay on screen
	trick_feed.clear()
	visible = false
	# With the default `disable_mode` (remove) a disabled body also leaves the physics world:
	# no collisions, no forces, and the pick up area disappears with it
	process_mode = Node.PROCESS_MODE_DISABLED
	stowed_changed.emit(true)


## Sets a stowed drone down at `at`, at rest and disarmed. A lost one has to recharge first.
func deploy(at: Transform3D) -> void:
	if not stowed or recharge.is_running():
		return
	if health <= 0.0:
		health = 1.0
	stowed = false
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	_place(at)
	stowed_changed.emit(false)


## Move a flying drone with its surroundings, preserving velocity and control input.
func shift_with_room(offset: Vector3) -> void:
	global_position += offset
	drone_transform = global_transform
	drone_pos = global_position
	var tracking := flight_controller.flight_mode as FlightModeTrack
	if tracking:
		tracking.shift_reference(offset)
	# An orbit sample from the previous room cannot count toward the new event.
	maneuvers.reset()
	reset_physics_interpolation()


func _place(at: Transform3D) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_recent_velocities.clear()
	_pending_impact = 0.0
	_impact_cooldown = 0.0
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
		led.change_color(Color(0.1, 0.95, 1.0) if flight_mode.type == FlightMode.Type.CINE else Color(0, 1, 0))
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
