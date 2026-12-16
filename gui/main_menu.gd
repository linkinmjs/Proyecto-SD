extends MenuScreen
## Start screen of the game. "Play" opens the level select.


var packed_level_menu := preload("res://gui/level_menu.tscn")
var packed_quad_settings_menu := preload("res://gui/quad_settings_menu.tscn")
var packed_options_menu := preload("res://gui/options_menu/options_menu.tscn")
var packed_help_page := preload("res://gui/help_page.tscn")

@onready var button_play := %ButtonPlay as Button
@onready var button_quad := %ButtonQuad as Button
@onready var button_options := %ButtonOptions as Button
@onready var button_help := %ButtonHelp as Button
@onready var button_quit := %ButtonQuit as Button
@onready var menu_container := %MenuColumn as Control


func _ready() -> void:
	allow_back = false
	initial_focus = button_play
	super()
	var _discard := button_play.pressed.connect(_on_play_pressed)
	_discard = button_quad.pressed.connect(_on_quad_settings_pressed)
	_discard = button_options.pressed.connect(_on_options_pressed)
	_discard = button_help.pressed.connect(_on_help_pressed)
	_discard = button_quit.pressed.connect(_on_quit_pressed)

	# Coming back from a level: it leaves the tree paused and the mouse captured
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false

	Global.load_startup_settings()
	for error in Global.startup_errors:
		Global.show_error_popup(error)
	Global.startup_errors.clear()


func _on_play_pressed() -> void:
	open_submenu(packed_level_menu, menu_container)


func _on_quad_settings_pressed() -> void:
	open_submenu(packed_quad_settings_menu, menu_container)


func _on_options_pressed() -> void:
	open_submenu(packed_options_menu, menu_container)


func _on_help_pressed() -> void:
	open_submenu(packed_help_page, menu_container)


func _on_quit_pressed() -> void:
	if await UI.confirm("MENU_QUIT_CONFIRM", "MENU_QUIT", "UI_CANCEL", true):
		get_tree().quit()
