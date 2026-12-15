@tool
class_name HalfPipe
extends CSGPolygon3D
## Medio tubo paramétrico para testear transiciones y aire.
##
## El perfil se arma en el plano XY (se cruza de pared a pared por el eje X) y se
## extruye `width` metros hacia -Z. Todo el tubo (paredes, fondo plano y decks) queda
## FLAT_LIFT por encima del piso del nivel: así la superficie completa está en la capa
## "vert" (fricción de transición) y no hay z-fighting con el piso.
## Colocar el nodo con su origen a la altura del piso.

const BASE_DEPTH := 0.3   # cuánto se entierra la base bajo el piso
const FLAT_LIFT := 0.02   # altura del fondo plano sobre el piso del nivel

## Radio de la transición (la curva de cada pared)
@export_range(0.5, 10.0, 0.1, "suffix:m") var radius: float = 3.0:
	set(value):
		radius = value
		_rebuild()
## Ángulo de la pared en el labio (90 = vertical)
@export_range(10.0, 90.0, 1.0, "suffix:°") var transition_deg: float = 80.0:
	set(value):
		transition_deg = value
		_rebuild()
## Distancia entre el pie de una pared y el de la otra
@export_range(0.5, 30.0, 0.1, "suffix:m") var flat_length: float = 6.0:
	set(value):
		flat_length = value
		_rebuild()
## Plataforma plana arriba de cada pared
@export_range(0.2, 10.0, 0.1, "suffix:m") var deck_length: float = 2.0:
	set(value):
		deck_length = value
		_rebuild()
## Ancho del tubo (extrusión hacia -Z)
@export_range(1.0, 50.0, 0.5, "suffix:m") var width: float = 10.0:
	set(value):
		width = value
		_rebuild()
## Segmentos por curva: más = transición más suave
@export_range(2, 64, 1) var segments: int = 16:
	set(value):
		segments = value
		_rebuild()
## Texto del cartel (Label3D "Sign"); se ubica solo, sobre el labio y al medio del ancho
@export var sign_text: String = "HALF-PIPE":
	set(value):
		sign_text = value
		_rebuild()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	var half_flat := flat_length * 0.5
	var angle := deg_to_rad(transition_deg)
	var lip_height := radius * (1.0 - cos(angle))
	var outer_x := half_flat + radius * sin(angle) + deck_length

	var points := PackedVector2Array()
	points.append(Vector2(-outer_x, -BASE_DEPTH))
	points.append(Vector2(outer_x, -BASE_DEPTH))
	points.append(Vector2(outer_x, lip_height + FLAT_LIFT))
	# Pared derecha: del labio al pie (el pie es el extremo del fondo plano)
	for i in range(segments, -1, -1):
		points.append(_wall_point(half_flat, angle * float(i) / float(segments), 1.0))
	# Pared izquierda: del pie al labio
	for i in range(0, segments + 1):
		points.append(_wall_point(half_flat, angle * float(i) / float(segments), -1.0))
	points.append(Vector2(-outer_x, lip_height + FLAT_LIFT))

	polygon = points
	depth = width

	# Los setters corren antes de que existan los hijos al instanciar: el cartel puede no estar aún
	var sign := get_node_or_null("Sign") as Label3D
	if sign:
		sign.text = sign_text
		sign.position = Vector3(0.0, lip_height + 3.5, -width * 0.5)


func _wall_point(half_flat: float, a: float, side: float) -> Vector2:
	return Vector2(side * (half_flat + radius * sin(a)), FLAT_LIFT + radius * (1.0 - cos(a)))
