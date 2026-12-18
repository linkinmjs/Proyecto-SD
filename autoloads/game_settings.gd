extends Node


signal hud_config_updated
signal game_settings_updated

enum HudPreset {MINIMAL, STANDARD, FULL, CUSTOM}

const LANGUAGES: Array[String] = ["es", "en"]
const SKY_RANDOM := "random"
## Degrees the view turns for every pixel the mouse moves
const MOUSE_SENSITIVITY_MIN := 0.01
const MOUSE_SENSITIVITY_MAX := 0.3
const MOUSE_SENSITIVITY_DEFAULT := 0.08
const HUD_PRESETS := [
	{"crosshair": true, "horizon": true, "ladder": false, "speed": false, "altitude": false,
			"heading": false, "sticks": false, "rpm": false, "flight_mode": true,
			"side_tapes": false},
	{"crosshair": true, "horizon": true, "ladder": false, "speed": true, "altitude": true,
			"heading": true, "sticks": false, "rpm": false, "flight_mode": true,
			"side_tapes": true},
	{"crosshair": true, "horizon": true, "ladder": true, "speed": true, "altitude": true,
			"heading": true, "sticks": true, "rpm": true, "flight_mode": true,
			"side_tapes": true},
]

var game_settings_path := "%s/GameSettings.cfg" % [Global.config_dir]

var hud_config := {"fps": 10, "crosshair": true, "horizon": true, "ladder": true,
		"speed": true, "altitude": true, "heading": true, "sticks": true, "rpm": true,
		"flight_mode": true, "side_tapes": true, "horizon_mode": "camera"}

## `sky`: "random" or a SkyCatalog id.
var game_config := {"language": "", "nav_scheme": 0, "sky": SKY_RANDOM,
		"mouse_sensitivity": MOUSE_SENSITIVITY_DEFAULT, "camera_motion": 1.0, "rumble": 0.7}

## Last sky drawn by "random", so the next flight gets a different one
var _last_random_sky := ""


func _ready() -> void:
	# Apply the language as early as possible so the first screen is already translated
	load_game_settings()


func load_game_settings() -> void:
	var config := ConfigFile.new()
	var err := config.load(game_settings_path)
	if err == OK and config.has_section("game"):
		for key: String in game_config.keys():
			if config.has_section_key("game", key):
				game_config[key] = config.get_value("game", key)
	if not LANGUAGES.has(str(game_config["language"])):
		var system := OS.get_locale_language()
		game_config["language"] = system if LANGUAGES.has(system) else "es"
	apply_game_settings()


func save_game_settings() -> void:
	var config := ConfigFile.new()
	var err := config.load(game_settings_path)
	if err == OK or err == ERR_FILE_NOT_FOUND or err == ERR_PARSE_ERROR:
		for key: String in game_config.keys():
			config.set_value("game", key, game_config[key])
		var _discard := config.save(game_settings_path)
	else:
		Global.log_error(err, "Error while saving game settings.")
	game_settings_updated.emit()


func apply_game_settings() -> void:
	TranslationServer.set_locale(str(game_config["language"]))
	# StickNavigation is registered after this autoload: it reads the scheme itself
	# in its _ready, and later changes are pushed from here.
	var stick_navigation := get_node_or_null(^"/root/StickNavigation")
	if stick_navigation:
		stick_navigation.set(&"scheme", get_nav_scheme())


func get_nav_scheme() -> int:
	return clampi(int(game_config["nav_scheme"]), 0, 1)


func set_language(language: String) -> void:
	if not LANGUAGES.has(language):
		return
	game_config["language"] = language
	apply_game_settings()
	save_game_settings()


func set_nav_scheme(scheme: int) -> void:
	game_config["nav_scheme"] = scheme
	apply_game_settings()
	save_game_settings()


func get_mouse_sensitivity() -> float:
	var value: Variant = game_config["mouse_sensitivity"]
	if not (value is float or value is int):
		return MOUSE_SENSITIVITY_DEFAULT
	return clampf(value, MOUSE_SENSITIVITY_MIN, MOUSE_SENSITIVITY_MAX)


