class_name PilotRig
extends Node3D
## Un participante de la partida: su jugador, su dron y su radio, y cuál de las dos vistas
## tiene en pantalla.
##
## El jugador (teclado y mouse) y el dron (joystick o radio) se simulan los dos todo el tiempo.
## `toggle_view` pasa la pantalla de los ojos del jugador a la cámara FPV del dron. Los sticks
## vuelan el dron siempre, así que también se puede volar mirándolo desde el piso; el teclado y
## el mouse sólo mueven al jugador mientras la pantalla muestra su vista. En FPV sin mando
## conectado, el teclado toma los cuatro ejes del dron.
##
## Un nivel no conoce a Player ni a Drone: tiene uno de estos por participante. Hoy hay uno
## solo, puesto a mano en la escena del nivel. En multijugador habrá uno por conexión y solo
## el propio (`is_local()`) tendrá cámara, HUD, radio y entrada; ver docs/arquitectura.md.

signal view_changed(view: View)

enum View {PLAYER, DRONE}

## Modo con el que se ofrece el dron al entrar. M sigue cambiándolo en vuelo.
@export_enum("Acro", "Horizon", "Speed", "Posición", "Cine") var initial_mode := 0

## El contorno del dron empieza a aparecer a esta distancia (m) del jugador y a la segunda
## se ve entero. Más cerca el dron se encuentra solo.
@export var outline_from := 5.0
@export var outline_full := 8.0
## Un dron que se cayó a esta profundidad por debajo del punto de aparición se da por perdido (m)
const DRONE_LOST_DEPTH := 100.0
const DRONE_READY := preload("res://assets/audio/game/item_ready.wav")

var view := View.PLAYER

@onready var player := $Player as Player
@onready var drone := $Drone as Drone
@onready var fpv_camera := $Drone/FPVCamera as FPVCamera
## La señal de video: ensucia la vista del dron según lo lejos que esté de su piloto
@onready var analog_video := $AnalogVideo as AnalogVideo
@onready var radio := $RadioController as RadioController
## Los trucos en pantalla; solo lo tiene el participante local
var trick_hud: TrickHud = null
## Los pozos y la zona de juego; también solo del local
var limits: PlayerLimits = null
## Quién lo tiene en la mira y qué está revisando el dron; solo del local
var alert_hud: AlertHud = null
## Patineta, dron y piedra, con lo que les falta para volver; solo del local
var inventory_hud: InventoryHud = null
## Durante el calentamiento el contorno se dibuja siempre, para que su shader quede listo
var _warming_up := false
var _visor: ColorRect
var _visor_tween: Tween


func _ready() -> void:
	add_to_group(&"pilot_rig")
	# El dron es de este jugador: él lo agarra, y a él vuelve cuando lo llama
	drone.pilot = player
	drone.flight_controller.flight_mode_idx = initial_mode
	if is_local():
		add_child(RideFeedback.new(self))
		if DisplayServer.get_name() != "headless":
			player.add_child(FirstPersonBody.new(player))
		trick_hud = TrickHud.new()
		trick_hud.name = "TrickHud"
		add_child(trick_hud)
		trick_hud.watch(player.trick_feed)
		trick_hud.watch(drone.trick_feed)
		limits = PlayerLimits.new(player)
		add_child(limits)
		alert_hud = AlertHud.new(player, drone)
		add_child(alert_hud)
		inventory_hud = InventoryHud.new()
		inventory_hud.name = "InventoryHud"
		add_child(inventory_hud)
		var _discard := drone.stowed_changed.connect(_on_drone_stowed_changed)
		set_view(View.PLAYER)
		# Un pulso al ajustar el visor. El control y la escucha cambian de inmediato.
		var layer := CanvasLayer.new()
		layer.layer = 1
		add_child(layer)
		_visor = ColorRect.new()
		_visor.color = Color(UIPalette.BG, 0.0)
		_visor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_visor)
		_visor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		_make_remote()


## Si este participante es el que juega en esta máquina. Sin red siempre es true; en red lo
## decide la autoridad del nodo (la asigna quien lo crea, antes de agregarlo al árbol).
func is_local() -> bool:
	return is_multiplayer_authority()


func _physics_process(delta: float) -> void:
	# El rig local procesa antes que el jugador y la radio. Aunque haya varios
	# pasos de física por imagen, no diferir una pulsación hasta el próximo dibujo.
	Input.flush_buffered_events()
	if drone.recharge.is_running():
		drone.tick_recharge(delta)
		if not drone.recharge.is_running():
			Sfx.play(self, DRONE_READY)
	elif drone.stowed:
		drone.tick_repairs(delta)
	elif drone.global_position.y < player.respawn_transform.origin.y - DRONE_LOST_DEPTH:
		drone.break_down()


