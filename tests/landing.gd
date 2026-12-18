# Aterrizaje: conserva la velocidad tangencial de llegada; el peso va a la cámara (dip + shake).
# Correr con: tests/run_headless.sh tests/landing.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"
# Los ticks del probe están pensados a 60 Hz; ticks(n) los pasa al tick rate del proyecto (mismo tiempo).
var fails := 0

func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c: fails += 1

func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)

func frames(n: int) -> void:
	for i in ticks(n): await get_tree().physics_frame

func pframes(n: int) -> void:
	for i in n: await get_tree().process_frame

func p() -> Player:
	return get_tree().get_first_node_in_group("player") as Player

func st() -> String:
	return String(p().player_state_machine.state.name)

func place(pos: Vector3, dir: Vector3, mount: bool) -> void:
	var yaw := atan2(-dir.x, -dir.z)
	p().respawn_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	p().respawn(mount)

class Landing:
	var tick := -1
	var expected := -1.0       # |pre_vel proyectada al piso|
	var got := -1.0            # |velocity| al final del tick de aterrizaje
	var got_h := -1.0
	var flag_next := -1.0      # vert_flag_weight un tick después
	var state_next := ""
	var fell := false
	var min_x := 99.0
	var shake_after := 0.0
	var cam_min := 99.0

## Deja caer al jugador (ya en el aire) y registra el tick en que toca piso.
## n en ticks de 60 Hz (se convierte). "i > 1" (ignorar el estado de piso viejo tras colocar), la
## velocidad previa y "un tick después" son por tick y no se convierten.
func drop(n: int) -> Landing:
	var l := Landing.new()
	var prev_vel := Vector3.ZERO
	var cam_window := ticks(12)   # 12 ticks a 60 Hz = 0.2 s
	for i in ticks(n):
		await get_tree().physics_frame
		var pl := p()
		if st() == "Fallen": l.fell = true
		l.min_x = minf(l.min_x, pl.global_position.x)
		if l.tick < 0 and i > 1 and pl.is_on_floor():
			l.tick = i
			l.expected = prev_vel.slide(pl.get_floor_normal()).length()
			l.got = pl.velocity.length()
			l.got_h = Vector3(pl.velocity.x, 0, pl.velocity.z).length()
			l.shake_after = pl.shaker.shake_time_left
		elif l.tick >= 0 and i == l.tick + 1:
			l.flag_next = pl.vert_flag_weight
			l.state_next = st()
		if l.tick >= 0 and i <= l.tick + cam_window:
			l.cam_min = minf(l.cam_min, pl.camera.position.y)
		prev_vel = pl.velocity
	return l

func _ready() -> void:
	await frames(20)
	var pl := p()

	print("== L1 caer sobre la pared del tubo conserva la tangencial")
	place(Vector3(5.6, 5.0, -27), Vector3.LEFT, true)
	await frames(2)
	pl.velocity = Vector3.ZERO
	var l := await drop(150)
	print("  tick=%d esperado=%.2f obtenido=%.2f flag+1=%.2f estado+1=%s min_x=%.2f" % [l.tick, l.expected, l.got, l.flag_next, l.state_next, l.min_x])
	check(l.expected > 5.0, "llega con más de 5 m/s tangenciales (%.2f)" % l.expected)
	check(l.got >= 0.9 * l.expected, "conserva ≥ 90 %% de la tangencial (%.2f de %.2f)" % [l.got, l.expected])
	check(l.flag_next == 1.0, "peso vert = 1 al tick siguiente (%.2f)" % l.flag_next)
	check(not l.fell, "sin Fallen")
	check(l.min_x < 3.0, "baja hasta el fondo (min_x=%.2f)" % l.min_x)

	print("== L2 aterrizar en plano conserva la horizontal y golpea la cámara")
	place(Vector3(-20, 0.6, -30), Vector3.RIGHT, true)
	await frames(5)
	pl.global_position += Vector3(0, 1.5, 0)
	pl.velocity = Vector3(6, 4, 0)
	l = await drop(120)
	print("  tick=%d h=%.2f estado+1=%s shake=%.2f cam.y=%.3f dip=%.3f" % [l.tick, l.got_h, l.state_next, l.shake_after, pl.camera.position.y, pl._landing_dip])
	check(l.tick > 0 and l.got_h >= 5.7, "horizontal ≥ 5.7 tras aterrizar (%.2f)" % l.got_h)
	check(l.state_next == "SkateBoarding", "vuelve a SkateBoarding (%s)" % l.state_next)
	check(l.shake_after > 0.0, "hay shake de aterrizaje (%.2f s)" % l.shake_after)
	check(l.cam_min < -0.05, "la cámara baja tras el golpe (mín %.3f en los %d ticks siguientes = 0.2 s)" % [l.cam_min, ticks(12)])
	check(pl.camera.position.y > -0.01, "la cámara vuelve a nivel en menos de 1 s (%.3f)" % pl.camera.position.y)
	check(not l.fell, "sin Fallen")

	print("== L3 a pie: feedback sin frenar ni caer")
	place(Vector3(-20, 0.6, -30), Vector3.RIGHT, false)
	await frames(5)
	pl.global_position += Vector3(0, 1.5, 0)
	pl.velocity = Vector3(3, 4, 0)
	l = await drop(120)
	print("  tick=%d estado+1=%s shake=%.2f" % [l.tick, l.state_next, l.shake_after])
	check(l.tick > 0 and (l.state_next == "Idle" or l.state_next == "Walk"), "aterriza a pie en Idle/Walk (%s)" % l.state_next)
	check(l.shake_after > 0.0, "hay shake a pie")
	check(not l.fell, "sin Fallen")

	print("\nRESULTADO aterrizaje: %d fallas" % fails)
	await finish_simulation(fails)
