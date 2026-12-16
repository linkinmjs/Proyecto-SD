@tool
class_name QuarterPipe
extends Block
## Quarter pipe para bocetar niveles: una transición curva que nace en el piso, al frente (+Z), y
## termina en un labio con una plataforma atrás.
##
## El alto y el largo salen de la caja: la curva ocupa lo que necesita para llegar al alto con
## `lip_angle_deg`, y lo que sobra de largo es la plataforma. La curva y la plataforma son siempre
## transición, como en HalfPipe.

## Inclinación de la curva en el labio (90 = vertical)
@export_range(20.0, 90.0, 1.0, "suffix:°") var lip_angle_deg := 80.0:
	set(value):
		lip_angle_deg = value
		_refresh()
## Segmentos de la curva: más = transición más suave
@export_range(4, 64, 1) var segments := 32:
	set(value):
		segments = value
		_refresh()


func _init() -> void:
	face_front = Surface.Type.VERT


func _hidden_properties() -> Array[StringName]:
	return [&"face_front", &"edge_right", &"edge_left"]


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super()
	if curve_length() > size.z:
		warnings.append("Le falta largo: con ese alto la curva ocupa %.2f m y la pieza tiene %.2f m, así que no llega al labio. Alargala, bajala o usá menos ángulo." % [curve_length(), size.z])
	return warnings


## Radio de la curva.
func radius() -> float:
	return size.y / (1.0 - cos(deg_to_rad(lip_angle_deg)))


## Cuánto del largo ocupa la curva, del pie al labio.
func curve_length() -> float:
	return radius() * sin(deg_to_rad(lip_angle_deg))


func _cut_profiles() -> Array[PackedVector2Array]:
	var h := size * 0.5
	var r := radius()
	var front := h.z + CUT_MARGIN
	var above := h.y + CUT_MARGIN
	var points := PackedVector2Array([Vector2(front, -h.y)])
	for i in segments + 1:
		var a := deg_to_rad(lip_angle_deg) * i / segments
		points.append(Vector2(h.z - r * sin(a), -h.y + r * (1.0 - cos(a))))
	points.append(Vector2(h.z - curve_length(), above))
	points.append(Vector2(front, above))
	return [points]


## La curva arranca horizontal y la plataforma lo es: las dos cuentan como la cara de frente.
func _front_from() -> float:
	return -0.01


func _edge_line(side: Side) -> PackedVector3Array:
	var line := super(side)
	if side == Side.FRONT:
		for i in line.size():
			line[i].z = size.z * 0.5 - curve_length()
	return line
