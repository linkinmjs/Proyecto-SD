# Wallride: solo sobre muros marcados (capa 5), solo desde el aire, de costado; gravedad reducida;
# salida por salto, borde o piso. Muro marcado en x=-30 (z de -40 a -32), muro sin marcar en x=-24.
# Correr con: tests/run_headless.sh tests/wallride.gd (ver tests/README.md)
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

func act(a: String, pressed: bool) -> void:
	var ev := InputEventAction.new(); ev.action = a; ev.pressed = pressed; Input.parse_input_event(ev)

func p() -> Player:
	return get_tree().get_first_node_in_group("player") as Player

func st() -> String:
	return String(p().player_state_machine.state.name)

func place(pos: Vector3, dir: Vector3, mount: bool) -> void:
	var yaw := atan2(-dir.x, -dir.z)
	p().respawn_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	p().respawn(mount)

class Run:
	var states := {}
	var order: PackedStringArray = []
	var wr_ticks := 0
	var wr_first := -1
	var y_at_wr := 0.0
	var vy_at_wr := 0.0
	var vy_after_30 := 99.0
	var fell := false
	var up_dot_min := 1.0
	var hud_seen := {}
	var active_end := false
	var end_state := ""
	var end_pos := Vector3.ZERO
	var end_vel := Vector3.ZERO

## n en ticks de 60 Hz (se convierte). vy_after_30: vy medio segundo (30 ticks a 60 Hz) después de engancharse.
func run(n: int, on_tick: Callable = Callable()) -> Run:
	var r := Run.new()
	var prev := ""
	var half_second := ticks(30)
	for i in ticks(n):
		await get_tree().physics_frame
		var pl := p()
		var s := st()
		r.states[s] = true
		if s != prev:
			r.order.append(s)
			prev = s
		if s == "Fallen": r.fell = true
		r.up_dot_min = minf(r.up_dot_min, pl.up_direction.dot(Vector3.UP))
		r.hud_seen[pl.hud_board_status.text] = true
		if pl.wallride_weight > 0.5:
			r.wr_ticks += 1
			if r.wr_first < 0:
				r.wr_first = i
				r.y_at_wr = pl.global_position.y
				r.vy_at_wr = pl.velocity.y
		if r.wr_first >= 0 and i == r.wr_first + half_second:
			r.vy_after_30 = pl.velocity.y
		if on_tick.is_valid(): on_tick.call(i, r)
	var pl := p()
	r.active_end = pl.wallride_active
	r.end_state = st()
	r.end_pos = pl.global_position
	r.end_vel = pl.velocity
	return r

var _jump_state := 0
var _jump_tick := -1
var _vy_prev := 0.0
var _vel_after := Vector3.ZERO
var _air_tick := -1
var _reattached := false
var _ground_tick := -1
var _ground_vel := Vector3.ZERO

func _ground_cb(i: int, r: Run) -> void:
	var q := p()
	if _ground_tick < 0 and r.wr_first >= 0 and not q.wallride_active and q.is_on_floor():
		_ground_tick = i
		_ground_vel = q.velocity

func _jump_cb(i: int, r: Run) -> void:
	var pl := p()
	# Press tras 10 ticks de ride a 60 Hz; release al tick siguiente (pulso de 1 tick, no se convierte)
	if _jump_state == 0 and r.wr_ticks >= ticks(10):
		_jump_state = 1
		_jump_tick = i
		_vy_prev = pl.velocity.y
		act("jump", true)
	elif _jump_state == 1 and i == _jump_tick + 1:
		_jump_state = 2
		act("jump", false)
	elif _jump_state == 2:
		if _air_tick < 0 and st() == "InAir":
			_air_tick = i
			_vel_after = pl.velocity
		elif _air_tick >= 0 and i <= _air_tick + ticks(15) and pl.wallride_active:
			_reattached = true

