class_name OrbitScan
extends RefCounted
## Cuánto se lleva orbitado alrededor de un punto: la "carga" con que el dron revisa algo.
##
## Solo hace la cuenta. El dueño le pasa en cada tick dónde está el dron respecto del centro y hacia
## dónde apunta su nariz. Suma el ángulo recorrido, así que quedarse quieto o ir y volver no carga, y
## salirse la descarga de a poco después de un momento.

## Coseno entre la nariz y el centro (en planta) desde el que cuenta como estar mirándolo
const MIN_FACING := 0.3
## Cuánto se puede salir sin perder nada (s), y cuánto pierde después (vueltas por segundo)
const GRACE := 1.0
const DECAY := 0.25

## Las vueltas que hay que dar
var turns := 2.0
var min_radius := 1.0
var max_radius := 9.0
## Cuánto más arriba o más abajo del centro se puede volar
var max_height := 8.0

## El ángulo recorrido en radianes. El signo es el sentido: dar la vuelta para el otro lado resta.
var _angle := 0.0
var _bearing := NAN
var _away := 0.0


## Avanza un tick. `offset` va del centro al dron. Devuelve si está en posición de orbitar.
func track(offset: Vector3, nose: Vector3, delta: float) -> bool:
	var flat := Vector2(offset.x, offset.z)
	var look := Vector2(nose.x, nose.z)
	var distance := flat.length()
	var orbiting := distance >= min_radius and distance <= max_radius and absf(offset.y) <= max_height \
			and look.length() > 0.05 and look.normalized().dot(-flat / distance) >= MIN_FACING
	if orbiting:
		_away = 0.0
		var bearing := flat.angle()
		if not is_nan(_bearing):
			_angle += angle_difference(_bearing, bearing)
		_bearing = bearing
	else:
		leave(delta)
	return orbiting


## El tick en que no hay ningún dron cerca.
func leave(delta: float) -> void:
	_bearing = NAN
	_away += delta
	if _away > GRACE:
		_angle = move_toward(_angle, 0.0, DECAY * TAU * delta)


func turns_done() -> float:
	return absf(_angle) / TAU


## De 0 a 1.
func progress() -> float:
	return clampf(turns_done() / turns, 0.0, 1.0) if turns > 0.0 else 1.0


func reset() -> void:
	_angle = 0.0
	_bearing = NAN
	_away = 0.0
