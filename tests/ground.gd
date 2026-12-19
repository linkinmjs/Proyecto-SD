# Terrenos donde no se patina (GroundPatch: agua, pasto y escombros): a pie se cruzan más lento, la
# patineta se frena con su inercia y el jugador la guarda solo, no se puede volver a subir hasta
# salir, y lo que sobresale de la capa (piedras, rieles) sirve para cruzar.
# Correr con: tests/run_headless.sh tests/ground.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"

# Zona libre del piso exterior del sandbox (y = 0.48)
const FLOOR_Y := 0.48
const BASE := Vector3(150.0, FLOOR_Y, -40.0)
const NAMES: Dictionary[Ground.Type, String] = {Ground.Type.WATER: "agua", Ground.Type.GRASS: "pasto", Ground.Type.RUBBLE: "escombros"}

var fails := 0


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


func tap(a: String) -> void:
	act(a, true)
	await frames(2)
	act(a, false)
	await frames(2)


func player() -> Player:
	return (get_tree().current_scene as Level).local_rig.player


func state() -> String:
	return String(player().player_state_machine.state.name)


# Una capa apoyada en el piso, con el centro en BASE + offset
func patch(type: Ground.Type, box := Vector3(8.0, 0.15, 20.0), offset := Vector3.ZERO) -> GroundPatch:
	var ground := GroundPatch.new()
	ground.type = type
	ground.size = box
	ground.position = BASE + offset + Vector3.UP * box.y * 0.5
	get_tree().current_scene.add_child(ground)
	await frames(5)
	return ground


func block(box: Vector3, offset := Vector3.ZERO) -> Block:
	var piece := Block.new()
	piece.size = box
	piece.position = BASE + offset + Vector3.UP * box.y * 0.5
	get_tree().current_scene.add_child(piece)
	await frames(5)
	return piece


func remove(piece: Node) -> void:
	piece.queue_free()
	await frames(5)


func put(offset: Vector3, mount: bool, vel := Vector3.ZERO) -> void:
	var pl := player()
	pl.respawn_transform = Transform3D(Basis.IDENTITY, BASE + offset)
	pl.respawn(mount)
	await frames(2)
	pl.velocity = vel


# Velocidad a pie hacia adelante, ya estabilizada
func walk_speed(run: bool) -> float:
	act("up", true)
	act("sprint", run)
	await frames(60)
	var from := player().global_position
	await frames(30)
	var speed := from.distance_to(player().global_position) / 0.5
	act("up", false)
	act("sprint", false)
	await frames(5)
	return speed


func _ready() -> void:
	await frames(20)
	await _on_foot()
	await _on_board()
	await _getting_back_on()
	await _strips_and_stones()
	await _over_it()
	await _slope()
	await _piece()
	print("\nRESULTADO ground: %d fallas" % fails)
	await finish_simulation(fails)


func _on_foot() -> void:
	print("== 1. A pie se cruza, más lento")
	var pl := player()
	await put(Vector3(0, 0.05, 9), false)
	var plain := await walk_speed(false)
	await put(Vector3(0, 0.05, 9), false)
	var plain_run := await walk_speed(true)
	var factors: Dictionary[Ground.Type, float] = {Ground.Type.WATER: pl.WATER_FOOT_SPEED, Ground.Type.GRASS: pl.GRASS_FOOT_SPEED, Ground.Type.RUBBLE: pl.RUBBLE_FOOT_SPEED}
	for type: Ground.Type in NAMES:
		var ground := await patch(type)
		await put(Vector3(0, 0.05, 9), false)
		await frames(5)
		check(pl.ground_effects.current == type and absf(pl.global_position.y - FLOOR_Y) < 0.03, "%s: se pisa el piso de abajo (y=%.3f)" % [NAMES[type], pl.global_position.y - FLOOR_Y])
		var slow := await walk_speed(false)
		await put(Vector3(0, 0.05, 9), false)
		var slow_run := await walk_speed(true)
		print("  caminando %.2f → %.2f, corriendo %.2f → %.2f m/s" % [plain, slow, plain_run, slow_run])
		check(absf(slow / plain - factors[type]) < 0.03 and absf(slow_run / plain_run - factors[type]) < 0.03, "y frena lo que dice el ajuste (%.2f)" % factors[type])
		if type == Ground.Type.WATER:
			await _jumping(slow_run)
		await remove(ground)


