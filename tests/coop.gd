# Prueba el circuito sin red en la copia del runner. Usa la física real del
# skate, el dron y las piedras. Reubica al piloto al comienzo de cada tramo.
extends Node

var fails := 0
var run: BlockRun
var p: Player
var d: Drone


func check(ok: bool, message: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + message)
	if not ok:
		fails += 1


func wait(seconds: float) -> void:
	for tick in ceili(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func action(key: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = key
	event.pressed = pressed
	Input.parse_input_event(event)


func at(position: Vector3, board := false) -> void:
	p.respawn(board)
	p.global_position = position + Vector3.UP * 0.05
	await wait(0.18)


func _ready() -> void:
	get_tree().create_timer(90).timeout.connect(func() -> void:
		print("RESULTADO coop: se agotó el tiempo")
		get_tree().quit(1))
	await wait(0.15)
	var err := get_tree().change_scene_to_file(BlockNet.LOBBY)
	await wait(0.3)
	var menu := get_tree().current_scene
	menu._cycle(0, -1)
	menu._cycle(1, 1)
	menu._cycle(2, 1)
	check(err == OK and menu.look == Creature.read_profile(), "la apariencia persiste")
	check(BlockNet.join("0.1") != OK and not BlockNet.connecting, "IP inválida no inicia la conexión")
	get_tree().change_scene_to_file(BlockNet.RUN)
	await wait(0.35)
	run = get_tree().current_scene
	p = run.local_rig.player
	d = run.local_rig.drone
	check(run.pilots.size() == 1 and not BlockNet.online and p.is_on_floor(), "piloto individual en el piso")
	check(run.room.exit.position.y == 2.5 and not run.room.bridges[0].visible, "salida y puentes cerrados")
	BlockNet.act(0, &"sd", 0)
	check(run.progress.count() == 0, "no se puede recoger desde lejos")
	await _pool()
	await _next()
	await _event()
	await _next()
	await _sentries()
	await _next()
	await _crossing()
	await _next()
	check(run.progress.kind() == BlockProgress.Kind.POOL and run.progress.number == 4 and run.progress.count() == 0,
			"otra vuelta con las tres memorias")
	print("RESULTADO coop: %d fallas" % fails)
	get_tree().unload_current_scene()
	for frame in 30:
		OS.delay_msec(10)
		await get_tree().process_frame
	get_tree().quit(fails)


func _pool() -> void:
	await at(BlockMap.PAD)
	check(run.progress.switches == 0, "a pie no activa la placa")
	action("mount", true)
	await wait(0.05)
	action("mount", false)
	await wait(0.1)
	check(p.on_board and run.progress.switches == BlockProgress.SKATE and run.room.bridges[0].collision_layer == Layers.TERRAIN,
			"subirse al skate en la placa construye el primer puente")
	run.local_rig.toggle_view()
	Input.action_press("throttle_down")
	await wait(0.1)
	d.flight_controller._on_arm_input()
	Input.action_release("throttle_down")
	Input.action_press("throttle_up", 0.8)
	await wait(1.85)
	Input.action_release("throttle_up")
	Input.action_press("pitch_down")
	Input.action_press("roll_right", 0.42)
	await wait(1.42)
	Input.action_release("pitch_down")
	Input.action_release("roll_right")
	await wait(0.45)
	print("  Dron en ", d.global_position, " aro en ", BlockMap.HOOP)
	check(d.is_flying() and run.progress.switches == BlockProgress.BOTH and run.room.bridges[1].visible,
			"llegar volando al aro habilita el segundo puente")
	run.local_rig.toggle_view()
	d.flight_controller._on_disarm_input()
	# Salto real desde la primera pasarela a la isla.
	await jump_from(Vector3(-5, 0, -18.7), Vector3.FORWARD, 0.45)
	for i in 3:
		await at(BlockMap.CARDS[i] + Vector3.BACK)
		action("interact", true)
		await wait(0.06)
		action("interact", false)
		await wait(0.1)
		check(run.progress.count() == i + 1 and not run.room.cards[i].visible, "SD %d con E" % (i + 1))
		BlockNet.act(0, &"sd", i)
		check(run.progress.count() == i + 1, "no duplica la misma tarjeta")
	p.global_position.y = -3.0
	await wait(0.25)
	check(p.global_position.distance_to(p.respawn_transform.origin) < 0.2 and run.progress.count() == 3,
			"caer devuelve al piloto y conserva el progreso")


func _event() -> void:
	check(run.progress.kind() == BlockProgress.Kind.TRICKS and run.progress.remaining == 0, "el reloj espera el primer truco")
	BlockNet.act(0, &"ollie", 0)
	check(run.progress.points == 0, "descarta mensajes del mapa anterior")
	await at(Vector3(0, 0, -6), true)
	action("jump", true)
	await wait(0.62)
	action("jump", false)
	await wait(1.7)
	check(run.progress.points == 100 and run.progress.remaining > 0, "un ollie inicia el evento")
	run.progress.fly_through(1)
	run.progress.fly_through(1)
	check(run.progress.points == 250, "los aros pagan una vez por intento")
	run.progress.remaining = 0.02
	await wait(0.08)
	BlockNet.act(1, &"ollie", 0)
	check(run.progress.attempt == 1 and run.progress.points == 0 and run.progress.switches == 0,
			"tiempo agotado, aros disponibles y truco tardío descartado")
	p.trick_feed.add(SkateTricks.OLLIE)
	d.trick_feed.add(DroneManeuvers.ROLL)
	d.trick_feed.add(DroneManeuvers.DIVE)
	await wait(0.1)
	check(run.progress.points == BlockProgress.TARGET and run.progress.complete(), "skate y dron suman en el reintento")


func _sentries() -> void:
	await at(BlockMap.ENEMIES[0] * Vector3(1, 0, 1))
	check(p.global_position.distance_to(p.respawn_transform.origin) < 0.2, "el campo del guardián devuelve al piloto")
	for i in 3:
		var target: Vector3 = BlockMap.ENEMIES[i]
		await at(Vector3(target.x, 0, target.z + 8))
		p.stones.cooldown.stop()
		p.stones.throw()
		await wait(0.65)
		check(run.progress.count() == i + 1, "la piedra derriba al guardián %d" % (i + 1))


func jump_from(point: Vector3, forward: Vector3, height: float) -> void:
	await at(point)
	p.head.rotation.y = atan2(-forward.x, -forward.z)
	p.velocity = forward * 5.5
	action("up", true)
	action("sprint", point.y < height)
	action("jump", true)
	await wait(0.08)
	action("jump", false)
	await wait(0.48)
	action("up", false)
	action("sprint", false)
	await wait(0.61)
	check(p.is_on_floor() and absf(p.global_position.y - height) < 0.12 and p.global_position.z < point.z - 2.8,
			"salto desde %s a %s" % [point, p.global_position])


func _crossing() -> void:
	await jump_from(Vector3(-2, 0, -8.8), Vector3.FORWARD, 0.5)
	await jump_from(Vector3(-4, 0.5, -16), Vector3.FORWARD, 1.1)
	await jump_from(Vector3(-3, 1.1, -22), Vector3.FORWARD, 1.5)
	await jump_from(Vector3(2, 1.5, -28), Vector3.FORWARD, 1.0)
	await jump_from(Vector3(2, 1, -34), Vector3.FORWARD, 0.5)
	await jump_from(Vector3(1, 0.5, -39), Vector3.FORWARD, 0.0)
	await at(BlockMap.FINISH)
	check(run.progress.complete(), "B abre la salida")


func _next() -> void:
	var previous := run.room
	var number := run.progress.number
	await wait(0.6)
	check(previous.exit.position.y > 7, "objetivo cumplido y puerta abierta")
	await at(Vector3(0, 0, -52))
	check(run.progress.sealing, "se cierra el pasillo")
	await wait(1.85)
	check(not is_instance_valid(previous) and run.progress.number == number + 1 and p.global_position.z > 0,
			"se libera el mapa y aparece el siguiente sin perder al piloto")
