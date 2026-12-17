# La partida: juntar las memorias SD, extraer de a partes o todas juntas, el reloj, perder todo al
# morir, y las memorias escondidas que aparecen orbitando con el dron.
# Correr con: tests/run_headless.sh tests/mission.gd (ver tests/README.md)
extends Node

## Un nivel armado acá: el base, más la partida, dos memorias a la vista, una entre escombros, unos
## escombros vacíos y la salida
const LEVEL := "user://mission_test.tscn"
const SCENE := """[gd_scene format=3]

[ext_resource type="PackedScene" path="res://levels/template/level_template.tscn" id="1"]
[ext_resource type="Script" path="res://game/mission.gd" id="2"]
[ext_resource type="PackedScene" path="res://levels/props/sd_card/sd_card.tscn" id="3"]
[ext_resource type="PackedScene" path="res://levels/props/search_spot/rubble_spot.tscn" id="4"]
[ext_resource type="PackedScene" path="res://levels/blocks/extraction.tscn" id="5"]

[node name="LevelTemplate" instance=ExtResource("1")]

[node name="Mission" type="Node" parent="."]
script = ExtResource("2")
time_limit = 100.0

[node name="Card1" parent="Blocks" instance=ExtResource("3")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, -20)

[node name="Card2" parent="Blocks" instance=ExtResource("3")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 5, 0, -20)

[node name="Spot" parent="Blocks" instance=ExtResource("4")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -20, 0, -20)

[node name="Empty" parent="Blocks" instance=ExtResource("4")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 20, 0, -20)
has_card = false

[node name="Exit" parent="Blocks" instance=ExtResource("5")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 10)
"""

var fails := 0
var endings: Array[bool] = []


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func frames(n: int) -> void:
	for i in ceili(n * Engine.physics_ticks_per_second / 60.0):
		await get_tree().physics_frame


func until(done: Callable, limit: float) -> float:
	var waited := 0.0
	while not done.call() and waited < limit:
		await get_tree().physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	return waited if done.call() else INF


## Sin ventana el motor no dibuja y nunca lo emite, y SceneTransition lo espera para cambiar de nivel.
func _process(_delta: float) -> void:
	if SceneTransition.is_busy():
		RenderingServer.frame_post_draw.emit()


func level() -> Level:
	return get_tree().current_scene as Level


func mission() -> Mission:
	return level().mission


func player() -> Player:
	return level().local_rig.player


func drone() -> Drone:
	return level().local_rig.drone


func put(at: Vector3) -> void:
	player().global_position = at
	player().velocity = Vector3.ZERO
	await frames(6)


## Espera a que el nivel (`old` es el id del que estaba) se vuelva a cargar. Devuelve si pasó.
func reloaded(old: int) -> bool:
	var seconds := await until(func() -> bool:
		var scene := get_tree().current_scene
		return scene != null and scene.get_instance_id() != old and not SceneTransition.is_busy(), 8.0)
	await frames(6)
	if mission():
		var _discard := mission().extracted.connect(func(complete: bool) -> void: endings.append(complete))
	return is_finite(seconds)


func _ready() -> void:
	_scan_rules()
	var file := FileAccess.open(LEVEL, FileAccess.WRITE)
	file.store_string(SCENE)
	file.close()
	await frames(5)
	var old := level().get_instance_id()
	SceneTransition.change_scene(LEVEL)
	var _loaded := await reloaded(old)
	await _collect_and_extract()
	await _lose()
	await _searching()
	await _complete()
	print("\nRESULTADO mission: %d fallas" % fails)
	get_tree().quit(fails)


# --- 1. La cuenta de la órbita -------------------------------------------------------------------

## Da `turns` vueltas (negativas: para el otro lado) a esa distancia, mirando al centro salvo que
## `facing` sea 1. Arranca en la vuelta `from`.
func circle(scan: OrbitScan, turns: float, radius: float, facing := -1.0, from := 0.0, height := 1.0) -> void:
	var steps := int(absf(turns) * 120.0)
	for i in steps + 1:
		var angle := TAU * (from + turns * i / steps)
		var at := Vector3(cos(angle), 0.0, sin(angle)) * radius
		var _orbiting := scan.track(at + Vector3.UP * height, at.normalized() * facing, 1.0 / 60.0)