func _jumping(walking: float) -> void:
	# Un salto y otro justo al aterrizar, barriendo el momento de a un tick. `flight` es lo que dura
	# el primero, medido en la primera vuelta.
	var flight := 0
	var jumps := 0
	var worst := 0.0
	for delay in range(-4, 7):
		await put(Vector3(0, 0.05, 9), false)
		act("up", true)
		act("sprint", true)
		await frames(40)
		await _hop()
		if flight == 0:
			while not player().is_on_floor():
				await get_tree().physics_frame
				flight += 1
			await frames(5)
			await _hop()
		for i in flight + delay:
			await get_tree().physics_frame
		await _hop()
		for i in ticks(40):
			await get_tree().physics_frame
			worst = maxf(worst, Vector2(player().velocity.x, player().velocity.z).length())
			jumps += int(i == ticks(10) and not player().is_on_floor())
		act("up", false)
		act("sprint", false)
		await frames(40)
	print("  saltando al aterrizar: hasta %.2f m/s (%d de 11 salieron)" % [worst, jumps])
	check(jumps >= 5 and worst < walking * 1.01, "saltar no es una forma de ir más rápido")


func _hop() -> void:
	act("jump", true)
	for i in 4:
		await get_tree().physics_frame
	act("jump", false)
	await get_tree().physics_frame


# Cae desde varias alturas y cuenta los ticks en el piso con otro terreno que el esperado. Al
# aterrizar, el cuerpo se hunde unos centímetros por un instante.
func fall_misses(floor_height: float, mount: bool, expected: Ground.Type) -> int:
	var misses := 0
	for height: float in [0.2, 0.5, 1.0, 2.0, 4.0]:
		await put(Vector3(0, floor_height + height, 0), mount)
		var on_floor := false
		for i in ticks(90):
			await get_tree().physics_frame
			# El terreno se consulta al empezar el tick siguiente al del aterrizaje
			if on_floor and player().is_on_floor() and player().ground_effects.current != expected:
				misses += 1
			on_floor = player().is_on_floor()
	return misses


class Ride:
	var stop := 0.0        # metros adentro de la capa hasta guardar la tabla
	var seconds := 0.0
	var fell := false
	var air := 0
	var top := 0.0


# Entra por el frente de una capa de 20 m de largo y mide hasta que guarda la patineta
func ride(speed: float, hold: Array[String] = [], limit := 240) -> Ride:
	var r := Ride.new()
	var pl := player()
	await put(Vector3(0, 0.05, 12), true, Vector3(0, 0, -speed))
	for a in hold:
		act(a, true)
	var entered := -1
	for i in ticks(limit):
		await get_tree().physics_frame
		r.fell = r.fell or state() == "Fallen"
		r.air += int(state() == "InAir")
		r.top = maxf(r.top, pl.get_ground_speed())
		if entered < 0 and pl.ground_effects.stops_board():
			entered = i
		if entered >= 0 and not pl.on_board:
			r.seconds = (i - entered) / float(Engine.physics_ticks_per_second)
			break
	r.stop = BASE.z + 10.0 - pl.global_position.z
	for a in hold:
		act(a, false)
	return r


func _on_board() -> void:
	print("== 2. En patineta se frena con su inercia y la guarda")
	var pl := player()
	for type: Ground.Type in NAMES:
		var ground := await patch(type)
		var r := await ride(10.0)
		print("  %s a 10 m/s: guarda la tabla a los %.1f m, en %.2f s" % [NAMES[type], r.stop, r.seconds])
		check(not pl.on_board and r.stop > 1.0 and r.stop < 6.0 and not r.fell, "%s: rueda unos metros, la guarda y no se cae" % NAMES[type])
		check(pl.has_board_equipped and not pl.skate_pivot.visible and get_tree().get_nodes_in_group("world_board").is_empty(), "la lleva encima")
		await frames(5)
		check(state() in ["Idle", "Walk"], "queda de pie (%s)" % state())
		var slow := await ride(5.0)
		check(slow.stop > 0.0 and slow.stop < r.stop * 0.6, "más despacio, frena antes (%.1f m)" % slow.stop)
		await remove(ground)

	var ground := await patch(Ground.Type.GRASS)
	var free := await ride(10.0)
	var pushing := await ride(10.0, ["up", "sprint"] as Array[String])
	print("  empujando: %.1f m (sin tocar nada, %.1f)" % [pushing.stop, free.stop])
	check(not pl.on_board and pushing.stop < free.stop + 5.0 and pushing.top < 14.0, "empujar no alcanza para seguir")
	var jumping := await ride(10.0, ["jump"] as Array[String])
	check(jumping.air == 0 and not pl.on_board, "no se puede saltar con las ruedas clavadas")
	var crouched := await ride(10.0, ["crouch"] as Array[String])
	check(not pl.on_board and not crouched.fell, "agachado también la guarda (%.1f m)" % crouched.stop)
	await put(Vector3(0, 0.05, 12), true, Vector3(0, 0, -10))
	act("crouch", true)
	await frames(100)
	check(state() == "Crouch" and not pl.on_board, "y sigue agachado, a pie")
	act("crouch", false)
	await frames(20)
	await remove(ground)


