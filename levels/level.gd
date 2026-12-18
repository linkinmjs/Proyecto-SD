class_name Level
extends Node3D
## Lo que comparten todos los niveles: el cielo, la pausa, la línea de ayuda de teclas y el
## calentamiento de shaders de la pantalla de carga.
##
## Un nivel es el mundo (geometría, luces, puntos de aparición) más un PilotRig por
## participante. Este script no sabe de skate ni de vuelo: lo que es de un participante (su
## jugador, su dron, qué vista tiene) vive en el PilotRig, y acá solo se usa el local.
##
## Estructura que espera en la escena: `WorldEnvironment`, `DirectionalLight3D` y al menos un
## PilotRig. Si además tiene un nodo Mission, se juega por las memorias SD: acá se lo arranca y se
## hace lo que pasa al morir, al extraer y al completarlo.

## Lo emite `warm_up_view()` cuando terminó de mirar alrededor (lo espera SceneTransition)
signal view_warmed_up

const MAIN_MENU_SCENE := "res://gui/main_menu.tscn"
const PAUSE_MENU := preload("res://gui/pause_menu.tscn")
const HUD_THEME := preload("res://gui/theme/hud_theme.tres")
## Sobre el panel de debug (50), bajo los diálogos de confirmación (90) y el fundido (100)
const MENU_LAYER := 60
const WARM_UP_STEPS := 8
const EXTRACT := preload("res://assets/audio/game/extract.wav")
## Cuánto queda la pantalla en nieve después de morir
const DEATH_SECONDS := 1.8
## Cuánto se ve el aviso de que una parte de las memorias quedó a salvo
const PARTIAL_SECONDS := 2.2

## El participante que juega en esta máquina
var local_rig: PilotRig = null
## La partida, si este nivel la tiene
var mission: Mission = null
var field_camera: FieldCamera

var _pause_menu: PauseMenu = null
var _menu_layer: CanvasLayer = null
var _hint: Label = null
var _signal_cut: SignalCut = null
var _warming_up := false
## La opción de cielo de la que salió el cielo actual ("random" o un id de SkyCatalog)
var _sky_choice := ""


func _ready() -> void:
	_apply_sky()
	var _discard := GameSettings.game_settings_updated.connect(_on_game_settings_updated)
	_build_overlays()
	_attach_local(_find_local_rig())
	_apply_mouse_mode()


## Un invitado recibe su rig cuando el anfitrión le confirma la plaza.
func _attach_local(rig: PilotRig) -> void:
	local_rig = rig
	if local_rig:
		var _discard := local_rig.view_changed.connect(_on_view_changed)
		_discard = local_rig.drone.stowed_changed.connect(_on_drone_stowed_changed)
		_discard = local_rig.player.carried_changed.connect(_update_hint)
		_discard = local_rig.player.killed.connect(_on_player_killed)
		_start_mission()
	_update_hint()


func _unhandled_input(event: InputEvent) -> void:
	if _warming_up or SceneTransition.is_busy() or event.is_echo():
		return
	if event.is_action_pressed(&"pause_menu"):
		get_viewport().set_input_as_handled()
		pause()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_hint()


func _find_local_rig() -> PilotRig:
	for node in get_tree().get_nodes_in_group(&"pilot_rig"):
		var rig := node as PilotRig
		if rig and rig.is_local() and is_ancestor_of(rig):
			return rig
	return null


# --- Partida -------------------------------------------------------------------------------

func _start_mission() -> void:
	mission = Mission.of(self)
	if mission == null:
		return
	var _discard := mission.extracted.connect(_on_extracted)
	local_rig.alert_hud.show_scan_text = mission.show_objective_text
	add_child(MissionHud.new(mission))
	mission.begin(self, local_rig.player)
	field_camera = FieldCamera.new(local_rig, mission)
	add_child(field_camera)


## La muerte no se muestra: la señal se corta. Con partida se empieza todo de nuevo; sin partida
## (el sandbox) se vuelve al punto de aparición.
func _on_player_killed(_cause: StringName) -> void:
	local_rig.set_view(PilotRig.View.PLAYER)
	_signal_cut.cut(&"MISSION_FAILED" if mission else &"")
	if mission:
		mission.fail()
	await get_tree().create_timer(DEATH_SECONDS, false).timeout
	if not is_inside_tree():
		return
	if mission:
		_reload()
	else:
		# Pudo haber reaparecido antes por otro lado (se cayó a un pozo ya muerto)
		if local_rig.player.dead:
			local_rig.player.respawn(local_rig.player.on_board)
		_signal_cut.restore()


func _on_extracted(complete: bool) -> void:
	local_rig.player.invulnerable = true
	Sfx.play(self, EXTRACT)
	if complete:
		_finish()
		return
	local_rig.alert_hud.show_notice(&"PHOTO_SAVE_FAILED" if mission.roll.failed else &"MISSION_PARTIAL")
	await get_tree().create_timer(PARTIAL_SECONDS, false).timeout
	if is_inside_tree():
		_reload()


