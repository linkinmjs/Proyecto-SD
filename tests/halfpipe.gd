# Half-pipe: energía en la transición, drop-in, salida por el labio, aterrizar en la pared, salto en la pared.
# Correr con: tests/run_headless.sh tests/halfpipe.gd (ver tests/README.md)
extends Node
# T2/T3: half-pipe (centro z=-27, piso y=0.5, labio y=2.98)
# Los ticks del probe están pensados a 60 Hz; ticks(n) los pasa al tick rate del proyecto (mismo tiempo).
var fails := 0

func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c: fails += 1

func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)

func frames(n: int) -> void:
	for i in ticks(n): await get_tree().physics_frame

func act(a: String, pressed: bool) -> void:
	var ev := InputEventAction.new(); ev.action = a; ev.pressed = pressed; Input.parse_input_event(ev)

func p() -> Player:
	return get_tree().get_first_node_in_group("player") as Player

func st() -> String:
	return String(p().player_state_machine.state.name)

func marker(n: String) -> Node3D:
	for m in get_tree().get_nodes_in_group("debug_spawn"):
		if String(m.name) == n: return m
	return null

## Coloca al jugador en pos mirando hacia dir (horizontal) y hace respawn.
func place(pos: Vector3, dir: Vector3, mount: bool) -> void:
	var yaw := atan2(-dir.x, -dir.z)
	p().respawn_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	p().respawn(mount)

class Run:
	var max_y := -99.0
	var min_x := 99.0
	var max_x := -99.0
	var max_y_right := -99.0   # y máx mientras x > 3 (pared derecha)
	var states := {}
	var air_ticks := 0
	var air_min_y := 99.0
	var vert_ticks := 0
	var max_speed := 0.0
	var fell := false
	var first_air_vy := 0.0
	var first_air_tick := -1
	var end_state := ""

## n y hold_ticks en ticks de 60 Hz (se convierten); on_tick recibe el índice de tick real.
func run_ticks(n: int, hold: Array = [], hold_ticks: int = 0, on_tick: Callable = Callable()) -> Run:
	var r := Run.new()
	var hold_t := ticks(hold_ticks) if hold_ticks > 0 else 0
	for a in hold: act(a, true)
	for i in ticks(n):
		if hold_t > 0 and i == hold_t:
			for a in hold: act(a, false)
		await get_tree().physics_frame
		var pl := p()
		var s := st()
		r.states[s] = true
		r.max_y = maxf(r.max_y, pl.global_position.y)
		r.min_x = minf(r.min_x, pl.global_position.x)
		r.max_x = maxf(r.max_x, pl.global_position.x)
		if pl.global_position.x > 3.0: r.max_y_right = maxf(r.max_y_right, pl.global_position.y)
		r.max_speed = maxf(r.max_speed, pl.velocity.length())
		if s == "InAir":
			r.air_ticks += 1
			r.air_min_y = minf(r.air_min_y, pl.global_position.y)
			if r.first_air_tick < 0:
				r.first_air_tick = i
				r.first_air_vy = pl.velocity.y
		if pl.vert_weight > 0.5: r.vert_ticks += 1
		if s == "Fallen": r.fell = true
		if on_tick.is_valid(): on_tick.call(i, r)
	if hold_t == 0:
		for a in hold: act(a, false)
	r.end_state = st()
	return r

var _jumped := false
var _pressed_tick := -1
var _speed_before := 0.0
var _speed_after := 0.0

func _wall_jump_tick(i: int, _r: Run) -> void:
	var q := p()
	# Press en un tick y release en el siguiente: la carga arranca en física con el press en piso
	# (es un pulso de 1 tick, no una duración: no se convierte)
	if _pressed_tick < 0 and q.vert_weight > 0.5 and q.velocity.y > 3.0 and q.is_on_floor():
		_pressed_tick = i
		act("jump", true)
	elif _pressed_tick >= 0 and not _jumped and i == _pressed_tick + 1:
		_jumped = true
		_speed_before = q.velocity.length()
		act("jump", false)
	elif _jumped and _speed_after == 0.0 and String(q.player_state_machine.state.name) == "InAir":
		_speed_after = q.velocity.length()

