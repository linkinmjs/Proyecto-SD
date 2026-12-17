class_name Cooldown
extends RefCounted
## Una cuenta regresiva: cuánto falta para volver a tener algo (la piedra, el dron roto, la
## patineta perdida). El dueño la hace correr con `tick()`.

## Cuánto dura entera, en segundos. 0 si nunca arrancó.
var seconds := 0.0
var time_left := 0.0


func start(duration: float) -> void:
	seconds = maxf(duration, 0.0)
	time_left = seconds


func stop() -> void:
	time_left = 0.0


## Avanza. Devuelve true solo en el tick en que termina.
func tick(delta: float) -> bool:
	if time_left <= 0.0:
		return false
	time_left = maxf(time_left - delta, 0.0)
	return time_left <= 0.0


func is_running() -> bool:
	return time_left > 0.0


## Cuánto va, de 0 (recién arranca) a 1 (terminó o no está corriendo).
func progress() -> float:
	return 1.0 - time_left / seconds if seconds > 0.0 else 1.0
