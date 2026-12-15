# Trucos de skate, cadena de puntos y minijuego de equilibrio del grind.
# Correr con: tests/run_headless.sh tests/tricks.gd (ver tests/README.md)
extends Node

# Zona libre del piso exterior (y = 0.48), lejos de los bloques del sandbox
const BASE := Vector3(150.0, 0.48, 0.0)
const RAIL_LENGTH := 200.0
const RAIL_TOP := 1.02

var fails := 0
var pl: Player
var chain: TrickChain
var rail: GrindRail
var last_banked := 0
var last_lost := 0


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)


func frames(n: int) -> void:
	for i in ticks(n):
		await get_tree().physics_frame


func act(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)


func tap(action: String) -> void:
	act(action, true)
	await get_tree().physics_frame
	await get_tree().process_frame
	act(action, false)


func state() -> String:
	return String(pl.player_state_machine.state.name)


## Los ids de la cadena abierta, en orden.
func ids() -> Array:
	return chain.entries.map(func(e: TrickChain.Entry) -> String: return String(e.trick.id))


## Arriba de la tabla en `at`, quieto, mirando hacia -Z y con la cadena vacía.
func ride_at(at: Vector3) -> void:
	for action in ["left", "right", "up", "down", "jump"]:
		act(action, false)
	pl.respawn_transform = Transform3D(Basis.IDENTITY, at)
	pl.respawn(true)
	await frames(15)
	chain.bank()
	last_banked = 0
	last_lost = 0


## En el aire sobre la tabla, en `at` y con esa velocidad.
func launch(at: Vector3, velocity: Vector3) -> void:
	await ride_at(BASE + Vector3(20, 0.1, 0))
	pl.global_position = at
	pl.velocity = velocity
	for i in ticks(10):
		await get_tree().physics_frame
		if state() == "InAir":
			break


func build_rail() -> void:
	rail = (load("res://levels/props/grind_rail/grind_rail.tscn") as PackedScene).instantiate() as GrindRail
	(rail.get_node("Start") as Node3D).position = Vector3(0, RAIL_TOP - BASE.y, 0)
	(rail.get_node("End") as Node3D).position = Vector3(0, RAIL_TOP - BASE.y, -RAIL_LENGTH)
	rail.position = BASE
	get_tree().current_scene.add_child(rail)


## Entra volando por el extremo del riel (aparecer justo encima lo apoyaría como si fuera piso).
func start_grind(side := 0.0, velocity := Vector3(0, 0, -10)) -> bool:
	await launch(BASE + Vector3(side, RAIL_TOP - BASE.y + 0.25, 1.0), velocity)
	for i in ticks(40):
		await get_tree().physics_frame
		if state() == "Grind":
			return true
	return false


## Cuánto aguanta un grind (segundos, con un tope). `pilot` recibe el equilibrio y devuelve
## -1, 0 o 1: para dónde empuja.
func ride_balance(limit: float, pilot: Callable) -> float:
	if not await start_grind():
		return -1.0
	var balance := pl.grind_balance
	while state() == "Grind" and balance.time < limit:
		var push: float = pilot.call(balance)
		act("left", push < 0.0)
		act("right", push > 0.0)
		await get_tree().physics_frame
	act("left", false)
	act("right", false)
	return balance.time


func _ready() -> void:
	await frames(20)
	seed(7)
	pl = get_tree().get_first_node_in_group("player") as Player
	chain = pl.trick_chain
	chain.banked.connect(func(points: int, _count: int) -> void: last_banked = points)
	chain.lost.connect(func(points: int, _count: int) -> void: last_lost = points)
	build_rail()
	await frames(5)

	await test_chain()
	await test_air_tricks()
	await test_ollie()
	await test_grind_tricks()
	await test_wallride()
	await test_balance()

	print("\nRESULTADO trucos: %d fallas" % fails)
	get_tree().quit(fails)


func test_chain() -> void:
	print("== 1. Cadena de puntos")
	var c := TrickChain.new()
	c.window = 0.5
	add_child(c)
	var log: Array = []
	c.banked.connect(func(points: int, count: int) -> void: log.append(["banked", points, count]))
	c.lost.connect(func(points: int, count: int) -> void: log.append(["lost", points, count]))
	var a := Trick.new(&"a", "A", 100)
	var b := Trick.new(&"b", "B", 50, 100.0)
	c.add(a)
	var held := c.add(b)
	c.sustain(held, 2.0)
	check(c.get_base_points() == 350 and c.get_multiplier() == 2 and c.get_points() == 700,
			"100 + (50 + 2 s x 100) por 2 trucos = 700 (%d)" % c.get_points())
	c.add(a)
	check(c.entries[2].get_points() == 75, "repetir un truco rinde 75 %% (%d)" % c.entries[2].get_points())
	c.held = true
	await frames(60)
	check(c.is_open(), "retenida no vence")
	c.held = false
	await frames(40)
	check(not c.is_open() and log == [["banked", 1275, 3]] and c.total == 1275 and c.best == 1275,
			"al vencer el tiempo se cobra (%s)" % [log])
	c.add(a)
	c.drop()
	check(log[-1] == ["lost", 100, 1] and c.total == 1275, "perderla no suma (%s)" % [log[-1]])
	c.queue_free()


