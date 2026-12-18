# Pistas del sandbox. Prueba entradas reales, colisiones, cruces entre ticks y reinicio.
extends Node

var fails := 0
var panel: Practice
var rig: PilotRig


func check(ok: bool, label: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + label)
	if not ok:
		fails += 1


func wait(time: float) -> void:
	for i in ceili(time * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await wait(0.05)


func _ready() -> void:
	await wait(0.3)
	panel = get_tree().current_scene.get_node("Practice") as Practice
	rig = panel.rig
	check(panel.tracks.size() == 8 and not panel.current, "ocho circuitos y recorrido libre")
	for id: int in range(1, 9):
		await key((KEY_0 + id) as Key)
		await wait(0.2)
		var lane := panel.current
		check(lane == panel.tracks[id - 1] and lane.gates.size() >= 4 and not panel.running,
				"pista %d sin adelantar el reloj" % id)
		check(rig.player.is_on_floor() and rig.player.on_board == lane.skate and
				(rig.view == PilotRig.View.DRONE) == lane.flight, "postura y cámara")
		if lane.flight:
			check(not rig.drone.is_flying() and lane.to_local(rig.drone.global_position).distance_to(Vector3(0, 0, -2.7)) < 0.15,
					"dron en la base y desarmado")
			_rings(lane)
	await _columns()
	await _street()
	await _board()
	await _flight()
	await key(KEY_0)
	check(not panel.current and rig.view == PilotRig.View.PLAYER and rig.player.auto_step_off, "salir a libre")
	print("RESULTADO practice: %d fallas" % fails)
	get_tree().unload_current_scene()
	await wait(0.5)
	get_tree().quit(fails)


func _rings(track: PracticeTrack) -> void:
	var holes := true
	var rims := true
	for gate in track.gates:
		if gate.kind != CourseGate.Kind.RING:
			continue
		var center := gate.frame.origin
		var normal := gate.frame.basis.z * 1.4
		var edge := gate.frame.basis.x * (gate.half_size.x + 0.21)
		check(gate.crossed(center + normal, center - normal)
				and not gate.crossed(center - normal, center + normal)
				and not gate.crossed(center + edge + normal, center + edge - normal), "dirección y borde de aro")
		holes = holes and not _hit(track, center, normal)
		rims = rims and _hit(track, center + edge, normal)
	check(holes and rims, "todos los centros están abiertos y los bordes son sólidos")


func _hit(track: PracticeTrack, point: Vector3, normal: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(track.to_global(point + normal), track.to_global(point - normal), Layers.TERRAIN)
	return not track.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _columns() -> void:
	await key(KEY_1)
	Input.action_press("up")
	Input.action_press("sprint")
	var course := panel.current
	var jumps := 0
	for i in 13 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if panel.complete or not panel.clean:
			break
		var pos := course.to_local(rig.player.global_position)
		var next := course.gates[panel.index]
		if jumps == panel.index and pos.z - (next.frame.origin.z + next.half_size.z) <= 7.65:
			jumps += 1
			await key(KEY_SPACE)
	Input.action_release("up")
	Input.action_release("sprint")
	check(panel.complete and panel.best.has(0) and panel.clean, "serie completa a pie con saltos reales (%d apoyos)" % panel.index)
	await key(KEY_R)
	check(panel.index == 0 and not panel.complete and panel.best.has(0), "reiniciar conserva el récord")
	Input.action_press("up")
	await wait(4.1)
	Input.action_release("up")
	check(not panel.clean and panel.index == 0 and rig.player.global_position.y > 2.0, "un salto fallido vuelve a la plataforma")
	await key(KEY_2)
	check(panel.clean and panel.index == 0 and not panel.best.has(1), "sin arrastrar intentos entre pistas")


func _street() -> void:
	await key(KEY_4)
	# A velocidad de crucero alcanza un ollie corto en la valla. Al riel
	# se llega cargando un poco más para engancharlo en la bajada.
	var distances := [6.8, 8.25, 18.8, 21.5, 47.5, 57.0, 65.5]
	var keys := [KEY_SPACE, KEY_SPACE, KEY_SPACE, KEY_SPACE, KEY_CTRL, KEY_CTRL]
	var step := 0
	Input.action_press("up")
	for i in 11 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if panel.complete or not rig.player.on_board:
			break
		if step >= distances.size() or -panel._previous.z < distances[step]:
			continue
		if step < keys.size():
			var event := InputEventKey.new()
			event.physical_keycode = keys[step]
			event.pressed = step % 2 == 0
			Input.parse_input_event(event)
		else:
			Input.action_release("up")
			Input.action_press("down")
		step += 1
	Input.action_release("up")
	Input.action_release("down")
	check(panel.complete and panel.clean and panel.best.has(3), "ollie, grind, barra baja y frenada en una sola pasada")


func _board() -> void:
	await key(KEY_3)
	await wait(3.2)
	check(rig.player.on_board, "la patineta sigue lista para largar")
	Input.action_press("up")
	await wait(1.6)
	Input.action_release("up")
	print("METRICA slalom ", panel._previous, " pasos ", panel.index)
	check(panel.running and panel.index == 1, "atraviesa el primer control de slalom")
	# Completar la curva con el mouse simulado y frenar dentro del rectángulo.
	Input.action_press("up")
	for i in 9 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if panel.complete:
			break
		var to := panel.current.gates[panel.index].frame.origin - panel._previous
		if panel.index == 6 and to.length() < 2.6:
			Input.action_release("up")
			Input.action_press("down")
		else:
			if panel.index < 6 and to.z > -2.0:
				var following := panel.current.gates[panel.index + 1].frame.origin - panel._previous
				to = to.lerp(following, (2.0 + to.z) / 4.0)
			rig.player.head.rotation.y = atan2(-to.x, -to.z)
	Input.action_release("up")
	Input.action_release("down")
	print("METRICA fin ", panel._previous, " ", panel.index, " ", rig.player.player_state_machine.state.name)
	check(panel.complete and panel.best.has(2), "slalom y frenada completa (%d pasos)" % panel.index)
	await key(KEY_5)
	Input.action_press("up")
	await wait(0.95)
	Input.action_release("up")
	var duck := InputEventAction.new()
	duck.action = &"crouch"
	duck.pressed = true
	Input.parse_input_event(duck)
	await wait(3.8)
	var stand := InputEventAction.new()
	stand.action = &"crouch"
	Input.parse_input_event(stand)
	print("METRICA descenso ", panel._previous, " pasos ", panel.index)
	check(panel.index >= 1 and rig.player.on_board, "pasa la barra del descenso en tabla")


func _flight() -> void:
	await key(KEY_6)
	var drone := rig.drone
	check(drone.flight_controller.flight_mode is FlightModeAcro, "selecciona Acro")
	Input.action_press("throttle_down")
	await wait(0.05)
	drone.flight_controller._on_arm_input()
	Input.action_release("throttle_down")
	var ring := panel.current.gates[0]
	drone.global_position = panel.current.to_global(ring.frame.origin + Vector3.BACK * 0.75)
	drone.linear_velocity = Vector3.FORWARD * 9.0
	await wait(0.18)
	check(panel.index == 1 and panel.running, "un dron en vuelo pasa el aro una sola vez")
	drone.break_down()
	await wait(0.1)
	await key(KEY_R)
	check(not drone.stowed and not drone.recharge.is_running() and not drone.is_flying() and panel.index == 0,
			"reintento inmediato tras romper el dron")
	await key(KEY_8)
	check(drone.flight_controller.flight_mode.type == FlightMode.Type.TRACK, "órbita en Posición")
