# Interacción con `interact` (E): agarrar y dejar el dron, levantar la patineta, el cartel del HUD
# y los casos en que no se puede (dron armado, de espaldas, detrás de una pared).
# Correr con: tests/run_headless.sh tests/interaction.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"

# Zona libre del piso exterior (y = 0.48), lejos de los bloques del sandbox
const BASE := Vector3(150.0, 0.48, 40.0)

var fails := 0
var pl: Player
var drone: Drone
var level: Level
var rig: PilotRig


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)


func frames(n: int) -> void:
	for i in ticks(n):
		await get_tree().physics_frame


func key(action: String, pressed: bool) -> void:
	var ev := InputEventKey.new()
	# La primera tecla de la acción (puede tener antes un botón de gamepad)
	for bound in InputMap.action_get_events(action):
		if bound is InputEventKey:
			ev.physical_keycode = (bound as InputEventKey).physical_keycode
			break
	ev.keycode = ev.physical_keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)


func tap(action: String) -> void:
	key(action, true)
	await frames(3)
	key(action, false)
	await frames(6)


## Jugador a pie en `at`, mirando hacia -Z (yaw 0) salvo que se pida otro yaw.
func stand_at(at: Vector3, yaw_deg: float = 0.0) -> void:
	pl.respawn_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), at + Vector3.UP * 0.1)
	pl.respawn(false)
	await frames(20)


func put_drone(at: Vector3) -> void:
	if drone.stowed:
		drone.deploy(Transform3D(Basis.IDENTITY, at))
	else:
		drone._place(Transform3D(Basis.IDENTITY, at))
	await frames(40)


func focus_name() -> String:
	var f := pl.interactor.focus
	return String(f.get_parent().name) if f != null else "nada"


func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func build_wall(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "ProbeWall"
	body.collision_layer = Layers.TERRAIN
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 0.2)
	shape.shape = box
	body.add_child(shape)
	get_tree().current_scene.add_child(body)
	body.global_position = at + Vector3.UP * 1.5
	return body