func _ready() -> void:
	await frames(20)
	var pl := p()

	print("== T2.1 energía sin salida (v=6, h teórica 1.8 m)")
	place(Vector3(0, 0.5, -27), Vector3.RIGHT, true)
	await frames(10)
	pl.velocity = Vector3(6, 0, 0)
	var r := await run_ticks(240)
	print("  max_y=%.2f (subió %.2f m de 1.80) min_x=%.2f max_x=%.2f vert_ticks=%d estados=%s fin=%s pos=%s" % [r.max_y, r.max_y - 0.5, r.min_x, r.max_x, r.vert_ticks, r.states.keys(), r.end_state, pl.global_position.snapped(Vector3.ONE * 0.01)])
	check(r.max_y >= 1.6 and r.max_y <= 2.9, "subió entre 1.1 y 2.4 m (max_y=%.2f)" % r.max_y)
	check(not r.states.has("InAir") and not r.fell, "nunca InAir ni Fallen")
	check(r.min_x < -3.0, "volvió y entró en la pared izquierda (min_x=%.2f)" % r.min_x)
	check(r.vert_ticks > 0, "hubo ticks en vert")

	print("== T2.2 drop-in suave desde el deck (15 ticks de push a 60 Hz = 0.25 s)")
	DebugTools.teleport_player(marker("2_Half_pipe"))
	await frames(30)
	r = await run_ticks(300, ["up"], 15)
	print("  max_x=%.2f max_y_der=%.2f air_ticks=%d air_min_y=%.2f first_air=%d vy=%.2f estados=%s fin=%s" % [r.max_x, r.max_y_right, r.air_ticks, r.air_min_y, r.first_air_tick, r.first_air_vy, r.states.keys(), r.end_state])
	check(not r.fell, "sin Fallen")
	check(r.max_x > 3.0, "llegó a la pared opuesta (max_x=%.2f)" % r.max_x)
	check(r.max_y_right > 1.5, "subió la pared derecha > 1.5 (%.2f)" % r.max_y_right)
	check(r.air_ticks == 0 or r.air_min_y > 2.9, "InAir solo por encima del labio (air_min_y=%.2f)" % r.air_min_y)

	print("== T2.2b drop-in empujado (60 ticks a 60 Hz = 1 s, informativo: a >4 m/s vuela del labio)")
	DebugTools.teleport_player(marker("2_Half_pipe"))
	await frames(30)
	r = await run_ticks(300, ["up"], 60)
	print("  max_x=%.2f max_y_der=%.2f air_ticks=%d air_min_y=%.2f estados=%s fin=%s" % [r.max_x, r.max_y_right, r.air_ticks, r.air_min_y, r.states.keys(), r.end_state])
	check(not r.fell, "sin Fallen")

	print("== T2.3 a pie no escala la pared")
	place(Vector3(0, 0.5, -27), Vector3.RIGHT, false)
	await frames(10)
	r = await run_ticks(180, ["up"])
	print("  max_y=%.2f estados=%s" % [r.max_y, r.states.keys()])
	# A pie la transición se camina hasta FOOT_FLOOR_MAX_ANGLE_DEG (radio 3 m, fondo en y=0.52); el labio está en y=2.98
	var foot_limit_y := 0.52 + 3.0 * (1.0 - cos(deg_to_rad(pl.FOOT_FLOOR_MAX_ANGLE_DEG)))
	check(r.max_y < foot_limit_y + 0.1 and r.max_y < 2.7, "a pie no pasa del límite caminable y=%.2f ni llega al labio (max_y=%.2f)" % [foot_limit_y, r.max_y])
	check(not r.fell, "sin Fallen")

	print("== T3.1 salida por el labio (v=10 m/s)")
	place(Vector3(0, 0.5, -27), Vector3.RIGHT, true)
	await frames(10)
	pl.velocity = Vector3(10, 0, 0)
	r = await run_ticks(240)
	print("  max_y=%.2f first_air_tick=%d vy=%.2f air_ticks=%d estados=%s fin=%s pos=%s floor=%s" % [r.max_y, r.first_air_tick, r.first_air_vy, r.air_ticks, r.states.keys(), r.end_state, pl.global_position.snapped(Vector3.ONE * 0.01), pl.is_on_floor()])
	check(r.max_y > 3.2, "superó el labio (max_y=%.2f)" % r.max_y)
	check(r.first_air_tick >= 0 and r.first_air_vy > 0.0, "salió a InAir subiendo (vy=%.2f)" % r.first_air_vy)
	check(not r.fell, "sin Fallen")
	check(absf(pl.global_position.x) < 12.0 and pl.is_on_floor() and r.end_state != "InAir", "terminó en piso cerca del tubo (x=%.1f estado=%s)" % [pl.global_position.x, r.end_state])

	print("== T3.1b salida con sprint y con velocidad extra")
	for speed: float in [8.0, 16.0, 25.0]:
		place(Vector3(0, 0.5, -27), Vector3.RIGHT, true)
		await frames(10)
		pl.velocity = Vector3.RIGHT * speed
		r = await run_ticks(170, ["up", "sprint"])
		var height := r.max_y - 2.98
		check(r.first_air_vy > 0.0 and height > 0.3 and height < pl.VERT_AIR_HEIGHT + 0.12,
				"entrada a %.0f m/s con sprint, %.2f m sobre el labio" % [speed, height])

	print("== T3.2 aterrizar en la pared")
	place(Vector3(5.6, 5.0, -27), Vector3.LEFT, true)
	await frames(2)
	pl.velocity = Vector3.ZERO
	r = await run_ticks(150)
	print("  estados=%s fin=%s vert_ticks=%d speed=%.2f pos=%s min_x=%.2f" % [r.states.keys(), r.end_state, r.vert_ticks, pl.get_ground_speed(), pl.global_position.snapped(Vector3.ONE * 0.01), r.min_x])
	check(not r.fell, "sin Fallen")
	check(r.vert_ticks > 0, "estuvo en vert")
	check(r.min_x < 3.0, "bajó por la pared hasta el fondo (min_x=%.2f)" % r.min_x)

	print("== T3.3 salto en la pared no frena")
	place(Vector3(0, 0.5, -27), Vector3.RIGHT, true)
	await frames(10)
	pl.velocity = Vector3(8, 0, 0)
	_jumped = false
	_pressed_tick = -1
	_speed_before = 0.0
	_speed_after = 0.0
	r = await run_ticks(120, [], 0, _wall_jump_tick)
	print("  saltó=%s v_antes=%.2f v_después=%.2f estados=%s" % [_jumped, _speed_before, _speed_after, r.states.keys()])
	check(_jumped and _speed_after >= _speed_before - 0.1, "salto en pared conserva la velocidad")

	print("\nRESULTADO T2/T3: %d fallas" % fails)
	get_tree().unload_current_scene()
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(fails)
