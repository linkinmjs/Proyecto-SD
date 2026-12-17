# Maniobras del dron: el detector con trayectorias armadas a mano (qué reconoce y qué no) y con el
# dron volando de verdad, con los sticks simulados.
# Correr con: tests/run_headless.sh tests/maneuvers.gd (ver tests/README.md)
extends Node

const DT := 1.0 / 120.0
# Zona libre del piso exterior (y = 0.48)
const BASE := Vector3(150.0, 0.48, -40.0)
const STICKS := ["throttle_up", "throttle_down", "pitch_up", "pitch_down", "roll_left", "roll_right", "yaw_left", "yaw_right"]

var fails := 0
var seen: Array[String] = []
var detector: ManeuverDetector
var pos := Vector3.ZERO
var bas := Basis.IDENTITY
var drone: Drone


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)


func frames(n: int) -> void:
	for i in ticks(n):
		await get_tree().physics_frame


func _ready() -> void:
	await frames(20)
	seed(3)
	drone = (get_tree().current_scene as Level).local_rig.drone
	test_paths()
	await test_flight()
	print("\nRESULTADO maniobras: %d fallas" % fails)
	get_tree().quit(fails)


# --- Trayectorias armadas a mano --------------------------------------------------------------

## Empieza un caso: detector nuevo, dron nivelado a 50 m mirando a -Z.
func begin() -> void:
	if detector:
		detector.free()
	detector = ManeuverDetector.new()
	detector.maneuver_detected.connect(func(m: Trick) -> void: seen.append(String(m.id)))
	seen.clear()
	pos = Vector3(0, 50, 0)
	bas = Basis.IDENTITY
	fly(0.3, Vector3.ZERO, Vector3(0, 0, -5))


## Vuela `time` segundos girando a `rate` (grados/s en ejes del dron: x nariz arriba, y nariz a
## la izquierda, z roll a la izquierda). `velocity` es un vector fijo o una función del tiempo.
func fly(time: float, rate: Vector3, velocity: Variant) -> void:
	var count := roundi(time / DT)
	for i in count:
		var v: Vector3 = velocity.call(i * DT) if velocity is Callable else velocity
		var turn := rate * (PI / 180.0) * DT
		if not turn.is_zero_approx():
			bas = (bas * Basis(turn.normalized(), turn.length())).orthonormalized()
		pos += v * DT
		detector.track(Transform3D(bas, pos), v, DT)


func expect(names: Array, what: String) -> void:
	fly(0.5, Vector3.ZERO, Vector3(0, 0, -5))
	check(seen == Array(names, TYPE_STRING, "", null), "%s = %s (%s)" % [what, names, seen])


## Vuelta horizontal hacia la izquierda de radio `radius`. `nose`: grados de la nariz hacia el
## centro (0 = adelante, 90 = mirando al centro). `bank`: inclinación.
func circle(radius: float, speed: float, laps: float, nose: float, bank: float) -> void:
	var rate := speed / radius
	for i in roundi(laps * TAU / rate / DT):
		var course := rate * i * DT
		var v := Vector3(-sin(course), 0, -cos(course)) * speed
		pos += v * DT
		bas = Basis(Vector3.UP, course + deg_to_rad(nose)) * Basis(Vector3.BACK, deg_to_rad(bank))
		detector.track(Transform3D(bas, pos), v, DT)