func _finish() -> void:
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var next := LevelCatalog.next_chapter(scene_file_path)
	var action := "MISSION_REPLAY" if next.is_empty() else "MISSION_NEXT"
	var result := "MISSION_COMPLETE"
	if mission.roll.failed:
		result = "PHOTO_SAVE_FAILED"
	elif mission.roll.saved > 0:
		result = "PHOTO_SAVED"
	if not await UI.confirm(result, action, "MENU_RETURN_TO_MAIN"):
		_on_return_to_menu()
		return
	get_tree().paused = false
	if next.is_empty():
		_reload()
	else:
		LevelCatalog.last_played = next
		SceneTransition.change_scene(LevelCatalog.get_scene_path(next), true)


func _reload() -> void:
	SceneTransition.change_scene(scene_file_path)


# --- Cielo ---------------------------------------------------------------------------------

func _apply_sky() -> void:
	_sky_choice = GameSettings.get_sky_choice()
	SkyCatalog.apply(GameSettings.pick_sky(), $WorldEnvironment as WorldEnvironment,
			$DirectionalLight3D as DirectionalLight3D)


## Otros ajustes (idioma, sensibilidad del mouse...) se guardan por la misma señal: solo una
## opción de cielo distinta lo cambia, así cambiar el idioma no sortea otro cielo.
func _on_game_settings_updated() -> void:
	if GameSettings.get_sky_choice() != _sky_choice:
		_apply_sky()


# --- Pausa ---------------------------------------------------------------------------------

func pause() -> void:
	if get_tree().paused or _pause_menu != null:
		return
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_pause_menu = PAUSE_MENU.instantiate() as PauseMenu
	_menu_layer.add_child(_pause_menu)
	var _discard := _pause_menu.resumed.connect(_on_resume)
	_discard = _pause_menu.menu.connect(_on_return_to_menu)


func is_paused_by_menu() -> bool:
	return _pause_menu != null


func _on_resume() -> void:
	if _pause_menu == null:
		return
	_pause_menu.queue_free()
	_pause_menu = null
	_apply_mouse_mode()
	await get_tree().process_frame
	# La tecla, botón o gesto de stick con que se reanudó no tiene que llegar al juego (Enter
	# también arma el dron, Espacio también salta): se espera a que se suelte.
	while is_inside_tree() and _resume_input_held():
		await get_tree().process_frame
	if is_inside_tree():
		get_tree().paused = false


func _resume_input_held() -> bool:
	return Input.is_action_pressed(&"ui_accept") or Input.is_action_pressed(&"ui_cancel") \
			or Input.is_action_pressed(&"pause_menu") or StickNavigation.any_axis_deflected()


## El juego sigue en pausa detrás del fundido; el menú principal despausa el árbol al abrir.
func _on_return_to_menu() -> void:
	if _pause_menu:
		_pause_menu.queue_free()
		_pause_menu = null
	Engine.time_scale = 1.0
	# Lo que estaba a salvo vale mientras se siga jugando este nivel
	Mission.forget(scene_file_path)
	SceneTransition.change_scene(MAIN_MENU_SCENE)


## En el nivel el mouse es de la cámara, salvo con el panel de debug abierto.
func _apply_mouse_mode() -> void:
	var captured := not DebugTools.is_panel_open()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE)


# --- Pantalla de carga ---------------------------------------------------------------------

## Lo llama SceneTransition con la pantalla de carga puesta.
func warm_up_view() -> void:
	_warming_up = true
	if local_rig:
		await local_rig.warm_up_view(WARM_UP_STEPS)
	_warming_up = false
	view_warmed_up.emit()


# --- Ayuda de teclas -----------------------------------------------------------------------

func _build_overlays() -> void:
	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "MenuLayer"
	_menu_layer.layer = MENU_LAYER
	add_child(_menu_layer)
	_signal_cut = SignalCut.new()
	_signal_cut.name = "SignalCut"
	add_child(_signal_cut)

	# Una línea con las teclas de la vista actual, debajo de los HUD del jugador y del dron
	var hint_layer := CanvasLayer.new()
	hint_layer.name = "HintLayer"
	hint_layer.layer = 2
	add_child(hint_layer)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.theme = HUD_THEME
	_hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_hint.add_theme_font_size_override(&"font_size", 16)
	_hint.modulate = Color(1, 1, 1, 0.8)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_layer.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_left = 16.0
	_hint.offset_bottom = -12.0


func _on_view_changed(_view: PilotRig.View) -> void:
	_update_hint()


func _on_drone_stowed_changed(_stowed: bool) -> void:
	_update_hint()


func _update_hint() -> void:
	if _hint == null or local_rig == null:
		return
	var key := "GAME_HINT_PLAYER"
	if local_rig.view == PilotRig.View.DRONE:
		key = "GAME_HINT_DRONE"
	elif local_rig.player.carried_drone:
		key = "GAME_HINT_PLAYER_CARRYING"
	elif local_rig.drone.stowed:
		key = "GAME_HINT_PLAYER_NO_DRONE"
	_hint.text = tr(key)
