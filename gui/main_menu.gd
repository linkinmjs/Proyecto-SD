extends MenuScreen
## Start screen of the game. "Play" opens the level select.


const NEIGHBORHOOD := preload("res://assets/levels/level_1.jpg")
var _shade := _fade(UIPalette.BG, Color(UIPalette.BG, 0.38), Vector2(0.15, 0), Vector2(0.88, 0))
var _floor_shade := _fade(Color(UIPalette.BG, 0.0), UIPalette.BG, Vector2(0, 0.56), Vector2(0, 1))

var packed_archive := preload("res://gui/archive_menu.tscn")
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
	_discard = %ButtonArchive.pressed.connect(func() -> void: open_submenu(packed_archive, menu_container))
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


func _draw() -> void:
	super()
	# La misma calle que se ve en el último capítulo, en el fondo de la tarjeta.
	var source := NEIGHBORHOOD.get_size()
	var crop := size / maxf(size.x / source.x, size.y / source.y)
	var screen := Rect2(Vector2.ZERO, size)
	draw_texture_rect_region(NEIGHBORHOOD, screen, Rect2((source - crop) * 0.5, crop))
	draw_texture_rect(_shade, screen, false)
	draw_texture_rect(_floor_shade, screen, false)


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
