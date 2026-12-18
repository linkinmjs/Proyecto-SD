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
	process_mode = Node.PROCESS_MODE_ALWAYS
	await wait(0.3)
	panel = get_tree().current_scene.get_node("Practice") as Practice
	rig = panel.rig
	check(panel.tracks.size() == 10 and not panel.current, "nueve circuitos, sigilo y recorrido libre")
	for id: int in range(1, 10):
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
	await _precision()
	await _street()
	await _board()
	await _flight()
	await _relay()
	await _patrol()
	await key(KEY_0)
	check(not panel.current and rig.view == PilotRig.View.PLAYER and rig.player.auto_step_off, "salir a libre")
	print("RESULTADO practice: %d fallas" % fails)
	get_tree().unload_current_scene()
	# El mezclador usa tiempo real incluso con --fixed-fps. Dejar que retire
	# los sonidos pendientes después de soltar el nivel.
	for frame in 30:
		OS.delay_msec(10)
		await get_tree().process_frame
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


# El tiempo de vuelo depende de la altura del próximo apoyo. Apuntar al
# centro y aterrizar un metro antes deja espacio para cambiar de dirección.
func _precision() -> void:
	await key(KEY_2)
	Input.action_press("up")
	Input.action_press("sprint")
	var jumps := 0
	var pl := rig.player
	for i in 14 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if panel.complete or not panel.clean:
			break
		var next := panel.current.gates[panel.index]
		var to := next.frame.origin - panel._previous
		pl.head.rotation.y = atan2(-to.x, -to.z)
		if jumps == panel.index:
			var height := to.y - next.half_size.y
			var vy := pl.FOOT_JUMP_FORCE
			var air_time := (vy + sqrt(maxf(0, vy * vy - 2 * pl.GRAVITY * height))) / pl.GRAVITY
			if to.slide(Vector3.UP).length() < pl.SPRINT_SPEED * air_time + 1.1:
				jumps += 1
				await key(KEY_SPACE)
	Input.action_release("up")
	Input.action_release("sprint")
	check(panel.complete and panel.clean, "seis plataformas con cambio de altura y dirección")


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
	await _steer_and_stop()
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
	for i in 6 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if panel._previous.z < -41.5:
			break
	var stand := InputEventAction.new()
	stand.action = &"crouch"
	Input.parse_input_event(stand)
	check(panel.index == 1 and rig.player.on_board, "pasa la barra del descenso en tabla")
	await _steer_and_stop()
	print("METRICA descenso ", panel._previous, " pasos ", panel.index)
	check(panel.complete and panel.best.has(4), "curvas y frenada del descenso")


# Completar la curva con el mouse simulado y frenar dentro del rectángulo.
func _steer_and_stop(relay := false) -> void:
	var finish := panel.current.handoff - 1 if relay else panel.current.gates.size() - 1
	Input.action_press("up")
	for i in 9 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if panel.complete or (relay and panel.in_flight()):
			break
		var to := panel.current.gates[panel.index].frame.origin - panel._previous
		if panel.index == finish and to.length() < 2.6:
			Input.action_release("up")
			Input.action_press("down")
		else:
			if panel.index < finish and to.z > -2.0:
				var following := panel.current.gates[panel.index + 1].frame.origin - panel._previous
				to = to.lerp(following, (2.0 + to.z) / 4.0)
			rig.player.head.rotation.y = atan2(-to.x, -to.z)
	Input.action_release("up")
	Input.action_release("down")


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

	await _fly_course()
	check(panel.complete and panel.best.has(7), "nueve aros y aterrizaje en Posición")


func _fly_course() -> void:
	var drone := rig.drone
	# Vuelo en Posición desde la salida. Apuntar un metro más allá de cada
	# aro permite cruzar su plano. Descender sólo encima de la plataforma.
	Input.action_press("throttle_down")
	await wait(0.15)
	drone.flight_controller._on_arm_input()
	Input.action_release("throttle_down")
	for i in 65 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if panel.complete:
			break
		var gate := panel.current.gates[panel.index]
		var goal := gate.frame.origin
		if gate.kind == CourseGate.Kind.RING:
			goal -= gate.frame.basis.z * 1.0
		else:
			goal.y = 3.4 if (goal - panel._previous).slide(Vector3.UP).length() > 1.15 else -0.25
		var diff := goal - panel._previous
		if panel.index == maxi(panel.current.handoff, 0) and panel._previous.y < goal.y - 0.25:
			diff.z = 0.0
		var target := diff * 1.25 - drone.linear_velocity * 0.15
		var horizontal := Vector2(target.x, target.z).limit_length(3.2)
		_axis("roll_left", "roll_right", horizontal.x / 5.0)
		_axis("pitch_down", "pitch_up", horizontal.y / 5.0)
		_axis("throttle_down", "throttle_up", clampf(target.y / 2.5, -1.0, 1.0))
	for action in ["roll_left", "roll_right", "pitch_down", "pitch_up", "throttle_down", "throttle_up"]:
		Input.action_release(action)


func _axis(low: String, high: String, amount: float) -> void:
	Input.action_release(low)
	Input.action_release(high)
	if absf(amount) > 0.01:
		Input.action_press(low if amount < 0.0 else high, absf(amount))


func _relay() -> void:
	await key(KEY_9)
	await key(KEY_T)
	await wait(0.16)
	await _steer_and_stop(true)
	print("METRICA relevo ", panel.index, " ", panel._previous)
	check(panel.in_flight() and rig.view == PilotRig.View.DRONE, "frenar el skate entrega el control al dron")
	if not panel.in_flight():
		return
	await _fly_course()
	var review := panel.review
	check(panel.complete and panel.best.has(8) and review.best.has(8), "relevo y fantasma registrados")
	check(review.telemetry and review.peak > 3.0 and review.distance > 80 and review.distance < 100, "telemetría sin contar el cambio de vehículo")
	if not panel.complete:
		return
	var time := panel.elapsed
	await key(KEY_V)
	check(get_tree().paused and review.playing and review.slow, "la repetición congela la partida")
	await key(KEY_L)
	check(not review.slow and is_equal_approx(panel.elapsed, time), "velocidad normal sólo en la repetición")
	await key(KEY_ESCAPE)
	check(not get_tree().paused and not review.playing and not panel.get_parent().is_paused_by_menu(), "cierra sin abrir la pausa")
	await key(KEY_R)
	Input.action_press("up")
	await wait(0.66)
	Input.action_release("up")
	check(review._ghost.visible and review.best[8].size() > 80, "fantasma en la pasada siguiente")
	await key(KEY_G)
	check(not review._ghost.visible, "ocultar fantasma")


func _patrol() -> void:
	await key(KEY_F4)
	await wait(0.4)
	check(panel.current.layout == PracticeTrack.Layout.STEALTH and is_instance_valid(panel.patrol), "patio de práctica")
	var patrol := panel.patrol
	var at := patrol.global_position
	var stone := Stone.new()
	panel.add_child(stone)
	stone.global_position = at + Vector3(-2, -3.8, 0)
	await wait(0.46)
	check(patrol.state == SchoolPatrol.State.INVESTIGATE and patrol.last_contact.distance_to(at + Vector3(-2, -4.2, 0)) < 0.3,
			"la primera caída de la piedra desvía la patrulla")
	await key(KEY_R)
	check(not is_instance_valid(patrol) and panel.patrol.training, "reinicio sin duplicar patrullas")
