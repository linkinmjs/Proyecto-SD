# Calibración rápida de los ejes de vuelo: el asistente reconoce cada eje por el movimiento,
# con un gamepad estándar y con una radio con los canales en orden AETR, mide dónde descansan
# los sticks y lo que guarda llega bien al dron. Los ejes se simulan con InputEventJoypadMotion:
# no hace falta un mando real.
# Correr con: tests/run_headless.sh tests/calibracion.gd (ver tests/README.md)
extends Node

const WIZARD := preload("res://gui/options_menu/controls_menu/calibration_menu.tscn")
const CONTROLS_MENU := preload("res://gui/options_menu/controls_menu/controls_menu.tscn")
## Más que CalibrationMenu.HOLD_TIME: un movimiento sostenido este tiempo se toma
const HOLD := 0.7
## Una radio DJI en reposo: los sticks con resorte quedan en -0.05 y no en 0, y el acelerador,
## sin resorte, abajo del todo
const RADIO_REST := [-0.05, -0.05, -1.0, -0.05]

var fails := 0
var rig: PilotRig
## Adónde vuelve cada eje al soltarlo
var rest: Array = [0.0, 0.0, 0.0, 0.0]


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Hasta que el dron leyó los ejes recién mandados.
func settle() -> void:
	await wait(0.1)
	await get_tree().physics_frame


