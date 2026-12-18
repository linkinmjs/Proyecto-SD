# Los tres recorridos de introducción. Movimiento real hasta el objetivo.
# En los dos primeros se aísla la recogida. En la escuela se vuelve a pie sin reposicionar.
extends Node

var fails := 0
var level: Level
var player: Player


func check(ok: bool, label: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + label)
	if not ok:
		fails += 1


func wait(time: float) -> void:
	for i in ceili(time * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func put(at: Vector3) -> void:
	player.respawn_transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.04)
	player.respawn(false)
	await wait(0.12)


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	await wait(0.05)


func advance(z: float) -> void:
	for i in 4 * Engine.physics_ticks_per_second:
		if player.global_position.z < z:
			break
		await get_tree().physics_frame


func _ready() -> void:
	await wait(0.15)
	var ids := LevelCatalog.get_ids()
	check(ids.slice(0, 4) == PackedStringArray(LevelCatalog.CHAPTERS), "orden de campaña en el selector")
	for i in 3:
		var path := LevelCatalog.get_scene_path(ids[i])
		check(LevelCatalog.next_chapter(path) == ids[i + 1], "siguiente desde " + ids[i])
		get_tree().change_scene_to_file(path)
		await get_tree().scene_changed
		await wait(0.4)
		level = get_tree().current_scene as Level
		player = level.local_rig.player
		check(level.mission.running and level.mission.total == 1 and player.is_on_floor(), "salida con una memoria")
		check(level.get_node("HintLayer/Guide").visible, "guía de la acción")
		match i:
			0: await _courtyard()
			1: await _bus()
			2: await _school()
		if i == 2:
			await _return_from_school()
		else:
			await _extract()
	check(LevelCatalog.next_chapter(LevelCatalog.get_scene_path(ids[3])).is_empty() and
			LevelCatalog.next_chapter(LevelCatalog.get_scene_path("sandbox")).is_empty(), "fin de campaña y práctica libre")
	print("RESULTADO chapters: %d fallas" % fails)
	get_tree().unload_current_scene()
	# El mezclador usa tiempo real incluso con --fixed-fps. Dejar que retire
	# los sonidos pendientes después de soltar el nivel.
	for frame in 30:
		OS.delay_msec(10)
		await get_tree().process_frame
	get_tree().quit(fails)


func _courtyard() -> void:
	Input.action_press("up")
	await wait(4.15)
	check(player.global_position.z > -11 and player.global_position.z < -10, "la persiana detiene al jugador de pie")
	await key(KEY_CTRL, true)
	await advance(-12)
	await key(KEY_CTRL, false)
	await advance(-17.7)
	check(player.global_position.z < -17 and not player.is_crouching, "sale de abajo de la persiana")
	for z: float in [-17.7, -21.7]:
		await advance(z)
		await key(KEY_SPACE, true)
		await key(KEY_SPACE, false)
	await advance(-25.3)
	Input.action_release("up")
	await wait(0.45)
	print("METRICA patio ", player.global_position)
	check(player.is_on_floor() and player.global_position.y > 1.4, "dos saltos a pie hasta la memoria")


func _bus() -> void:
	await key(KEY_X, true)
	await key(KEY_X, false)
	Input.action_press("up")
	Input.action_press("sprint")
	await advance(-18.2)
	check(player.on_board and player.global_position.y > 1.9, "sube por la rampa con la tabla")
	await key(KEY_SPACE, true)
	await advance(-25)
	await key(KEY_SPACE, false)
	await advance(-37)
	Input.action_release("up")
	Input.action_release("sprint")
	Input.action_press("down")
	await wait(0.9)
	Input.action_release("down")
	print("METRICA anden ", player.global_position)
	check(player.is_on_floor() and player.global_position.y > 1.9 and player.global_position.z < -35, "salto al andén")
	await put(Vector3(4.9, 0, -33))
	Input.action_press("up")
	await advance(-46)
	Input.action_release("up")
	await wait(0.3)
	check(player.global_position.y > 1.9 and player.is_on_floor(), "desvío a pie si se falla el salto")


func _school() -> void:
	var drone := level.local_rig.drone
	var spot := level.get_node("Blocks/Escombros") as SearchSpot
	level.local_rig.set_view(PilotRig.View.DRONE)
	Input.action_press("throttle_down")
	await wait(0.2)
	drone.flight_controller._on_arm_input()
	Input.action_release("throttle_down")
	Input.action_press("throttle_up")
	await wait(1.1)
	Input.action_release("throttle_up")
	await wait(1.4)
	var subject := level.field_camera.subject
	check(subject == "SCHOOL", "el cartel queda en cuadro al levantar vuelo")
	# El servidor sin pantalla no renderiza un SubViewport.
	level.mission.roll.archive_dir = "user://tests/chapters"
	check(level.mission.roll.expose(subject, Image.create(16, 9, false, Image.FORMAT_RGB8)), "foto en la SD")
	Input.action_press("roll_right")
	for i in 24 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if spot.done:
			break
	Input.action_release("roll_right")
	print("METRICA orbita ", drone.global_position, " vueltas ", spot.scan.turns_done())
	check(drone.is_flying() and spot.done, "desde el inicio alcanza la órbita con acelerador y roll")
	level.local_rig.set_view(PilotRig.View.PLAYER)


# Caminar hasta la tarjeta y volver corriendo. Comprueba el recorrido con la
# patrulla activa sin teletransportar al jugador al otro lado de los muros.
func _return_from_school() -> void:
	level.mission.extracted.disconnect(level._on_extracted)
	Input.action_press("up")
	await advance(-9.95)
	Input.action_release("up")
	await wait(0.22)
	player.interactor.interact()
	await wait(0.44)
	check(level.mission.count() == 1, "recogida a pie entre los muros")
	check(not get_tree().get_nodes_in_group(&"sound_watch").is_empty(), "regreso con patrulla")
	Input.action_press("down")
	Input.action_press("sprint")
	for i in 3 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if player.global_position.z > -1.16:
			break
	Input.action_release("down")
	Input.action_release("sprint")
	await wait(3.65)
	check(is_instance_valid(level) and not level.mission.running and level.mission.roll.saved == 1,
			"extracción con foto a pie")
	if is_instance_valid(level):
		check(is_zero_approx(level.get_node("Umbral").light_energy), "se apagó el timbre de la escuela")


func _extract() -> void:
	for source in get_tree().get_nodes_in_group(Mission.CARDS):
		if source is SdCard:
			await put(source.global_position + Vector3.BACK * 0.55)
			player.interactor.interact()
			break
	await wait(0.15)
	check(level.mission.count() == 1 and level.get_node("HintLayer/Guide").text == "CHAPTER_RETURN", "recogida y vuelta")
	level.mission.extracted.disconnect(level._on_extracted)
	await put(Vector3.ZERO)
	await wait(3.25)
	check(not level.mission.running and level.mission.extracting >= 1.0, "extracción")
	# Darle tiempo al timbre a terminar después del traslado directo del test.
	await wait(2.25)
	check(is_zero_approx(level.get_node("Umbral").light_energy), "se apagó la luz del umbral")
