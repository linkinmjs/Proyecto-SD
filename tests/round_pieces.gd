# Piezas redondas para bocetar niveles (Tube y Arch): tienen la forma que dicen sus medidas, siguen
# redondas al estirar un solo eje, un poste se choca, el puente se cruza en patineta y por adentro
# del tubo y debajo del arco se camina, un tubo dentro de un Block le abre un hueco redondo, la
# escena guarda solo lo que se configuró, refrescar no acumula nodos y el panel las mide bien.
# Correr con: tests/run_headless.sh tests/round_pieces.gd (ver tests/README.md)
extends Node

const PieceShape := preload("res://addons/level_pieces/piece_shape.gd")
# Zona libre del piso exterior del sandbox (y = 0.48)
const FLOOR_Y := 0.48
const BASE := Vector3(150.0, FLOOR_Y, -40.0)
const PLAYER_RADIUS := 0.3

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


func piece(scene: String) -> Block:
	return (load("res://levels/blocks/%s.tscn" % scene) as PackedScene).instantiate() as Block


# Agrega la pieza apoyada en el piso, con el centro en BASE + offset
func add(block: Block, offset := Vector3.ZERO) -> Block:
	block.position = BASE + offset + Vector3.UP * block.size.y * 0.5
	get_tree().current_scene.add_child(block)
	return block


func remove(node: Node) -> void:
	node.queue_free()
	await frames(5)


func put(pos: Vector3, dir: Vector3, mount: bool, vel := Vector3.ZERO) -> void:
	var pl := player()
	pl.respawn_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), pos)
	pl.respawn(mount)
	await frames(2)
	pl.velocity = vel


class Run:
	var air := 0
	var fell := false
	var max_y := -99.0
	# Lo más alto que estuvo sobre lo que tenía debajo, en el aire
	var gap := 0.0
	# Lo más cerca que pasó del eje vertical de BASE
	var closest := 999.0
	var end := Vector3.ZERO

	func _to_string() -> String:
		return "aire=%d despegue=%.3f cae=%s max_y=%.2f cerca=%.2f fin=%s" % [air, gap, fell, max_y, closest, end.snapped(Vector3.ONE * 0.01)]


func run(n: int) -> Run:
	var r := Run.new()
	var pl := player()
	for i in ticks(n):
		await get_tree().physics_frame
		if state() == "InAir":
			r.air += 1
			var below := pl.global_position - BASE
			r.gap = maxf(r.gap, below.y - height_at(below.x, below.z, below.y))
		r.fell = r.fell or state() == "Fallen"
		r.max_y = maxf(r.max_y, pl.global_position.y - FLOOR_Y)
		r.closest = minf(r.closest, Vector2(pl.global_position.x - BASE.x, pl.global_position.z - BASE.z).length())
	r.end = pl.global_position - BASE
	return r


