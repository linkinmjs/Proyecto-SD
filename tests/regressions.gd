# Regresiones de bugs arreglados: cámara bajo techo, reinicio agachado, yaw tras caída, dirección de F1, agachado cayendo a InAir.
# Correr con: tests/run_headless.sh tests/regressions.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"
# Los ticks del probe están pensados a 60 Hz; ticks(n) los pasa al tick rate del proyecto (mismo tiempo).
# pf() espera process frames (teclas que se sueltan antes del siguiente tick): no se convierte.
var fails := 0
func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c: fails += 1
func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)
func frames(n: int) -> void:
	for i in ticks(n): await get_tree().physics_frame
func pf(n: int) -> void:
	for i in n: await get_tree().process_frame
func key(action: String, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = (InputMap.action_get_events(action)[0] as InputEventKey).physical_keycode
	ev.keycode = ev.physical_keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)
func p() -> Player:
	return get_tree().get_first_node_in_group("player") as Player
func st() -> String:
	return String(p().player_state_machine.state.name)
func _ready() -> void:
	await frames(20)
	print("== 1. Cámara bajo la barra al soltar Ctrl")
	p().respawn_transform = Transform3D(Basis.IDENTITY, Vector3(25, 0.6, -18.5))
	p().respawn(false)
	await frames(10)
	key("crouch", true)
	await frames(25)
	p().global_position = Vector3(25, 0.5, -22)
	await frames(10)
	key("crouch", false)
	await frames(40)
	check(st() == "Crouch" and p().is_crouching, "sigue agachado bajo la barra (estado=%s)" % st())
	check(p().camera.global_position.y < 1.8, "cámara debajo de la barra (y=%.2f, barra desde 1.80)" % p().camera.global_position.y)
	p().global_position = Vector3(25, 0.5, -18.5)
	await frames(40)
	check(st() == "Idle" and not p().is_crouching and absf(p().camera.position.y) < 0.01, "al salir de la barra se para (estado=%s cam.y=%.2f)" % [st(), p().camera.position.y])

	print("== 2. F2 estando agachado")
	key("crouch", true)
	await frames(30)
	var h_before := (p().collision_shape.shape as CapsuleShape3D).height
	key("crouch", false)
	DebugTools.restart_scene()
	await frames(30)
	var shape := p().collision_shape.shape as CapsuleShape3D
	check(is_equal_approx(h_before, 1.2), "antes del reinicio estaba agachado (altura=%.2f)" % h_before)
	check(is_equal_approx(shape.height, 1.8) and is_equal_approx((p().mesh_instance.mesh as CapsuleMesh).height, 1.8), "player nuevo con altura 1.80 (colisión=%.2f)" % shape.height)

	print("== 3. Levantarse después de caer mantiene la vista")
	p().respawn(true)
	await frames(20)
	p().head.rotation.y = deg_to_rad(90)
	p().player_state_machine.transition_to("Fallen", {"knockback": Vector3.BACK})
	await frames(40)
	key("jump", true)
	await pf(2)
	key("jump", false)
	await frames(5)
	check(st() == "Idle" and absf(rad_to_deg(p().head.rotation.y) - 90.0) < 0.5, "yaw se mantiene en 90° (estado=%s yaw=%.1f°)" % [st(), rad_to_deg(p().head.rotation.y)])

	print("== 4. F1 mirando hacia +X")
	p().respawn(true)
	await frames(20)
	p().head.rotation.y = deg_to_rad(-90)
	await frames(2)
	key("debug_force_fall", true)
	await pf(1)
	key("debug_force_fall", false)
	await frames(3)
	var boards := get_tree().get_nodes_in_group("world_board")
	var board_dir := ((boards[0] as Node3D).global_position - p().global_position) if boards.size() > 0 else Vector3.ZERO
	check(st() == "Fallen" and p().velocity.x > 3.0, "empujón hacia +X (vel=%s)" % p().velocity.snapped(Vector3.ONE * 0.1))
	check(board_dir.x > 0.3, "la tabla sale hacia +X (offset=%s)" % board_dir.snapped(Vector3.ONE * 0.1))

	print("== 5. Agachado en skate cayendo de un cajón pasa por InAir")
	p().respawn_transform = Transform3D(Basis.IDENTITY, Vector3(0, 3.1, 4.1))   # arriba de Box2 (tope y=2.5)... usar Box3 (tope 3.5)
	p().respawn_transform = Transform3D(Basis.IDENTITY, Vector3(4.64, 3.6, 4.1))
	p().respawn(true)
	await frames(20)
	key("crouch", true)
	await frames(10)
	var seen := {}
	p().velocity = Vector3(0, 0, 4)
	for i in ticks(90):
		await get_tree().physics_frame
		seen[st()] = true
	key("crouch", false)
	check(seen.has("InAir"), "estados vistos: %s" % [seen.keys()])

	print("== 6. Caerse de la tabla en el aire: el jugador cae hasta el piso")
	p().respawn_transform = Transform3D(Basis.IDENTITY, Vector3(-25, 6.0, 30))
	p().respawn(true)
	await frames(3)
	p().player_state_machine.transition_to("Fallen", {"knockback": Vector3.FORWARD})
	await frames(120)
	check(st() == "Fallen" and p().is_on_floor() and p().global_position.y < 1.0, "caído y en el piso (estado=%s piso=%s y=%.2f)" % [st(), p().is_on_floor(), p().global_position.y])
	print("
RESULTADO regresiones: %d fallas" % fails)
	await finish_simulation(fails)
