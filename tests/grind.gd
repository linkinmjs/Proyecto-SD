# GrindRail y estado Grind: API del componente, enganche desde el aire, recorrido, salto, riel inclinado.
# Correr con: tests/run_headless.sh tests/grind.gd (ver tests/README.md)
extends Node
# T5: componente GrindRail · T6: estado Grind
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

func near(a: Vector3, b: Vector3, tol: float) -> bool:
	return a.distance_to(b) <= tol

func ray_down(x: float, z: float) -> float:
	var space := get_viewport().world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 30, z), Vector3(x, -5, z), 128)
	var hit := space.intersect_ray(q)
	return hit.position.y if hit else -999.0

class Run:
	var states := {}
	var order: PackedStringArray = []
	var grind_ticks := 0
	var grind_x_err := 0.0
	var grind_y_err := 0.0
	var grind_vz_max := -99.0
	var grind_first := -1
	var grind_last := -1
	var exit_pos := Vector3.ZERO
	var exit_vel := Vector3.ZERO
	var fell := false
	var grind_speed_first := 0.0
	var grind_speed_last := 0.0

## Corre n ticks (de 60 Hz, se convierten) registrando el grind respecto de un riel en x = rail_x, tope y = rail_y.
func run_ticks(n: int, rail_x: float, rail_y: float, on_tick: Callable = Callable()) -> Run:
	var r := Run.new()
	var prev := ""
	for i in ticks(n):
		await get_tree().physics_frame
		var pl := p()
		var s := st()
		r.states[s] = true
		if s != prev:
			r.order.append(s)
			prev = s
		if s == "Grind":
			if r.grind_first < 0:
				r.grind_first = i
				r.grind_speed_first = pl.velocity.length()
			r.grind_last = i
			r.grind_ticks += 1
			r.grind_x_err = maxf(r.grind_x_err, absf(pl.global_position.x - rail_x))
			r.grind_y_err = maxf(r.grind_y_err, absf(pl.global_position.y - (rail_y + pl.GRIND_FEET_OFFSET)))
			r.grind_vz_max = maxf(r.grind_vz_max, pl.velocity.z)
			r.grind_speed_last = pl.velocity.length()
		elif r.grind_last == i - 1 and r.grind_first >= 0 and r.exit_pos == Vector3.ZERO:
			r.exit_pos = pl.global_position
			r.exit_vel = pl.velocity
		if s == "Fallen": r.fell = true
		if on_tick.is_valid(): on_tick.call(i, r)
	return r

var _jump_tick := -1
var _post_jump_vy := 0.0
var _regrind := false

func _jump_tick_cb(i: int, r: Run) -> void:
	var pl := p()
	# Salta tras 20 ticks de grind a 60 Hz (1/3 s); vy se lee al tick siguiente (eso sí es por tick)
	if _jump_tick < 0 and r.grind_ticks == ticks(20):
		_jump_tick = i
		act("jump", true)
		act("jump", false)
	elif _jump_tick >= 0 and i == _jump_tick + 1:
		_post_jump_vy = pl.velocity.y
	elif _jump_tick >= 0 and i > _jump_tick + 1 and i <= _jump_tick + ticks(15) and st() == "Grind":
		_regrind = true