func test_air_tricks() -> void:
	print("== 2. Trucos de aire según la dirección")
	for case: Array in [["", "kickflip"], ["up", "kickflip"], ["right", "heelflip"], ["left", "pop_shove_it"], ["down", "tre_flip"]]:
		await launch(BASE + Vector3(0, 6, 60), Vector3(0, 0, -6))
		var before := pl.skate_visual.transform.basis
		if case[0] != "":
			act(case[0], true)
			await frames(2)
		await tap("jump")
		if case[0] != "":
			act(case[0], false)
		await frames(42)
		var after := pl.skate_visual.transform.basis
		check(ids() == [case[1]], "%s + Espacio = %s (%s)" % [case[0] if case[0] != "" else "nada", case[1], ids()])
		var turned := Basis(Vector3.UP, PI) * before if case[1] == "pop_shove_it" else before
		check((after.y - turned.y).length() < 0.5 and (after.z - turned.z).length() < 0.5, "  la tabla termina derecha")
	await launch(BASE + Vector3(0, 1.5, 60), Vector3(0, 0, -6))
	# Que pase la ventana de coyote: si no, soltar Espacio además salta
	await frames(14)
	act("down", true)
	await frames(1)
	await tap("jump")
	act("down", false)
	await frames(60)
	check(state() == "Fallen" or pl.has_board_equipped == false, "aterrizar a mitad del giro es caída (%s)" % state())
	check(ids().is_empty(), "y el truco no cuenta")

	print("== 3. Dos trucos encadenados y cobrados al aterrizar")
	await launch(BASE + Vector3(0, 9, 60), Vector3(0, 0, -6))
	await tap("jump")
	await frames(30)
	act("right", true)
	await frames(2)
	await tap("jump")
	act("right", false)
	await frames(30)
	check(ids() == ["kickflip", "heelflip"] and chain.get_points() == 400, "kickflip + heelflip = 200 x 2 (%s, %d)" % [ids(), chain.get_points()])
	await frames(60)
	check(state() != "InAir" and chain.is_open(), "al aterrizar la cadena sigue abierta (%s)" % state())
	var total := chain.total
	await frames(150)
	check(not chain.is_open() and chain.total == total + last_banked and last_banked >= 400, "y a los 2 s se cobra (+%d)" % last_banked)

	print("== 4. Caerse pierde la cadena")
	await launch(BASE + Vector3(0, 6, 60), Vector3(0, 0, -6))
	await tap("jump")
	await frames(30)
	total = chain.total
	pl.player_state_machine.transition_to("Fallen", {"knockback": Vector3.FORWARD})
	await frames(5)
	check(last_lost == 100 and not chain.is_open() and chain.total == total, "se pierden los 100 en juego (%d)" % last_lost)


func test_ollie() -> void:
	print("== 5. Ollie y big air")
	await ride_at(BASE + Vector3(0, 0.1, 60))
	act("jump", true)
	await frames(30)
	act("jump", false)
	await frames(100)
	check(ids() == ["ollie"], "salto limpio = ollie (%s)" % [ids()])
	# Un truco apenas despega: soltar Espacio no tiene que volver a saltar (cortaba la altura)
	await ride_at(BASE + Vector3(0, 0.1, 60))
	var apex := 0.0
	act("jump", true)
	await frames(30)
	act("jump", false)
	await frames(4)
	await tap("jump")
	for i in ticks(70):
		await get_tree().physics_frame
		apex = maxf(apex, pl.global_position.y - BASE.y)
	check(apex > 1.9 and state() != "Fallen", "kickflip apenas despega: el salto conserva su altura (%.2f m, %s)" % [apex, state()])
	check(ids() == ["kickflip"], "y cuenta como kickflip, no como ollie (%s)" % [ids()])
	await ride_at(BASE + Vector3(0, 0.1, 60))
	await frames(60)
	check(ids().is_empty(), "rodar no suma nada (%s)" % [ids()])
	await launch(BASE + Vector3(0, 3, 60), Vector3(0, 0, -6))
	await frames(70)
	check(ids().is_empty() and state() != "InAir", "caer de un borde no es un ollie (%s)" % [ids()])
	await launch(BASE + Vector3(0, 14, 60), Vector3(0, 0, -6))
	await frames(120)
	check(ids() == ["big_air"], "1,6 s en el aire = big air (%s)" % [ids()])


