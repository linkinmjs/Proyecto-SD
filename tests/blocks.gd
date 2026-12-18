# Piezas para bocetar niveles (Block, Ramp, QuarterPipe): cada cara y cada borde responden según su
# marca, la rampa y el quarter tienen la forma que dice la caja, a pie la rampa se sube y se baja
# derecho y parejo, ningún corte deja triángulos degenerados, un hueco se atraviesa, la escena
# guarda solo lo que se configuró y el nivel base arranca.
# Correr con: tests/run_headless.sh tests/blocks.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"

const TEMPLATE := "res://levels/template/level_template.tscn"
# Zona libre del piso exterior del sandbox (y = 0.48)
const FLOOR_Y := 0.48
const BASE := Vector3(150.0, FLOOR_Y, -40.0)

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


func player() -> Player:
	return (get_tree().current_scene as Level).local_rig.player


func state() -> String:
	return String(player().player_state_machine.state.name)


# Agrega la pieza apoyada en el piso, con el centro en BASE + offset
func add(piece: Block, box: Vector3, offset := Vector3.ZERO, yaw_deg := 0.0) -> Block:
	piece.size = box
	piece.position = BASE + offset + Vector3.UP * box.y * 0.5
	piece.rotation.y = deg_to_rad(yaw_deg)
	get_tree().current_scene.add_child(piece)
	return piece


func remove(piece: Node) -> void:
	piece.queue_free()
	await frames(5)


func put(pos: Vector3, dir: Vector3, mount: bool, vel := Vector3.ZERO) -> void:
	var pl := player()
	pl.respawn_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), pos)
	pl.respawn(mount)
	await frames(2)
	pl.velocity = vel


class Run:
	var wallride := 0
	var vert := 0
	var grind := 0
	var sideways := false
	var air := 0
	var fell := false
	var max_y := -99.0
	var min_z := 99999.0
	var closest_x := 999.0
	var end := Vector3.ZERO

	func _to_string() -> String:
		return "wallride=%d vert=%d grind=%d%s aire=%d cae=%s max_y=%.2f fin=%s" % [wallride, vert, grind,
				" (cruzado)" if sideways else "", air, fell, max_y, end.snapped(Vector3.ONE * 0.01)]


func run(n: int) -> Run:
	var r := Run.new()
	var pl := player()
	for i in ticks(n):
		await get_tree().physics_frame
		r.wallride += int(pl.wallride_active)
		r.vert += int(pl.on_vert_surface and pl.is_on_floor())
		r.grind += int(pl.grinding)
		r.sideways = r.sideways or (pl.grinding and pl.grind_sideways)
		r.air += int(state() == "InAir")
		r.fell = r.fell or state() == "Fallen"
		r.max_y = maxf(r.max_y, pl.global_position.y - FLOOR_Y)
		r.min_z = minf(r.min_z, pl.global_position.z)
		r.closest_x = minf(r.closest_x, absf(pl.global_position.x - BASE.x))
	r.end = pl.global_position - BASE
	return r


