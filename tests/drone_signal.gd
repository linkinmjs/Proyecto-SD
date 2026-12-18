# Señal de video y contorno del dron: el ruido depende de la distancia al piloto y solo está en la
# vista del dron; el contorno solo está en la vista del jugador y con el dron lejos. También el
# contorno de la patineta suelta, que usa el mismo componente.
# Correr con: tests/run_headless.sh tests/drone_signal.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"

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


func pf(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func put_drone(drone: Drone, meters: float) -> void:
	drone._place(Transform3D(Basis.IDENTITY, BASE + Vector3(0.0, 0.1, -meters)))
	await pf(3)


func overlays(root: Node) -> Array[String]:
	var names: Array[String] = []
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.material_overlay != null:
			names.append(String(mesh.name))
	return names


# Adelanta la señal `seconds` sin esperar: cuántas ráfagas hubo y qué parte del tiempo ocuparon
func run_signal(video: AnalogVideo, seconds: float) -> Vector2:
	var dt := 1.0 / 60.0
	var count := 0
	var on := 0
	var total := int(seconds / dt)
	var was := video.burst > 0.0
	for i in total:
		video._process(dt)
		var now := video.burst > 0.0
		if now and not was:
			count += 1
		if now:
			on += 1
		was = now
	return Vector2(count, float(on) / total)


func _ready() -> void:
	seed(7)
	await frames(20)
	var level := get_tree().current_scene as Level
	var rig := level.local_rig
	var pl := rig.player
	var drone := rig.drone
	var video := rig.analog_video
	pl.respawn_transform = Transform3D(Basis.IDENTITY, BASE + Vector3.UP * 0.1)
	pl.respawn(false)
	await frames(20)
	drone.freeze = true

	print("== 1. Contorno: en la vista del jugador, con el dron lejos")
	await put_drone(drone, 2.5)
	check(drone.outline.strength == 0.0 and overlays(drone).is_empty(), "a 2.5 m no hay contorno")
	await put_drone(drone, 6.5)
	check(drone.outline.strength > 0.2 and drone.outline.strength < 0.8, "a 6.5 m va apareciendo (%.2f)" % drone.outline.strength)
	await put_drone(drone, 40.0)
	var marked := overlays(drone)
	check(drone.outline.strength == 1.0 and marked.size() > 10, "a 40 m está entero (%d mallas)" % marked.size())
	check(not "PropBlurDisk" in marked, "los discos de las hélices girando no llevan contorno")
	check(overlays(pl).is_empty(), "el jugador no se marca")

	print("== 2. En la vista del dron no hay contorno y sí señal de video")
	check(not video.visible, "desde el jugador no hay video análogo")
	rig.toggle_view()
	await pf(3)
	check(rig.view == PilotRig.View.DRONE and video.visible, "al pasar al dron aparece")
	check(drone.outline.strength == 0.0 and overlays(drone).is_empty(), "y se va el contorno, aunque siga a 40 m")
	check(video.layer > 0 and video.layer < rig.trick_hud.layer and video.layer < (level.get_node("HintLayer") as CanvasLayer).layer,
			"ensucia el HUD de vuelo, pero no los trucos ni la ayuda de teclas")

	print("== 3. La señal se pierde con la distancia")
	check(video.loss_at(0.0) == 0.0 and video.loss_at(video.clear_range) == 0.0, "entera hasta %d m" % video.clear_range)
	check(video.loss_at(video.lost_range) == 1.0 and video.loss_at(video.lost_range * 4.0) == 1.0, "perdida desde %d m" % video.lost_range)
	var previous := 0.0
	var grows := true
	for d in range(int(video.clear_range) + 10, int(video.lost_range), 10):
		grows = grows and video.loss_at(d) > previous
		previous = video.loss_at(d)
	check(grows, "y en el medio empeora siempre")
	await put_drone(drone, 40.0)
	check(is_equal_approx(video.distance, pl.global_position.distance_to(drone.global_position)) and video.loss == 0.0, "con el dron a 40 m, entera")
	await put_drone(drone, 200.0)
	check(video.loss > 0.15 and video.loss < 0.85, "a 200 m, a medias (%.2f)" % video.loss)
	await put_drone(drone, 320.0)
	check(video.loss == 1.0, "a 320 m, perdida")

	print("== 4. Ráfagas de interferencia")
	rig.set_process(false)
	video.distance = 20.0
	run_signal(video, 15.0)
	var near := run_signal(video, 120.0)
	check(near.x >= 8 and near.x <= 32 and near.y < 0.12, "cerca, de vez en cuando: %d en 2 min, %.1f %% del tiempo" % [near.x, near.y * 100.0])
	video.distance = 260.0
	run_signal(video, 15.0)
	var far := run_signal(video, 120.0)
	check(far.x > near.x * 3 and far.y > near.y * 3, "lejos, mucho más seguidas: %d en 2 min, %.1f %% del tiempo" % [far.x, far.y * 100.0])
	rig.set_process(true)

	print("== 5. De vuelta al jugador, y con el dron guardado")
	rig.toggle_view()
	await pf(3)
	check(not video.visible and not video.is_processing(), "el video análogo se apaga")
	check(drone.outline.strength == 1.0, "y vuelve el contorno")
	check(drone.stow(), "se guarda el dron")
	await pf(3)
	check(drone.outline.strength == 0.0, "guardado no se marca")
	drone.deploy(Transform3D(Basis.IDENTITY, BASE + Vector3(0.0, 0.1, -20.0)))
	await pf(3)
	check(drone.outline.strength == 1.0, "al dejarlo a 20 m, sí")
	await rig.warm_up_view(4)
	await pf(3)
	check(rig.view == PilotRig.View.PLAYER and not video.visible and drone.outline.strength == 1.0, "el calentamiento de la carga deja todo como estaba")

	print("== 6. La patineta suelta")
	pl.respawn(true)
	await frames(20)
	pl.player_state_machine.transition_to("Fallen", {"knockback": Vector3.FORWARD})
	await frames(10)
	var board := get_tree().get_first_node_in_group("world_board") as WorldBoard
	check(board != null and not overlays(board).is_empty(), "lleva contorno")
	var seen_on := false
	var seen_off := false
	board._elapsed = board.auto_return_timeout - board.blink_start + 0.1
	for i in ticks(60):
		await get_tree().process_frame
		if is_instance_valid(board):
			seen_on = seen_on or not overlays(board).is_empty()
			seen_off = seen_off or overlays(board).is_empty()
	check(seen_on and seen_off, "y parpadea antes de volver sola")

	print("\nRESULTADO drone_signal: %d fallas" % fails)
	await finish_simulation(fails)
