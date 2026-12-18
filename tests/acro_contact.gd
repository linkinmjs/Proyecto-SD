# Acro usa la asistencia sólo cuando hay contacto con el terreno.
extends Node

# Zona libre del piso exterior (y = 0.48)
const BASE := Vector3(150.0, 0.48, -40.0)
const STICKS := ["throttle_up", "throttle_down", "pitch_up", "pitch_down", "roll_left", "roll_right", "yaw_left", "yaw_right"]

var fails := 0
var drone: Drone


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func seconds(time: float) -> void:
	for i in roundi(time * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


## Acelerador 0..1 (0,5 = quieto), el resto -1..1 (pitch + hacia atrás, roll + derecha, yaw + derecha).
func sticks(throttle: float, pitch := 0.0, roll := 0.0, yaw := 0.0) -> void:
	for action: String in STICKS:
		Input.action_release(action)
	_press("throttle_down", "throttle_up", throttle * 2.0 - 1.0)
	_press("pitch_down", "pitch_up", pitch)
	_press("roll_left", "roll_right", roll)
	_press("yaw_left", "yaw_right", yaw)


func _press(negative: String, positive: String, value: float) -> void:
	if not is_zero_approx(value):
		Input.action_press(positive if value > 0.0 else negative, absf(value))


func mode() -> FlightMode.Type:
	return drone.flight_controller.flight_mode.type


func tilt_deg() -> float:
	return rad_to_deg(drone.global_basis.y.angle_to(Vector3.UP))


func place(at: Vector3, attitude: Basis, velocity: Vector3) -> void:
	var fc := drone.flight_controller
	sticks(0.0)
	if fc.state_armed:
		fc._on_disarm_input()
	drone.health = 1.0
	drone._place(Transform3D(attitude, BASE + at))
	fc.select_mode(FlightMode.Type.ACRO)
	await get_tree().physics_frame
	await get_tree().physics_frame
	fc._on_arm_input()
	drone.linear_velocity = velocity


func _ready() -> void:
	await seconds(0.3)
	drone = (get_tree().current_scene as Level).local_rig.drone
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.TERRAIN
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(22, 18, 0.4)
	shape.shape = box
	wall.add_child(shape)
	wall.position = BASE + Vector3(0, 9, -4.2)
	get_tree().current_scene.add_child(wall)
	for angle: float in [15.0, 30.0, 45.0, 65.0, 85.0, 90.0, 115.0]:
		await place(Vector3(0, 5, -3), Basis(Vector3.RIGHT, -deg_to_rad(angle)), Vector3.FORWARD * 6.0)
		sticks(0.45)
		await seconds(1.15)
		var gap := drone.global_position.z - BASE.z + 4.0
		check(drone.health < 1.0, "hubo impacto y hay daño a %.0f°" % angle)
		check(gap > 0.4 and tilt_deg() < 22.0 and drone.is_flying() and mode() == FlightMode.Type.ACRO,
				"sale de la pared a %.0f°, separación %.2f m, inclinación %.1f°" % [angle, gap, tilt_deg()])
	wall.free()
	for angle: float in [180.0, 175.0, 150.0, 120.0, -105.0]:
		await place(Vector3(0, 0.28, 6), Basis(Vector3.BACK, deg_to_rad(angle)), Vector3.ZERO)
		sticks(0.25)
		await seconds(1.4)
		check(tilt_deg() < 18.0 and drone.is_flying() and mode() == FlightMode.Type.ACRO,
				"vuelco %.0f°, vuelve derecho (%.1f°)" % [angle, tilt_deg()])
	await place(Vector3(0, 12, 4), Basis(Vector3.RIGHT, PI), Vector3.ZERO)
	sticks(0.2)
	await seconds(0.45)
	check(tilt_deg() > 170.0 and mode() == FlightMode.Type.ACRO, "vuelo invertido libre")
	drone.flight_controller._on_disarm_input()
	await place(Vector3(0, 0.23, 4), Basis(Vector3.RIGHT, PI), Vector3.ZERO)
	sticks(0.0)
	await seconds(0.36)
	check(mode() == FlightMode.Type.RECOVER, "se activa al apoyar invertido")
	drone.flight_controller._on_disarm_input()
	check(mode() == FlightMode.Type.ACRO and not drone.is_flying(), "desarmar interrumpe el rescate")
	print("RESULTADO acro_contact: %d fallas" % fails)
	get_tree().unload_current_scene()
	# El mezclador usa tiempo real incluso con --fixed-fps. Dejar que retire
	# los sonidos pendientes después de soltar el nivel.
	for frame in 30:
		OS.delay_msec(10)
		await get_tree().process_frame
	get_tree().quit(fails)