func _process(_delta: float) -> void:
	_update_inventory()
	var distance := player.global_position.distance_to(drone.global_position)
	analog_video.distance = distance
	drone.outline.strength = 1.0 if _warming_up else outline_strength_at(distance)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local() or event.is_echo() or SceneTransition.is_busy():
		return
	if event.is_action_pressed(&"toggle_view") and not player.dead:
		get_viewport().set_input_as_handled()
		toggle_view()


# --- Vistas --------------------------------------------------------------------------------

func toggle_view() -> void:
	# Por un dron guardado no hay nada que ver
	if view == View.PLAYER and drone.stowed:
		return
	set_view(View.DRONE if view == View.PLAYER else View.PLAYER)


## Pone la pantalla en el jugador o en el dron. El otro se sigue simulando.
func set_view(new_view: View) -> void:
	if not is_local():
		return
	if _visor and new_view != view and not _warming_up and not player.dead and not SceneTransition.is_busy():
		if _visor_tween:
			_visor_tween.kill()
		_visor.color.a = 0.36 * player.camera_motion
		_visor_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_visor_tween.tween_property(_visor, "color:a", 0.0, 0.14)
	view = new_view
	var on_drone := view == View.DRONE
	# Primero se va la cámara que sale, así la que entra queda como la actual
	if on_drone:
		player.set_view_active(false)
		fpv_camera.set_active(true)
	else:
		fpv_camera.set_active(false)
		player.set_view_active(true)
	radio.keyboard_fpv = on_drone
	drone.hud.visible = on_drone
	analog_video.set_active(on_drone)
	view_changed.emit(view)


## El dron salió del mundo: si se lo estaba mirando por la cámara, la pantalla vuelve al jugador.
func _on_drone_stowed_changed(stowed: bool) -> void:
	if stowed and view == View.DRONE:
		set_view(View.PLAYER)


func _update_inventory() -> void:
	if inventory_hud == null:
		return
	var board := player.get_lost_board()
	if board:
		inventory_hud.show_item(InventoryHud.Item.BOARD, InventoryHud.State.COOLDOWN,
				1.0 - board.time_left() / board.auto_return_timeout, board.time_left())
	else:
		inventory_hud.show_item(InventoryHud.Item.BOARD,
				InventoryHud.State.IN_USE if player.on_board else InventoryHud.State.READY)
	if drone.recharge.is_running():
		inventory_hud.show_item(InventoryHud.Item.DRONE, InventoryHud.State.COOLDOWN,
				drone.recharge.progress(), drone.recharge.time_left)
	else:
		inventory_hud.show_item(InventoryHud.Item.DRONE,
				InventoryHud.State.READY if drone.stowed else InventoryHud.State.IN_USE)
	inventory_hud.show_drone_health(drone.health)
	var stone := player.stones.cooldown
	inventory_hud.show_item(InventoryHud.Item.STONE,
			InventoryHud.State.COOLDOWN if stone.is_running() else InventoryHud.State.READY,
			stone.progress(), stone.time_left)


## Cuánto se marca el dron propio a esa distancia del jugador, de 0 a 1. Solo se marca desde
## los ojos del jugador: en la vista del dron taparía la cámara con sus propias hélices.
func outline_strength_at(distance: float) -> float:
	if view == View.DRONE or drone.stowed:
		return 0.0
	return clampf(inverse_lerp(outline_from, outline_full, distance), 0.0, 1.0)


## Mira una vez alrededor desde los ojos del jugador y después por la cámara FPV, para que los
## primeros shaders y texturas de las dos vistas estén listos antes de mostrar el nivel.
func warm_up_view(steps: int) -> void:
	var head := player.head
	var original := head.transform
	_warming_up = true
	for i in steps:
		head.rotate_y(TAU / steps)
		await get_tree().process_frame
		await get_tree().process_frame
	head.transform = original
	set_view(View.DRONE)
	for i in 4:
		await get_tree().process_frame
	set_view(View.PLAYER)
	_warming_up = false
	await get_tree().process_frame


# --- Participante remoto ---------------------------------------------------------------------

## El participante de otra máquina: se ve y se choca, pero no tiene pantalla ni entrada acá.
## Su movimiento va a llegar por la red; hasta entonces queda quieto donde aparece.
func _make_remote() -> void:
	player.set_view_active(false)
	player.camera.clear_current(false)
	# El cuerpo propio va en una capa que la cámara propia no dibuja; el ajeno tiene que verse
	player.mesh_instance.layers = 1
	fpv_camera.set_active(false)
	drone.hud.visible = false
	# El contorno y la señal de video son para el piloto de ese dron, que no está acá
	set_process(false)
	set_physics_process(false)
	analog_video.queue_free()
	# Sin radio local nadie le escribe los sticks ni lo arma
	radio.queue_free()
