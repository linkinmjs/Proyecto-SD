class_name GrindBalance
extends RefCounted
## Minijuego de equilibrio del grind: un péndulo invertido. Cuanto más lejos del centro, más
## rápido se va hacia ese lado, y con el tiempo se vuelve más inestable. El jugador empuja para
## el otro lado con A y D; si `value` llega a -1 o 1, se cae.
##
## Los valores se ajustan en Player (GRIND_BALANCE_*) y en el panel de debug.

## A los cuántos segundos `get_difficulty()` llega a 1 (solo para el medidor)
const DIFFICULTY_FULL_TIME := 10.0
## El vaivén crece hasta el doble en este tiempo
const WOBBLE_GROW_TIME := 5.0

## -1 = se cae a la izquierda, 0 = centrado, 1 = se cae a la derecha
var value := 0.0
var time := 0.0
var _speed := 0.0
var _phase_a := 0.0
var _phase_b := 0.0
var _player: Player


func _init(player: Player) -> void:
	_player = player


## `offset`: qué tan descentrado cayó sobre el riel (-1 a 1).
func start(offset: float) -> void:
	value = clampf(offset, -1.0, 1.0) * _player.GRIND_BALANCE_START_OFFSET
	time = 0.0
	_speed = 0.0
	_phase_a = randf() * TAU
	_phase_b = randf() * TAU


## Un tick. `input`: -1 izquierda, 1 derecha. Devuelve false si perdió el equilibrio.
func step(delta: float, input: float) -> bool:
	time += delta
	var instability := _player.GRIND_BALANCE_INSTABILITY + _player.GRIND_BALANCE_GROWTH * time
	# Vaivén suave e impredecible: sin esto, centrado se quedaría quieto
	var wobble := (0.6 * sin(2.1 * time + _phase_a) + 0.4 * sin(3.7 * time + _phase_b)) \
			* _player.GRIND_BALANCE_WOBBLE * (1.0 + minf(time / WOBBLE_GROW_TIME, 1.0))
	_speed += (instability * value + _player.GRIND_BALANCE_CONTROL * input + wobble
			- _player.GRIND_BALANCE_DAMPING * _speed) * delta
	value += _speed * delta
	if absf(value) < 1.0:
		return true
	value = signf(value)
	_speed = 0.0
	return false


## 0 al empezar, 1 cuando ya es muy difícil.
func get_difficulty() -> float:
	return clampf(time / DIFFICULTY_FULL_TIME, 0.0, 1.0)