func hit(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(BASE + from, BASE + to, Layers.TERRAIN)
	return get_viewport().find_world_3d().direct_space_state.intersect_ray(query)


func _ready() -> void:
	await frames(20)
	await _faces()
	await _edges()
	await _ramp()
	await _ramp_on_foot()
	await _no_slivers()
	await _quarter_pipe()
	await _hole_and_drone()
	_saved_scene()
	await _template()
	print("\nRESULTADO blocks: %d fallas" % fails)
	await finish_simulation(fails)


func _faces() -> void:
	print("== 1. Caras: cada una responde por su marca")
	var block := Block.new()
	block.face_right = Surface.Type.WALLRIDE
	add(block, Vector3(2.0, 3.0, 14.0))
	await frames(10)
	await put(BASE + Vector3(1.8, 2.3, 6.0), Vector3.FORWARD, true, Vector3(-2, 1, -5))
	var r := await run(120)
	print("  derecha: ", r)
	check(r.wallride > ticks(30) and not r.fell, "la cara marcada se patina de costado")
	await put(BASE + Vector3(-1.8, 2.3, 6.0), Vector3.FORWARD, true, Vector3(2, 1, -5))
	r = await run(120)
	print("  izquierda: ", r)
	check(r.wallride == 0 and r.closest_x < 1.5, "la de enfrente, sin marcar, no (y la tocó)")

	block.face_right = Surface.Type.PLAIN
	block.face_left = Surface.Type.WALLRIDE
	await put(BASE + Vector3(-1.8, 2.3, 6.0), Vector3.FORWARD, true, Vector3(2, 1, -5))
	r = await run(120)
	check(r.wallride > ticks(30), "al cambiar la marca de cara, cambia")
	await remove(block)

	# Girada 90°: la derecha de la pieza (+X) queda mirando a -Z
	block = Block.new()
	block.face_right = Surface.Type.WALLRIDE
	add(block, Vector3(2.0, 3.0, 14.0), Vector3.ZERO, 90.0)
	await frames(10)
	await put(BASE + Vector3(6.0, 2.3, -1.8), Vector3.LEFT, true, Vector3(-5, 1, 2))
	r = await run(120)
	print("  girada: ", r)
	check(r.wallride > ticks(30), "girada 90°, la marca gira con la pieza")

	block.rotation = Vector3.ZERO
	var up := Vector3.UP
	check(block.surface_layers_at(up) == Layers.TERRAIN, "el techo es piso común aunque la pieza tenga marcas")
	check(Surface.layers_of(block, Vector3.RIGHT) & Layers.WALLRIDE != 0 and Surface.layers_of(block, Vector3.LEFT) & Layers.WALLRIDE == 0,
			"Surface distingue las caras")
	var wall := get_tree().current_scene.get_node("TestBlocks/WallrideWall/Wall")
	check(Surface.layers_of(wall, up) & Layers.WALLRIDE != 0, "y un objeto común sigue respondiendo por su capa")
	await remove(block)


func _edges() -> void:
	print("== 2. Bordes: grind y slide solo donde se marcó")
	# Se llega desde afuera del borde: reapareciendo encima, se engancharía antes de tener velocidad
	var block := Block.new()
	block.edge_left = true
	add(block, Vector3(3.0, 1.0, 14.0))
	await frames(10)
	await put(BASE + Vector3(-1.5, 1.5, 8.2), Vector3.FORWARD, true, Vector3(0, 0, -7))
	var r := await run(50)
	print("  izquierdo: ", r)
	check(r.grind > ticks(25) and not r.sideways, "el borde marcado se grindea")
	await put(BASE + Vector3(-2.4, 1.5, 6.0), Vector3(1, 0, -1), true, Vector3(5, 0, -5))
	r = await run(40)
	print("  izquierdo, cruzado: ", r)
	check(r.grind > 0 and r.sideways, "entrando cruzado es un slide")
	await put(BASE + Vector3(1.5, 1.5, 8.2), Vector3.FORWARD, true, Vector3(0, 0, -7))
	r = await run(50)
	print("  derecho: ", r)
	check(r.grind == 0, "el borde sin marcar, no")
	await put(BASE + Vector3(-1.5, 1.5, 8.2), Vector3.FORWARD, true, Vector3(0, 0, -7))
	r = await run(30)
	check(player().grinding, "a mitad de un grind...")
	block.edge_left = false
	await frames(5)
	check(not player().grinding and player().velocity.length() > 5.0, "si el borde deja de existir, sigue en el aire con su velocidad")
	await put(BASE + Vector3(-1.5, 1.5, 8.2), Vector3.FORWARD, true, Vector3(0, 0, -7))
	r = await run(50)
	check(r.grind == 0, "al desmarcarlo deja de grindearse")
	block.edge_back = true
	block.edge_front = true
	await frames(5)
	for z: float in [-7.0, 7.0]:
		await put(BASE + Vector3(-1.2, 1.4, z), Vector3.RIGHT, true, Vector3(5, 0, 0))
		r = await run(25)
		check(r.grind > ticks(8), "borde de %s" % ("atrás" if z < 0.0 else "frente"))
	await remove(block)


func _ramp() -> void:
	print("== 3. Rampa: la forma sale de la caja")
	var ramp := Ramp.new()
	ramp.edge_right = true
	add(ramp, Vector3(4.0, 2.0, 5.0))
	await frames(10)
	check(absf(ramp.angle_deg - 21.8) < 0.1, "2 m de alto en 5 de largo son 21,8° (%.1f)" % ramp.angle_deg)
	var middle := hit(Vector3(0, 5, 0), Vector3(0, -1, 0))
	check(not middle.is_empty() and absf(middle.position.y - FLOOR_Y - 1.0) < 0.01, "a mitad de camino mide la mitad")
	check(not middle.is_empty() and absf(rad_to_deg((middle.normal as Vector3).angle_to(Vector3.UP)) - 21.8) < 0.2, "y tiene esa inclinación")
	for on_board: bool in [false, true]:
		await put(BASE + Vector3(0, 0.1, 5.0), Vector3.FORWARD, on_board)
		await frames(15)
		act("up", true)
		var r := await run(110 if on_board else 240)
		act("up", false)
		print("  ", "skate: " if on_board else "a pie: ", r)
		check(r.max_y > 1.9 and r.min_z < BASE.z - 2.5 and not r.fell, "se sube %s y se pasa del otro lado" % ("en skate" if on_board else "a pie"))
		check(r.vert == 0, "como pendiente común")
	# El borde del costado acompaña la pendiente: desde arriba, bajando
	await put(BASE + Vector3(2.0, 2.1, -1.9), Vector3.BACK, true, Vector3(0, -1, 6))
	var slide := await run(40)
	print("  borde: ", slide)
	check(slide.grind > ticks(15), "el borde del costado se grindea en bajada")
	ramp.face_front = Surface.Type.VERT
	await frames(5)
	var slope := Vector3(0, 5, 2).normalized()
	check(Surface.layers_of(ramp, slope) & Layers.VERT != 0, "la pendiente se puede marcar como transición")
	await remove(ramp)


## Camina derecho `seconds` segundos. Devuelve cuánto se corrió al costado y, en ese tramo de la
## pendiente, en cuántos ticks subió o bajó distinto que lo normal.
func walk(from: Vector3, dir: Vector3, seconds: float) -> Dictionary:
	await put(from, dir, false)
	await frames(20)
	var pl := player()
	var start := pl.global_position
	act("up", true)
	var sideways := 0.0
	var steps := PackedFloat32Array()
	var last := start
	for i in int(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		var at := pl.global_position
		sideways = maxf(sideways, absf((at - start).dot(dir.cross(Vector3.UP))))
		# En plena pendiente, ya a velocidad de crucero
		if absf(at.z - BASE.z) < 0.8:
			steps.append(at.y - last.y)
		last = at
	act("up", false)
	var sorted := steps.duplicate()
	sorted.sort()
	var usual: float = sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0
	var uneven := 0
	for step in steps:
		if absf(step - usual) > 0.002:
			uneven += 1
	return {"sideways": sideways, "steps": steps.size(), "usual": usual, "uneven": uneven}


func _ramp_on_foot() -> void:
	print("== 3b. Rampa a pie: derecho y sin escalones")
	var ramp := add(Ramp.new(), Vector3(4.0, 1.5, 4.0))
	await frames(5)
	for x: float in [-1.5, 0.0, 1.5]:
		var up := await walk(BASE + Vector3(x, 0.05, 3.5), Vector3(0, 0, -1), 2.2)
		check(up["sideways"] < 0.01 and up["steps"] > 20 and up["usual"] > 0.0,
				"se sube sin correrse al costado, desde %.1f (%.3f m)" % [x, up["sideways"]])
		var down := await walk(BASE + Vector3(x, 1.45, -1.6), Vector3(0, 0, 1), 2.2)
		check(down["sideways"] < 0.01 and down["steps"] > 20 and down["usual"] < 0.0,
				"y se baja igual (%.3f m)" % down["sideways"])
		# Uno puede haber: al cruzar la unión de los dos triángulos de la pendiente
		check(down["uneven"] <= 1, "parejo, no a escalones (%d de %d ticks distintos)" % [down["uneven"], down["steps"]])
	await remove(ramp)


## El alto del triángulo más fino de la malla, que es la misma que la de la colisión.
func thinnest(piece: Block) -> float:
	var faces := (piece.get_meshes()[1] as Mesh).get_faces()
	var least := INF
	for i in range(0, faces.size(), 3):
		var a := faces[i + 1] - faces[i]
		var b := faces[i + 2] - faces[i]
		var longest := maxf(maxf(a.length(), b.length()), a.distance_to(b))
		least = minf(least, a.cross(b).length() / maxf(longest, 0.000001))
	return least


func _no_slivers() -> void:
	print("== 3c. Ningún corte deja triángulos degenerados")
	for scene: String in ["ramp", "quarter_pipe", "arch", "tube", "ring"]:
		var least := INF
		for box: Vector3 in [Vector3.ZERO, Vector3(4, 1.5, 4), Vector3(10, 3, 7.3), Vector3(6.1, 0.7, 2.9), Vector3(3, 3, 3), Vector3(5, 2.5, 5)]:
			var piece := (load("res://levels/blocks/%s.tscn" % scene) as PackedScene).instantiate() as Block
			add(piece, box if box != Vector3.ZERO else piece.size)
			await frames(3)
			least = minf(least, thinnest(piece))
			await remove(piece)
		check(least > 0.0001, "%s: el más fino mide %.2f mm" % [scene, least * 1000.0])


func _quarter_pipe() -> void:
	print("== 4. Quarter pipe: se entra desde el piso, se vuelve y se sale por el labio")
	var quarter := QuarterPipe.new()
	add(quarter, Vector3(8.0, 2.5, 5.0))
	await frames(10)
	var foot := hit(Vector3(0, 5, 2.4), Vector3(0, -1, 2.4))
	check(not foot.is_empty() and foot.position.y - FLOOR_Y < 0.02, "la curva nace a ras del piso")
	var deck := hit(Vector3(0, 5, -2.2), Vector3(0, -1, -2.2))
	check(not deck.is_empty() and absf(deck.position.y - FLOOR_Y - 2.5) < 0.01, "y atrás hay plataforma, a la altura de la caja")
	await put(BASE + Vector3(0, 0.1, 3.2), Vector3.FORWARD, true, Vector3(0, 0, -6))
	var r := await run(200)
	print("  a 6 m/s: ", r)
	check(r.max_y > 1.0 and r.max_y < 2.5 and r.air == 0 and not r.fell, "a 6 m/s sube sin llegar al labio (%.2f m)" % r.max_y)
	check(r.vert > ticks(20) and r.end.z > 2.5, "y vuelve rodando al piso")
	await put(BASE + Vector3(0, 0.1, 5.0), Vector3.FORWARD, true, Vector3(0, 0, -10))
	r = await run(300)
	print("  a 10 m/s: ", r)
	check(r.max_y > 2.8 and r.air > 0 and not r.fell, "a 10 m/s sale por el labio (%.2f m) y cae bien" % r.max_y)

	quarter.edge_front = true
	await frames(5)
	var lip := BASE + Vector3(-5.0, 3.0, 2.5 - quarter.curve_length())
	await put(lip, Vector3.RIGHT, true, Vector3(6, 0, 0))
	r = await run(40)
	print("  coping: ", r)
	check(r.grind > ticks(20), "el coping marcado se grindea")
	check(Surface.layers_of(quarter, Vector3.FORWARD) & Layers.VERT == 0, "la pared de atrás no es transición")
	check(quarter._get_configuration_warnings().is_empty(), "sin avisos con largo suficiente")
	quarter.size.z = 2.0
	check(not quarter._get_configuration_warnings().is_empty(), "avisa si la curva no entra en el largo")
	await remove(quarter)


func _hole_and_drone() -> void:
	print("== 5. Huecos y dron")
	var block := Block.new()
	block.face_front = Surface.Type.WALLRIDE
	var hole := Block.new()
	hole.operation = CSGShape3D.OPERATION_SUBTRACTION
	hole.size = Vector3(2.0, 2.0, 2.0)
	block.add_child(hole)
	add(block, Vector3(6.0, 4.0, 1.0))
	await frames(10)
	check(hit(Vector3(0, 2, 5), Vector3(0, 2, -5)).is_empty(), "el hueco se atraviesa")
	check(not hit(Vector3(2, 2, 5), Vector3(2, 2, -5)).is_empty(), "la pared alrededor, no")
	check(hole.material == block.material, "el hueco toma la grilla de la pieza")
	var drone := (get_tree().current_scene as Level).local_rig.drone
	drone._place(Transform3D(Basis.IDENTITY, BASE + Vector3(2.0, 4.6, 0.0)))
	await frames(90)
	var height := drone.global_position.y - FLOOR_Y
	check(height > 3.95 and height < 4.4, "el dron se apoya arriba (%.2f m)" % height)
	drone._place(Transform3D(Basis.IDENTITY, BASE + Vector3(2.0, 2.0, 2.0)))
	drone.linear_velocity = Vector3(0, 2, -12)
	await frames(40)
	check(drone.global_position.z > BASE.z + 0.4, "y contra la pared choca (z=%.2f)" % (drone.global_position.z - BASE.z))
	await remove(block)


func _saved_scene() -> void:
	print("== 6. La escena guarda solo lo que se configuró")
	for kind: Block in [Block.new(), Ramp.new(), QuarterPipe.new()]:
		kind.size = Vector3(5, 3, 6)
		kind.face_right = Surface.Type.WALLRIDE
		kind.edge_back = true
		get_tree().current_scene.add_child(kind)
		var packed := PackedScene.new()
		packed.pack(kind)
		var saved: Array[String] = []
		for i in packed.get_state().get_node_property_count(0):
			saved.append(String(packed.get_state().get_node_property_name(0, i)))
		saved.sort()
		check(packed.get_state().get_node_count() == 1 and saved == ["edge_back", "face_right", "script", "size"],
				"%s: %s" % [kind.get_script().get_global_name(), ", ".join(saved)])
		var copy := kind.duplicate() as Block
		get_tree().current_scene.add_child(copy)
		check(copy.find_children("*", "CSGPolygon3D", true, false).size() == kind.find_children("*", "CSGPolygon3D", true, false).size()
				and copy.get_child_count(true) == kind.get_child_count(true) and copy.material != kind.material,
				"y duplicada no repite lo que se arma solo (%d hijos)" % copy.get_child_count(true))
		copy.free()
		kind.free()
	for path: String in ["block", "ramp", "quarter_pipe"]:
		var piece := (load("res://levels/blocks/%s.tscn" % path) as PackedScene).instantiate() as Block
		get_tree().current_scene.add_child(piece)
		check(piece._get_configuration_warnings().is_empty() and piece.use_collision and piece.collision_layer & Layers.TERRAIN != 0,
				"%s.tscn arranca lista y sin avisos" % path)
		piece.free()


func _template() -> void:
	print("== 7. El nivel base")
	check(get_tree().change_scene_to_file(TEMPLATE) == OK, "abre")
	await frames(60)
	var level := get_tree().current_scene as Level
	check(level != null and level.local_rig != null, "tiene su participante")
	var pl := player()
	check(pl.is_on_floor() and absf(pl.global_position.y) < 0.05, "el jugador está parado en el piso, en y = 0 (%.3f)" % pl.global_position.y)
	check(level.local_rig.drone.global_position.y > -0.05 and level.local_rig.drone.global_position.y < 0.5, "y el dron también (%.2f)" % level.local_rig.drone.global_position.y)
	check(get_tree().get_nodes_in_group(&"debug_spawn").size() == 1, "con un punto de teleport")
	act("up", true)
	await frames(60)
	act("up", false)
	check(pl.global_position.length() > 1.0, "y se camina")
