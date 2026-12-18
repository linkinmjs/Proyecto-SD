# Suite general: escena, geometría de los bloques, teleports, panel de debug, respawn, barra baja, half-pipe (informativo).
# Correr con: tests/run_headless.sh tests/suite.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"

const AUTOLOADS := ["Global", "Audio", "Controls", "GameSettings", "Graphics", "QuadSettings",
		"UI", "StickNavigation", "SceneTransition", "BlockNet", "DebugTools"]

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  OK   ", msg)
	else:
		fails += 1
		print("  FAIL ", msg)

## Las cantidades de ticks de los probes están pensadas a 60 Hz: ticks(n) es la cantidad de ticks
## que dura lo mismo a Engine.physics_ticks_per_second (120 en este proyecto).
func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)

func frames(n: int) -> void:
	for i in ticks(n):
		await get_tree().physics_frame

func ray_down(x: float, z: float, from_y := 30.0) -> float:
	var space := get_viewport().world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -5, z), 128)
	var hit := space.intersect_ray(q)
	return hit.position.y if hit else -999.0

func ray_up(x: float, y: float, z: float) -> float:
	var space := get_viewport().world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y, z), Vector3(x, y + 10, z), 128)
	var hit := space.intersect_ray(q)
	return hit.position.y if hit else -999.0

func send_action(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)

func player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player

func state_name() -> String:
	return String(player().player_state_machine.state.name)

func marker(n: String) -> Node3D:
	for m in get_tree().get_nodes_in_group("debug_spawn"):
		if String(m.name) == n:
			return m
	return null

