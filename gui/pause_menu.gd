class_name PauseMenu
extends MenuScreen
## Pause screen of a level. The level pauses the tree, adds this menu and listens to it:
## `resumed` asks to go on playing and `menu` to leave to the main menu. The menu itself does
## not unpause or change the mouse; that is the level's job.


signal resumed
signal menu

var packed_quad_settings_menu := preload("res://gui/quad_settings_menu.tscn")
var packed_help_page := preload("res://gui/help_page.tscn")
var packed_options_menu := preload("res://gui/options_menu/options_menu.tscn")

var can_resume := true

@onready var button_resume := %ButtonResume as Button
@onready var button_quad := %ButtonQuad as Button
@onready var button_help := %ButtonHelp as Button
@onready var button_options := %ButtonOptions as Button
@onready var button_main_menu := %ButtonMainMenu as Button
@onready var menu_container := %MenuColumn as Control


func _ready() -> void:
	backdrop = Backdrop.PAUSE
	initial_focus = button_resume
	if BlockNet.online:
		process_mode = Node.PROCESS_MODE_ALWAYS
		var info := Label.new()
		info.theme_type_variation = &"SubtitleLabel"
		info.modulate = BlockKit.MINT
		info.text = tr("BLOCK_ONLINE")
		if multiplayer.is_server():
			info.text += "\n" + tr("BLOCK_ADDRESS") % BlockNet.local_addresses()
		menu_container.add_child(info)
		menu_container.move_child(info, 1)
		$MenuColumn/Title.text = "BLOCK_ROOM"
	super()
	var _discard := button_resume.pressed.connect(_on_resume_pressed)
	_discard = button_quad.pressed.connect(_on_quad_settings_pressed)
	_discard = button_help.pressed.connect(_on_help_pressed)
	_discard = button_options.pressed.connect(_on_options_pressed)
	_discard = button_main_menu.pressed.connect(_on_menu_pressed)


func _input(event: InputEvent) -> void:
	if UI.has_modal():
		return
	if event.is_action("pause_menu") and event.is_pressed() and not event.is_echo():
		if (get_tree().paused or BlockNet.online) and can_resume and menu_container.visible:
			accept_event()
			unpause_game()
		return
	super(event)


## Back (Esc / B / stick gesture) on the pause menu resumes the game.
func request_back() -> void:
	if can_resume and menu_container.visible:
		unpause_game()


func _on_resume_pressed() -> void:
	unpause_game()


func _open(packed: PackedScene) -> void:
	can_resume = false
	await open_submenu(packed, menu_container)
	can_resume = true


func _on_quad_settings_pressed() -> void:
	_open(packed_quad_settings_menu)


func _on_help_pressed() -> void:
	_open(packed_help_page)


func _on_options_pressed() -> void:
	_open(packed_options_menu)


func _on_menu_pressed() -> void:
	can_resume = false
	var confirmed: bool = await UI.confirm("MENU_RETURN_CONFIRM", "MENU_RETURN_TO_MAIN", "UI_CANCEL", true)
	can_resume = true
	if confirmed:
		can_resume = false
		menu.emit()


func unpause_game() -> void:
	visible = false
	resumed.emit()
