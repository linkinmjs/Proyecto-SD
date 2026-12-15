class_name Trick
extends RefCounted
## Un truco de skate o una maniobra del dron: cómo se llama y cuánto vale.
##
## Los catálogos viven con quien los hace: `SkateTricks` y `DroneManeuvers`.

var id: StringName
## Clave de traducción del nombre
var name_key: String
var points: int
## Para los que se sostienen (grind, wallride): puntos por segundo, además de `points`
var points_per_second: float


func _init(p_id: StringName, p_name_key: String, p_points: int, p_points_per_second := 0.0) -> void:
	id = p_id
	name_key = p_name_key
	points = p_points
	points_per_second = p_points_per_second
