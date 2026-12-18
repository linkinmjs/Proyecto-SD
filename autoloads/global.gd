extends Node


var log_path := "user://output.log"

var startup := true
## Errors found by load_startup_settings(), shown and cleared by the main menu
var startup_errors: Array[String] = []


var config_dir := "user://config"


# También se guardan opciones cuando el editor inicia el nivel directamente.
func _ready() -> void:
	var dir := DirAccess.open("user://")
	if not dir.dir_exists(config_dir):
		var _discard := dir.make_dir(config_dir)


## Loads every settings file once per run. The boot sequence calls it before the studio card,
## so the window mode and volumes are right from the start; the main menu calls it too, for
## runs that open the menu directly. Errors wait in `startup_errors` for the menu to show.
func load_startup_settings() -> void:
	if not startup:
		return
	startup = false
	GameSettings.load_game_settings()
	var errors: Array[String] = [Graphics.load_graphics_settings(), Audio.load_audio_settings(),
			Controls.load_input_map(true)]
	for error in errors:
		if not error.is_empty():
			startup_errors.append(error)


func get_formatted_date_time() -> String:
	var date_time := Time.get_datetime_dict_from_system()
	var time := "[%04d-%02d-%02d %02d:%02d:%02d]" % [date_time["year"], date_time["month"], \
			date_time["day"], date_time["hour"], date_time["minute"], date_time["second"]]
	return time


## Shows an error inside the interface. `error` may be a translation key.
func show_error_popup(error: String) -> void:
	if error.is_empty():
		return
	await get_tree().process_frame
	UI.play("error")
	await UI.alert(error)


func log_error(err_code: int, message: String = "") -> void:
	# READ_WRITE keeps the previous errors but fails if the file does not exist yet
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(log_path) else FileAccess.WRITE
	var file := FileAccess.open(log_path, mode)
	if file == null:
		return
	file.seek_end()
	var _discard := file.store_line("%s ERROR %d: %s" % [get_formatted_date_time(), err_code, message])
	file = null
