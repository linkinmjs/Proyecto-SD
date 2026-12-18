# Mismas entradas en pasos de física. Repetir a 30, 60 y 120 FPS con RENDER_FPS.
extends Node

const FLOOR := Vector3(150, 0.48, -40)
var fails := 0
var rig: PilotRig
var player: Player


func check(ok: bool, message: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + message)
	if not ok:
		fails += 1


func seconds(duration: float) -> void:
	for i in roundi(duration * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func act(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func place(skate: bool) -> void:
	player.respawn_transform = Transform3D(Basis.IDENTITY, FLOOR + Vector3.UP * 0.06)
	player.respawn(skate)
	await seconds(0.3)


func _ready() -> void:
	await seconds(0.3)
	rig = (get_tree().current_scene as Level).local_rig
	player = rig.player
	await _foot()
	await _board()
	await _landings()
	await _view()
	print("RESULTADO movimiento: %d fallas" % fails)
	get_tree().unload_current_scene()
	# El mezclador necesita tiempo real para retirar las voces con --fixed-fps.
	for frame in 30:
		OS.delay_msec(10)
		await get_tree().process_frame
	get_tree().quit(fails)


func _foot() -> void:
	await place(false)
	var from := player.global_position
	act("up", true)
	act("sprint", true)
	await seconds(1.0)
	var released := player.global_position
	check(player.get_ground_speed() > 7.9, "sprint desde quieto")
	act("up", false)
	act("sprint", false)
	await seconds(0.4)
	var travel := from.distance_to(released)
	var braking := released.distance_to(player.global_position)
	print("METRICA pie 1 s %.3f m, frenada %.3f m" % [travel, braking])
	check(travel > 6.95 and travel < 7.1 and braking > 0.45 and braking < 0.7, "arranque y frenada a pie")
	act("sprint", true)
	act("up", true)
	await seconds(0.4)
	act("crouch", true)
	await seconds(0.25)
	check(player.is_crouching and player.camera.position.y < -0.35, "agacharse en carrera")
	act("crouch", false)
	act("up", false)
	act("sprint", false)
	await seconds(0.3)
	check(not player.is_crouching and absf(player.camera.position.y) < 0.01, "recupera la postura")
	await place(false)
	player.global_position += Vector3.UP * 1.5
	await seconds(0.49)
	check(not player.is_on_floor(), "la orden se da en el aire")
	act("jump", true)
	act("jump", false)
	await seconds(0.19)
	check(player.velocity.y > 2.0 and not player.is_on_floor(), "salta al apoyar aunque haya soltado la tecla")
	await place(false)
	player.global_position += Vector3.UP * 1.5
	await seconds(0.32)
	act("jump", true)
	act("jump", false)
	await seconds(0.4)
	check(player.is_on_floor(), "una pulsación demasiado temprana caduca")


func _board() -> void:
	await place(true)
	act("right", true)
	await seconds(0.5)
	check(player.get_ground_speed() < 0.05, "girar desde quieto no da velocidad")
	act("right", false)
	act("up", true)
	act("sprint", true)
	await seconds(1.0)
	var travel := FLOOR.z - player.global_position.z
	print("METRICA tabla 1 s %.3f m" % travel)
	check(travel > 10.1 and travel < 10.4 and player.get_ground_speed() > 14.0, "impulso en el primer segundo")
	act("up", false)
	act("sprint", false)
	var before := player.velocity
	act("right", true)
	await seconds(0.2)
	check(player.velocity.x > 2.0 and player.velocity.length() <= before.length() and player.skate_physics.lean > 0.3,
			"el giro conserva la inercia sin crear energía")
	act("down", true)
	await seconds(0.18)
	check(player.skate_physics.sliding and player.skate_physics.slide > 0.5, "freno y giro cruzan la tabla")
	await seconds(1.0)
	check(player.get_ground_speed() < 0.05, "el derrape frena sin pasar a reversa")
	act("right", false)
	act("down", false)
	await place(true)
	act("jump", true)
	act("jump", false)
	await seconds(0.08)
	check(player.velocity.y > 0.5, "un toque breve hace el ollie mínimo")
	await place(false)
	act("up", true)
	await seconds(0.4)
	act("mount", true)
	act("mount", false)
	await seconds(0.1)
	check(player.on_board and player.get_ground_speed() > 3.0, "sube a la tabla sin detenerse")
	act("up", false)


func _landings() -> void:
	for kind in [PlayerMotion.Landing.SOFT, PlayerMotion.Landing.PERFECT, PlayerMotion.Landing.HEAVY]:
		await place(true)
		player.global_position += Vector3.UP * (4.5 if kind == PlayerMotion.Landing.HEAVY else 1.5)
		player.velocity = Vector3.FORWARD * 6.0
		await seconds(0.47)
		if kind == PlayerMotion.Landing.PERFECT:
			act("crouch", true)
		await seconds(0.6)
		act("crouch", false)
		check(player.motion.last_landing == kind, "apoyo %s" % PlayerMotion.Landing.find_key(kind))
		check((player.hud_board_status.text == "PLAYER_STATE_CLEAN") == (kind == PlayerMotion.Landing.PERFECT),
				"indicación de apoyo limpio sólo al acertar")


func _view() -> void:
	await place(true)
	act("jump", true)
	await seconds(0.15)
	rig.set_view(PilotRig.View.DRONE)
	act("jump", false)
	await seconds(3.5)
	act("up", true)
	await seconds(0.1)
	rig.set_view(PilotRig.View.PLAYER)
	await seconds(0.1)
	check(player.on_board and player.is_on_floor() and player.jump_velocity == 0.0,
			"FPV conserva la tabla y cancela el ollie pendiente")
	check(player.get_ground_speed() < 0.05, "mantener W al sacarse el visor no empuja la tabla")
	act("up", false)
	var menu := preload("res://gui/options_menu/game_settings_menu.tscn").instantiate()
	add_child(menu)
	var slider := menu.get_node("%MotionSlider") as HSlider
	var vibration := menu.get_node("%RumbleSlider") as HSlider
	var gain := vibration.value
	vibration.value = 0.0
	var before := slider.value
	slider.value = 0.0
	GameSettings.game_config["camera_motion"] = 1.0
	GameSettings.game_config["rumble"] = 1.0
	GameSettings.load_game_settings()
	check(is_zero_approx(GameSettings.get_rumble()), "se puede desactivar la vibración")
	vibration.value = gain
	check(GameSettings.get_camera_motion() == 0.0 and player.camera_motion == 0.0,
			"la opción de cámara se aplica y se recupera del archivo")
	act("up", true)
	act("right", true)
	await seconds(0.7)
	check(player.get_ground_speed() > 2.0, "al volver a apretar W recupera el impulso")
	check(is_equal_approx(player.camera.fov, PlayerMotion.BASE_FOV) and player.camera.position.is_zero_approx(),
			"el ajuste de movimiento de cámara se puede desactivar")
	act("up", false)
	act("right", false)
	slider.value = before
	menu.queue_free()