func test_paths() -> void:
	print("== 1. Flips, rolls y giros")
	var cruise := Vector3(0, 0, -8)
	begin(); fly(0.6, Vector3(600, 0, 0), cruise); expect(["back_flip"], "nariz arriba 360°")
	begin(); fly(0.6, Vector3(-600, 0, 0), cruise); expect(["front_flip"], "nariz abajo 360°")
	begin(); fly(0.6, Vector3(0, 0, 600), cruise); expect(["roll"], "roll a la izquierda")
	begin(); fly(0.6, Vector3(0, 0, -600), cruise); expect(["roll"], "roll a la derecha")
	begin(); fly(1.2, Vector3(0, 0, -600), cruise); expect(["roll", "roll"], "dos rolls seguidos")
	begin(); fly(0.1, Vector3(-400, 0, 0), cruise); fly(0.6, Vector3(0, 0, 600), cruise); expect(["roll"], "roll con la nariz 40° abajo")
	begin(); fly(0.6, Vector3(600, 0, 0), Vector3(0, 8, 0)); expect(["back_flip"], "flip subiendo no es un power loop")
	begin(); fly(0.3, Vector3(500, 0, 0), cruise); fly(0.3, Vector3(-500, 0, 0), cruise); expect([], "medio flip y volver")
	begin(); fly(0.2, Vector3(0, 0, 400), cruise); fly(0.4, Vector3(0, 0, -400), cruise); fly(0.2, Vector3(0, 0, 400), cruise); expect([], "ladearse 80° a cada lado")
	begin(); fly(1.2, Vector3(0, 300, 0), Vector3.ZERO); expect(["yaw_spin"], "giro de yaw en el lugar")
	begin(); fly(1.2, Vector3(0, -300, 0), cruise); expect(["yaw_spin"], "giro de yaw avanzando derecho")
	begin(); fly(0.6, Vector3(0, 300, 0), cruise); fly(0.6, Vector3(0, -300, 0), cruise); expect([], "medio giro y volver")

	print("== 2. Power loop, split-S e Immelmann")
	for radius: float in [2.5, 8.0]:
		begin()
		var rate := 12.0 / radius
		fly(TAU / rate, Vector3(rad_to_deg(rate), 0, 0), func(t: float) -> Vector3: return Vector3(0, sin(rate * t), -cos(rate * t)) * 12.0)
		expect(["power_loop"], "vuelta vertical de radio %.1f m" % radius)
	var half := PI / 3.0
	begin()
	fly(0.5, Vector3(0, 0, 360), Vector3(0, 0, -12))
	fly(half, Vector3(180.0 / half, 0, 0), func(t: float) -> Vector3: return Vector3(0, -sin(3.0 * t), -cos(3.0 * t)) * 12.0)
	expect(["split_s"], "medio roll y media vuelta hacia abajo")
	begin()
	fly(half, Vector3(180.0 / half, 0, 0), func(t: float) -> Vector3: return Vector3(0, sin(3.0 * t), -cos(3.0 * t)) * 12.0)
	fly(0.5, Vector3(0, 0, -360), Vector3(0, 0, 12))
	expect(["immelmann"], "media vuelta hacia arriba y medio roll")

	print("== 3. Órbitas")
	begin(); circle(6.0, 8.0, 1.0, 70.0, 20.0); expect(["orbit"], "una vuelta mirando al centro")
	begin(); circle(6.0, 8.0, 2.1, 70.0, 20.0); expect(["orbit", "orbit"], "dos vueltas")
	begin(); circle(3.0, 8.0, 1.0, 60.0, 30.0); expect(["orbit"], "órbita cerrada y rápida (no es un giro de yaw)")
	begin(); circle(10.0, 12.0, 1.5, 0.0, 60.0); expect([], "curva de 360° con la nariz adelante")
	begin(); circle(6.0, 8.0, 0.7, 70.0, 20.0); expect([], "tres cuartos de vuelta")
	begin(); fly(4.0, Vector3.ZERO, Vector3(0, 0, -12)); circle(6.0, 8.0, 1.0, 70.0, 20.0); expect(["orbit"], "llegar derecho y orbitar")

	print("== 4. Picada")
	begin(); fly(0.2, Vector3(-400, 0, 0), cruise); fly(1.5, Vector3.ZERO, Vector3(0, -14, -3)); fly(0.2, Vector3(400, 0, 0), cruise); expect(["dive"], "21 m con la nariz abajo")
	begin(); fly(1.5, Vector3.ZERO, Vector3(0, -14, 0)); expect([], "caer 21 m nivelado")
	begin(); fly(0.2, Vector3(-400, 0, 0), cruise); fly(0.4, Vector3.ZERO, Vector3(0, -14, -3)); fly(0.2, Vector3(400, 0, 0), cruise); expect([], "5 m con la nariz abajo")

	print("== 5. Vuelo común")
	begin()
	for i in 60:
		var sway := Vector3(randf_range(-60, 60), randf_range(-60, 60), randf_range(-60, 60))
		fly(0.25, sway, Vector3(randf_range(-3, 3), randf_range(-2, 2), -10))
		fly(0.25, -sway, Vector3(randf_range(-3, 3), randf_range(-2, 2), -10))
	expect([], "30 s de correcciones al azar")
	detector.free()


# --- Vuelo de verdad ----------------------------------------------------------------------------

## Sticks: acelerador 0..1, el resto -1..1 (pitch + nariz arriba, roll + derecha, yaw + derecha).
func sticks(throttle: float, pitch := 0.0, roll := 0.0, yaw := 0.0) -> void:
	for action: String in STICKS:
		Input.action_release(action)
	_press("throttle_down", "throttle_up", throttle * 2.0 - 1.0)
	_press("pitch_down", "pitch_up", pitch)
	_press("roll_left", "roll_right", roll)
	_press("yaw_left", "yaw_right", yaw)