func _ready() -> void:
	await frames(20)
	pl = get_tree().get_first_node_in_group("player") as Player
	level = get_tree().current_scene as Level
	rig = level.local_rig
	drone = rig.drone
	var hint := level.get_node("HintLayer/Hint") as Label

	print("== 1. El dron en el piso, cerca y de frente, se enfoca")
	check(drone.pilot == pl, "el nivel le asignó el dron al jugador")
	await stand_at(BASE)
	await put_drone(BASE + Vector3(0, 0.1, -1.5))
	check(pl.interactor.focus == drone.interactable, "foco en el dron (foco=%s)" % focus_name())
	check(pl.interactor.get_prompt() == &"PROMPT_DRONE_PICK_UP", "cartel de agarrar (%s)" % pl.interactor.get_prompt())
	check(pl.hud_interact_prompt.text == "PROMPT_DRONE_PICK_UP", "el HUD muestra el cartel (%s)" % pl.hud_interact_prompt.text)
	check(tr("PROMPT_DRONE_PICK_UP") != "PROMPT_DRONE_PICK_UP", "el cartel está traducido (%s)" % tr("PROMPT_DRONE_PICK_UP"))
	check(hint.text == tr("GAME_HINT_PLAYER") and hint.text != "GAME_HINT_PLAYER", "ayuda de teclas del jugador")

	print("== 2. E lo guarda")
	await tap("interact")
	check(drone.stowed and pl.carried_drone == drone, "dron guardado y a cargo del jugador")
	check(not drone.visible and not drone.can_process(), "oculto y sin procesar")
	check(pl.interactor.focus == null and pl.hud_interact_prompt.text == "", "sin foco ni cartel (foco=%s)" % focus_name())
	check(hint.text == tr("GAME_HINT_PLAYER_CARRYING"), "la ayuda de teclas ofrece dejarlo")
	rig.toggle_view()
	check(rig.view == PilotRig.View.PLAYER and pl.input_enabled, "con el dron guardado no se pasa a su vista")
	await tap("toggle_arm")
	check(not drone.flight_controller.state_armed, "guardado no se arma")
	await tap("respawn")
	check(drone.stowed and not drone.recharge.is_running(), "guardado no se lo puede dar por perdido")

	print("== 3. E en otro lugar lo deja en el piso, delante")
	await stand_at(BASE + Vector3(12, 0, 0))
	await tap("interact")
	await frames(60)
	var ahead := drone.global_position - pl.global_position
	check(not drone.stowed and pl.carried_drone == null and drone.visible and drone.can_process(), "dron de vuelta en el mundo")
	check(absf(flat_distance(drone.global_position, pl.global_position) - Player.DRONE_DEPLOY_DISTANCE) < 0.2 and ahead.z < -1.0,
			"queda a %.2f m delante (offset=%s)" % [flat_distance(drone.global_position, pl.global_position), ahead.snapped(Vector3.ONE * 0.01)])
	check(drone.global_position.y > BASE.y and drone.global_position.y < BASE.y + 0.3 and drone.linear_velocity.length() < 0.1,
			"apoyado en el piso y quieto (y=%.2f v=%.2f)" % [drone.global_position.y, drone.linear_velocity.length()])
	check(not drone.flight_controller.state_armed, "queda desarmado")
	check(hint.text == tr("GAME_HINT_PLAYER"), "la ayuda de teclas vuelve a la normal")
	rig.toggle_view()
	check(rig.view == PilotRig.View.DRONE and hint.text == tr("GAME_HINT_DRONE"), "ya en el mundo, se puede pasar a su vista")
	rig.toggle_view()

	print("== 4. Armado no se agarra")
	drone.flight_controller.state_armed = true
	await frames(3)
	check(pl.interactor.focus == drone.interactable and pl.interactor.get_prompt() == &"PROMPT_DRONE_DISARM_FIRST",
			"enfocado pero pide desarmar (%s)" % pl.interactor.get_prompt())
	await tap("interact")
	check(not drone.stowed and pl.carried_drone == null, "E no lo guarda")
	drone.flight_controller.state_armed = false
	await frames(30)
	await tap("interact")
	check(drone.stowed, "desarmado, E lo guarda")

	print("== 5. Hay que tenerlo de frente, salvo que esté pegado")
	await stand_at(BASE)
	await put_drone(BASE + Vector3(0, 0.1, 2.0))
	check(not drone.stowed and pl.carried_drone == null, "si el dron vuelve al mundo por otro camino, el jugador deja de llevarlo")
	check(pl.interactor.focus == null, "a 2 m de espaldas no se enfoca (foco=%s)" % focus_name())
	await put_drone(BASE + Vector3(0, 0.1, 0.7))
	check(pl.interactor.focus == drone.interactable, "a 0.7 m de espaldas sí (foco=%s)" % focus_name())
	await put_drone(BASE + Vector3(0, 0.1, -4.0))
	check(pl.interactor.focus == null, "a 4 m de frente queda fuera de alcance (foco=%s)" % focus_name())

	print("== 6. Detrás de una pared no se agarra")
	var wall := build_wall(BASE + Vector3(0, 0, -1.0))
	await put_drone(BASE + Vector3(0, 0.1, -2.0))
	check(pl.interactor.focus == null, "con pared en el medio no se enfoca (foco=%s)" % focus_name())
	wall.queue_free()
	await frames(5)
	check(pl.interactor.focus == drone.interactable, "sin la pared, sí (foco=%s)" % focus_name())

	print("== 7. Dar el dron por perdido: se recarga y vuelve al inventario")
	drone.recharge_seconds = 1.0
	await put_drone(BASE + Vector3(30, 5.0, 30))
	await tap("respawn")
	check(drone.stowed and pl.carried_drone == null and drone.recharge.is_running(), "desaparece y empieza la recarga")
	check(hint.text == tr("GAME_HINT_PLAYER_NO_DRONE") and hint.text != "GAME_HINT_PLAYER_NO_DRONE", "la ayuda de teclas no lo ofrece")
	await tap("interact")
	check(drone.stowed, "mientras tanto no hay dron para dejar")
	await frames(60)
	check(pl.carried_drone == drone and not drone.recharge.is_running(), "al terminar lo tiene encima")
	check(hint.text == tr("GAME_HINT_PLAYER_CARRYING"), "y la ayuda vuelve a ofrecer dejarlo")
	await tap("interact")
	await frames(40)
	check(not drone.stowed and pl.interactor.focus == drone.interactable, "lo deja en el piso y se puede volver a agarrar (foco=%s)" % focus_name())

	var held := InputEventJoypadButton.new()
	held.button_index = JOY_BUTTON_BACK
	held.pressed = true
	for event in InputMap.action_get_events("respawn"):
		if event is InputEventJoypadButton:
			held.button_index = (event as InputEventJoypadButton).button_index
	Input.parse_input_event(held)
	await frames(6)
	drone.recharge.stop()
	drone.deploy(Transform3D(Basis.IDENTITY, BASE + Vector3(0, 0.1, -1.5)))
	await frames(10)
	await tap("respawn")
	check(drone.stowed, "la tecla responde aunque el mando tenga apretado el botón de esa acción")
	held = held.duplicate() as InputEventJoypadButton
	held.pressed = false
	Input.parse_input_event(held)
	await frames(70)
	await tap("interact")
	await frames(40)

	print("== 8. Sin lugar adelante, se deja hacia un costado y nunca dentro de la pared")
	await tap("interact")
	check(drone.stowed and pl.carried_drone == drone, "guardado otra vez")
	wall = build_wall(BASE + Vector3(0, 0, -0.8))
	await frames(5)
	await tap("interact")
	await frames(60)
	var dp := drone.global_position
	check(not drone.stowed and dp.z > BASE.z - 0.5, "no atraviesa la pared (pos=%s)" % (dp - BASE).snapped(Vector3.ONE * 0.01))
	check(flat_distance(dp, pl.global_position) >= Player.DROP_MIN_DISTANCE - 0.05 and dp.y > BASE.y,
			"a %.2f m del jugador y sobre el piso" % flat_distance(dp, pl.global_position))
	wall.queue_free()

	print("== 9. La patineta caída se levanta con E")
	await put_drone(BASE + Vector3(40, 0.1, 0))
	pl.respawn_transform = Transform3D(Basis.IDENTITY, BASE + Vector3.UP * 0.1)
	pl.respawn(true)
	await frames(20)
	pl.player_state_machine.transition_to("Fallen", {"knockback": Vector3.FORWARD})
	await frames(90)
	var boards := get_tree().get_nodes_in_group("world_board")
	var board := boards[0] as WorldBoard if boards.size() == 1 else null
	check(board != null and board.board_owner == pl and not pl.has_board_equipped, "la tabla quedó en el mundo a nombre del jugador")
	if board != null:
		check(board.get_parent() == pl.get_parent(), "es hermana del jugador en el nivel")
		# El jugador se para a un metro de donde quedó la tabla, mirándola (-Z)
		pl.velocity = Vector3.ZERO
		pl.global_position = Vector3(board.global_position.x, BASE.y + 0.05, board.global_position.z + 1.0)
		pl.head.rotation.y = 0.0
		await frames(20)
		check(pl.interactor.focus == board.interactable and pl.interactor.get_prompt() == &"PROMPT_BOARD_PICK_UP",
				"foco en la tabla (foco=%s cartel=%s)" % [focus_name(), pl.interactor.get_prompt()])
		await tap("interact")
		await frames(5)
		check(pl.has_board_equipped and get_tree().get_nodes_in_group("world_board").is_empty(), "tabla recuperada y fuera del mundo")
		check(pl.interactor.focus == null, "sin foco (foco=%s)" % focus_name())

	print("== 10. Una tabla ajena no se puede levantar")
	pl.respawn(true)
	await frames(20)
	pl.player_state_machine.transition_to("Fallen", {"knockback": Vector3.FORWARD})
	await frames(90)
	boards = get_tree().get_nodes_in_group("world_board")
	if boards.size() == 1:
		board = boards[0] as WorldBoard
		board.board_owner = null
		pl.velocity = Vector3.ZERO
		pl.global_position = Vector3(board.global_position.x, BASE.y + 0.05, board.global_position.z + 1.0)
		pl.head.rotation.y = 0.0
		await frames(20)
		check(pl.interactor.focus == null, "la tabla sin dueño no se enfoca (foco=%s)" % focus_name())
		board.board_owner = pl
		await frames(3)
		check(pl.interactor.focus == board.interactable, "con dueño, sí")
	else:
		check(false, "no apareció la tabla (%d)" % boards.size())

	print("\nRESULTADO interacción: %d fallas" % fails)
	await finish_simulation(fails)