func _getting_back_on() -> void:
	print("== 3. No se vuelve a subir hasta salir")
	var pl := player()
	var ground := await patch(Ground.Type.WATER)
	await put(Vector3(0, 0.05, 0), false)
	await frames(10)
	await tap("mount")
	check(not pl.on_board, "adentro, la tecla no la saca")
	check(pl.hud_board_status.text == "%s · %s" % [tr("PLAYER_STATE_FOOT"), tr("GROUND_WATER")] and tr("GROUND_WATER") != "GROUND_WATER", "y la pantalla dice por qué (%s)" % pl.hud_board_status.text)
	await put(Vector3(0, 0.05, 12), false)
	await frames(10)
	check(tr(pl.hud_board_status.text) == tr("PLAYER_STATE_FOOT"), "afuera ya no")
	await tap("mount")
	check(pl.on_board, "y se sube")
	await remove(ground)


func _strips_and_stones() -> void:
	print("== 4. Franjas y piedras")
	var pl := player()
	var ground := await patch(Ground.Type.GRASS, Vector3(8.0, 0.15, 1.0))
	await put(Vector3(0, 0.05, 4), true, Vector3(0, 0, -10))
	await frames(40)
	print("  franja de 1 m a 10 m/s: sale a %.1f m/s" % pl.get_ground_speed())
	check(pl.on_board and pl.global_position.z < BASE.z - 1.0, "con velocidad, una franja de 1 m se pasa")
	await put(Vector3(0, 0.05, 2), true, Vector3(0, 0, -4))
	await frames(60)
	check(not pl.on_board, "despacio, no")
	await remove(ground)

	ground = await patch(Ground.Type.WATER)
	for height: float in [0.15, 0.4]:
		var stone := await block(Vector3(2.0, height, 2.0))
		await put(Vector3(0, height + 0.05, 0), false)
		await frames(15)
		check(pl.ground_effects.current == Ground.Type.NONE, "una piedra de %.2f m en el agua queda seca" % height)
		await tap("mount")
		check(pl.on_board, "y arriba se puede subir a la patineta")
		var misses := await fall_misses(height, true, Ground.Type.NONE)
		check(misses == 0 and pl.on_board, "también al caerle encima (%d ticks mojados)" % misses)
		await remove(stone)
	var sunk := await fall_misses(0.0, false, Ground.Type.WATER)
	check(sunk == 0, "y al caer al agua, se pisa agua desde el primer instante (%d ticks en seco)" % sunk)
	var path := await block(Vector3(2.0, 0.15, 20.0))
	await put(Vector3(0, 0.2, 9), true, Vector3(0, 0, -10))
	await frames(60)
	check(pl.on_board and pl.global_position.z < BASE.z + 2.0, "y por un camino a ras del agua se patina")
	await remove(path)
	await remove(ground)


func _over_it() -> void:
	print("== 5. Por arriba")
	var pl := player()
	var ground := await patch(Ground.Type.WATER, Vector3(8.0, 0.15, 4.0))
	await put(Vector3(0, 0.05, 3.5), true, Vector3(0, 0, -10))
	pl.velocity.y = 4.5
	pl.player_state_machine.transition_to("InAir", {"takeoff": true})
	var slowest := 99.0
	for i in ticks(70):
		await get_tree().physics_frame
		slowest = minf(slowest, absf(pl.velocity.z))
		if pl.global_position.z < BASE.z - 3.0:
			break
	check(pl.on_board and slowest > 9.0 and pl.global_position.z < BASE.z - 2.0, "un salto la pasa sin perder velocidad (%.1f m/s)" % slowest)
	await remove(ground)

	ground = await patch(Ground.Type.WATER)
	var rail := (load("res://levels/props/grind_rail/grind_rail.tscn") as PackedScene).instantiate() as GrindRail
	(rail.get_node("Start") as Marker3D).position = Vector3(0, 0.12, 8)
	(rail.get_node("End") as Marker3D).position = Vector3(0, 0.12, -8)
	rail.position = BASE
	get_tree().current_scene.add_child(rail)
	await frames(5)
	# Desde afuera: reapareciendo encima, se engancharía antes de tener velocidad
	await put(Vector3(0, 0.8, 9.5), true, Vector3(0, 0, -8))
	var grind := 0
	for i in ticks(60):
		await get_tree().physics_frame
		grind += int(pl.grinding)
	check(grind > ticks(40) and pl.velocity.length() > 6.0, "un riel bajo, metido en el agua, se grindea igual")
	await remove(rail)
	await remove(ground)