func _ready() -> void:
	await frames(20)
	var pl := p()
	var rail := get_tree().current_scene.get_node("TestBlocks/GrindRail") as GrindRail
	var ledge := get_tree().current_scene.get_node("TestBlocks/GrindLedge") as GrindRail
	var slope := get_tree().current_scene.get_node("TestBlocks/GrindRailSlope") as GrindRail

	print("== T5 componente GrindRail")
	check(rail != null and ledge != null and slope != null, "los tres rieles son GrindRail")
	check(absf(rail.get_length() - 8.0) < 0.01, "largo del riel 8 m (%.3f)" % rail.get_length())
	var s0: Dictionary = rail.sample(0.0)
	var s8: Dictionary = rail.sample(8.0)
	print("  sample(0)=%s sample(8)=%s tangente=%s" % [s0["position"].snapped(Vector3.ONE * 0.001), s8["position"].snapped(Vector3.ONE * 0.001), s0["tangent"].snapped(Vector3.ONE * 0.001)])
	check(near(s0["position"], Vector3(-22, 1.04, 9.5), 0.01), "sample(0) en el extremo z=9.5")
	check(near(s8["position"], Vector3(-22, 1.04, 1.5), 0.01), "sample(8) en el extremo z=1.5")
	check(near(s0["tangent"], Vector3(0, 0, -1), 0.01), "tangente (0,0,-1)")
	check(absf(rail.get_closest_offset(Vector3(-21.7, 1.3, 5.5)) - 4.0) < 0.01, "closest_offset de (-21.7,1.3,5.5) = 4")
	check(rail.is_past_end(8.0, 1.0) and rail.is_past_end(0.0, -1.0) and not rail.is_past_end(4.0, 1.0), "is_past_end")
	check(absf(ledge.sample(0.0)["position"].y - 0.95) < 0.01, "tope del ledge 0.95 (%.3f)" % ledge.sample(0.0)["position"].y)
	check(absf(slope.sample(slope.get_length())["position"].y - 2.04) < 0.02, "riel inclinado termina en y=2.04 (%.3f)" % slope.sample(slope.get_length())["position"].y)
	check(absf(ray_down(-22, 5.5) - 1.04) < 0.03 and absf(ray_down(-28, 5.5) - 0.95) < 0.02, "los CSG siguen siendo obstáculo sólido (raycasts 1.04 / 0.95)")
	var slope_ray := ray_down(-16, 5.5)
	check(absf(slope_ray - 1.54) < 0.08, "riel inclinado con visual automático sólido (raycast en el medio %.2f ≈ 1.54)" % slope_ray)
	var shape := (rail.get_node("Detect/Shape") as CollisionShape3D).shape as CapsuleShape3D
	check(shape != null and absf(shape.height - (8.0 + 1.4)) < 0.01 and absf(shape.radius - 0.7) < 0.001, "cápsula de detección 8+1.4 m × r0.7")
	check(get_tree().get_nodes_in_group("debug_spawn").size() == 12, "12 puntos de spawn")

	print("== T6.1 enganche desde el aire y recorrido completo")
	place(Vector3(-22, 0.6, 13), Vector3.FORWARD, true)
	await frames(10)
	pl.global_position = Vector3(-22, 1.15, 10.0)
	pl.velocity = Vector3(0, 0, -5)
	var r := await run_ticks(180, -22.0, 1.04)
	print("  orden=%s grind_first=%d ticks=%d x_err=%.3f y_err=%.3f vz_max=%.2f v_ini=%.2f v_fin=%.2f salida=%s vel=%s fin=%s" % [r.order, r.grind_first, r.grind_ticks, r.grind_x_err, r.grind_y_err, r.grind_vz_max, r.grind_speed_first, r.grind_speed_last, r.exit_pos.snapped(Vector3.ONE * 0.01), r.exit_vel.snapped(Vector3.ONE * 0.01), st()])
	check(r.grind_first >= 0 and r.grind_first <= ticks(15), "entra en Grind en ≤ %d ticks (= 15 a 60 Hz) (%d)" % [ticks(15), r.grind_first])
	check(r.grind_ticks > ticks(30) and r.grind_x_err < 0.03 and r.grind_y_err < 0.05, "sigue el riel > %d ticks (ticks=%d x_err=%.3f y_err=%.3f)" % [ticks(30), r.grind_ticks, r.grind_x_err, r.grind_y_err])
	check(r.grind_vz_max < 0.0, "avanza hacia -Z")
	check(r.exit_pos != Vector3.ZERO and absf(r.exit_pos.z - 1.5) < 0.4 and r.exit_vel.z < -2.5, "sale por el extremo z≈1.5 con vz<-2.5 (z=%.2f vz=%.2f)" % [r.exit_pos.z, r.exit_vel.z])
	check(not r.fell and r.states.has("InAir") and st() != "Fallen", "aterriza sin Fallen (estado final %s)" % st())

	print("== T6.2 salto desde el riel + cooldown")
	place(Vector3(-22, 0.6, 13), Vector3.FORWARD, true)
	await frames(10)
	pl.global_position = Vector3(-22, 1.15, 10.0)
	pl.velocity = Vector3(0, 0, -5)
	_jump_tick = -1; _post_jump_vy = 0.0; _regrind = false
	r = await run_ticks(120, -22.0, 1.04, _jump_tick_cb)
	print("  orden=%s jump_tick=%d vy_post=%.2f regrind=%s" % [r.order, _jump_tick, _post_jump_vy, _regrind])
	check(_jump_tick > 0 and _post_jump_vy >= pl.GRIND_JUMP_UP - 0.5, "tras Espacio sale a InAir con vy ≈ %.1f (%.2f)" % [pl.GRIND_JUMP_UP, _post_jump_vy])
	check(not _regrind, "no vuelve a engancharse en los %d ticks siguientes (= 15 a 60 Hz)" % ticks(15))
	check(not r.fell, "sin Fallen")

	print("== T6.3 no engancha desde el piso")
	place(Vector3(-22.4, 0.6, 12), Vector3.FORWARD, true)
	await frames(10)
	act("up", true)
	r = await run_ticks(120, -22.0, 1.04)
	act("up", false)
	print("  orden=%s pos=%s" % [r.order, pl.global_position.snapped(Vector3.ONE * 0.01)])
	check(not r.states.has("Grind"), "rodar al lado del riel nunca engancha")

	print("== T6.4 riel inclinado")
	place(Vector3(-16, 0.6, 13), Vector3.FORWARD, true)
	await frames(10)
	pl.global_position = Vector3(-16, 1.15, 10.0)
	pl.velocity = Vector3(0, 0, -4)
	r = await run_ticks(180, -16.0, 1.04)
	print("  orden=%s ticks=%d v_ini=%.2f v_fin=%.2f salida=%s vel=%s" % [r.order, r.grind_ticks, r.grind_speed_first, r.grind_speed_last, r.exit_pos.snapped(Vector3.ONE * 0.01), r.exit_vel.snapped(Vector3.ONE * 0.01)])
	check(r.grind_first >= 0, "engancha el riel inclinado")
	check(r.grind_speed_last < r.grind_speed_first, "subiendo pierde velocidad (%.2f → %.2f)" % [r.grind_speed_first, r.grind_speed_last])
	check(not r.fell, "sin Fallen")

	print("== T6.5 elegir la línea en un cruce")
	var crossing := preload("res://levels/props/grind_rail/grind_rail.tscn").instantiate() as GrindRail
	crossing.auto_visual = false
	crossing.rotation.y = PI / 2.0
	get_tree().current_scene.add_child(crossing)
	crossing.global_position = Vector3(-18, 0.54, 5.5)
	# Con ambos sensores solapados, cambiar la trayectoria debe cambiar el riel.
	place(Vector3(-22, 1.3, 5.5), Vector3.FORWARD, true)
	pl.grind_cooldown = 1.0
	await frames(3)
	pl.grind_cooldown = 0.0
	pl.velocity = Vector3.FORWARD * 5.0
	check(pl.find_grind_candidate().get("rail") == rail, "en el cruce sigue recto hacia -Z")
	pl.velocity = Vector3.RIGHT * 5.0
	check(pl.find_grind_candidate().get("rail") == crossing, "en el cruce sigue recto hacia +X")
	pl.global_position.z += 0.35
	check(pl.find_grind_candidate().get("rail") == rail, "lejos del cruce permite entrar de costado al más cercano")
	crossing.queue_free()

	print("\nRESULTADO T5/T6: %d fallas" % fails)
	get_tree().quit(fails)
