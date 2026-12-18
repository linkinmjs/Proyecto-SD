extends MenuScreen
## Level select: one entry per level of `LevelCatalog`, in its order. A level shows up here by
## itself as soon as its scene exists. A locked one is listed, but disabled.


@onready var preview := $Preview as ChapterPreview
@onready var level_list := %LevelList as VBoxContainer
@onready var button_back := %ButtonBack as Button

## Level id → its button, in the order of the list
var _buttons := {}


func _ready() -> void:
	_build_list()
	initial_focus = _pick_initial_focus()
	if initial_focus != button_back:
		preview.show_level(_buttons.find_key(initial_focus))
	super()
	bind_back_button(button_back)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_texts()


## The button of a level, or null when it is not in the list.
func get_level_button(id: String) -> Button:
	return _buttons.get(id) as Button


func _build_list() -> void:
	for id in LevelCatalog.get_ids():
		var button := Button.new()
		button.theme_type_variation = &"MenuItemButton"
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# The catalog already gives the title in the current language
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.disabled = not LevelCatalog.is_unlocked(id)
		var _discard := button.pressed.connect(_on_level_pressed.bind(id))
		_discard = button.focus_entered.connect(preview.show_level.bind(id))
		_discard = button.mouse_entered.connect(preview.show_level.bind(id))
		level_list.add_child(button)
		_buttons[id] = button
	_update_texts()


func _update_texts() -> void:
	for id: String in _buttons:
		var button := _buttons[id] as Button
		var title := LevelCatalog.get_title(id)
		button.text = tr("LEVELS_LOCKED") % title if button.disabled else title


## The last level played, or else the first one that can be played.
func _pick_initial_focus() -> Control:
	var last := get_level_button(LevelCatalog.last_played)
	if last and not last.disabled:
		return last
	for id: String in _buttons:
		var button := _buttons[id] as Button
		if not button.disabled:
			return button
	return button_back


func _on_level_pressed(id: String) -> void:
	if SceneTransition.is_busy():
		return
	LevelCatalog.last_played = id
	SceneTransition.change_scene(LevelCatalog.get_scene_path(id), true)
