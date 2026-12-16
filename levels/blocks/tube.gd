@tool
class_name Tube
extends Block
## Cilindro o tubo para bocetar niveles: un poste, un caño, un anillo para que pase el dron.
##
## `size` es la caja que lo contiene y la sección es siempre un círculo. Parado, el ancho y el largo
## son el diámetro; acostado (`lying`) va de frente a atrás, y el diámetro son el ancho y el alto.
## Si se estira uno solo de los dos, el otro lo sigue.
##
## No tiene marcas. Dentro de otra pieza, con `operation` en Subtraction, le abre un hueco redondo.

## El lado más largo que puede tener el círculo: los tubos finos tienen menos lados que los anchos
const SIDE_LENGTH := 0.25
const MIN_SIDES := 16
const MAX_SIDES := 64

## Acostado: va de frente (+Z) a atrás (-Z). Si no, está parado.
@export var lying := false:
	set(value):
		if value != lying and is_node_ready():
			# El alto pasa a ser el largo y al revés, con la base donde estaba
			var old_height := size.y
			size = Vector3(size.x, size.z, size.y)
			position += basis.y.normalized() * (size.y - old_height) * 0.5
		lying = value
		_refresh()
## Espesor de la pared. Con 0, o si llega al centro, es macizo.
@export_range(0.0, 10.0, 0.01, "or_greater", "suffix:m") var wall := 0.0:
	set(value):
		wall = value
		_refresh()


## El eje a lo largo del tubo.
func axis() -> int:
	return Vector3.AXIS_Z if lying else Vector3.AXIS_Y


## Cuántos lados tiene el círculo, según el diámetro. Siempre múltiplo de 4: así queda una cara
## plana abajo, una arriba y una a cada costado (ver `_circle`).
func sides() -> int:
	return clampi(ceili(PI * size.x / SIDE_LENGTH / 4.0) * 4, MIN_SIDES, MAX_SIDES)


func _refresh() -> void:
	if is_node_ready():
		_keep_round()
	super()


## Si se estiró uno solo de los dos ejes de la sección, el otro lo sigue. Si no se sabe cuál fue,
## manda el ancho.
func _keep_round() -> void:
	var other := Vector3.AXIS_Y if lying else Vector3.AXIS_Z
	var fitted := size
	if fitted[other] != _built_size[other] and fitted.x == _built_size.x:
		fitted.x = fitted[other]
	else:
		fitted[other] = fitted.x
	if fitted != size:
		size = fitted


func _hidden_properties() -> Array[StringName]:
	return [&"face_right", &"face_left", &"face_back", &"face_front",
			&"edge_right", &"edge_left", &"edge_back", &"edge_front"]


func _cut_axis() -> int:
	return axis()


func _outline() -> PackedVector2Array:
	return _circle(size.x * 0.5)


func _cut_profiles() -> Array[PackedVector2Array]:
	var inside := size.x * 0.5 - wall
	if wall <= 0.0 or inside <= 0.0:
		return []
	return [_circle(inside)]


func _circle(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var count := sides()
	for i in count:
		# Corrido medio lado: las caras planas quedan en los cuatro lados y las puntas no tocan la
		# caja, que es justo del diámetro
		var angle := TAU * (i + 0.5) / count
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	return points
