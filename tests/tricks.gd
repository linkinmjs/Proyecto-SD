# Trucos de skate, la línea de trucos y su HUD, y el minijuego de equilibrio del grind.
# Correr con: tests/run_headless.sh tests/tricks.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"

# Zona libre del piso exterior (y = 0.48), lejos de los bloques del sandbox
const BASE := Vector3(150.0, 0.48, 0.0)
const RAIL_LENGTH := 200.0
const RAIL_TOP := 1.02

var fails := 0
var pl: Player
var feed: TrickFeed
var rail: GrindRail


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


## Los ids de la línea abierta, en orden.
func ids() -> Array:
	return feed.entries.map(func(e: TrickFeed.Entry) -> String: return String(e.trick.id))


## Arriba de la tabla en `at`, quieto, mirando hacia -Z y con la línea vacía.
func ride_at(at: Vector3) -> void:
	for action in ["left", "right", "up", "down", "jump"]:
		act(action, false)
	pl.respawn_transform = Transform3D(Basis.IDENTITY, at)
	pl.respawn(true)
	await frames(15)
	feed.clear()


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
	feed = pl.trick_feed
	build_rail()
	await frames(5)

	await test_feed()
	await test_air_tricks()
	await test_ollie()
	await test_grind_tricks()
	await test_wallride()
	await test_balance()

	print("\nRESULTADO trucos: %d fallas" % fails)
	await finish_simulation(fails)


func test_feed() -> void:
	print("== 1. La línea de trucos y su HUD")
	var f := TrickFeed.new()
	f.window = 0.5
	add_child(f)
	var hud := TrickHud.new()
	add_child(hud)
	hud.watch(f)
	var cleared := [0]
	f.cleared.connect(func() -> void: cleared[0] += 1)
	f.add(SkateTricks.KICKFLIP)
	f.add(SkateTricks.KICKFLIP)
	var grind := f.add(SkateTricks.FIFTY_FIFTY)
	var line := hud._names_previous.text + hud._names_last.text
	check(line == "%s x2 + %s" % [tr("TRICK_KICKFLIP"), tr("TRICK_FIFTY_FIFTY")] and hud._block.visible,
			"el HUD muestra los nombres, con los repetidos juntos (%s)" % line)
	check(hud._names_last.text == tr("TRICK_FIFTY_FIFTY") and not hud._seconds.visible, "  el último va aparte, todavía sin segundos")
	# Sostenido un segundo, de a un tick: no se vacía aunque la ventana sea más corta
	for i in ticks(60):
		await get_tree().physics_frame
		f.sustain(grind, 1.0 / Engine.physics_ticks_per_second)
	await get_tree().process_frame
	check(f.is_open() and cleared[0] == 0, "sostener un truco mantiene abierta la línea")
	check(hud._seconds.visible and hud._seconds.text.strip_edges() == "1.0 %s" % tr("HUD_UNIT_S"),
			"  y el HUD muestra sus segundos (%s)" % hud._seconds.text)
	await frames(40)
	check(not f.is_open() and f.entries.is_empty() and cleared[0] == 1, "sin otro truco se vacía sola")
	check(hud._block.visible and hud._block.modulate.a < 1.0 and hud._names_last.text == tr("TRICK_FIFTY_FIFTY"),
			"  y el HUD la desvanece (%.2f)" % hud._block.modulate.a)
	await frames(45)
	check(not hud._block.visible, "  hasta que no queda nada")
	f.add(SkateTricks.OLLIE)
	check(hud._block.visible and hud._block.modulate.a == 1.0 and hud._names_last.text == tr("TRICK_OLLIE") \
			and hud._names_previous.text == "", "un truco nuevo vuelve a mostrarla, sola")
	f.clear()
	f.clear()
	check(not f.is_open() and cleared[0] == 2, "clear la vacía de golpe, una sola vez")
	hud.queue_free()
	f.queue_free()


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

	print("== 3. Dos trucos seguidos, y la línea se vacía sola")
	await launch(BASE + Vector3(0, 9, 60), Vector3(0, 0, -6))
	await tap("jump")
	await frames(30)
	act("right", true)
	await frames(2)
	await tap("jump")
	act("right", false)
	await frames(30)
	check(ids() == ["kickflip", "heelflip"], "kickflip + heelflip (%s)" % [ids()])
	await frames(60)
	check(state() != "InAir" and feed.is_open(), "al aterrizar la línea sigue abierta (%s)" % state())
	await frames(150)
	check(not feed.is_open(), "y a los %.1f s sin otro truco se vacía" % feed.window)

	print("== 4. Caerse vacía la línea")
	await launch(BASE + Vector3(0, 6, 60), Vector3(0, 0, -6))
	await tap("jump")
	await frames(30)
	var had := ids()
	pl.player_state_machine.transition_to("Fallen", {"knockback": Vector3.FORWARD})
	await frames(5)
	check(had == ["kickflip"] and not feed.is_open(), "el kickflip se borra al caer (%s)" % [had])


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
	var early := feed.entries[0].seconds
	await frames(60)
	var late := feed.entries[0].seconds
	check(late > early + 0.8, "cuenta los segundos mientras dura (%.2f -> %.2f)" % [early, late])
	var board := pl.skate_pivot.global_basis.z
	check(absf(board.z) > 0.95, "la tabla va a lo largo del riel (%s)" % board.snapped(Vector3.ONE * 0.01))
	await tap("jump")
	await frames(6)
	check(state() == "InAir" and feed.entries.size() == 1, "saltar del riel no agrega un ollie (%s)" % [ids()])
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
			check(state() == "Fallen" and not pl.has_board_equipped and not feed.is_open(),
					"sin corregir se cae y vacía la línea (%s)" % state())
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
