class_name CourseGate
extends RefCounted
## Objetivo en coordenadas del circuito. La cara de entrada mira hacia el +Z local.
## El tramo recorrido en el tick evita perder aros angostos a gran velocidad.

enum Kind {RING, PASS, LAND, GRIND, CROUCH, STOP, TOUCHDOWN}

## Los pies pueden quedar unos milímetros bajo el piso por el margen del
## cuerpo. Se conserva el tamaño físico para los reintentos en la plataforma.
const GROUND_TOLERANCE := 0.055

var kind: Kind
var frame: Transform3D
var half_size: Vector3
var hold := 0.0
var marker: MeshInstance3D
var caption: String


func _init(rule: Kind, center: Vector3, extents: Vector3, normal := Vector3.BACK) -> void:
	kind = rule
	var up := Vector3.FORWARD if absf(normal.y) > 0.99 else Vector3.UP
	frame = Transform3D(Basis.looking_at(-normal.normalized(), up), center)
	half_size = extents


func crossed(previous: Vector3, current: Vector3) -> bool:
	var a := frame.inverse() * previous
	var b := frame.inverse() * current
	if a.z <= 0.0 or b.z > 0.0:
		return false
	var hit := a.lerp(b, a.z / (a.z - b.z))
	if kind == Kind.RING:
		return Vector2(hit.x, hit.y).length_squared() <= half_size.x * half_size.x
	return absf(hit.x) <= half_size.x and absf(hit.y) <= half_size.y + GROUND_TOLERANCE


func contains(point: Vector3) -> bool:
	var local := (frame.inverse() * point).abs()
	return local.x <= half_size.x and local.y <= half_size.y + GROUND_TOLERANCE and local.z <= half_size.z


func reset() -> void:
	hold = 0.0


func held(condition: bool, delta: float) -> bool:
	hold = hold + delta if condition else 0.0
	return hold >= 0.35
