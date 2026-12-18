# Registro desde la escuela, sigilo y guardado aislado del archivo del jugador.
extends Node

var fails := 0
var level: Level
var folder := "user://tests/film-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]


func check(ok: bool, label: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + label)
	if not ok:
		fails += 1


func wait(time: float) -> void:
	for i in ceili(time * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func put(at: Vector3) -> void:
	var player := level.local_rig.player
	player.respawn_transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.04)
	player.respawn(false)
	await wait(0.08)


func load_school() -> void:
	get_tree().change_scene_to_file(LevelCatalog.get_scene_path("chapter_3"))
	await get_tree().scene_changed
	await wait(0.36)
	level = get_tree().current_scene as Level
	level.mission.roll.archive_dir = folder


func _ready() -> void:
	await wait(0.22)
	await load_school()
	var roll := level.mission.roll
	var shot := Image.create(160, 90, false, Image.FORMAT_RGB8)
	shot.fill(Color("#679191"))
	for i in PhotoRoll.FREE_LIMIT:
		check(roll.expose("", shot), "toma libre")
	check(not roll.expose("", shot) and not roll.has_evidence(), "el límite de tomas libres conserva espacio para el registro")
	level.mission.collect("school")
	await wait(3.36)
	check(level.mission.running and is_zero_approx(level.mission.extracting), "la SD sin registro no alcanza")
	check(roll.expose("DESKS", shot) and roll.has_evidence(), "se reserva espacio para pupitres")
	level.mission.fail()
	check(roll.pending.is_empty() and PhotoRoll.files(folder).is_empty(), "se pierde el material pendiente")
	await load_school()
	await _sight()
	await _cover()
	await load_school()
	roll = level.mission.roll
	roll.expose("SCHOOL", shot)
	roll.expose("SCHOOL", shot)
	roll.expose("SHELTER", shot)
	check(roll.pending.size() == 2, "otra toma del mismo motivo reemplaza la anterior")
	level.mission.extracted.disconnect(level._on_extracted)
	level.mission.collect("school")
	await wait(3.36)
	check(roll.saved == 2 and roll.pending.is_empty() and PhotoRoll.files(folder).size() == 2, "extracción guarda dos archivos")
	var another := PhotoRoll.new()
	another.archive_dir = folder
	another.expose("SCHOOL", shot)
	another.save("chapter_3")
	check(PhotoRoll.files(folder).size() == 3 and not another.failed, "una salida posterior no sobrescribe")
	await _archive()
	for file in PhotoRoll.files(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	await _archive()
	print("RESULTADO fieldwork: %d fallas" % fails)
	get_tree().unload_current_scene()
	for frame in 30:
		OS.delay_msec(10)
		await get_tree().process_frame
	get_tree().quit(fails)


func _sight() -> void:
	var eye := level.local_rig.fpv_camera
	for key in ["SCHOOL", "DESKS", "SHELTER"]:
		var point := level.get_node(key) as Marker3D
		eye.global_position = Vector3(0, 3, -9.2)
		eye.look_at(point.global_position)
		level.field_camera._find_focus()
		check(level.field_camera.subject == key, "encuadra " + key)
	eye.global_position = Vector3(3.5, 0.48, -4.65)
	eye.look_at(level.get_node("SCHOOL").global_position)
	level.field_camera._find_focus()
	check(level.field_camera.subject.is_empty(), "un muro bloquea el encuadre aunque se apunte al cartel")


func _cover() -> void:
	var patrol := SchoolPatrol.new()
	patrol.position = Vector3(3.2, 2.4, -15.5)
	patrol.training = true
	level.add_child(patrol)
	patrol._direction = Vector3.BACK
	await put(Vector3(3.2, 0, -8.0))
	await wait(0.5)
	check(patrol.state == SchoolPatrol.State.SUSPECT and patrol.suspicion < 1.0, "la detección no es inmediata")
	for i in 2 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if patrol.state == SchoolPatrol.State.CHASE:
			break
	check(patrol.state == SchoolPatrol.State.CHASE, "contacto sostenido inicia la persecución")
	var known := patrol.last_contact
	await put(Vector3(3.2, 0, -5.34))
	await wait(0.15)
	check(patrol.state == SchoolPatrol.State.INVESTIGATE and patrol.last_contact.is_equal_approx(known),
			"al perder de vista al jugador sigue hasta el último contacto")
	await put(Vector3.ZERO)
	await wait(2.8)
	check(patrol.state == SchoolPatrol.State.SEARCH and patrol.catches == 0, "busca sin adivinar la posición detrás del muro")
	await wait(3.8)
	check(patrol.state == SchoolPatrol.State.WATCH, "vuelve a la ronda")
	patrol.queue_free()


func _archive() -> void:
	var menu := preload("res://gui/archive_menu.tscn").instantiate()
	menu.folder = folder
	add_child(menu)
	await wait(0.12)
	if PhotoRoll.files(folder).is_empty():
		check(menu.picture == null and not menu.get_node("Row/Data/Nav").visible, "archivo vacío")
	else:
		check(menu.files.size() == 3 and menu.picture.get_size() == Vector2(160, 90), "archivo lee el JPEG")
		menu.get_node("Row/Data/Nav/Prev").pressed.emit()
		check(menu.index == 2 and menu.picture != null, "recorre el archivo hacia atrás")
	menu.queue_free()
	await wait(0.06)
