# Dos procesos ENet en localhost. El runner los lanza con -- host / -- guest.
extends Node

var run: BlockRun
var host := false
var fails := 0


func check(ok: bool, message: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + message)
	if not ok:
		fails += 1


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func until(test: Callable, message: String) -> void:
	for i in 120:
		if test.call():
			check(true, message)
			return
		await wait(0.05)
	check(false, message)


func _ready() -> void:
	host = OS.get_cmdline_user_args().has("host")
	get_tree().create_timer(35).timeout.connect(func() -> void:
		print("RESULTADO coop_network: tiempo agotado")
		get_tree().quit(1))
	await wait(0.1 if host else 1.0)
	Creature.save_profile(Vector3i.ZERO if host else Vector3i(2, 1, 1))
	if host:
		check(BlockNet.host() == OK, "crear sala")
	else:
		check(BlockNet.join("127.0.0.1") == OK, "unirse por IP")
		await until(func() -> bool: return BlockNet.online, "conectado al servidor")
	if not BlockNet.online:
		get_tree().quit(1)
		return
	get_tree().change_scene_to_file(BlockNet.RUN)
	await wait(0.25)
	run = get_tree().current_scene
	if host:
		run.local_rig.player.respawn(true)
		run.local_rig.player.global_position = BlockMap.PAD + Vector3.UP * 0.05
	await until(func() -> bool: return run.pilots.size() == 2 and run.local_rig != null, "dos pilotos")
	if run.pilots.size() < 2 or not run.local_rig:
		get_tree().quit(1)
		return
	await wait(0.3)
	var other: BlockPilot
	for pilot: BlockPilot in run.pilots.values():
		if not pilot.local:
			other = pilot
	check(other != null and other.look == (Vector3i(2, 1, 1) if host else Vector3i.ZERO), "apariencia del otro piloto")
	check(get_viewport().get_camera_3d() == run.local_rig.player.camera and not other.rig.player.can_process()
			and other.rig.drone.freeze and other.visible, "una sola cámara y física independiente")
	check(run.progress.switches == BlockProgress.SKATE, "un invitado ve el puente que ya se abrió")
	run.pause()
	await wait(0.1)
	check(not get_tree().paused and not run.local_rig.player.input_enabled and run._pause_menu.can_process(),
			"la pausa en red bloquea el control local y mantiene la sala")
	check(is_equal_approx(run.local_rig.drone.flight_controller.input.power, 0.5),
			"en Posición el menú mantiene el acelerador centrado")
	run._pause_menu.unpause_game()
	await wait(0.15)
	check(run.local_rig.player.input_enabled, "recupera el control")
	if not host:
		var drone := run.local_rig.drone
		drone._place(Transform3D(Basis.IDENTITY, BlockMap.HOOP))
		Input.action_press("throttle_down")
		await wait(0.05)
		drone.flight_controller._on_arm_input()
		Input.action_release("throttle_down")
	await until(func() -> bool: return run.progress.switches == BlockProgress.BOTH, "el dron invitado activa el segundo puente")
	var player := run.local_rig.player
	for i in [2] if host else [0, 1]:
		player.respawn(false)
		player.global_position = BlockMap.CARDS[i] + Vector3.BACK
		await wait(0.25)
		check(player.interactor.interact(), "tomar SD %d" % i)
		await wait(0.18)
	await until(func() -> bool: return run.progress.complete(), "las memorias de ambos abren la salida")
	if host:
		player.global_position = Vector3(-1, 0.1, -52)
		await wait(0.45)
		check(not run.progress.sealing, "espera al segundo piloto")
	else:
		await wait(0.85)
		player.global_position = Vector3(1, 0.1, -53)
	await until(func() -> bool: return run.progress.sealing, "cierre compartido")
	player.camera.rotation.x = -0.25
	var stayed_visible := true
	while run.progress.number == 0:
		await get_tree().physics_frame
		stayed_visible = stayed_visible and other.visible
	check(run.progress.number == 1 and stayed_visible and absf(player.camera.rotation.x + 0.25) < 0.01,
			"transición compartida sin ocultar al compañero ni reiniciar la vista")
	await wait(0.4)
	player.trick_feed.add(SkateTricks.KICKFLIP)
	player.trick_feed.add(SkateTricks.OLLIE)
	await until(func() -> bool: return run.progress.points == 600, "300 puntos por participante")
	if host:
		await until(func() -> bool: return run.pilots.size() == 1, "el invitado sale sin trabar el pasillo")
		player.global_position = Vector3(0, 0.1, -52)
		await until(func() -> bool: return run.progress.number == 2, "el anfitrión sigue jugando")
	else:
		await wait(0.3)
	print("RESULTADO coop_network %s: %d fallas" % ["host" if host else "guest", fails])
	get_tree().unload_current_scene()
	await wait(0.4)
	get_tree().quit(fails)
