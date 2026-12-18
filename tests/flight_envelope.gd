# Límites de las curvas, masa, mando diagonal, viento y lectura del giróscopo.
extends Node

var fails := 0
var drone: Drone


func check(ok: bool, message: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + message)
	if not ok:
		fails += 1


func seconds(time: float) -> void:
	for i in roundi(time * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _curves() -> void:
	var profile := ControlProfile.new()
	for curve in ControlProfile.RateCurve.values():
		profile.rate_curve = curve
		var limits := profile.rate_limits()
		var valid := true
		for rate: float in [limits[0].x, limits[0].y]:
			for rc: float in [limits[1].x, limits[1].y]:
				profile.roll_rate = rate
				profile.roll_rc = rc
				var previous := -1.01
				for j in range(-100, 101):
					var value := profile.get_normalized_axis_command(ControlProfile.Axis.ROLL, j * 0.01)
					valid = valid and is_finite(value) and absf(value) <= 1.0001 and value >= previous
					previous = value
		check(valid, "%s, curvas finitas y monótonas" % ControlProfile.RateCurve.find_key(curve))
	var pid := PID.new()
	pid.set_coefficients(1.0, 0.2, 0.15)
	pid.set_clamp_limits(-1, 1)
	pid.target = 7.0
	check(pid.get_output(7.0, 0.001) == 0.0 and not pid.saturated, "primera medición sin golpe derivativo")


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _switch(action: StringName, on: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = on
	Input.parse_input_event(event)
	await seconds(0.04)


func _radio(rig: PilotRig) -> void:
	var fc := drone.flight_controller
	for action: StringName in [&"mode_angle", &"mode_speed", &"mode_horizon", &"mode_position", &"mode_cine"]:
		await _switch(action, true)
		var expected := FlightMode.Type.HORIZON
		if action == &"mode_speed":
			expected = FlightMode.Type.SPEED
		if action == &"mode_position":
			expected = FlightMode.Type.TRACK
		if action == &"mode_cine":
			expected = FlightMode.Type.CINE
		check(fc.flight_mode.type == expected and fc.flight_mode_idx == expected, "selector de radio %s" % action)
		await _switch(action, false)
		check(fc.flight_mode.type == FlightMode.Type.ACRO and fc.flight_mode_idx == FlightMode.Type.ACRO,
				"al apagar %s vuelve a Acro" % action)
	# Con dos interruptores puestos manda el de más ayuda, se muevan en el orden que sea.
	await _switch(&"mode_position", true)
	await _switch(&"mode_horizon", true)
	check(fc.flight_mode_idx == FlightMode.Type.TRACK, "con Posición puesta, Horizon no la saca")
	await _switch(&"mode_position", false)
	check(fc.flight_mode_idx == FlightMode.Type.HORIZON, "al apagar Posición queda el otro interruptor")
	await _switch(&"mode_horizon", false)
	check(fc.flight_mode_idx == FlightMode.Type.ACRO, "con todos apagados, Acro")
	if Input.get_connected_joypads().is_empty():
		_key(KEY_S, true)
		await seconds(0.08)
		check(is_equal_approx(fc.input.power, 0.5), "a pie, S no afecta el acelerador")
		rig.set_view(PilotRig.View.DRONE)
		await seconds(0.1)
		check(fc.input.power == 0.0, "en FPV, S lleva el acelerador a cero")
		_key(KEY_S, false)
		_key(KEY_UP, true)
		_key(KEY_RIGHT, true)
		await seconds(0.15)
		check(fc.input.pitch < -0.9 and fc.input.roll > 0.9, "teclado en FPV, adelante y derecha")
		_key(KEY_UP, false)
		_key(KEY_RIGHT, false)
		rig.set_view(PilotRig.View.PLAYER)
		await seconds(0.12)
		check(fc.input.pitch == 0.0 and fc.input.roll == 0.0, "sin arrastrar las teclas al cambiar de vista")
		# Armado en Acro, al dejar el FPV el acelerador queda al medio: es potencia y se iría solo.
		drone._place(Transform3D(Basis.IDENTITY, Vector3(153, 0.56, -40)))
		fc.select_mode(FlightMode.Type.ACRO)
		rig.set_view(PilotRig.View.DRONE)
		_key(KEY_S, true)
		await seconds(0.1)
		fc._on_arm_input()
		await seconds(0.2)
		_key(KEY_S, false)
		_key(KEY_W, true)
		await seconds(0.05)
		check(fc.input.power > 0.0 and fc.input.power < 0.8, "en Acro una pulsación breve no satura los motores")
		_key(KEY_W, false)
		_key(KEY_S, true)
		await seconds(0.15)
		check(is_zero_approx(fc.input.power), "baja al mínimo sin arrastrar aceleración")
		rig.set_view(PilotRig.View.PLAYER)
		_key(KEY_S, false)
		var left := drone.global_position.y
		await seconds(1.5)
		check(drone.is_flying() and fc.flight_mode is FlightModeTrack, "al dejar el FPV con teclado, de Acro pasa a Posición")
		check(absf(drone.global_position.y - left) < 0.3,
				"y se queda donde estaba, se movió %.2f m" % absf(drone.global_position.y - left))
		fc._on_disarm_input()
		await seconds(0.5)


func _lock() -> void:
	var fc := drone.flight_controller
	for mode: FlightMode.Type in [FlightMode.Type.SPEED, FlightMode.Type.HORIZON]:
		fc.select_mode(mode)
		Input.action_press("altitude_hold")
		await seconds(0.1)
		var before := drone.global_position.y
		Input.action_press("throttle_up")
		await seconds(1.6)
		Input.action_release("throttle_up")
		check(absf(drone.global_position.y - before) < 0.18, "altura fija en %s" % fc.flight_mode)
		Input.action_release("altitude_hold")
		fc.select_mode(FlightMode.Type.TRACK)
		await seconds(0.8)


func _cine(rig: PilotRig) -> void:
	var fc := drone.flight_controller
	fc._on_cycle_flight_modes()
	check(fc.flight_mode.type == FlightMode.Type.CINE and drone.hud.mode_badge.mode_key == "HUD_MODE_CINE",
			"de Posición a Cine con el modo correcto en el visor")
	rig.set_view(PilotRig.View.DRONE)
	await seconds(0.5)
	var camera := rig.fpv_camera
	var height := drone.global_position.y - 0.48
	check(absf(camera.ground_clearance - height) < 0.15, "altura sobre el suelo en Cine")
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.TERRAIN
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10.0, 12.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	get_tree().current_scene.add_child(wall)
	wall.global_position = drone.global_position + Vector3.FORWARD * 2.0
	await seconds(0.15)
	check(absf(camera.front_clearance - 1.9) < 0.15, "cinta frontal a %.2f m" % camera.front_clearance)
	wall.free()
	Input.action_press("roll_right")
	await seconds(2.2)
	var speed := drone.linear_velocity.length()
	check(absf(speed - FlightModeTrack.CINE_SPEED) < 0.22 and absf(camera.global_basis.x.y) < 0.015,
			"Cine estable a %.2f m/s" % speed)
	Input.action_release("roll_right")
	var release := drone.global_position
	await seconds(1.5)
	var rest := drone.global_position
	await seconds(1.5)
	var stop := release.distance_to(rest)
	check(stop < 1.45 and drone.global_position.distance_to(rest) < 0.12, "Cine frena en %.2f m y sostiene" % stop)
	print("METRICA Cine %.2f m/s, freno %.2f m, deriva %.3f m" % [speed, stop, drone.global_position.distance_to(rest)])
	rig.set_view(PilotRig.View.PLAYER)
	await seconds(0.1)
	check(fc.flight_mode.type == FlightMode.Type.CINE and is_inf(camera.ground_clearance),
			"dejar FPV mantiene Cine y suspende el sondeo")


func _ready() -> void:
	_curves()
	await seconds(0.3)
	var rig := (get_tree().current_scene as Level).local_rig
	drone = rig.drone
	var fc := drone.flight_controller
	await _radio(rig)
	fc.select_mode(FlightMode.Type.TRACK)
	for mass: float in [0.2, 1.5, 0.73]:
		drone.mass = mass
		drone._place(Transform3D(Basis.IDENTITY, Vector3(153, 0.56, -40)))
		Input.action_press("throttle_down")
		await seconds(1.0)
		fc._on_arm_input()
		Input.action_release("throttle_down")
		Input.action_press("throttle_up")
		await seconds(1.8)
		Input.action_release("throttle_up")
		await seconds(1.5)
		var held := drone.global_position
		await seconds(2.0)
		check(held.y > 2.0 and held.distance_to(drone.global_position) < 0.25 and drone.is_flying(),
				"con %.2f kg despega y se queda a %.2f m" % [mass, held.y - 0.48])
	await _lock()
	# Inyectamos un solo golpe para medir la reparación sin alterar el estacionario.
	drone._pending_impact = 13.0
	await seconds(0.1)
	var damaged := drone.health
	await seconds(drone.repair_delay - 0.2)
	check(damaged < 1.0 and damaged == drone.health and drone.is_flying(), "conserva el mando y espera para reparar")
	await seconds(0.6)
	check(drone.is_flying() and is_equal_approx(snappedf(drone.health - damaged, 0.01), 0.05),
			"recupera un 5 % tras medio segundo en vuelo sin nuevos golpes")
	var home := drone.global_position
	drone.wind_velocity = Vector3(6, 0, 2)
	await seconds(4.0)
	check(drone.global_position.distance_to(home) < 0.6 and drone.linear_velocity.length() < 0.25,
			"corrige viento cruzado en Posición, deriva %.2f m" % home.distance_to(drone.global_position))
	check(drone.health == 1.0, "completa la reparación incluso con viento")
	drone.wind_velocity = Vector3.ZERO
	Input.action_press("roll_right")
	Input.action_press("pitch_down")
	await seconds(2.5)
	check(absf(drone.linear_velocity.length() - 5.0) < 0.5, "diagonal limitada a %.2f m/s" % drone.linear_velocity.length())
	Input.action_release("roll_right")
	Input.action_release("pitch_down")
	await seconds(2.0)
	await _cine(rig)
	var start := drone.global_position
	# Un salto de coordenadas no debe leerse como miles de m/s ni contaminar el PID.
	fc._on_cycle_flight_modes()
	check(fc.flight_mode.type == FlightMode.Type.ACRO, "de Cine a Acro")
	drone.global_position = Vector3(680, 100, -520)
	Input.action_press("throttle_down", 0.28)
	Input.action_press("roll_right")
	await seconds(0.45)
	var roll := -rad_to_deg((drone.angular_velocity * drone.global_basis).z)
	check(start.distance_to(drone.global_position) > 100.0 and fc.lin_vel.distance_to(drone.linear_velocity) < 0.3,
			"telemetría coherente lejos del origen")
	check(absf(roll - 300.0) < 20.0, "giro en Acro de %.1f grados/s" % roll)
	Input.action_release("roll_right")
	await seconds(0.35)
	check(drone.angular_velocity.length() < 0.3, "suelta el roll sin quedar girando")
	Input.action_release("throttle_down")
	fc._on_disarm_input()
	await seconds(1.0)
	print("RESULTADO flight_envelope: %d fallas" % fails)
	get_tree().unload_current_scene()
	# El mezclador necesita tiempo real para retirar las voces con --fixed-fps.
	for frame in 30:
		OS.delay_msec(10)
		await get_tree().process_frame
	get_tree().quit(fails)
