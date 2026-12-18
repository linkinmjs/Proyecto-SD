class_name PhotoRoll
extends RefCounted
## El rollo vive sólo en la misión actual. La galería lee únicamente salidas terminadas.
const DIRECTORY := "user://memorias"
const FREE_LIMIT := 4
var pending: Dictionary[String, PackedByteArray] = {}
var archive_dir := DIRECTORY
var saved := 0
var failed := false


func has_evidence() -> bool:
	for key in pending:
		if not key.begins_with("free"):
			return true
	return false


func slot(subject: String) -> String:
	if not subject.is_empty():
		return subject
	for i in FREE_LIMIT:
		var key := "free%d" % i
		if not pending.has(key):
			return key
	return ""


func expose(subject: String, picture: Image) -> bool:
	var key := slot(subject)
	if key.is_empty() or picture == null or picture.is_empty():
		return false
	var data := picture.save_jpg_to_buffer(0.93)
	if data.is_empty():
		return false
	pending[key] = data
	return true


func save(level_id: String) -> void:
	if pending.is_empty():
		return
	if DirAccess.make_dir_recursive_absolute(archive_dir) != OK:
		failed = true
		return
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	for key in pending:
		var file_name := "%s__%s__%s" % [stamp, level_id.validate_filename(), key.validate_filename()]
		var path := archive_dir.path_join(file_name + ".jpg")
		var copy := 1
		while FileAccess.file_exists(path):
			path = archive_dir.path_join("%s__%03d.jpg" % [file_name, copy])
			copy += 1
		# Un cierre inesperado no debe dejar una foto a medias en la galería.
		var temp := path + ".tmp"
		var stream := FileAccess.open(temp, FileAccess.WRITE)
		if stream == null:
			failed = true
			continue
		stream.store_buffer(pending[key])
		stream.flush()
		var ok := stream.get_error() == OK and stream.get_length() == pending[key].size()
		stream.close()
		if ok and DirAccess.rename_absolute(temp, path) == OK:
			saved += 1
		else:
			failed = true
			DirAccess.remove_absolute(temp)
	pending.clear()


static func files(folder := DIRECTORY) -> PackedStringArray:
	var entries := PackedStringArray()
	if DirAccess.dir_exists_absolute(folder):
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".jpg") and file.get_basename().split("__").size() >= 3:
				entries.append(file)
	entries.sort()
	entries.reverse()
	return entries
