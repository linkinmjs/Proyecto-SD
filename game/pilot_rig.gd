class_name PilotRig
extends Node3D
## Un participante de la partida: su jugador, su dron y su radio, y cuál de las dos vistas
## tiene en pantalla.
##
## El jugador (teclado y mouse) y el dron (joystick o radio) se simulan los dos todo el tiempo.
## `toggle_view` pasa la pantalla de los ojos del jugador a la cámara FPV del dron. Los sticks
## vuelan el dron siempre, así que también se puede volar mirándolo desde el piso; el teclado y
## el mouse solo mueven al jugador mientras la pantalla muestra su vista.
##
## Un nivel no conoce a Player ni a Drone: tiene uno de estos por participante. Hoy hay uno
## solo, puesto a mano en la escena del nivel. En multijugador habrá uno por conexión y solo
## el propio (`is_local()`) tendrá cámara, HUD, radio y entrada; ver docs/arquitectura.md.

signal view_changed(view: View)

enum View {PLAYER, DRONE}

var view := View.PLAYER

@onready var player := $Player as Player
@onready var drone := $Drone as Drone
@onready var fpv_camera := $Drone/FPVCamera as FPVCamera
@onready var radio := $RadioController as RadioController
## Los puntos en pantalla; solo lo tiene el participante local
var trick_hud: TrickHud = null


func _ready() -> void:
	add_to_group(&"pilot_rig")
	# El dron es de este jugador: él lo agarra, y a él vuelve cuando lo llama
	drone.pilot = player
	if is_local():
		trick_hud = TrickHud.new()
		trick_hud.name = "TrickHud"
		add_child(trick_hud)
		trick_hud.watch(player.trick_chain)
		trick_hud.watch(drone.trick_chain)
		set_view(View.PLAYER)
	else:
		_make_remote()


## Si este participante es el que juega en esta máquina. Sin red siempre es true; en red lo
## decide la autoridad del nodo (la asigna quien lo crea, antes de agregarlo al árbol).
func is_local() -> bool:
	return is_multiplayer_authority()


func _unhandled_input(event: InputEvent) -> void:
	if not is_local() or event.is_echo() or SceneTransition.is_busy():
		return
	if event.is_action_pressed(&"toggle_view"):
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
	view = new_view
	var on_drone := view == View.DRONE
	# Primero se va la cámara que sale, así la que entra queda como la actual
	if on_drone:
		player.set_view_active(false)
		fpv_camera.set_active(true)
	else:
		fpv_camera.set_active(false)
		player.set_view_active(true)
	drone.hud.visible = on_drone
	view_changed.emit(view)


## Mira una vez alrededor desde los ojos del jugador y después por la cámara FPV, para que los
## primeros shaders y texturas de las dos vistas estén listos antes de mostrar el nivel.
func warm_up_view(steps: int) -> void:
	var head := player.head
	var original := head.transform
	for i in steps:
		head.rotate_y(TAU / steps)
		await get_tree().process_frame
		await get_tree().process_frame
	head.transform = original
	set_view(View.DRONE)
	for i in 4:
		await get_tree().process_frame
	set_view(View.PLAYER)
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
	# Sin radio local nadie le escribe los sticks ni lo arma
	radio.queue_free()