func _scan_rules() -> void:
	print("== 1. La cuenta de la órbita")
	var scan := OrbitScan.new()
	circle(scan, 1.0, 5.0)
	check(absf(scan.turns_done() - 1.0) < 0.02 and absf(scan.progress() - 0.5) < 0.02, "una vuelta mirando al centro carga la mitad de dos")
	circle(scan, 1.0, 5.0)
	check(scan.progress() >= 0.99, "y dos la completan")
	scan.reset()
	circle(scan, -2.0, 5.0)
	check(scan.progress() >= 0.99, "para el otro lado también")
	scan.reset()
	circle(scan, 0.5, 5.0)
	circle(scan, -0.5, 5.0, -1.0, 0.5)
	check(scan.turns_done() < 0.05, "ir y volver no carga")
	scan.reset()
	circle(scan, 2.0, 5.0, 1.0)
	check(scan.turns_done() < 0.01, "de espaldas al centro tampoco")
	scan.reset()
	circle(scan, 2.0, 12.0)
	check(scan.turns_done() < 0.01, "ni más lejos de lo que se pide")
	scan.reset()
	circle(scan, 1.0, 5.0)
	for i in 50:
		scan.leave(1.0 / 60.0)
	check(scan.turns_done() > 0.95, "salirse menos de un segundo no cuesta nada")
	for i in 60 * 3:
		scan.leave(1.0 / 60.0)
	check(scan.turns_done() < 0.5 and scan.turns_done() > 0.1, "más, la va descargando (%.2f)" % scan.turns_done())


# --- 2. Juntar y extraer -------------------------------------------------------------------------

func _collect_and_extract() -> void:
	print("== 2. Juntar y extraer")
	var run := mission()
	check(run != null and run.total == 3 and run.count() == 0, "cuenta tres memorias, sin los escombros vacíos")
	var before := run.time_left
	await frames(60)
	check(absf(before - run.time_left - 1.0) < 0.1 and level().has_node(^"MissionHud"), "el reloj corre y se ve")

	await put(Vector3(0, 0.05, 10))
	await frames(60 * 4)
	check(endings.is_empty() and run.extracting <= 0.0, "en la salida sin ninguna memoria no pasa nada")

	var pl := player()
	var card := level().get_node(^"Blocks/Card1") as SdCard
	await put(card.global_position + Vector3(0, 0.05, 1.6))
	var to := card.global_position + Vector3.UP * 0.6 - pl.camera.global_position
	pl.head.rotation.y = atan2(-to.x, -to.z)
	pl.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	await frames(6)
	check(pl.interactor.focus != null and pl.interactor.focus.prompt_key == &"PROMPT_SD_PICK_UP", "mirándola de cerca sale el cartel")
	var press := InputEventAction.new()
	press.action = "interact"
	press.pressed = true
	Input.parse_input_event(press)
	await frames(4)
	press = press.duplicate() as InputEventAction
	press.pressed = false
	Input.parse_input_event(press)
	check(run.count() == 1 and not is_instance_valid(card), "y con la tecla la agarra")

	await put(Vector3(0, 0.05, 10))
	await frames(60)
	var going := run.extracting
	await put(Vector3(0, 0.05, 0))
	await frames(6)
	check(going > 0.2 and run.extracting <= 0.0 and endings.is_empty(), "salir de la zona corta la extracción (iba %.2f)" % going)
	var old := level().get_instance_id()
	await put(Vector3(0, 0.05, 10))
	var seconds := await until(func() -> bool: return not endings.is_empty(), 5.0)
	check(endings == [false] and absf(seconds - 3.0) < 0.3, "quedarse 3 s la saca (%.1f s)" % seconds)
	check(not player().kill(&"blast"), "ya afuera no lo mata nada")
	check(await reloaded(old), "y empieza otra salida")
	run = mission()
	check(run.count() == 1 and run.total == 3 and run.time_left > 98.0, "con una a salvo y el reloj entero")
	check(not level().has_node(^"Blocks/Card1") and level().has_node(^"Blocks/Card2"), "la que ya sacó no vuelve a aparecer")


# --- 3. Perder -------------------------------------------------------------------------------------

func _lose() -> void:
	print("== 3. Perder")
	var old := level().get_instance_id()
	mission().collect("Blocks/Card2")
	check(mission().count() == 2, "suma la que lleva encima")
	var _killed := player().kill(&"sniper")
	await frames(2)
	check(level()._signal_cut.is_cut() and not mission().running, "al morir se corta la señal")
	check(await reloaded(old), "se empieza de nuevo")
	check(mission().count() == 0 and level().has_node(^"Blocks/Card1"), "sin ninguna, tampoco la que estaba a salvo")

	old = level().get_instance_id()
	mission().time_left = 0.5
	check(is_finite(await until(func() -> bool: return player().dead, 2.0)), "cuando se acaba el tiempo muere")
	check(await reloaded(old) and mission().count() == 0 and mission().time_left > 98.0, "y empieza de nuevo")
	player().debug_invulnerable = true
	mission().time_left = 0.2
	await frames(30)
	mission().collect("Blocks/Card2")
	await put(Vector3(0, 0.05, 10))
	await frames(60)
	check(not player().dead and mission().extracting > 0.2, "con la opción de debug sigue, y se puede extraer")
	await put(Vector3(0, 0.05, 0))
	mission().carried.clear()