func axis(device: int, index: int, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = index as JoyAxis
	ev.axis_value = value
	Input.parse_input_event(ev)


func sticks(device: int, values: Array) -> void:
	for i in values.size():
		axis(device, i, values[i])


## Mueve un eje, lo sostiene y lo suelta a su reposo (o lo deja, si `release` es false).
func push(device: int, index: int, value: float, release := true) -> void:
	axis(device, index, value)
	await wait(HOLD)
	if release:
		axis(device, index, rest[index])
		await wait(0.1)


## Abre el asistente con el mando 0 en reposo. Sin un mando real el asistente lo conoce por su
## primer evento, que toma como reposo: por eso se le mandan los ejes recién abierto.
func open_wizard() -> CalibrationMenu:
	var wizard := WIZARD.instantiate() as CalibrationMenu
	get_tree().root.add_child(wizard)
	await wait(0.1)
	sticks(0, rest)
	await wait(0.1)
	return wizard


func center_of(channels: Dictionary, channel: StringName) -> float:
	return float(channels[channel].get("center", NAN)) if channels.has(channel) else NAN


func close(wizard: CalibrationMenu, button: Button) -> void:
	button.pressed.emit()
	await wizard.back
	wizard.queue_free()
	await wait(0.1)


func event_of(action: StringName) -> InputEventJoypadMotion:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadMotion:
			return ev
	return null


func describe(channels: Dictionary) -> String:
	var parts: Array[String] = []
	for channel in Controls.FLIGHT_CHANNELS:
		if channels.has(channel):
			parts.append("%s=%d%s" % [channel, channels[channel]["axis"],
					"+" if channels[channel]["sign"] > 0 else "-"])
	return ", ".join(parts)


func _ready() -> void:
	# El probe no pasa por el arranque, que es quien crea la carpeta de configuración
	var _discard := DirAccess.make_dir_recursive_absolute(Global.config_dir)
	# Un paso que espera algo que no llega (un aviso modal, un asistente que no cierra) no
	# deja el proceso colgado
	_discard = get_tree().create_timer(90.0).timeout.connect(func() -> void:
		print("RESULTADO calibracion: FALLA (se quedó esperando)")
		get_tree().quit(fails + 1))
	await wait(0.5)
	rig = (get_tree().current_scene as Level).local_rig

	print("== 1. Gamepad estándar (Mode 2): un empujón por eje")
	var wizard := await open_wizard()
	check(wizard.step == CalibrationMenu.Step.THROTTLE, "empieza por el acelerador")
	check(StickNavigation.suspended, "los sticks no navegan el menú mientras calibra")
	axis(0, 1, -1.0)
	await wait(0.15)
	axis(0, 1, 0.0)
	await wait(HOLD)
	check(wizard.step == CalibrationMenu.Step.THROTTLE, "un toque corto no alcanza")
	await push(0, 1, -1.0)
	check(wizard.step == CalibrationMenu.Step.YAW, "acelerador arriba sostenido: pasa al yaw")
	await push(0, 0, 1.0)
	await push(0, 3, -1.0)
	await push(0, 2, 1.0)
	check(wizard.step == CalibrationMenu.Step.CENTER, "después de cuatro movimientos pide soltar los sticks")
	await wait(HOLD)
	check(wizard.step == CalibrationMenu.Step.REVIEW, "con los sticks quietos en el medio queda en la revisión")
	var expected := {&"throttle": {"axis": 1, "sign": -1}, &"yaw": {"axis": 0, "sign": 1},
			&"pitch": {"axis": 3, "sign": -1}, &"roll": {"axis": 2, "sign": 1}}
	check(describe(wizard.channels) == describe(expected),
			"igual al mapeo por defecto (%s)" % describe(wizard.channels))
	check(center_of(wizard.channels, &"yaw") == 0.0 and center_of(wizard.channels, &"roll") == 0.0,
			"un gamepad que descansa en 0 tiene el centro en 0")
	await close(wizard, wizard.button_cancel)
	var throttle_up := event_of(&"throttle_up")
	check(throttle_up != null and throttle_up.axis == 1 and throttle_up.axis_value < 0.0
			and throttle_up.device == -1 and Controls.flight_channels.is_empty(),
			"cancelar deja el mapeo de antes")
	check(not StickNavigation.suspended, "al salir los sticks vuelven a navegar")

	print("== 2. Radio con canales AETR: roll 0, pitch 1, acelerador 2, yaw 3")
	# Los sticks con resorte descansan un poco corridos del medio y el acelerador abajo del todo
	rest = RADIO_REST.duplicate()
	sticks(0, rest)
	await wait(0.1)
	wizard = await open_wizard()
	await wait(HOLD)
	check(wizard.step == CalibrationMenu.Step.THROTTLE, "un eje quieto en una punta no se toma")
	await push(0, 2, 1.0, false)
	check(wizard.step == CalibrationMenu.Step.YAW, "acelerador de abajo hacia arriba")
	await push(0, 3, 1.0)
	# Bajar el acelerador (ya asignado) durante el pitch no lo confunde
	await push(0, 2, -1.0, false)
	check(wizard.step == CalibrationMenu.Step.PITCH, "un eje ya asignado no se vuelve a tomar")
	await push(0, 1, 1.0)
	await push(0, 0, 1.0)
	check(wizard.step == CalibrationMenu.Step.CENTER, "pide soltar los sticks")
	axis(0, 3, 0.8)
	await wait(HOLD)
	check(wizard.step == CalibrationMenu.Step.CENTER, "con un stick sostenido no mide el centro")
	axis(0, 3, rest[3])
	await wait(HOLD)
	check(wizard.step == CalibrationMenu.Step.REVIEW, "al soltarlo llega a la revisión")
	expected = {&"throttle": {"axis": 2, "sign": 1}, &"yaw": {"axis": 3, "sign": 1},
			&"pitch": {"axis": 1, "sign": 1}, &"roll": {"axis": 0, "sign": 1}}
	check(describe(wizard.channels) == describe(expected),
			"cada canal en su eje y con su signo (%s)" % describe(wizard.channels))
	var centers := [center_of(wizard.channels, &"yaw"), center_of(wizard.channels, &"pitch"),
			center_of(wizard.channels, &"roll")]
	check(centers.all(func(c: float) -> bool: return is_equal_approx(c, -0.05)),
			"yaw, pitch y roll descansan en -0.05 (%s)" % [centers])
	check(not wizard.channels[&"throttle"].has("center"), "el acelerador no tiene centro")

	print("== 3. En la revisión la calibración nueva ya maneja al dron")
	await settle()
	var input := rig.radio.input
	check(input.yaw == 0.0 and input.pitch == 0.0 and input.roll == 0.0,
			"con los sticks soltados el dron no recibe nada (yaw %.3f, pitch %.3f, roll %.3f)"
			% [input.yaw, input.pitch, input.roll])
	axis(0, 3, rest[3] + 0.3)
	await settle()
	check(rig.radio.input.yaw > 0.25, "medio corrido a la derecha mueve el yaw (%.3f)" % rig.radio.input.yaw)
	axis(0, 3, rest[3] - 0.015)
	await settle()
	check(rig.radio.input.yaw == 0.0, "un roce dentro de la banda muerta no (%.3f)" % rig.radio.input.yaw)
	axis(0, 3, 0.3)
	await settle()
	# Godot da 0 justo hasta que el mando manda el primer valor del eje: cuenta como en reposo
	axis(0, 3, 0.0)
	await settle()
	check(rig.radio.input.yaw == 0.0, "un eje sin datos todavía cuenta como en reposo (%.3f)" % rig.radio.input.yaw)
	sticks(0, [1.0, 1.0, 1.0, 1.0])
	await settle()
	check(is_equal_approx(input.power, 1.0), "acelerador arriba: potencia 1 (%.2f)" % input.power)
	check(is_equal_approx(input.yaw, 1.0), "yaw a la derecha: +1 (%.2f)" % input.yaw)
	check(is_equal_approx(input.pitch, -1.0), "stick derecho arriba: pitch -1, nariz abajo (%.2f)" % input.pitch)
	check(is_equal_approx(input.roll, 1.0), "roll a la derecha: +1 (%.2f)" % input.roll)
	axis(0, 3, -1.0)
	await settle()
	check(is_equal_approx(rig.radio.input.yaw, -1.0),
			"yaw a la izquierda del todo: -1, aunque el centro esté corrido (%.2f)" % rig.radio.input.yaw)
	wizard._inverts[3].button_pressed = true
	axis(0, 0, 0.0)
	axis(0, 0, 1.0)
	await wait(0.1)
	await get_tree().physics_frame
	check(is_equal_approx(rig.radio.input.roll, -1.0),
			"invertir el roll lo da vuelta (%.2f)" % rig.radio.input.roll)
	sticks(0, rest)

	print("== 4. Guardar")
	await close(wizard, wizard.button_save)
	var config := ConfigFile.new()
	check(config.load(Controls.input_map_path) == OK, "se escribió InputMap.cfg")
	var section := Controls.controller_section(config, Controls.active_controller_guid)
	expected[&"roll"] = {"axis": 0, "sign": -1}
	var saved := Controls.read_flight_channels(config, section)
	check(describe(saved) == describe(expected), "el archivo tiene la calibración (%s)" % describe(saved))
	check(is_equal_approx(center_of(saved, &"yaw"), -0.05) and not saved[&"throttle"].has("center"),
			"y el centro de los sticks con resorte (yaw %.3f)" % center_of(saved, &"yaw"))
	var pitch_down := event_of(&"pitch_down")
	check(pitch_down != null and pitch_down.axis == 1 and pitch_down.axis_value > 0.0
			and pitch_down.device == 0, "guardar deja aplicada la calibración nueva, solo para ese mando")
	await settle()
	check(rig.radio.input.yaw == 0.0 and rig.radio.input.roll == 0.0,
			"después de guardar, en reposo el dron sigue quieto (yaw %.3f)" % rig.radio.input.yaw)

	print("== 5. El archivo se lee por nombre de clave, no por orden")
	config = ConfigFile.new()
	config.set_value("controls_x", "arm", ControllerAction.Type.BUTTON)
	config.set_value("controls_x", "roll_sign", 1)
	config.set_value("controls_x", "throttle_up", 3)
	config.set_value("controls_x", "roll_axis", 4)
	config.set_value("controls_x", "arm_button", 5)
	config.set_value("controls_x", "yaw_axis", 6)
	saved = Controls.read_flight_channels(config, "controls_x")
	check(describe(saved) == "roll=4+", "solo los canales completos, en cualquier orden (%s)" % describe(saved))
	check(not saved[&"roll"].has("center"), "una calibración guardada sin centro se lee igual")

	print("== 5b. El mismo mando con otro nombre")
	# SDL pone en el GUID una suma del nombre, y Windows a veces llama a la radio DJI
	# "DJI HID Interface" y a veces "HID Interface"
	var with_dji := "0300afe7a32c00002110000000000000"
	var without_dji := "0300c373a32c00002110000000000000"
	check(Controls.same_controller(with_dji, without_dji), "la radio DJI con los dos nombres es el mismo mando")
	check(not Controls.same_controller(with_dji, "0300afe7a32c00002010000000000000"),
			"otro producto del mismo fabricante no")
	config = ConfigFile.new()
	config.set_value("controls_" + with_dji, "yaw_axis", 3)
	check(Controls.controller_section(config, without_dji) == "controls_" + with_dji,
			"su calibración se encuentra con el GUID del otro nombre")
	check(Controls.controller_section(config, "0300afe7a32c00002010000000000000")
			== "controls_0300afe7a32c00002010000000000000", "un mando nuevo tiene su propia sección")

	print("== 6. Sin calibración vuelve el mapeo del proyecto")
	Controls.apply_flight_channels({}, 0)
	throttle_up = event_of(&"throttle_up")
	check(throttle_up != null and throttle_up.axis == 1 and throttle_up.axis_value < 0.0
			and throttle_up.device == -1, "acelerador en el eje 1, para cualquier mando")

	print("== 7. Menú de controles: el transmisor muestra qué stick mover")
	rest = [0.0, 0.0, 0.0, 0.0]
	sticks(0, rest)
	var menu := CONTROLS_MENU.instantiate()
	get_tree().root.add_child(menu)
	await wait(0.2)
	var radio: Node = menu.get_node("%RadioTransmitter")
	(menu.get_node("%ButtonCalibrate") as Button).pressed.emit()
	await wait(0.2)
	sticks(0, [0.0, 0.0, 0.0, 0.0])
	await wait(0.1)
	var found: Array[Node] = menu.find_children("*", "CalibrationMenu", true, false)
	check(found.size() == 1, "abre el asistente")
	check(not radio.accept_input, "el transmisor deja de copiar los sticks y anima el paso")
	if found.size() == 1:
		wizard = found[0] as CalibrationMenu
		await push(0, 1, -1.0)
		await push(0, 0, 1.0)
		await push(0, 3, -1.0)
		await push(0, 2, 1.0)
		check(wizard.step == CalibrationMenu.Step.CENTER and not radio.accept_input,
				"para soltar los sticks los muestra quietos")
		await wait(HOLD)
		check(wizard.step == CalibrationMenu.Step.REVIEW and radio.accept_input,
				"en la revisión vuelve a copiar los sticks")
		wizard.button_cancel.pressed.emit()
		await wait(0.4)
		check(not is_instance_valid(wizard) or wizard.is_queued_for_deletion(), "cancelar cierra el asistente")
		check(radio.accept_input, "el transmisor queda copiando los sticks")
	menu.queue_free()

	print("RESULTADO calibracion: %s (%d fallas)" % ["OK" if fails == 0 else "FALLA", fails])
	get_tree().quit(fails)