func set_mouse_sensitivity(sensitivity: float) -> void:
	game_config["mouse_sensitivity"] = clampf(sensitivity, MOUSE_SENSITIVITY_MIN,
			MOUSE_SENSITIVITY_MAX)
	save_game_settings()


func get_camera_motion() -> float:
	var value: Variant = game_config["camera_motion"]
	if not (value is float or value is int) or not is_finite(value):
		return 1.0
	return clampf(value, 0.0, 1.0)


func set_camera_motion(amount: float) -> void:
	game_config["camera_motion"] = clampf(amount, 0.0, 1.0)
	save_game_settings()


func get_rumble() -> float:
	var value: Variant = game_config["rumble"]
	if not (value is float or value is int) or not is_finite(value):
		return 0.7
	return clampf(value, 0.0, 1.0)


func set_rumble(amount: float) -> void:
	game_config["rumble"] = clampf(amount, 0.0, 1.0)
	save_game_settings()


## "random" or a SkyCatalog id; anything unknown counts as random.
func get_sky_choice() -> String:
	var choice := str(game_config["sky"])
	return choice if SkyCatalog.has_sky(choice) else SKY_RANDOM


func set_sky(choice: String) -> void:
	game_config["sky"] = choice if SkyCatalog.has_sky(choice) else SKY_RANDOM
	save_game_settings()


## The sky for the level being loaded. A random choice never repeats the previous draw.
func pick_sky() -> String:
	var choice := get_sky_choice()
	if choice != SKY_RANDOM:
		return choice
	var ids := SkyCatalog.get_ids()
	if ids.size() > 1 and ids.has(_last_random_sky):
		ids.remove_at(ids.find(_last_random_sky))
	_last_random_sky = ids[randi() % ids.size()]
	return _last_random_sky


func load_hud_config() -> void:
	var config := ConfigFile.new()
	var text := ""
	var err := config.load(game_settings_path)
	if err == OK:
		var hud_section := "hud_config"
		if config.has_section(hud_section):
			for key in config.get_section_keys(hud_section):
				var value: Variant = config.get_value(hud_section, key)
				if hud_config.has(key):
					if key == "fps" and (value is int or value is float):
						hud_config[key] = clampf(value, 5, 60) as int
					elif key == "horizon_mode" and value is String:
						hud_config[key] = "attitude" if value == "attitude" else "camera"
					elif value is bool:
						hud_config[key] = value
		return
	elif err == ERR_PARSE_ERROR:
		Global.log_error(err, "Parse error while loading HUD config.")
		text = "ERR_SETTINGS_PARSE"
	elif err == ERR_FILE_NOT_FOUND:
		# First run: no settings file yet, write the defaults silently
		save_hud_config()
		return
	else:
		Global.log_error(err, "Error while loading HUD config.")
		text = "ERR_SETTINGS_OPEN"
	Global.show_error_popup(text)


func save_hud_config() -> void:
	var config := ConfigFile.new()
	var err := config.load(game_settings_path)
	if err == OK or err == ERR_FILE_NOT_FOUND or err == ERR_PARSE_ERROR:
		for key: String in hud_config.keys():
			config.set_value("hud_config", key, hud_config[key])
		var _discard := config.save(game_settings_path)
		hud_config_updated.emit()
	else:
		Global.log_error(err, "Error while saving HUD config.")


func apply_hud_preset(preset: HudPreset) -> void:
	if preset < 0 or preset >= HUD_PRESETS.size():
		return
	var values: Dictionary = HUD_PRESETS[preset]
	for key: String in values:
		hud_config[key] = values[key]
	save_hud_config()


func get_hud_preset() -> HudPreset:
	for i in HUD_PRESETS.size():
		var values: Dictionary = HUD_PRESETS[i]
		var matches := true
		for key: String in values:
			if bool(hud_config[key]) != bool(values[key]):
				matches = false
				break
		if matches:
			return i as HudPreset
	return HudPreset.CUSTOM