# --- 4. Buscar con el dron ---------------------------------------------------------------------------

## El dron llevado a mano alrededor de `center`, mirándolo.
func orbit(center: Vector3, turns: float, radius: float, seconds_per_turn := 3.0) -> void:
	var d := drone()
	var steps := int(turns * seconds_per_turn * Engine.physics_ticks_per_second)
	for i in steps:
		var angle := TAU * turns * i / steps
		var at := center + Vector3(cos(angle) * radius, 2.0, sin(angle) * radius)
		d.global_transform = Transform3D(Basis.looking_at(Vector3(center.x - at.x, 0.0, center.z - at.z)), at)
		await get_tree().physics_frame


func take_off(at: Vector3, armed := true) -> void:
	var d := drone()
	if d.stowed:
		d.deploy(Transform3D(Basis.IDENTITY, at))
	d.freeze = true
	d.global_position = at
	d.flight_controller.state_armed = armed
	await frames(2)


func _searching() -> void:
	print("== 4. Buscar con el dron")
	await put(Vector3(0, 0.05, 0))
	var spot := level().get_node(^"Blocks/Spot") as SearchSpot
	var empty := level().get_node(^"Blocks/Empty") as SearchSpot
	await take_off(Vector3(0, 5, 0), false)
	await orbit(spot.global_position, 0.6, 5.0)
	check(spot.scan.turns_done() <= 0.0, "desarmado no revisa nada")
	await take_off(Vector3(0, 5, 0))
	await orbit(spot.global_position, 1.0, 5.0)
	check(absf(spot.scan.turns_done() - 1.0) < 0.05 and drone().scan == spot and not spot.done, "una vuelta va cargando")
	check(level().local_rig.alert_hud._scan_box.visible, "y se ve cuánto va")
	await orbit(spot.global_position, 1.1, 5.0)
	check(spot.done and drone().scan == null, "a las dos vueltas termina")
	var card: SdCard = null
	for node in level().get_node(^"Blocks").get_children():
		if node is SdCard and node.name != &"Card1" and node.name != &"Card2":
			card = node
	check(card != null and card.card_id == "Blocks/Spot", "y aparece la memoria al lado")
	check(mission().total == 3, "que ya estaba contada")
	await orbit(empty.global_position, 0.4, 5.0)
	check(empty.done and empty.scan.turns_done() < 0.35, "uno vacío se corta enseguida (%.2f vueltas)" % empty.scan.turns_done())
	if card:
		card._on_interacted(player())
	check(mission().count() == 1, "la agarra el jugador y cuenta")
	drone().freeze = false


# --- 5. Completar ------------------------------------------------------------------------------------

func _complete() -> void:
	print("== 5. Completar")
	endings.clear()
	var old := level().get_instance_id()
	await put(Vector3(0, 0.05, 10))
	check(is_finite(await until(func() -> bool: return not endings.is_empty(), 5.0)) and endings == [false], "saca la de los escombros")
	var _again := await reloaded(old)
	check((level().get_node(^"Blocks/Spot") as SearchSpot).done and mission().count() == 1, "los escombros ya quedaron revisados")
	mission().collect("Blocks/Card1")
	mission().collect("Blocks/Card2")
	endings.clear()
	old = level().get_instance_id()
	await put(Vector3(0, 0.05, 10))
	check(is_finite(await until(func() -> bool: return not endings.is_empty(), 5.0)) and endings == [true], "con las últimas dos, está completo")
	await get_tree().process_frame
	var dialog: ConfirmOverlay = null
	for node in get_tree().root.find_children("*", "Control", true, false):
		if node is ConfirmOverlay:
			dialog = node
	check(dialog != null and get_tree().paused, "el juego para y pregunta qué hacer")
	if dialog:
		dialog._close(true)
	check(await reloaded(old), "se puede jugar otra vez")
	check(mission().count() == 0 and mission().total == 3 and not get_tree().paused, "desde cero")