func _ready() -> void:
	await frames(20)
	print("== Escena / jugador")
	# El sandbox no es la escena principal (lo es la placa de arranque): el runner lo pasa por línea de comandos
	check(get_tree().current_scene.name == "Sandbox" and get_tree().current_scene is Level, "escena actual Sandbox (un Level)")
	check(player() != null, "player en grupo 'player'")
	check(DebugTools._has_player(), "DebugTools encontró al player")
	check(get_tree().get_nodes_in_group("debug_spawn").size() == 12, "12 puntos de spawn")
	check(get_tree().root.has_node("DebugTools"), "autoload DebugTools")
	for n in ["DayCycleManager", "DeliveryManager", "GameManager", "DebugGeometry"]:
		check(not get_tree().root.has_node(n), "sin autoload " + n)

	print("== Entorno del juego nuevo (dron, autoloads, vista)")
	var root_names: PackedStringArray = []
	for c in get_tree().root.get_children():
		root_names.append(String(c.name))
	var idx := root_names.find("DebugTools")
	var loaded := root_names.slice(0, idx + 1) if idx >= 0 else PackedStringArray()
	check(loaded == PackedStringArray(AUTOLOADS), "autoloads en orden (%s)" % ", ".join(loaded))
	check(idx >= 0 and idx + 1 < root_names.size() and root_names[idx + 1] == "_Probe", "el probe quedó después de DebugTools")
	var scene := get_tree().current_scene
	var rig := (scene as Level).local_rig
	check(rig != null and rig.is_local() and rig.player == player(), "el nivel tiene un participante local con su jugador")
	check(rig.drone is RigidBody3D and rig.drone.pilot == player() and rig.radio != null, "con su dron y su radio")
	check(player().input_enabled and rig.view == PilotRig.View.PLAYER, "la vista está en el jugador (input_enabled)")
	check(not DebugTools.is_panel_open(), "panel de debug cerrado al arrancar")
	check(absf(ray_down(70, 0) - 0.48) < 0.01, "fuera de la plataforma el suelo exterior está en y=0.48 (%.3f)" % ray_down(70, 0))

	print("== Geometría (raycasts)")
	var hp_deck := ray_down(-7.5, -27)
	print("  half-pipe x=-7.5 deck y=", hp_deck, " x=-5.9 y=", ray_down(-5.9, -27), " x=-4.5 y=", ray_down(-4.5, -27), " x=-3.2 y=", ray_down(-3.2, -27), " x=0 y=", ray_down(0, -27), " x=+7.5 y=", ray_down(7.5, -27))
	check(absf(hp_deck - (0.52 + 3.0 * (1.0 - cos(deg_to_rad(80))))) < 0.05, "deck del half-pipe a la altura del labio")
	check(absf(ray_down(0, -27) - 0.52) < 0.02, "fondo plano del tubo 2 cm sobre el piso")
	check(absf(ray_down(25, 6) - 0.8) < 0.02, "cordón de 30 cm")
	check(absf(ray_down(25, -1) - 1.1) < 0.02, "cordón de 60 cm")
	check(absf(ray_down(25, -8) - 1.5) < 0.02, "cajón de 1 m")
	check(absf(ray_up(25, 0.6, -15) - 2.0) < 0.02, "barra con luz de 1.50 m")
	check(absf(ray_up(25, 0.6, -22) - 1.8) < 0.02, "barra con luz de 1.30 m")
	check(absf(ray_down(-22, 5.5) - 1.04) < 0.03, "rail a ~0.54 m")
	check(absf(ray_down(60, -0.5) - 1.02) < 0.03, "rail largo a ~0.54 m sobre el suelo exterior, en su mitad (%.2f)" % ray_down(60, -0.5))
	check(absf(ray_down(-28, 5.5) - 0.95) < 0.02, "ledge de 45 cm")
	check(absf(ray_down(-25, -85, 60) - 40.48) < 0.02, "torre de órbita de 40 m (%.2f)" % ray_down(-25, -85, 60))
	check(absf(ray_down(-21.8, -85, 60) - 0.48) < 0.02, "al lado de la torre (r = 3 m) está el suelo")
	check(absf(ray_down(30, -85) - 24.98) < 0.02, "arco del power loop: tope a 24.5 m (%.2f)" % ray_down(30, -85))
	check(absf(ray_up(30, 15, -85) - 22.48) < 0.02, "arco del power loop: luz de 22 m en el centro (%.2f)" % ray_up(30, 15, -85))
	check(ray_up(30, 1, -85) == -999.0 and ray_up(22.2, 1, -85) == -999.0, "arco del power loop: el hueco de 16 m está libre")

	print("== Teleports")
	for m in get_tree().get_nodes_in_group("debug_spawn"):
		DebugTools.teleport_player(m)
		await frames(90)
		var p := player()
		var fwd := -p.head.global_transform.basis.z
		var mfwd := -(m as Node3D).global_transform.basis.z
		print("  %-16s pos=%s floor=%s state=%s" % [m.name, p.global_position.snapped(Vector3.ONE * 0.01), p.is_on_floor(), state_name()])
		check(p.global_position.distance_to(m.global_position) < 1.5 and p.is_on_floor(), "teleport %s: en el piso cerca del marker" % m.name)
		check(fwd.dot(mfwd) > 0.99, "teleport %s: mira hacia donde apunta el marker" % m.name)

	print("== Parámetros en vivo + reinicio")
	DebugTools._set_panel_open(true)
	await frames(2)
	check(DebugTools._spawn_grid.get_child_count() == 12, "panel lista 12 botones de teleport")
	check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE or DisplayServer.get_name() == "headless", "panel libera el mouse")
	DebugTools._ranges["SKATE_MAX_FLAT_SPEED"].value = 12.5
	check(is_equal_approx(player().SKATE_MAX_FLAT_SPEED, 12.5), "slider cambia SKATE_MAX_FLAT_SPEED en el player")
	DebugTools._set_panel_open(false)
	DebugTools.restart_scene()
	await frames(20)
	check(is_equal_approx(player().SKATE_MAX_FLAT_SPEED, 12.5), "override sobrevive al reinicio de escena")
	DebugTools._restore_defaults()
	check(is_equal_approx(player().SKATE_MAX_FLAT_SPEED, 10.0), "restaurar valores vuelve a 10")
	DebugTools._copy_values()

	print("== Respawn desde caído")
	DebugTools.teleport_player(marker("1_Inicio"))
	await frames(30)
	player().player_state_machine.transition_to("Fallen", {"knockback": Vector3.FORWARD})
	await frames(30)
	check(get_tree().get_nodes_in_group("world_board").size() == 1, "al caer aparece la tabla en el mundo")
	DebugTools.respawn_player()
	await frames(30)
	check(get_tree().get_nodes_in_group("world_board").size() == 0, "respawn descarta la tabla tirada")
	check(player().on_board and player().has_board_equipped, "respawn vuelve arriba de la patineta")

	print("== Barra 1.30 m: parado choca, agachado pasa")
	# de pie en skate a 7 m/s (debajo de COLLISION_FALL_SPEED para no caer)
	await _ride_to_bar(false)
	var z_stand := player().global_position.z
	check(z_stand > -21.8, "parado no pasa la barra (z=%.2f)" % z_stand)
	await _ride_to_bar(true)
	var z_crouch := player().global_position.z
	check(z_crouch < -22.5, "agachado pasa la barra (z=%.2f)" % z_crouch)
	send_action("crouch", false)
	await frames(10)

	print("== Half-pipe (informativo)")
	var m := marker("2_Half_pipe")
	DebugTools.teleport_player(m)
	await frames(30)
	send_action("up", true)
	send_action("sprint", true)
	var max_y := 0.0
	var states := {}
	for i in ticks(240):
		await get_tree().physics_frame
		max_y = maxf(max_y, player().global_position.y)
		states[state_name()] = true
	send_action("up", false)
	send_action("sprint", false)
	print("  altura máx alcanzada=%.2f (labio en y=%.2f)  estados=%s  pos final=%s" % [max_y, hp_deck, states.keys(), player().global_position.snapped(Vector3.ONE * 0.01)])

	print("\nRESULTADO: %s (%d fallas)" % ["OK" if fails == 0 else "CON FALLAS", fails])
	await finish_simulation(fails)


func _ride_to_bar(crouch: bool) -> void:
	var p := player()
	p.respawn_transform = Transform3D(Basis.IDENTITY, Vector3(25, 0.6, -18.5))
	p.respawn(true)
	await frames(20)
	if crouch:
		send_action("crouch", true)
		await frames(20)
	print("  crouch=%s estado=%s altura colisión=%.2f" % [crouch, state_name(), (p.collision_shape.shape as CapsuleShape3D).height])
	p.velocity = Vector3(0, 0, -7)
	await frames(120)
	print("  -> z=%.2f estado=%s" % [p.global_position.z, state_name()])