func _ready() -> void:
	await frames(20)
	var pl := p()

	print("== W1 entrada de costado desde el aire: se pega y la gravedad baja")
	place(Vector3(-29.2, 3.0, -32.5), Vector3.FORWARD, true)
	await frames(2)
	pl.velocity = Vector3(-2, 1, -5)
	var r := await run(150)
	print("  orden=%s wr_ticks=%d wr_first=%d y@wr=%.2f vy@wr=%.2f vy+0.5s=%.2f fin=%s pos=%s vel=%s hud=%s" % [r.order, r.wr_ticks, r.wr_first, r.y_at_wr, r.vy_at_wr, r.vy_after_30, r.end_state, r.end_pos.snapped(Vector3.ONE * 0.01), r.end_vel.snapped(Vector3.ONE * 0.01), r.hud_seen.keys()])
	check(r.wr_ticks >= ticks(30), "wallride durante ≥ %d ticks (= 30 a 60 Hz, 0.5 s) (%d)" % [ticks(30), r.wr_ticks])
	check(r.wr_first >= 0 and r.vy_after_30 < 99.0 and r.vy_after_30 - r.vy_at_wr > -2.5, "en 0.5 s vy cambia más de -2.5 (Δvy=%.2f; gravedad real daría -5)" % (r.vy_after_30 - r.vy_at_wr))
	check(not r.fell, "sin Fallen")
	check(r.end_state == "InAir" or (pl.is_on_floor() and r.end_pos.y < 1.0), "termina en el aire por el borde o en el piso (estado=%s y=%.2f)" % [r.end_state, r.end_pos.y])
	check(r.hud_seen.has("PLAYER_STATE_WALLRIDE"), "el HUD mostró WALLRIDE")

	print("== W2 de frente a 10 m/s tumba (muro sin marcar y muro marcado)")
	place(Vector3(-26, 1.5, -36), Vector3.RIGHT, true)
	await frames(2)
	pl.velocity = Vector3(10, 0, 0)
	r = await run(60)
	print("  sin marcar: orden=%s" % [r.order])
	check(r.fell, "contra el muro sin marcar → Fallen")
	place(Vector3(-28, 1.5, -36), Vector3.LEFT, true)
	await frames(2)
	pl.velocity = Vector3(-10, 0, 0)
	r = await run(60)
	print("  marcado: orden=%s" % [r.order])
	check(r.fell, "contra el muro marcado → Fallen")

	print("== W3 de costado contra el muro sin marcar: no hay wallride")
	place(Vector3(-24.8, 2.5, -32.5), Vector3.FORWARD, true)
	await frames(2)
	pl.velocity = Vector3(2, 0, -5)
	r = await run(150)
	print("  orden=%s wr_ticks=%d fin=%s pos=%s" % [r.order, r.wr_ticks, r.end_state, r.end_pos.snapped(Vector3.ONE * 0.01)])
	check(r.wr_ticks == 0, "nunca wallride")
	check(not r.fell, "sin Fallen")
	check(pl.is_on_floor() and r.end_pos.y < 1.0, "termina en el piso")

	print("== W4 salto desde la pared: se despega hacia arriba y no se re-engancha")
	place(Vector3(-29.2, 3.0, -32.5), Vector3.FORWARD, true)
	await frames(2)
	pl.velocity = Vector3(-2, 1, -5)
	_jump_state = 0; _jump_tick = -1; _air_tick = -1; _reattached = false; _vel_after = Vector3.ZERO
	r = await run(120, _jump_cb)
	print("  orden=%s jump_tick=%d air_tick=%d vy_prev=%.2f vel_post=%s reengancho=%s" % [r.order, _jump_tick, _air_tick, _vy_prev, _vel_after.snapped(Vector3.ONE * 0.01), _reattached])
	check(_air_tick >= 0 and _air_tick <= _jump_tick + ticks(3), "sale a InAir en ≤ %d ticks (= 3 a 60 Hz) desde el press" % ticks(3))
	check(_vel_after.x > 1.0, "se aleja de la pared (vx=%.2f)" % _vel_after.x)
	check(_vel_after.y > _vy_prev + 1.0, "gana altura (vy %.2f → %.2f)" % [_vy_prev, _vel_after.y])
	check(not _reattached, "sin re-enganche en %d ticks (= 15 a 60 Hz)" % ticks(15))
	check(not r.fell, "sin Fallen")

	print("== W5 desde el piso, el muro marcado es una pared común")
	var dir := Vector3(-sin(deg_to_rad(20)), 0, -cos(deg_to_rad(20)))
	place(Vector3(-27, 0.6, -33), dir, true)
	await frames(5)
	pl.velocity = dir * 6.0
	act("up", true)
	r = await run(120)
	act("up", false)
	print("  orden=%s wr_ticks=%d up·UP min=%.3f vel=%s" % [r.order, r.wr_ticks, r.up_dot_min, r.end_vel.snapped(Vector3.ONE * 0.01)])
	check(r.wr_ticks == 0, "nunca wallride")
	check(not r.fell, "sin Fallen")
	check(r.up_dot_min > 0.99, "up_direction siempre UP (mín %.3f)" % r.up_dot_min)
	check(Vector3(r.end_vel.x, 0, r.end_vel.z).length() > 3.0, "sigue rodando pegado al muro (%.2f)" % Vector3(r.end_vel.x, 0, r.end_vel.z).length())

	print("== W6 enganche bajo: llega al piso, el ride termina y conserva la lateral")
	place(Vector3(-29.2, 1.2, -32.5), Vector3.FORWARD, true)
	await frames(2)
	pl.velocity = Vector3(-2, 0, -4)
	_ground_tick = -1
	_ground_vel = Vector3.ZERO
	r = await run(120, _ground_cb)
	print("  orden=%s wr_ticks=%d activo_fin=%s ground_tick=%d vel_al_tocar=%s up·UP=%.3f" % [r.order, r.wr_ticks, r.active_end, _ground_tick, _ground_vel.snapped(Vector3.ONE * 0.01), pl.up_direction.dot(Vector3.UP)])
	check(r.wr_ticks > 0, "hubo wallride")
	check(not r.fell, "sin Fallen")
	check(not r.active_end and r.end_pos.y < 1.0, "terminó en el piso con el ride apagado")
	check(pl.up_direction.dot(Vector3.UP) > 0.99, "up_direction volvió a UP")
	check(_ground_tick > 0 and absf(_ground_vel.z) >= 2.0, "conserva la lateral al tocar el piso (vz=%.2f)" % _ground_vel.z)

	print("\nRESULTADO wallride: %d fallas" % fails)
	await finish_simulation(fails)
