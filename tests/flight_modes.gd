# Modo Posición y recuperación, con el dron volando de verdad y los sticks simulados: se queda donde
# está, los sticks lo mueven según la nariz, al soltarlos frena ahí, rearmarlo en otro lado no lo
# lleva de vuelta, y un golpe contra una pared no lo termina en el piso.
# Correr con: tests/run_headless.sh tests/flight_modes.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"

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


func select(type: FlightMode.Type) -> void:
	while drone.flight_controller.flight_mode.type != type:
		drone.flight_controller._on_cycle_flight_modes()


func mode() -> FlightMode.Type:
	return drone.flight_controller.flight_mode.type


func tilt_deg() -> float:
	return rad_to_deg(drone.global_basis.y.angle_to(Vector3.UP))


## Apoyado en el piso, desarmado, con la nariz girada `yaw` radianes.
func put(offset: Vector3, yaw := 0.0) -> void:
	sticks(0.0)
	if drone.flight_controller.state_armed:
		drone.flight_controller._on_disarm_input()
	drone._place(Transform3D(Basis(Vector3.UP, yaw), BASE + offset + Vector3.UP * 0.1))
	await seconds(0.5)


## Despega en Speed y se queda quieto a unos 5 m.
func hover(yaw := 0.0) -> void:
	await put(Vector3.ZERO, yaw)
	select(FlightMode.Type.SPEED)
	drone.flight_controller._on_arm_input()
	sticks(0.9)
	await seconds(1.25)
	sticks(0.5)
	await seconds(1.0)


func _ready() -> void:
	await seconds(0.3)
	seed(4)
	drone = (get_tree().current_scene as Level).local_rig.drone
	await _hold()
	await _move()
	await _arm()
	await _walls()
	sticks(0.5)
	print("\nRESULTADO flight_modes: %d fallas" % fails)
	await finish_simulation(fails)


func _hold() -> void:
	print("== 1. Quedarse en el lugar")
	for yaw: float in [0.0, PI / 2.0, -2.5]:
		await hover(yaw)
		var from := drone.global_position
		select(FlightMode.Type.TRACK)
		var worst := 0.0
		for i in 8:
			await seconds(0.5)
			worst = maxf(worst, tilt_deg())
		check(mode() == FlightMode.Type.TRACK and worst < 5.0 and drone.global_position.distance_to(from) < 0.3,
				"entrar volando, con la nariz a %d°, no lo mueve (%.2f m)" % [rad_to_deg(yaw), drone.global_position.distance_to(from)])
		check(absf(angle_difference(drone.global_rotation.y, yaw)) < 0.1, "ni lo gira")
	var held := drone.global_position
	sticks(0.54)
	await seconds(2.0)
	check(absf(drone.global_position.y - held.y) < 0.15, "un acelerador apenas corrido del medio no cambia la altura")
	sticks(0.5)
	drone.linear_velocity = Vector3(4, 0, 0)
	await seconds(0.4)
	var pushed := drone.global_position.distance_to(held)
	await seconds(6.0)
	check(pushed > 0.7 and drone.global_position.distance_to(held) < 0.4, "si algo lo corre %.1f m, vuelve (%.2f m)" % [pushed, drone.global_position.distance_to(held)])
	select(FlightMode.Type.ACRO)
	drone.linear_velocity = Vector3(8, 0, 0)
	select(FlightMode.Type.TRACK)
	await seconds(2.0)
	held = drone.global_position
	await seconds(2.0)
	check(drone.global_position.distance_to(held) < 0.1, "entrar a 8 m/s: frena y se queda donde paró")


