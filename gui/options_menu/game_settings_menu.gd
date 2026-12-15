extends MenuScreen


const LANGUAGE_NAMES: Array[String] = ["Español", "English"]

@onready var button_back := %ButtonBack as Button
@onready var tab_container := %TabContainer as TabContainer
@onready var language_options := %LanguageOptions as OptionButton
@onready var nav_options := %NavOptions as OptionButton
@onready var nav_help := %NavHelp as Label
@onready var sky_options := %SkyOptions as OptionButton
@onready var mouse_slider := %MouseSlider as HSlider
@onready var mouse_value := %MouseValue as Label


func _ready() -> void:
	initial_focus = language_options
	super()
	tab_container.set_tab_title(0, "GAME_TAB_GAMEPLAY")
	tab_container.set_tab_title(1, "GAME_TAB_HUD")

	for language_name in LANGUAGE_NAMES:
		language_options.add_item(language_name)
	language_options.select(maxi(GameSettings.LANGUAGES.find(str(GameSettings.game_config["language"])), 0))
	var _discard := language_options.item_selected.connect(_on_language_selected)

	nav_options.add_item("GAME_STICK_NAVIGATION_BETAFLIGHT")
	nav_options.add_item("GAME_STICK_NAVIGATION_YAW")
	nav_options.select(GameSettings.get_nav_scheme())
	_update_nav_help()
	_discard = nav_options.item_selected.connect(_on_nav_scheme_selected)

	# Item 0 is "random", then the catalog skies in order
	sky_options.add_item("GAME_SKY_RANDOM")
	for id in SkyCatalog.get_ids():
		sky_options.add_item(str(SkyCatalog.resolve(id)["label"]))
	sky_options.select(SkyCatalog.get_ids().find(GameSettings.get_sky_choice()) + 1)
	_discard = sky_options.item_selected.connect(_on_sky_selected)

	mouse_slider.min_value = GameSettings.MOUSE_SENSITIVITY_MIN
	mouse_slider.max_value = GameSettings.MOUSE_SENSITIVITY_MAX
	mouse_slider.step = 0.01
	mouse_slider.value = GameSettings.get_mouse_sensitivity()
	_update_mouse_value()
	_discard = mouse_slider.value_changed.connect(_on_mouse_sensitivity_changed)

	bind_back_button(button_back)


func _on_language_selected(idx: int) -> void:
	GameSettings.set_language(GameSettings.LANGUAGES[idx])


func _on_nav_scheme_selected(idx: int) -> void:
	GameSettings.set_nav_scheme(idx)
	_update_nav_help()


func _on_sky_selected(idx: int) -> void:
	GameSettings.set_sky(GameSettings.SKY_RANDOM if idx == 0 else SkyCatalog.get_ids()[idx - 1])


func _on_mouse_sensitivity_changed(value: float) -> void:
	_update_mouse_value()
	GameSettings.set_mouse_sensitivity(value)


func _update_mouse_value() -> void:
	mouse_value.text = "%.2f" % [mouse_slider.value]


func _update_nav_help() -> void:
	if GameSettings.get_nav_scheme() == StickNavigation.Scheme.YAW_SELECT:
		nav_help.text = "GAME_STICK_NAVIGATION_HELP_YAW"
	else:
		nav_help.text = "GAME_STICK_NAVIGATION_HELP_BETAFLIGHT"