func _press(negative: String, positive: String, value: float) -> void:
	if not is_zero_approx(value):
		Input.action_press(positive if value > 0.0 else negative, absf(value))


## Dron armado y nivelado a `height` metros, con esa velocidad.
func take_off(height: float, velocity := Vector3.ZERO) -> void:
	sticks(0.0)
	drone._place(Transform3D(Basis.IDENTITY, BASE + Vector3.UP * 0.1))
	await frames(10)
	drone.flight_controller._on_arm_input()
	await frames(2)
	drone.global_position = BASE + Vector3.UP * height
	drone.linear_velocity = velocity
	sticks(0.4)
	await frames(10)
	# La teletransportación se lee como un golpe: la línea arranca vacía
	drone.trick_feed.clear()
	seen.clear()


func test_flight() -> void:
	print("== 6. El dron volando")
	var live := drone.get_node("ManeuverDetector") as ManeuverDetector
	live.maneuver_detected.connect(func(m: Trick) -> void: seen.append(String(m.id)))
	var feed := drone.trick_feed

	# Al rate por defecto (300°/s) una vuelta tarda 1,2 s
	for case: Array in [["back_flip", 1.0, 0.0, 0.0], ["front_flip", -1.0, 0.0, 0.0], ["roll", 0.0, 1.0, 0.0], ["roll", 0.0, -1.0, 0.0], ["yaw_spin", 0.0, 0.0, 1.0]]:
		await take_off(40.0)
		sticks(0.4, case[1], case[2], case[3])
		await frames(92 if case[0] == "yaw_spin" else 76)
		sticks(0.4)
		await frames(10)
		check(seen == Array([case[0]], TYPE_STRING, "", null), "%s con los sticks (%s)" % [case[0], seen])

	await take_off(40.0, Vector3(0, 0, -14))
	var low := drone.global_position.y
	var high := low
	for i in ticks(240):
		# Como lo hace un piloto: gas para subir, y lo suelta mientras está cabeza abajo
		sticks(0.65 if drone.global_basis.y.y > 0.0 else 0.2, 0.68)
		await get_tree().physics_frame
		high = maxf(high, drone.global_position.y)
		if not seen.is_empty():
			break
	check(seen == Array(["power_loop"], TYPE_STRING, "", null), "power loop con los sticks, %.1f m de alto (%s)" % [high - low, seen])

	print("== 7. La línea del dron")
	# Con una ventana larga: así lo único que la puede vaciar es un choque
	var window := feed.window
	feed.window = 30.0
	await take_off(60.0)
	for i in 2:
		sticks(0.4, 0.0, 1.0)
		await frames(76)
		sticks(0.4)
		await frames(20)
	var ids := feed.entries.map(func(e: TrickFeed.Entry) -> String: return String(e.trick.id))
	check(ids == ["roll", "roll"], "dos rolls seguidos (%s)" % [ids])
	sticks(0.0)
	for i in ticks(600):
		await get_tree().physics_frame
		if not feed.is_open():
			break
	await frames(4)
	check(not feed.is_open() and drone.recharge.is_running(), "estrellarse contra el piso lo rompe y la vacía")
	drone.recharge.stop()
	drone.deploy(Transform3D(Basis.IDENTITY, BASE))
	await take_off(60.0)
	sticks(0.4, 0.0, 1.0)
	await frames(76)
	sticks(0.4)
	await frames(10)
	drone.flight_controller._on_disarm_input()
	check(feed.entries.size() == 1, "desarmar no la vacía (%d)" % feed.entries.size())
	sticks(0.0)
	await frames(120)
	check(feed.entries.size() == 1, "y desarmado, caer no la toca (%d)" % feed.entries.size())
	feed.window = window
	feed.clear()

	print("== 8. El HUD de trucos")
	var rig := (get_tree().current_scene as Level).local_rig
	var hud := rig.trick_hud
	feed.add(DroneManeuvers.ORBIT)
	await get_tree().process_frame
	check(hud != null and hud._block.visible and hud._names_last.text == tr("MANEUVER_ORBIT"),
			"muestra la línea del dron (%s)" % hud._names_last.text)
	feed.clear()
	await frames(50)
	check(not hud._block.visible, "y cuando se vacía no queda nada")
	for action: String in STICKS:
		Input.action_release(action)