func _move() -> void:
	print("== 2. Los sticks, vistos desde la nariz")
	for yaw: float in [0.0, 2.0]:
		await hover(yaw)
		select(FlightMode.Type.TRACK)
		for move: Array in [["adelante", -1.0, 0.0], ["a la derecha", 0.0, 1.0]]:
			await seconds(1.0)
			var from := drone.global_position
			var wanted := (drone.global_basis * Vector3(move[2], 0, move[1])).slide(Vector3.UP).normalized()
			sticks(0.5, move[1], move[2])
			await seconds(2.0)
			var gone := drone.global_position - from
			check(gone.normalized().dot(wanted) > 0.98 and absf(gone.y) < 0.3, "%s, con la nariz a %d° (%.1f m)" % [move[0], rad_to_deg(yaw), gone.length()])
			check(absf(drone.linear_velocity.length() - FlightModeTrack.MAX_H_SPEED) < 0.5, "a %.1f m/s" % drone.linear_velocity.length())
			sticks(0.5)
			await seconds(1.5)
			var stopped := drone.global_position
			await seconds(1.5)
			check(stopped.distance_to(from + gone) < 4.0 and drone.global_position.distance_to(stopped) < 0.1,
					"al soltar frena en %.1f m y no se mueve más" % stopped.distance_to(from + gone))
	var low := drone.global_position.y
	sticks(1.0)
	await seconds(1.5)
	sticks(0.5)
	await seconds(1.0)
	var high := drone.global_position.y
	await seconds(2.0)
	check(high - low > 2.0 and absf(drone.global_position.y - high) < 0.2, "sube %.1f m y mantiene esa altura" % (high - low))


func _arm() -> void:
	print("== 3. Armarlo")
	await put(Vector3.ZERO)
	select(FlightMode.Type.TRACK)
	for offset: Vector3 in [Vector3.ZERO, Vector3(20, 0, 12)]:
		await put(offset)
		drone.flight_controller._on_arm_input()
		# El acelerador abajo no acumula una deuda que después haya que subir
		await seconds(3.0)
		sticks(1.0)
		await seconds(1.5)
		sticks(0.5)
		await seconds(2.0)
		var from := BASE + offset
		var away := (drone.global_position - from).slide(Vector3.UP).length()
		check(drone.flight_controller.state_armed and away < 0.3 and drone.global_position.y - from.y > 2.0,
				"despega derecho desde %s (%.2f m al costado, %.1f de alto)" % [offset, away, drone.global_position.y - from.y])


func _walls() -> void:
	print("== 4. Golpes contra una pared")
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.TERRAIN
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 40, 1)
	shape.shape = box
	wall.add_child(shape)
	wall.position = BASE + Vector3(0, 5, -8)
	get_tree().current_scene.add_child(wall)
	var recoveries := [0]
	drone.flight_controller.flight_mode_changed.connect(func(m: FlightMode) -> void:
		if m is FlightModeRecover:
			recoveries[0] += 1)
	for type: FlightMode.Type in [FlightMode.Type.TRACK, FlightMode.Type.SPEED]:
		var flying := 0
		var settled := 0
		var lost := 0.0
		for i in 6:
			await hover(randf_range(-0.6, 0.6) if i % 2 == 0 else randf_range(1.0, 2.0))
			select(type)
			var height := drone.global_position.y
			var toward := Vector3.FORWARD * Basis(Vector3.UP, drone.global_rotation.y)
			sticks(0.5, toward.z, toward.x)
			# Llega y se queda empujando un segundo más
			await seconds(2.8)
			sticks(0.5)
			await seconds(2.5)
			if drone.flight_controller.state_armed and drone.global_position.y - BASE.y > 0.5:
				flying += 1
			if mode() == type and tilt_deg() < 20.0:
				settled += 1
			lost = maxf(lost, height - drone.global_position.y)
		var title := "Speed" if type == FlightMode.Type.SPEED else "Posición"
		check(flying == 6, "%s: sigue volando después de %d de 6 golpes (perdió hasta %.1f m)" % [title, flying, lost])
		# Speed se puede quedar apoyado: endereza con menos fuerza
		if type == FlightMode.Type.TRACK:
			check(settled == 6 and lost < 1.5, "y quedó derecho en su lugar después de %d" % settled)
	check(recoveries[0] > 0, "y en el medio la recuperación lo enderezó (%d veces)" % recoveries[0])
	wall.free()

	await put(Vector3(0, 0, 10))
	select(FlightMode.Type.TRACK)
	drone._place(Transform3D(Basis(Vector3.RIGHT, PI), BASE + Vector3(0, 0.1, 10)))
	await seconds(0.5)
	drone.flight_controller._on_arm_input()
	await seconds(3.0)
	check(not drone.flight_controller.state_armed and mode() == FlightMode.Type.TRACK, "dado vuelta en el piso se rinde y se desarma")
