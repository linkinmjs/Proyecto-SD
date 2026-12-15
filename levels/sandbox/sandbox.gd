class_name Sandbox
extends Node3D
## The only level for now: a place to skate and to fly, nothing else.
##
## The skater (keyboard and mouse) and the drone (joystick or radio transmitter) are both in
## the level and both are simulated all the time. `toggle_view` moves the screen between the
## eyes of the player and the FPV camera of the drone. The sticks always fly the drone, so it
## can also be flown by line of sight from the player's view; the keyboard and the mouse only
## move the player while the screen shows their view.


## Emitted when `warm_up_view()` has looked all around (used by the loading screen)
signal view_warmed_up
signal view_changed(view: View)

enum View {PLAYER, DRONE}

const MAIN_MENU_SCENE := "res://gui/main_menu.tscn"
const PAUSE_MENU := preload("res://gui/pause_menu.tscn")
const HUD_THEME := preload("res://hud/hud_theme.tres")
## Above the debug panel (50), below the confirmation dialogs (90) and the scene fade (100)
const MENU_LAYER := 60
const WARM_UP_STEPS := 8

var view := View.PLAYER

var _pause_menu: PauseMenu = null
var _menu_layer: CanvasLayer = null
var _hint: Label = null
var _warming_up := false
## The sky option the current sky came from ("random" or a SkyCatalog id)
var _sky_choice := ""

@onready var player := $Player as Player
@onready var drone := $Drone as Drone
@onready var fpv_camera := $Drone/FPVCamera as FPVCamera


func _ready() -> void:
	_apply_sky()
	var _discard := GameSettings.game_settings_updated.connect(_on_game_settings_updated)
	# The drone belongs to the player: they pick it up, and it comes back to them when recalled
	drone.pilot = player
	_discard = drone.stowed_changed.connect(_on_drone_stowed_changed)
	_build_overlays()
	set_view(View.PLAYER)
	_apply_mouse_mode()


func _unhandled_input(event: InputEvent) -> void:
	if _warming_up or SceneTransition.is_busy() or event.is_echo():
		return
	if event.is_action_pressed(&"toggle_view"):
		get_viewport().set_input_as_handled()
		toggle_view()
	elif event.is_action_pressed(&"pause_menu"):
		get_viewport().set_input_as_handled()
		pause()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_hint()


# --- Views ---------------------------------------------------------------------------------

func toggle_view() -> void:
	# There is nothing to see through a drone that is put away
	if view == View.PLAYER and drone.stowed:
		return
	set_view(View.DRONE if view == View.PLAYER else View.PLAYER)


func _on_drone_stowed_changed(_stowed: bool) -> void:
	_update_hint()


## Puts the screen on the player or on the drone. The other one keeps being simulated.
func set_view(new_view: View) -> void:
	view = new_view
	var on_drone := view == View.DRONE
	# The camera that leaves goes first, so the one that arrives ends up being the current one
	if on_drone:
		player.set_view_active(false)
		fpv_camera.set_active(true)
	else:
		fpv_camera.set_active(false)
		player.set_view_active(true)
	drone.hud.visible = on_drone
	_update_hint()
	view_changed.emit(view)


# --- Sky -----------------------------------------------------------------------------------

func _apply_sky() -> void:
	_sky_choice = GameSettings.get_sky_choice()
	SkyCatalog.apply(GameSettings.pick_sky(), $WorldEnvironment as WorldEnvironment,
			$DirectionalLight3D as DirectionalLight3D)


## Other settings (language, mouse sensitivity...) are saved through the same signal: only a
## new sky option changes the sky, so switching the language does not draw another random one.
func _on_game_settings_updated() -> void:
	if GameSettings.get_sky_choice() != _sky_choice:
		_apply_sky()


# --- Pause ---------------------------------------------------------------------------------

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
	# The key, button or stick gesture used to resume must not reach the game (Enter also arms
	# the drone, Space also jumps): wait until it is released before going on.
	while is_inside_tree() and _resume_input_held():
		await get_tree().process_frame
	if is_inside_tree():
		get_tree().paused = false


func _resume_input_held() -> bool:
	return Input.is_action_pressed(&"ui_accept") or Input.is_action_pressed(&"ui_cancel") \
			or Input.is_action_pressed(&"pause_menu") or StickNavigation.any_axis_deflected()


## The game stays paused behind the fade; the main menu unpauses the tree when it opens.
func _on_return_to_menu() -> void:
	if _pause_menu:
		_pause_menu.queue_free()
		_pause_menu = null
	Engine.time_scale = 1.0
	SceneTransition.change_scene(MAIN_MENU_SCENE)


## In the level the mouse belongs to the camera, except while the debug panel is open.
func _apply_mouse_mode() -> void:
	var captured := not DebugTools.is_panel_open()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE)


# --- Loading screen ------------------------------------------------------------------------

## Called by SceneTransition while the loading screen is up: looks around once from the eyes
## of the player and then through the FPV camera, so the first shaders and textures of both
## views are ready before the level is shown.
func warm_up_view() -> void:
	_warming_up = true
	var head := player.head
	var original := head.transform
	for i in WARM_UP_STEPS:
		head.rotate_y(TAU / WARM_UP_STEPS)
		await get_tree().process_frame
		await get_tree().process_frame
	head.transform = original
	set_view(View.DRONE)
	for i in 4:
		await get_tree().process_frame
	set_view(View.PLAYER)
	await get_tree().process_frame
	_warming_up = false
	view_warmed_up.emit()


# --- Overlays ------------------------------------------------------------------------------

func _build_overlays() -> void:
	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "MenuLayer"
	_menu_layer.layer = MENU_LAYER
	add_child(_menu_layer)

	# One line with the keys of the current view, under the HUDs of the player and the drone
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


func _update_hint() -> void:
	if _hint == null:
		return
	var key := "SANDBOX_HINT_PLAYER"
	if view == View.DRONE:
		key = "SANDBOX_HINT_DRONE"
	elif drone.stowed:
		key = "SANDBOX_HINT_PLAYER_CARRYING"
	_hint.text = tr(key)