func hit(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(BASE + from, BASE + to, Layers.TERRAIN)
	return get_viewport().find_world_3d().direct_space_state.intersect_ray(query)


# A qué altura sobre el piso pega un rayo que baja por (x, z), o -1 si no pega
func height_at(x: float, z: float, from_y := 10.0) -> float:
	var found := hit(Vector3(x, from_y, z), Vector3(x, -0.5, z))
	return found.position.y - FLOOR_Y if found else -1.0


# Lo mismo, subiendo
func ceiling_at(x: float, z: float, from_y: float) -> float:
	var found := hit(Vector3(x, from_y, z), Vector3(x, 10.0, z))
	return found.position.y - FLOOR_Y if found else -1.0


# Dónde pega un rayo horizontal a lo largo de Z, a esa altura
func z_at(y: float, from_z: float, to_z: float) -> float:
	var found := hit(Vector3(0.0, y, from_z), Vector3(0.0, y, to_z))
	return found.position.z - BASE.z if found else INF


func cuts(block: Block) -> int:
	return block.find_children("*", "CSGPolygon3D", false, false).size()


# Las medidas del panel: mismos nombres, mínimos y valores (en float32, como `size`)
func measures_are(piece_node: Node3D, expected: Array) -> bool:
	var got := PieceShape.measures(piece_node)
	if got.size() != expected.size():
		return false
	for i in got.size():
		if got[i].size() != expected[i].size() or got[i][0] != expected[i][0]:
			return false
		for j in range(1, got[i].size()):
			if not is_equal_approx(got[i][j], expected[i][j]):
				return false
	return true


func apply(changes: Array[Array]) -> void:
	for change in changes:
		(change[0] as Object).set(change[1], change[2])


func ghost_hits(mesh: Mesh, from: Vector3, to: Vector3) -> bool:
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		if Geometry3D.segment_intersects_triangle(from, to, faces[i], faces[i + 1], faces[i + 2]) != null:
			return true
	return false


func _ready() -> void:
	await frames(20)
	await _shapes()
	await _roundness()
	await _post()
	await _bridge()
	await _inside()
	await _round_hole()
	_saved_scene()
	_no_pileup()
	_piece_shape()
	print("\nRESULTADO round_pieces: %d fallas" % fails)
	get_tree().quit(fails)


func _shapes() -> void:
	print("== 1. La forma sale de las medidas")
	var post := add(piece("post"))
	await frames(10)
	check(absf(height_at(0.0, 0.0) - 6.0) < 0.01, "el poste mide 6 m (%.3f)" % height_at(0.0, 0.0))
	var side := hit(Vector3(1.0, 3.0, 0.0), Vector3(0.0, 3.0, 0.0))
	check(side and absf(side.position.x - BASE.x - 0.15) < 0.005, "y 0,15 m de radio")
	var corner := hit(Vector3(0.13, 10.0, 0.13), Vector3(0.13, -0.5, 0.13))
	check(corner and corner.collider != post, "la esquina de la caja no es parte del poste")
	await remove(post)

	var tube := add(piece("tube"))
	await frames(10)
	check(hit(Vector3(0.0, 2.0, 6.0), Vector3(0.0, 2.0, -6.0)).is_empty(), "el tubo se atraviesa de punta a punta por el medio")
	check(absf(height_at(0.0, 0.0) - 4.0) < 0.02, "por afuera mide 4 m de alto (%.3f)" % height_at(0.0, 0.0))
	check(absf(height_at(0.0, 0.0, 2.0) - 0.1) < 0.02, "por adentro, el piso está a 0,1 m: la pared (%.3f)" % height_at(0.0, 0.0, 2.0))
	var wall := hit(Vector3(0.0, 3.9, 6.0), Vector3(0.0, 3.9, -6.0))
	check(wall and absf(wall.position.z - BASE.z - 4.0) < 0.01, "la pared se choca de frente, en la punta")
	check(hit(Vector3(1.8, 3.8, 6.0), Vector3(1.8, 3.8, -6.0)).is_empty(), "y la esquina de la caja no existe")
	await remove(tube)

	var ring := add(piece("ring"))
	await frames(10)
	check(hit(Vector3(0.0, 2.5, 3.0), Vector3(0.0, 2.5, -3.0)).is_empty(), "el anillo tiene el hueco en el medio")
	check(not hit(Vector3(0.0, 4.7, 3.0), Vector3(0.0, 4.7, -3.0)).is_empty(), "y la pared es maciza")
	check(absf(height_at(0.0, 0.0, 2.5) - 0.6) < 0.02 and absf(ceiling_at(0.0, 0.0, 2.5) - 4.4) < 0.02 and absf(height_at(0.0, 0.0) - 5.0) < 0.02,
			"de 0,6 m de espesor: el hueco va de %.3f a %.3f m y afuera llega a %.3f" % [height_at(0.0, 0.0, 2.5), ceiling_at(0.0, 0.0, 2.5), height_at(0.0, 0.0)])
	check(hit(Vector3(2.3, 4.8, 3.0), Vector3(2.3, 4.8, -3.0)).is_empty(), "redondo también por afuera")
	await remove(ring)

	var arch := add(piece("arch")) as Arch
	await frames(10)
	check(absf(height_at(0.0, 0.0) - 1.2) < 0.01, "el puente mide 1,2 m en el medio (%.3f)" % height_at(0.0, 0.0))
	var radius := arch.radius()
	for z: float in [2.5, -4.0]:
		var expected := 1.2 - radius + sqrt(radius * radius - z * z)
		check(absf(height_at(0.0, z) - expected) < 0.01, "en z = %.1f sigue el arco (%.3f, se esperaba %.3f)" % [z, height_at(0.0, z), expected])
	check(height_at(0.0, 4.98) >= 0.0 and height_at(0.0, 4.98) < 0.03, "y nace a ras del piso en las puntas (%.3f)" % height_at(0.0, 4.98))
	check(absf(arch.slope_deg - rad_to_deg(2.0 * atan2(1.2, 5.0))) < 0.01, "pendiente en las puntas: %.1f°" % arch.slope_deg)
	check(hit(Vector3(-3.0, 0.4, 0.0), Vector3(3.0, 0.4, 0.0)).is_empty(), "por abajo queda el paso")
	check(absf(ceiling_at(0.0, 0.0, 0.3) - 0.9) < 0.01, "con 0,3 m de espesor (techo del paso a %.3f)" % ceiling_at(0.0, 0.0, 0.3))
	check(not hit(Vector3(-3.0, 0.1, 4.7), Vector3(3.0, 0.1, 4.7)).is_empty(), "y las puntas apoyan en el piso")
	arch.wall = 0.0
	await frames(5)
	check(not hit(Vector3(-3.0, 0.4, 0.0), Vector3(3.0, 0.4, 0.0)).is_empty(), "sin espesor es macizo")
	arch.size = Vector3(3.0, 4.0, 6.0)
	arch.position.y = FLOOR_Y + 2.0
	arch.wall = 0.5
	await frames(5)
	check(absf(arch.slope_deg - 90.0) < 0.01, "más alto que medio largo: las puntas son verticales")
	check(absf(height_at(0.0, 0.0) - 4.0) < 0.01 and absf(height_at(0.0, 2.0) - (1.0 + sqrt(5.0))) < 0.01,
			"medio círculo de 3 m de radio (%.3f en el medio, %.3f a 2 m)" % [height_at(0.0, 0.0), height_at(0.0, 2.0)])
	check(absf(z_at(0.1, 5.0, 0.0) - 3.0) < 0.001 and absf(z_at(0.95, 5.0, 0.0) - 3.0) < 0.001, "sobre patas rectas de 1 m, por afuera")
	check(absf(z_at(0.5, 0.0, 5.0) - 2.5) < 0.001 and absf(ceiling_at(0.0, 0.0, 0.5) - 3.5) < 0.01,
			"y por adentro, con la bóveda de 0,5 m (techo a %.3f)" % ceiling_at(0.0, 0.0, 0.5))
	await remove(arch)


func _roundness() -> void:
	print("== 2. Sigue redondo al estirar un solo eje")
	var tube := Tube.new()
	tube.size = Vector3(1.0, 3.0, 1.0)
	add(tube)
	# Como en el editor: Block nota ahí los cambios de `size` que no avisan
	tube.set_process(true)
	await frames(3)
	tube.size.x = 2.0
	await frames(3)
	check(tube.size.is_equal_approx(Vector3(2.0, 3.0, 2.0)), "estirando el ancho, el largo lo sigue (%s)" % tube.size)
	tube.size.z = 0.5
	await frames(3)
	check(tube.size.is_equal_approx(Vector3(0.5, 3.0, 0.5)), "y al revés (%s)" % tube.size)
	tube.size = Vector3(2.0, 3.0, 2.0)
	await frames(5)
	var side := hit(Vector3(-1.0, 1.5, 3.0), Vector3(-1.0, 1.5, -3.0))
	var diagonal := hit(Vector3(0.69, 1.5, 3.0), Vector3(0.69, 1.5, -3.0))
	check(side.is_empty() and diagonal and absf(diagonal.position.z - BASE.z - 0.72) < 0.03, "y la forma es un círculo de verdad")
	tube.lying = true
	await frames(3)
	check(tube.size.is_equal_approx(Vector3(2.0, 2.0, 3.0)) and is_equal_approx(tube.position.y - tube.size.y * 0.5, FLOOR_Y),
			"al acostarlo el alto pasa a ser el largo, con la base quieta (%s)" % tube.size)
	tube.size.y = 1.0
	await frames(3)
	check(tube.size.is_equal_approx(Vector3(1.0, 1.0, 3.0)), "acostado, estirando el alto, el ancho lo sigue (%s)" % tube.size)
	check(absf(height_at(0.0, 0.0) - (tube.position.y + 0.5 - FLOOR_Y)) < 0.02, "y la forma se rehace")
	await remove(tube)


func _post() -> void:
	print("== 3. Un poste se choca")
	var post := add(piece("post"))
	await frames(10)
	var touch := 0.15 + PLAYER_RADIUS
	for on_board: bool in [false, true]:
		await put(BASE + Vector3(0.0, 0.1, 4.0), Vector3.FORWARD, on_board, Vector3(0.0, 0.0, -6.0) if on_board else Vector3.ZERO)
		act("up", true)
		var r := await run(150)
		act("up", false)
		print("  ", "skate: " if on_board else "a pie: ", r)
		check(r.closest > touch - 0.05 and r.closest < touch + 0.1, "%s llega hasta el poste y no lo atraviesa (%.2f m del eje)"
				% ["en skate" if on_board else "a pie", r.closest])
	await remove(post)


func _bridge() -> void:
	print("== 4. El puente se cruza en patineta de punta a punta")
	var arch := add(piece("arch"))
	await frames(10)
	# Empujando se llega a unos 10 m/s. El arco está hecho de caras, y la tabla no tiene que dar un
	# saltito en cada una (ver SkateGroundPhysics._hold_crest)
	for speed: float in [5.0, 8.0]:
		await put(BASE + Vector3(0.0, 0.1, 8.0), Vector3.FORWARD, true, Vector3(0.0, 0.0, -speed))
		act("up", true)
		var r := await run(150)
		act("up", false)
		print("  a %.0f m/s, empujando: " % speed, r)
		check(r.max_y > 1.1 and r.end.z < -6.0 and not r.fell and player().is_on_floor(),
				"desde %.0f m/s pasa por arriba y llega del otro lado, sin caerse" % speed)
		check(r.air == 0, "sin despegarse ni un instante (%d ticks en el aire)" % r.air)
	await put(BASE + Vector3(0.0, 0.1, 8.0), Vector3.FORWARD, true, Vector3(0.0, 0.0, -18.0))
	var fast := await run(150)
	print("  a 18 m/s: ", fast)
	check(fast.gap > 0.5, "a 18 m/s despega de verdad (%.2f m)" % fast.gap)
	check(fast.end.z < -6.0 and not fast.fell and player().is_on_floor(), "y cae bien del otro lado")
	await put(BASE + Vector3(0.0, 0.1, 8.0), Vector3.FORWARD, false)
	act("up", true)
	var walk := await run(360)
	act("up", false)
	print("  a pie: ", walk)
	check(walk.max_y > 1.1 and walk.end.z < -6.0, "y a pie también")
	await remove(arch)


func _inside() -> void:
	print("== 5. Por adentro y por abajo se camina")
	var tube := add(piece("tube"))
	await frames(10)
	await put(BASE + Vector3(0.0, 0.4, 3.0), Vector3.FORWARD, false)
	act("up", true)
	var r := await run(240)
	act("up", false)
	print("  tubo: ", r)
	check(r.end.z < -4.5 and r.max_y < 1.0 and r.closest < 0.1, "dentro del tubo se camina y se sale por la otra punta")
	for on_board: bool in [false, true]:
		await put(BASE + Vector3(0.0, 0.05, 6.0), Vector3.FORWARD, on_board)
		act("up", true)
		r = await run(300)
		act("up", false)
		print("  entrando desde el piso: ", r)
		check(r.end.z < -4.5 and not r.fell, "y desde el piso se entra, %s" % ["en patineta" if on_board else "a pie"])
	await remove(tube)

	var arch := Arch.new()
	arch.size = Vector3(3.0, 4.0, 6.0)
	arch.wall = 0.5
	add(arch)
	await frames(10)
	await put(BASE + Vector3(-4.0, 0.1, 0.0), Vector3.RIGHT, false)
	act("up", true)
	r = await run(180)
	act("up", false)
	print("  arco: ", r)
	check(r.end.x > 2.5 and r.max_y < 0.3, "debajo de un arco alto se pasa caminando")
	await remove(arch)


func _round_hole() -> void:
	print("== 6. Un tubo dentro de un Block abre un hueco redondo")
	var block := Block.new()
	var hole := Tube.new()
	hole.lying = true
	hole.size = Vector3(2.0, 2.0, 1.4)
	hole.operation = CSGShape3D.OPERATION_SUBTRACTION
	block.add_child(hole)
	block.size = Vector3(6.0, 4.0, 1.0)
	add(block)
	await frames(10)
	check(hit(Vector3(0.0, 2.0, 5.0), Vector3(0.0, 2.0, -5.0)).is_empty(), "por el medio se atraviesa")
	check(hit(Vector3(0.6, 2.6, 5.0), Vector3(0.6, 2.6, -5.0)).is_empty(), "y cerca del borde también")
	check(not hit(Vector3(0.85, 2.85, 5.0), Vector3(0.85, 2.85, -5.0)).is_empty(), "las esquinas de su caja no se abren")
	check(not hit(Vector3(1.5, 2.0, 5.0), Vector3(1.5, 2.0, -5.0)).is_empty(), "ni la pared de al lado")
	check(hole.material == block.material and cuts(hole) == 1, "toma la grilla de la pieza")
	var drone := (get_tree().current_scene as Level).local_rig.drone
	drone._place(Transform3D(Basis.IDENTITY, BASE + Vector3(0.0, 2.0, 3.0)))
	drone.linear_velocity = Vector3(0.0, 1.0, -10.0)
	await frames(30)
	check(drone.global_position.z < BASE.z - 1.0, "el dron pasa por el hueco (z = %.2f)" % (drone.global_position.z - BASE.z))
	await remove(block)

	# Como lo abre el panel, entrando por cada cara
	for normal: Vector3 in [Vector3.BACK, Vector3.RIGHT, Vector3.UP]:
		for shape: Block in [Block.new(), Tube.new()]:
			block = Block.new()
			block.size = Vector3(9.0, 8.0, 10.0)
			shape.operation = CSGShape3D.OPERATION_SUBTRACTION
			PieceShape.fit_hole(shape, block, block.size * 0.5 * normal, normal, 0.5)
			block.add_child(shape)
			add(block)
			await frames(5)
			var round_hole := shape is Tube
			var width := 4.0 if normal == Vector3.UP else (2.0 if round_hole else 1.5)
			var side := Vector3(0.0, 0.0, 1.0) if normal == Vector3.RIGHT else Vector3.RIGHT
			var up := Vector3.BACK if normal == Vector3.UP else Vector3.UP
			var open := func(at: Vector3) -> bool:
				var center := Vector3.UP * block.size.y * 0.5 + at
				return hit(center + normal * 7.0, center - normal * (3.99 if normal == Vector3.UP else 7.0)).is_empty()
			var name_of := "%s por la cara %s" % ["redondo" if round_hole else "cuadrado", normal]
			check(open.call(Vector3.ZERO) and open.call(side * width * 0.45) and not open.call(side * width * 0.55), "%s: de lado a lado y de %.1f m" % [name_of, width])
			check(open.call((side * width + up * width) * 0.45) != round_hole, "con las esquinas %s" % ["cerradas" if round_hole else "abiertas"])
			await remove(block)
	var wall := Block.new()
	wall.size = Vector3(3.0, 1.0, 0.2)
	var small := Tube.new()
	PieceShape.fit_hole(small, wall, Vector3(1.5, 0.5, 0.1), Vector3.BACK, 0.5)
	check(is_equal_approx(small.size.x, 0.8) and absf(small.position.x) < 1.101 and absf(small.position.y) < 0.101,
			"en una cara chica entra entero (Ø %.1f en %s)" % [small.size.x, small.position])
	wall.free()
	small.free()


func _saved_scene() -> void:
	print("== 7. La escena guarda solo lo que se configuró")
	var tube := Tube.new()
	tube.lying = true
	tube.wall = 0.2
	var arch := Arch.new()
	arch.wall = 0.3
	for block: Block in [Tube.new(), tube, arch]:
		block.size = Vector3(3.0, 3.0, 5.0)
		get_tree().current_scene.add_child(block)
		var packed := PackedScene.new()
		packed.pack(block)
		var saved: Array[String] = []
		for i in packed.get_state().get_node_property_count(0):
			saved.append(String(packed.get_state().get_node_property_name(0, i)))
		saved.sort()
		var expected: Array[String] = ["script", "size"]
		if block is Tube and (block as Tube).lying:
			expected = ["lying", "script", "size", "wall"]
		elif block is Arch:
			expected = ["script", "size", "wall"]
		check(packed.get_state().get_node_count() == 1 and saved == expected,
				"%s: %s" % [block.get_script().get_global_name(), ", ".join(saved)])
		var copy := block.duplicate() as Block
		get_tree().current_scene.add_child(copy)
		check(cuts(copy) == cuts(block) and copy.get_child_count(true) == block.get_child_count(true) and copy.material != block.material,
				"y duplicada no repite lo que se arma solo (%d hijos)" % copy.get_child_count(true))
		copy.free()
		block.free()
	for scene: Array in [["post", 1, Vector3(0.3, 6.0, 0.3)], ["tube", 2, Vector3(4.0, 4.0, 8.0)],
			["ring", 2, Vector3(5.0, 5.0, 0.6)], ["arch", 2, Vector3(3.0, 1.2, 10.0)]]:
		var block := piece(scene[0])
		get_tree().current_scene.add_child(block)
		check(block._get_configuration_warnings().is_empty() and block.use_collision and block.collision_layer == Layers.TERRAIN
				and cuts(block) == scene[1] and block.size.is_equal_approx(scene[2]),
				"%s.tscn arranca lista, sin avisos y con su forma (%s)" % [scene[0], block.name])
		var marks := 0
		for property: StringName in [&"face_right", &"face_left", &"face_back", &"face_front", &"edge_right", &"edge_left", &"edge_back", &"edge_front"]:
			marks += int(block.can_mark(property))
		check(marks == 0 and block.face_at(Vector3.RIGHT) == Block.NO_SIDE and block.edge_at(block.global_position + Vector3.UP * 5.0) == Block.NO_SIDE,
				"y no tiene marcas")
		block.free()


func _no_pileup() -> void:
	print("== 8. Refrescar no acumula nodos")
	var tube := add(piece("tube")) as Tube
	var arch := add(piece("arch"), Vector3(10.0, 0.0, 0.0)) as Arch
	var children := [tube.get_child_count(true), arch.get_child_count(true)]
	for i in 50:
		tube.size = Vector3.ONE * (2.0 + i * 0.05)
		tube.wall = 0.0 if i % 2 else 0.2
		tube.lying = i % 3 == 0
		arch.size.z = 6.0 + i * 0.1
		arch.wall = 0.0 if i % 2 else 0.3
	check(cuts(tube) == 1 and cuts(arch) == 1, "macizos, un recorte cada uno (%d y %d)" % [cuts(tube), cuts(arch)])
	tube.wall = 0.2
	arch.wall = 0.3
	check(tube.get_child_count(true) == children[0] and arch.get_child_count(true) == children[1],
			"después de 50 cambios tienen los mismos hijos que al empezar (%d y %d)" % [tube.get_child_count(true), arch.get_child_count(true)])
	tube.free()
	arch.free()


func _piece_shape() -> void:
	print("== 9. Panel: medidas, cambios y escala")
	var post := add(piece("post")) as Tube
	var tube := add(piece("tube"), Vector3(6.0, 0.0, 0.0)) as Tube
	var arch := add(piece("arch"), Vector3(-6.0, 0.0, 0.0)) as Arch
	var box := add(piece("block"), Vector3(0.0, 0.0, 10.0))
	check(measures_are(post, [["Diámetro", 0.3], ["Alto", 6.0], ["Pared", 0.0, 0.0]]), "poste: %s" % [PieceShape.measures(post)])
	check(measures_are(tube, [["Diámetro", 4.0], ["Largo", 8.0], ["Pared", 0.1, 0.0]]), "tubo: %s" % [PieceShape.measures(tube)])
	check(measures_are(arch, [["Ancho", 3.0], ["Alto", 1.2], ["Largo", 10.0], ["Espesor", 0.3, 0.0]]), "puente: %s" % [PieceShape.measures(arch)])
	var ring := piece("ring")
	var ramp := piece("ramp")
	var bridge := piece("arch")
	check(PieceShape.same_measures(tube, ring) and not PieceShape.same_measures(tube, post) and PieceShape.same_measures(arch, bridge)
			and not PieceShape.same_measures(arch, box) and not PieceShape.same_measures(post, box) and PieceShape.same_measures(box, ramp),
			"se cambian juntas solo con las de su tipo")

	var base := tube.position.y - tube.size.y * 0.5
	apply(PieceShape.resize(tube, 0, 3.0))
	check(tube.size.is_equal_approx(Vector3(3.0, 3.0, 8.0)) and is_equal_approx(tube.position.y - tube.size.y * 0.5, base),
			"diámetro del tubo acostado: sigue redondo y con la base quieta (%s)" % tube.size)
	apply(PieceShape.resize(tube, 1, 5.0))
	check(tube.size.is_equal_approx(Vector3(3.0, 3.0, 5.0)), "largo del tubo")
	var position := post.position
	apply(PieceShape.resize(post, 0, 0.5))
	check(post.size.is_equal_approx(Vector3(0.5, 6.0, 0.5)) and post.position.is_equal_approx(position), "diámetro del poste, en el lugar")
	apply(PieceShape.resize(post, 1, 4.0))
	check(post.size.y == 4.0 and is_equal_approx(post.position.y - 2.0, FLOOR_Y), "alto del poste, con la base quieta")
	apply(PieceShape.resize(tube, 2, 0.05))
	check(is_equal_approx(tube.wall, 0.05), "la pared acepta menos que el mínimo de las medidas")
	apply(PieceShape.resize(tube, 2, -1.0))
	check(tube.wall == 0.0 and cuts(tube) == 1, "y 0, que lo deja macizo")
	apply(PieceShape.resize(tube, 0, 0.0))
	check(is_equal_approx(tube.size.x, PieceShape.MIN_MEASURE), "el diámetro no baja de %.1f" % PieceShape.MIN_MEASURE)
	base = arch.position.y - arch.size.y * 0.5
	apply(PieceShape.resize(arch, 1, 2.0))
	apply(PieceShape.resize(arch, 3, 0.0))
	check(arch.size.y == 2.0 and is_equal_approx(arch.position.y - 1.0, base) and arch.wall == 0.0, "alto y espesor del puente")

	tube.size = Vector3(4.0, 4.0, 8.0)
	tube.wall = 0.2
	var before := tube.transform
	base = tube.position.y - 2.0
	tube.scale = Vector3(2.0, 2.0, 2.0)
	apply(PieceShape.absorb_scale(tube, before))
	check(tube.size.is_equal_approx(Vector3(8.0, 8.0, 16.0)) and tube.scale.is_equal_approx(Vector3.ONE) and tube.wall == 0.2
			and is_equal_approx(tube.position.y - 4.0, base), "escala pareja: pasa a medidas, la pared no cambia y la base queda (%s)" % tube.size)
	before = tube.transform
	tube.scale = Vector3(0.5, 1.0, 1.0)
	apply(PieceShape.absorb_scale(tube, before))
	check(tube.size.is_equal_approx(Vector3(4.0, 4.0, 16.0)) and is_equal_approx(tube.position.y - 2.0, base), "en un solo eje sigue redondo (%s)" % tube.size)
	before = post.transform
	post.scale = Vector3(1.0, 1.0, 3.0)
	apply(PieceShape.absorb_scale(post, before))
	check(post.size.is_equal_approx(Vector3(1.5, 4.0, 1.5)), "también parado (%s)" % post.size)
	before = arch.transform
	arch.scale = Vector3(1.0, 1.5, 1.0)
	arch.wall = 0.3
	apply(PieceShape.absorb_scale(arch, before))
	check(arch.size.is_equal_approx(Vector3(3.0, 3.0, 10.0)) and arch.wall == 0.3, "el puente escala como una caja, sin tocar el espesor")

	tube.size = Vector3(4.0, 4.0, 8.0)
	var ghost := PieceShape.ghost_mesh(tube)
	check(not ghost_hits(ghost, Vector3(0, 0, 5), Vector3(0, 0, -5)) and ghost_hits(ghost, Vector3(0, 1.9, 5), Vector3(0, 1.9, -5))
			and ghost_hits(ghost, Vector3(0, 0, 0), Vector3(0, 3, 0)), "la silueta del tubo es hueca, con pared y tapas")
	post.size = Vector3(0.3, 6.0, 0.3)
	ghost = PieceShape.ghost_mesh(post)
	check(ghost_hits(ghost, Vector3(0, 4, 0), Vector3(0, -4, 0)) and not ghost_hits(ghost, Vector3(0.13, 4, 0.13), Vector3(0.13, -4, 0.13)),
			"la del poste es maciza y redonda")
	arch.size = Vector3(3.0, 1.2, 10.0)
	ghost = PieceShape.ghost_mesh(arch)
	check(not ghost_hits(ghost, Vector3(-3, -0.2, 0), Vector3(3, -0.2, 0)) and ghost_hits(ghost, Vector3(0, 1, 0), Vector3(0, 0.55, 0))
			and ghost_hits(ghost, Vector3(-3, -0.5, 4.7), Vector3(3, -0.5, 4.7)), "la del puente tiene el paso abajo")
	# La rampa de 4 x 1,5 x 4: a 1 m del frente, la pendiente está a -0,375
	ghost = PieceShape.ghost_mesh(ramp)
	check(ghost_hits(ghost, Vector3(0, 1, 1), Vector3(0, -0.5, 1)) and not ghost_hits(ghost, Vector3(0, 1, 1), Vector3(0, -0.3, 1)),
			"la de la rampa sigue igual")
	for node: Node in [post, tube, arch, box, ring, ramp, bridge]:
		node.free()
