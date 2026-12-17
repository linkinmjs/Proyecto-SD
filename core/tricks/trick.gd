class_name Trick
extends RefCounted
## Un truco de skate o una maniobra del dron: cómo se llama.
##
## Los catálogos viven con quien los hace: `SkateTricks` y `DroneManeuvers`.

var id: StringName
## Clave de traducción del nombre
var name_key: String


func _init(p_id: StringName, p_name_key: String) -> void:
	id = p_id
	name_key = p_name_key