func test_grind_tricks() -> void:
	print("== 6. 50-50 y boardslide")
	check(await start_grind(), "engancha el riel")
	check(ids() == ["fifty_fifty"], "derecho = 50-50 (%s)" % [ids()])
	var early := chain.get_points()
	await frames(60)
	check(chain.get_points() > early + 80, "suma mientras dura (%d -> %d)" % [early, chain.get_points()])
	var board := pl.skate_pivot.global_basis.z
	check(absf(board.z) > 0.95, "la tabla va a lo largo del riel (%s)" % board.snapped(Vector3.ONE * 0.01))
	await tap("jump")
	await frames(6)
	check(state() == "InAir" and chain.entries.size() == 1, "saltar del riel no agrega un ollie (%s)" % [ids()])
	await tap("jump")
	await frames(30)
	check(ids() == ["fifty_fifty", "kickflip"], "kickflip a la salida se encadena (%s)" % [ids()])
	check(await start_grind(-1.1, Vector3(5, 0, -6)), "engancha entrando cruzado")
	await frames(30)
	board = pl.skate_pivot.global_basis.z
	check(ids() == ["boardslide"] and absf(board.x) > 0.95, "cruzado = boardslide, con la tabla de costado (%s, %s)" % [ids(), board.snapped(Vector3.ONE * 0.01)])


func test_wallride() -> void:
	print("== 7. Wallride")
	var wall := get_tree().get_first_node_in_group("debug_spawn").get_parent().get_node("9_Wallride") as Node3D
	await ride_at(wall.global_position)
	var body := _find_wallride()
	check(body != null, "hay un muro de wallride en el sandbox")
	# Mismo enganche que tests/wallride.gd: en el aire, de costado contra el muro
	pl.global_position = Vector3(-28.6, 1.7, -32)
	pl.velocity = Vector3(-3, 1.5, -8)
	var seen: Array = []
	for i in ticks(90):
		await get_tree().physics_frame
		for id: String in ids():
			if not id in seen:
				seen.append(id)
	check(seen.has("wallride"), "se reconoce (%s)" % [seen])


func _find_wallride() -> Node:
	return get_tree().current_scene.get_node_or_null("TestBlocks/WallrideWall")


func test_balance() -> void:
	print("== 8. Equilibrio del grind")
	var alone: Array[float] = []
	for i in 6:
		alone.append(await ride_balance(20.0, func(_b: GrindBalance) -> float: return 0.0))
		if i == 0:
			check(state() == "Fallen" and not pl.has_board_equipped and not chain.is_open() and last_lost > 0,
					"sin corregir se cae y pierde la cadena (%s, -%d)" % [state(), last_lost])
	print("  sin tocar nada: %s s" % [alone.map(func(t: float) -> String: return "%.1f" % t)])
	check(alone.min() > 2.0 and alone.max() < 6.0, "sin corregir se aguanta entre 2 y 6 s (%.1f a %.1f)" % [alone.min(), alone.max()])

	var one_side := await ride_balance(20.0, func(_b: GrindBalance) -> float: return 1.0)
	check(one_side > 0.2 and one_side < 1.0 and pl.velocity.x > 0.5, "apretar siempre D tira hacia la derecha (%.1f s, vx=%.1f)" % [one_side, pl.velocity.x])

	# Un jugador simulado: reacciona con demora y corrige hacia el centro
	for delay: float in [0.15, 0.25]:
		var held: Array[float] = []
		for i in 6:
			held.append(await ride_balance(16.0, _make_pilot(delay)))
		print("  corrigiendo con %.2f s de reacción: %s s" % [delay, held.map(func(t: float) -> String: return "%.1f" % t)])
		check(held.min() > alone.max(), "corrigiendo se aguanta más que sin tocar nada (%.1f s)" % held.min())

	pl.debug_disable_falls = true
	var immune := await ride_balance(8.0, func(_b: GrindBalance) -> float: return 1.0)
	pl.debug_disable_falls = false
	check(immune >= 8.0, "con 'Sin caídas' no tira (%.1f s)" % immune)
	await ride_at(BASE + Vector3(0, 0.1, 60))
	check(absf(pl.camera.rotation.z) < 0.02, "fuera del riel la vista queda nivelada (%.3f)" % pl.camera.rotation.z)


func _make_pilot(delay: float) -> Callable:
	var seen: Array[float] = []
	var lag := ceili(delay * Engine.physics_ticks_per_second)
	return func(b: GrindBalance) -> float:
		# Ve el marcador con demora y estima hacia dónde va
		seen.append(b.value)
		if seen.size() <= lag + 6:
			return 0.0
		var now := seen[seen.size() - 1 - lag]
		var speed := (now - seen[seen.size() - 7 - lag]) / (6.0 / Engine.physics_ticks_per_second)
		var lean := now + speed * 0.45
		return 0.0 if absf(lean) < 0.08 else -signf(lean)
