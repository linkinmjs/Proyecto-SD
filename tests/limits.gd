# Hasta dónde puede ir el jugador (PlayerLimits), sobre el nivel base: caer por un hueco del piso al
# abismo, tocar un pozo puesto a mano o caer donde no hay nada lo devuelven a su punto de aparición;
# afuera de la zona de juego corre una cuenta regresiva que se corta al volver.
# Correr con: tests/run_headless.sh tests/limits.gd (ver tests/README.md)
extends Node

const TEMPLATE := "res://levels/template/level_template.tscn"
const START := Vector3(0, 0.05, 0)

var fails := 0
## Las veces que volvió, con el motivo
var returns: Array[PlayerLimits.Reason] = []


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)


func frames(n: int) -> void:
	for i in ticks(n):
		await get_tree().physics_frame


func act(a: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = pressed
	Input.parse_input_event(ev)


func level() -> Level:
	return get_tree().current_scene as Level


func player() -> Player:
	return level().local_rig.player


func limits() -> PlayerLimits:
	return level().local_rig.limits


func message() -> Control:
	return limits().get_node("Message") as Control


func shade() -> float:
	return (limits().get_node("Shade") as ColorRect).color.a


# El punto de aparición queda en START; el jugador, en `at`
func put(at: Vector3, mount: bool, vel := Vector3.ZERO) -> void:
	var pl := player()
	pl.respawn_transform = Transform3D(Basis.IDENTITY, at)
	pl.respawn(mount)
	pl.respawn_transform.origin = START
	returns.clear()
	await frames(4)
	pl.velocity = vel


# Espera a que vuelva y devuelve cuántos segundos tardó, o INF si no volvió
func until_back(limit: float) -> float:
	var waited := 0.0
	while returns.is_empty() and waited < limit:
		await get_tree().physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	return waited if not returns.is_empty() else INF


func add(piece: Node3D, at: Vector3) -> Node3D:
	piece.position = at
	level().get_node("Blocks").add_child(piece)
	await frames(5)
	return piece


func zone(size: Vector2, at: Vector3, seconds := 2.0) -> PlayZone:
	var made := PlayZone.new()
	made.size = size
	made.seconds = seconds
	return await add(made, at) as PlayZone


func remove(piece: Node) -> void:
	piece.queue_free()
	await frames(5)


func at_start() -> bool:
	var flat := player().global_position - START
	return flat.length() < 0.2 and player().velocity.length() < 0.5


func _ready() -> void:
	await frames(5)
	get_tree().change_scene_to_file(TEMPLATE)
	await frames(30)
	var _discard := limits().sent_back.connect(func(reason: PlayerLimits.Reason) -> void: returns.append(reason))
	await _floor_hole()
	await _pit()
	await _zone()
	await _zone_shapes()
	_saved_scene()
	print("\nRESULTADO limits: %d fallas" % fails)
	get_tree().quit(fails)


func _floor_hole() -> void:
	print("== 1. Un hueco en el piso y el abismo")
	var pl := player()
	await frames(60)
	check(returns.is_empty() and pl.is_on_floor(), "el nivel arranca con el jugador en el piso")
	var floor_piece := level().get_node("Floor") as LevelFloor
	check(not floor_piece.can_mark(&"face_front") and floor_piece.material == LevelFloor.MATERIAL, "el piso es una pieza sin marcas, con la grilla de siempre")
	var hole := _hole()
	floor_piece.add_child(hole)
	await frames(10)

	for mount: bool in [false, true]:
		var how := "en patineta" if mount else "a pie"
		await put(Vector3(0, 0.05, -10), mount)
		await frames(90)
		# Con una ventana larga: así solo la vacía la vuelta, no el tiempo que dura la caída
		var window := pl.trick_feed.window
		pl.trick_feed.window = 60.0
		pl.trick_feed.add(Trick.new(&"test", "TEST"))
		var seconds := 1.5 + await until_back(4.0)
		pl.trick_feed.window = window
		print("  %s: vuelve a los %.2f s" % [how, seconds])
		check(seconds < 4.0 and returns == [PlayerLimits.Reason.PIT], "%s cae por el hueco y vuelve" % how)
		check(at_start() and pl.on_board == mount, "al punto de aparición, quieto y como estaba")
		check(not pl.trick_feed.is_open(), "y se vacía la línea de trucos")
		check(shade() > 0.9, "con la pantalla en negro")
		await frames(60)
		check(returns.size() == 1 and shade() < 0.01 and at_start(), "que se aclara, y se sigue jugando")

	await put(Vector3(0, 0.05, -2), true, Vector3(0, 0, -9))
	var skated := await until_back(6.0)
	check(is_finite(skated), "patinando derecho al hueco también cae")
	await put(Vector3(2.8, 0.05, -2), true, Vector3(0, 0, -12))
	await frames(120)
	check(returns.is_empty() and pl.is_on_floor() and pl.global_position.z < -12.0, "por al lado del hueco se pasa (z=%.1f)" % pl.global_position.z)
	await remove(hole)
	await put(Vector3(0, 0.05, -10), false)
	await frames(60)
	check(returns.is_empty() and pl.is_on_floor(), "y sin el hueco, el piso vuelve a estar entero")

	(level().get_node("Abyss") as Node3D).position.y = -2000.0
	hole = _hole()
	floor_piece.add_child(hole)
	await frames(10)
	await put(Vector3(0, 0.05, -10), false)
	var lost := await until_back(20.0)
	check(is_finite(lost) and at_start(), "si abajo no hay nada, igual vuelve (%.1f s)" % lost)
	(level().get_node("Abyss") as Node3D).position.y = -20.5
	await remove(hole)


func _hole() -> Block:
	var hole := Block.new()
	hole.operation = CSGShape3D.OPERATION_SUBTRACTION
	hole.size = Vector3(4, 1.2, 4)
	hole.position = Vector3(0, 0, -10)
	return hole


func _pit() -> void:
	print("== 2. Un pozo puesto a mano")
	var pl := player()
	var pit := (load("res://levels/blocks/pit.tscn") as PackedScene).instantiate() as GroundPatch
	await add(pit, Vector3(0, pit.size.y * 0.5, -20))
	await put(Vector3(0, 0.05, -14), false)
	act("up", true)
	var walked := await until_back(5.0)
	var back := at_start()
	act("up", false)
	check(is_finite(walked) and back and not pl.on_board, "a pie: vuelve apenas lo toca")
	await frames(10)
	await put(Vector3(0, 0.05, -12), true, Vector3(0, 0, -10))
	var skated := await until_back(3.0)
	check(is_finite(skated) and pl.on_board, "en patineta: vuelve arriba de la patineta")
	await put(Vector3(0, 30.0, -20), false)
	check(is_finite(await until_back(6.0)), "cayendo de 30 m no lo atraviesa")
	await put(Vector3(6.0, 0.05, -20), false)
	await frames(30)
	check(returns.is_empty(), "al lado no pasa nada")
	var water := GroundPatch.new()
	water.size = Vector3(8, 1.2, 8)
	await add(water, pit.position)
	await put(Vector3(0, 0.05, -14), false)
	act("up", true)
	check(is_finite(await until_back(5.0)), "con agua encima sigue siendo un pozo")
	act("up", false)
	await remove(water)
	await remove(pit)


func _zone() -> void:
	print("== 3. La zona de juego")
	var pl := player()
	await put(Vector3(60, 0.05, 0), false)
	await frames(60)
	check(returns.is_empty() and not message().visible, "sin zona no hay límites")

	var area := await zone(Vector2(20, 30), Vector3.ZERO)
	await frames(180)
	check(returns.is_empty() and not message().visible, "estar afuera sin haber entrado no cuenta")
	await put(Vector3(9.5, 0.05, 14.5), false)
	await frames(60)
	check(not message().visible and is_inf(limits().time_left), "adentro, hasta la esquina, no pasa nada")
	pl.global_position = Vector3(9, 40, 0)
	pl.velocity = Vector3.ZERO
	await frames(30)
	check(not message().visible, "la altura no cuenta")

	await put(Vector3(8, 0.05, 0), false)
	pl.global_position.x = 12.0
	await frames(6)
	var count := message().get_child(1) as Label
	check(message().visible and count.text == "2", "al salir aparece la cuenta (%s)" % count.text)
	await frames(60)
	check(message().visible and count.text == "1" and returns.is_empty(), "y baja (%s)" % count.text)
	pl.global_position.x = 8.0
	await frames(6)
	check(not message().visible and returns.is_empty(), "si vuelve a tiempo se corta")
	pl.global_position.x = 12.0
	await frames(6)
	check(count.text == "2", "y al salir de nuevo empieza de cero")
	get_tree().paused = true
	var before := limits().time_left
	for i in 60:
		await get_tree().process_frame
	check(limits().time_left == before, "en pausa no corre")
	get_tree().paused = false
	var seconds := await until_back(4.0)
	check(returns == [PlayerLimits.Reason.OUT_OF_ZONE] and at_start() and absf(seconds - 1.9) < 0.2, "a los 2 s vuelve adentro (%.2f s)" % seconds)
	await frames(10)
	check(not message().visible, "y el cartel se va")

	await put(Vector3(8, 0.05, 0), true, Vector3(10, 0, 0))
	check(is_finite(await until_back(6.0)) and pl.on_board, "patinando, igual")
	await put(Vector3(8, 0.05, 0), false)
	pl.global_position.x = 12.0
	await frames(20)
	level().local_rig.set_view(PilotRig.View.DRONE)
	check(is_finite(await until_back(4.0)), "mirar por el dron no detiene la cuenta")
	level().local_rig.set_view(PilotRig.View.PLAYER)

	await put(Vector3(8, 0.05, 0), false)
	pl.global_position.x = 12.0
	await frames(20)
	await put(Vector3(50, 0.05, 0), false)
	await frames(180)
	check(returns.is_empty(), "un teletransporte del panel de debug no arrastra la cuenta")
	await remove(area)


func _zone_shapes() -> void:
	print("== 4. Formas de la zona")
	var pl := player()
	var a := await zone(Vector2(10, 10), Vector3.ZERO)
	var b := await zone(Vector2(10, 30), Vector3(10, 0, 10))
	await put(Vector3(4, 0.05, 0), false)
	for at: Vector3 in [Vector3(5.5, 0.05, 0), Vector3(14, 0.05, 24)]:
		pl.global_position = at
		await frames(10)
		check(is_inf(limits().time_left), "dos zonas pegadas valen como una (%.1f, %.1f)" % [at.x, at.z])
	pl.global_position = Vector3(0, 0.05, 10)
	await frames(10)
	check(not is_inf(limits().time_left), "y el rincón de la L queda afuera")
	await remove(a)
	await remove(b)

	var turned := await zone(Vector2(20, 4), Vector3.ZERO)
	turned.rotation.y = deg_to_rad(45.0)
	var along := turned.basis.x
	check(turned.contains(along * 9.0) and not turned.contains(Vector3(9, 0, 0)), "girada, sigue su forma")
	await put(Vector3.ZERO, false)
	pl.global_position = Vector3(8, 0.05, 0)
	await frames(5)
	await remove(turned)
	await frames(180)
	check(returns.is_empty() and not message().visible, "si la zona desaparece, la cuenta también")


func _saved_scene() -> void:
	print("== 5. Lo que se guarda")
	for path: String in ["res://levels/blocks/zone.tscn", "res://levels/blocks/pit.tscn"]:
		var piece := (load(path) as PackedScene).instantiate()
		level().add_child(piece)
		check(piece._get_configuration_warnings().is_empty(), "%s arranca sin avisos" % path.get_file())
		piece.set("size", Vector2(12, 7) if piece is PlayZone else Vector3(12, 1, 7))
		var packed := PackedScene.new()
		packed.pack(piece)
		var saved: Array[String] = []
		for i in packed.get_state().get_node_property_count(0):
			saved.append(String(packed.get_state().get_node_property_name(0, i)))
		saved.sort()
		check(packed.get_state().get_node_count() == 1 and saved == (["script", "size"] if piece is PlayZone else ["script", "size", "type"]), "y guarda solo lo suyo: %s" % ", ".join(saved))
		piece.free()