func _slope() -> void:
	print("== 6. En una pendiente")
	var pl := player()
	var ramp := Ramp.new()
	ramp.size = Vector3(6, 6, 20)
	ramp.position = BASE + Vector3.UP * 3.0
	get_tree().current_scene.add_child(ramp)
	var ground := GroundPatch.new()
	ground.type = Ground.Type.GRASS
	ground.size = Vector3(6, 0.15, 14)
	ground.rotation.x = atan2(6.0, 20.0)
	ground.position = BASE + Vector3(0, 3.0, 0) + ground.basis.y * 0.075
	get_tree().current_scene.add_child(ground)
	await frames(10)
	await put(Vector3(0, 6.1, -10.5), true, Vector3(0, 0, 8))
	await frames(150)
	print("  bajando: en z=%.1f, terreno %d" % [pl.global_position.z - BASE.z, pl.ground_effects.current])
	check(not pl.on_board and pl.ground_effects.current == Ground.Type.GRASS, "acompaña la rampa y frena también en bajada")
	await remove(ground)
	await remove(ramp)


func _piece() -> void:
	print("== 7. La pieza")
	var level := get_tree().current_scene
	for file: String in ["water", "grass", "rubble"]:
		var piece := (load("res://levels/blocks/%s.tscn" % file) as PackedScene).instantiate() as GroundPatch
		level.add_child(piece)
		check(Ground.Type.find_key(piece.type) == file.to_upper() and piece._get_configuration_warnings().is_empty(), "%s.tscn arranca lista y sin avisos" % file)
		piece.size = Vector3(5, 0.3, 7)
		var packed := PackedScene.new()
		packed.pack(piece)
		var saved: Array[String] = []
		for i in packed.get_state().get_node_property_count(0):
			saved.append(String(packed.get_state().get_node_property_name(0, i)))
		saved.sort()
		# El agua es el tipo por defecto: no hace falta guardarlo
		check(packed.get_state().get_node_count() == 1 and saved == (["script", "size"] if file == "water" else ["script", "size", "type"]), "y guarda solo lo suyo: %s" % ", ".join(saved))
		piece.free()

	var ground := await patch(Ground.Type.WATER)
	var query := PhysicsRayQueryParameters3D.create(BASE + Vector3(0, 5, 0), BASE + Vector3(0, -1, 0), Layers.TERRAIN)
	var hit := ground.get_world_3d().direct_space_state.intersect_ray(query)
	check(not hit.is_empty() and absf(hit.position.y - FLOOR_Y) < 0.01, "no es sólida: el dron y las demás piezas se apoyan en el piso")
	await put(Vector3(0, 0.05, 0), false)
	await frames(15)
	check(player().ground_effects.current == Ground.Type.WATER, "se pisa")
	ground.type = Ground.Type.RUBBLE
	await frames(5)
	check(player().ground_effects.current == Ground.Type.RUBBLE, "cambiarle el tipo cambia lo que se pisa")
	ground.size = Vector3(0.2, 0.15, 0.2)
	ground.position.x += 3.0
	ground._refresh()
	await frames(5)
	check(player().ground_effects.current == Ground.Type.NONE, "y el tamaño, hasta dónde llega")
	await remove(ground)

	# Al llevar el nivel a Blender, las matas y los cascotes no pueden salir como objetos sueltos
	for type: Ground.Type in NAMES:
		var exported := await patch(type)
		var gltf := GLTFState.new()
		var _error := GLTFDocument.new().append_from_scene(exported, gltf)
		check(gltf.get_meshes().size() == 1 and gltf.get_nodes().size() < 10, "%s se exporta a glTF como una sola malla (%d nodos)" % [NAMES[type], gltf.get_nodes().size()])
		await remove(exported)
