@tool
class_name Arch
extends Block
## Puente en arco para bocetar niveles: se cruza de frente (+Z) a atrás (-Z), subiendo y bajando.
##
## La cara de arriba es un arco de círculo que nace en las dos puntas de la base y pasa por el medio
## de arriba de la caja. Si el alto pasa la mitad del largo, es medio círculo sobre dos patas rectas.
## Con `wall` es una bóveda de ese espesor y por abajo queda el paso libre; sin, es un montículo.
##
## No tiene marcas.

## Lo que mide como mucho cada tramo del arco: la pendiente cambia de a poco y se patina suave
const SEGMENT_LENGTH := 0.2
const MIN_SEGMENTS := 8
const MAX_SEGMENTS := 256

## Espesor del arco. Con 0 es macizo.
@export_range(0.0, 10.0, 0.01, "or_greater", "suffix:m") var wall := 0.0:
	set(value):
		wall = value
		_refresh()

## Pendiente en las puntas (sale de `size`)
@export_custom(PROPERTY_HINT_NONE, "suffix:°", PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY)
var slope_deg: float:
	get:
		return minf(90.0, rad_to_deg(2.0 * atan2(size.y, size.z * 0.5)))


## Radio del arco de arriba: el del círculo que pasa por las dos puntas de la base y por el medio
## de arriba. Si el alto pasa medio largo, ese círculo se saldría de la caja: es medio círculo de
## medio largo de radio y lo que falta de alto son las patas.
func radius() -> float:
	var half := size.z * 0.5
	return half if size.y >= half else (half * half + size.y * size.y) / (2.0 * size.y)


func _hidden_properties() -> Array[StringName]:
	return [&"face_right", &"face_left", &"face_back", &"face_front",
			&"edge_right", &"edge_left", &"edge_back", &"edge_front"]


func _cut_profiles() -> Array[PackedVector2Array]:
	var h := size * 0.5
	var outer := radius()
	var center := Vector2(0.0, h.y - outer - EDGE_INSET)
	# El arco abarca el doble de la pendiente de las puntas
	var segments := clampi(ceili(outer * deg_to_rad(2.0 * slope_deg) / SEGMENT_LENGTH), MIN_SEGMENTS, MAX_SEGMENTS)
	# Lo de arriba del arco. Pasadas las puntas sigue hacia afuera y abajo, para no rozar la caja.
	var above := _arc(center, outer, segments)
	above.insert(0, above[0] + Vector2(CUT_MARGIN, -CUT_MARGIN))
	above.append(above[-1] + Vector2(-CUT_MARGIN, -CUT_MARGIN))
	above.append(Vector2(above[-1].x, h.y + CUT_MARGIN))
	above.append(Vector2(above[0].x, h.y + CUT_MARGIN))
	var cuts: Array[PackedVector2Array] = [above]
	# El paso de abajo, si el arco de adentro llega a asomar sobre la base
	var inner := outer - wall
	if wall > 0.0 and center.y + inner > -h.y:
		var passage := _arc(center, inner, segments)
		passage.insert(0, Vector2(passage[0].x, -h.y - CUT_MARGIN))
		passage.append(Vector2(passage[-1].x, -h.y - CUT_MARGIN))
		cuts.append(passage)
	return cuts


## Un arco con ese centro y ese radio, de adelante hacia atrás. Nace en la base o, si el centro
## queda más arriba, a la altura del centro: debajo van las patas rectas.
func _arc(center: Vector2, arc_radius: float, segments: int) -> PackedVector2Array:
	# Arranca apenas por debajo de la base, para no terminar justo en ella (ver EDGE_INSET)
	var start := asin(clampf((-size.y * 0.5 - EDGE_INSET - center.y) / arc_radius, 0.0, 1.0))
	var points := PackedVector2Array()
	for i in segments + 1:
		var angle := lerpf(start, PI - start, float(i) / segments)
		points.append(center + Vector2(cos(angle), sin(angle)) * arc_radius)
	return points
