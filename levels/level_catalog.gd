class_name LevelCatalog
extends RefCounted
## Los niveles que se pueden jugar, para el selector del menú.
##
## Un nivel es cualquier escena `res://levels/<id>/<id>.tscn`: aparece solo, sin registrarlo en
## ningún lado. Las carpetas que no son niveles (`template/`, `blocks/`, `props/`, `skies/`)
## quedan afuera porque ninguna tiene una escena con su mismo nombre.
##
## El nombre que se muestra es la clave `LEVEL_<ID>` de `translations.csv`, si existe. Si no,
## `level_3` es «Nivel 3» y cualquier otro, el de la carpeta en limpio: un nivel recién creado ya se
## ve bien sin tocar las traducciones.


const LEVELS_DIR := "res://levels/"
## Va siempre al final de la lista
const SANDBOX_ID := "sandbox"
const NUMBERED_PREFIX := "level_"
## El barrio conserva la ruta original para las escenas y herramientas ya existentes.
const CHAPTERS := ["chapter_1", "chapter_2", "chapter_3", "level_1"]

## El último nivel que se abrió desde el selector en esta sesión ("" si todavía ninguno)
static var last_played := ""


## Los ids de todos los niveles, en orden natural y con el sandbox al final.
static func get_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	# list_directory también anda en el juego exportado, donde las escenas quedan como .remap
	for entry in ResourceLoader.list_directory(LEVELS_DIR):
		if not entry.ends_with("/"):
			continue
		var id := entry.trim_suffix("/")
		if ResourceLoader.list_directory(LEVELS_DIR + entry).has(id + ".tscn"):
			var _discard := ids.append(id)
	var ordered := sort_ids(ids)
	var chapters := PackedStringArray()
	for chapter: String in CHAPTERS:
		var index := ordered.find(chapter)
		if index >= 0:
			chapters.append(chapter)
			ordered.remove_at(index)
	chapters.append_array(ordered)
	return chapters


static func next_chapter(path: String) -> String:
	var index := CHAPTERS.find(path.get_file().get_basename())
	if index < 0 or index + 1 >= CHAPTERS.size() or path != get_scene_path(CHAPTERS[index]):
		return ""
	return CHAPTERS[index + 1]


## Orden natural (`level_2` antes que `level_10`), sin mirar mayúsculas, y el sandbox al final.
static func sort_ids(ids: PackedStringArray) -> PackedStringArray:
	var list: Array[String] = []
	list.assign(ids)
	list.sort_custom(func(a: String, b: String) -> bool:
		if (a == SANDBOX_ID) != (b == SANDBOX_ID):
			return b == SANDBOX_ID
		return a.naturalnocasecmp_to(b) < 0)
	return PackedStringArray(list)


static func get_scene_path(id: String) -> String:
	return "%s%s/%s.tscn" % [LEVELS_DIR, id, id]


## El nombre del nivel en el idioma actual.
static func get_title(id: String) -> String:
	var key := "LEVEL_" + id.to_upper()
	var text := String(TranslationServer.translate(key))
	if text != key:
		return text
	var number := id.trim_prefix(NUMBERED_PREFIX)
	if number != id and number.is_valid_int():
		return String(TranslationServer.translate("LEVELS_NUMBERED")) % number
	return name_from_folder(id)


## El nombre de la carpeta en limpio: «azotea_norte» → «Azotea norte».
static func name_from_folder(id: String) -> String:
	var text := " ".join(id.replace("-", " ").replace("_", " ").split(" ", false))
	return text.left(1).to_upper() + text.substr(1)


## Hoy están todos destrabados. Cuando se defina cómo se destraba un nivel (por ejemplo, por
## logros), se decide acá y en ningún otro lado.
static func is_unlocked(_id: String) -> bool:
	return true
