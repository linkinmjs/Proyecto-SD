# Dos participantes en el mismo nivel, uno local y uno "de otra máquina" (autoridad de red ajena):
# el remoto no se queda con la cámara, la entrada, el HUD ni las herramientas de debug, y cada uno
# es dueño de su dron y de su patineta. Es la base sobre la que va a montarse el multijugador.
# Correr con: tests/run_headless.sh tests/participants.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"

const RIG_SCENE := "res://game/pilot_rig.tscn"
const REMOTE_PEER := 2
# Zona libre del piso exterior (y = 0.48)
const BASE := Vector3(150.0, 0.48, -40.0)

var fails := 0


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)


func frames(n: int) -> void:
	for i in ticks(n):
		await get_tree().physics_frame


func key(action: String, pressed: bool) -> void:
	var ev := InputEventKey.new()
	for bound in InputMap.action_get_events(action):
		if bound is InputEventKey:
			ev.physical_keycode = (bound as InputEventKey).physical_keycode
			break
	ev.keycode = ev.physical_keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)


func tap(action: String) -> void:
	key(action, true)
	await frames(3)
	key(action, false)
	await frames(6)


func _ready() -> void:
	await frames(20)
	var level := get_tree().current_scene as Level
	var local := level.local_rig
	var pl := local.player

	print("== 1. Entra un segundo participante, de otra máquina")
	pl.respawn_transform = Transform3D(Basis.IDENTITY, BASE + Vector3.UP * 0.1)
	pl.respawn(false)
	local.drone._place(Transform3D(Basis.IDENTITY, BASE + Vector3(-1.0, 0.1, -1.5)))
	var remote := (load(RIG_SCENE) as PackedScene).instantiate() as PilotRig
	remote.name = "RemoteRig"
	# La autoridad se asigna antes de entrar al árbol, como lo hará quien cree a los participantes
	remote.set_multiplayer_authority(REMOTE_PEER)
	remote.position = BASE + Vector3(6.0, 0.02, 0.0)
	level.add_child(remote)
	await frames(30)
	var other := remote.player
	check(local.is_local() and not remote.is_local(), "uno local y uno remoto")
	check(get_tree().get_nodes_in_group("player").size() == 2 and get_tree().get_nodes_in_group("pilot_rig").size() == 2,
			"dos jugadores y dos participantes en el nivel")
	check(level.local_rig == local, "el nivel sigue con su participante local")

	print("== 2. La pantalla, la entrada y el debug siguen siendo del local")
	check(get_viewport().get_camera_3d() == pl.camera, "la cámara en pantalla es la del jugador local")
	check(pl.input_enabled and not other.input_enabled, "solo el local lee teclado y mouse")
	check((pl.get_node("CanvasLayer") as CanvasLayer).visible and not (other.get_node("CanvasLayer") as CanvasLayer).visible,
			"solo el local muestra su HUD")
	check(not remote.drone.hud.visible and remote.get_node_or_null("RadioController") == null or remote.get_node("RadioController").is_queued_for_deletion(),
			"el dron remoto no tiene HUD en pantalla ni radio")
	check(remote.get_node_or_null("AnalogVideo") == null and local.get_node_or_null("AnalogVideo") != null,
			"la señal de video es solo del local")
	remote.drone._place(Transform3D(Basis.IDENTITY, BASE + Vector3(6.0, 0.1, -40.0)))
	await frames(6)
	check(remote.drone.outline.strength == 0.0, "el dron ajeno no lleva contorno, por lejos que esté")
	check(DebugTools._has_player() and DebugTools._player == pl, "DebugTools sigue con el jugador local")
	check(other.mesh_instance.layers == 1 and pl.mesh_instance.layers == 2 and (pl.camera.cull_mask & 2) == 0,
			"el cuerpo ajeno se dibuja; el propio sigue oculto para la cámara propia")
	check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless", "el mouse sigue capturado")

	print("== 3. El teclado mueve solo al local")
	var other_start := other.global_position
	var local_start := pl.global_position
	key("up", true)
	await frames(60)
	key("up", false)
	await frames(30)
	check(pl.global_position.distance_to(local_start) > 1.5, "el local caminó %.2f m" % pl.global_position.distance_to(local_start))
	check(other.global_position.distance_to(other_start) < 0.05, "el remoto no se movió (%.3f m)" % other.global_position.distance_to(other_start))

	print("== 4. Cambiar de vista y armar solo afecta al local")
	await tap("toggle_view")
	check(local.view == PilotRig.View.DRONE and remote.view == PilotRig.View.PLAYER, "solo el local pasó a la vista del dron")
	check(get_viewport().get_camera_3d() == local.fpv_camera, "en pantalla, la cámara FPV del local")
	await tap("toggle_view")
	check(local.view == PilotRig.View.PLAYER and get_viewport().get_camera_3d() == pl.camera, "y volvió a la del jugador local")
	Input.action_press("throttle_down")
	await frames(3)
	await tap("toggle_arm")
	check(local.drone.flight_controller.state_armed and not remote.drone.flight_controller.state_armed, "Enter arma solo el dron local")
	await tap("toggle_arm")
	Input.action_release("throttle_down")
	check(not local.drone.flight_controller.state_armed, "y lo desarma")

	print("== 5. Cada uno agarra solo su dron")
	pl.respawn_transform = Transform3D(Basis.IDENTITY, BASE + Vector3(20, 0.1, 0))
	pl.respawn(false)
	await frames(10)
	remote.drone._place(Transform3D(Basis.IDENTITY, BASE + Vector3(20, 0.1, -1.5)))
	await frames(40)
	check(remote.drone.pilot == other and local.drone.pilot == pl, "cada dron tiene a su piloto")
	check(pl.interactor.focus == null, "el dron ajeno, de frente y a 1.5 m, no se enfoca")
	await tap("interact")
	check(not remote.drone.stowed and pl.carried_drone == null, "E no se lo lleva")
	local.drone._place(Transform3D(Basis.IDENTITY, BASE + Vector3(20.6, 0.1, -1.5)))
	await frames(40)
	check(pl.interactor.focus == local.drone.interactable, "con el propio al lado, enfoca el propio")
	await tap("interact")
	check(local.drone.stowed and not remote.drone.stowed, "y E guarda el propio")
	await tap("respawn")
	await frames(30)
	check(remote.drone.global_position.distance_to(BASE + Vector3(20, 0.1, -1.5)) < 0.5, "dar el propio por perdido no toca el ajeno")

	print("== 6. Cada uno con su patineta")
	pl.respawn(true)
	await frames(20)
	pl.player_state_machine.transition_to("Fallen", {"knockback": Vector3.FORWARD})
	await frames(60)
	var boards := get_tree().get_nodes_in_group("world_board")
	check(boards.size() == 1 and (boards[0] as WorldBoard).board_owner == pl, "la tabla del local quedó en el mundo")
	other.respawn(false)
	await frames(10)
	check(get_tree().get_nodes_in_group("world_board").size() == 1, "el respawn del otro jugador no se lleva la tabla del local")
	pl.respawn(false)
	await frames(10)
	check(get_tree().get_nodes_in_group("world_board").is_empty() and pl.has_board_equipped, "el respawn propio sí")

	print("== 7. Si el remoto se va, el local sigue jugando")
	remote.queue_free()
	await frames(20)
	check(get_viewport().get_camera_3d() == pl.camera and pl.input_enabled and DebugTools._player == pl,
			"cámara, entrada y debug siguen en el local")
	check(get_tree().get_nodes_in_group("player").size() == 1, "queda un jugador")

	print("\nRESULTADO participantes: %d fallas" % fails)
	await finish_simulation(fails)
