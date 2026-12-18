@tool
class_name Ramp
extends Block
## Rampa recta para bocetar niveles: sube desde el frente (+Z) hacia atrás (-Z) y ocupa toda la
## caja, así que el ángulo sale del alto y el largo.
##
## La pendiente común responde según su ángulo (ver docs/pendientes.md). Sus marcas son las de
## Block; los bordes de los costados bajan con la pendiente.

## Ángulo de la pendiente (sale de `size`)
@export_custom(PROPERTY_HINT_NONE, "suffix:°", PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY)
var angle_deg: float:
	get:
		return rad_to_deg(atan2(size.y, size.z))


func _hidden_properties() -> Array[StringName]:
	return [&"edge_front"]


func _cut_profiles() -> Array[PackedVector2Array]:
	var h := size * 0.5
	var foot := Vector2(h.z - EDGE_INSET, -h.y)
	var top := Vector2(-h.z, h.y - EDGE_INSET)
	var overshoot := (top - foot).normalized() * CUT_MARGIN
	foot -= overshoot
	top += overshoot
	return [PackedVector2Array([foot, top, Vector2(top.x, top.y + CUT_MARGIN), Vector2(foot.x, top.y + CUT_MARGIN)])]


## La pendiente mira hacia adelante y hacia arriba: cualquier inclinación cuenta.
func _front_from() -> float:
	return 0.01


func _edge_line(side: Side) -> PackedVector3Array:
	var h := size * 0.5
	match side:
		Side.RIGHT:
			return [Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, -h.z)]
		Side.LEFT:
			return [Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, -h.z)]
		_:
			return super(side)
