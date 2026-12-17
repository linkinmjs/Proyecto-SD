class_name TrickFeed
extends Node
## La línea de los últimos trucos, para mostrar qué se hizo. No sabe de skate ni de vuelo: quien
## reconoce los trucos (`SkateTrickDetector`, `ManeuverDetector`) se los pasa y le avisa si hubo
## una caída o un choque.
##
## No vale nada: es solo informativa. Si pasan `window` segundos sin otro truco se vacía sola, y
## una caída, un choque o volver al punto de aparición la vacían de golpe (`clear`).

## Se sumó un truco a la línea
signal trick_added(entry: Entry)
## La línea quedó vacía, sola o con `clear`
signal cleared


## Un truco dentro de la línea.
class Entry:
	var trick: Trick
	## Cuánto se sostuvo (grind, wallride)
	var seconds := 0.0


## Segundos sin trucos hasta que la línea se vacía sola
@export_range(0.5, 10.0, 0.1, "suffix:s") var window := 2.5

var entries: Array[Entry] = []
var time_left := 0.0


func _physics_process(delta: float) -> void:
	if entries.is_empty():
		return
	time_left -= delta
	if time_left <= 0.0:
		clear()


## Suma un truco. Devuelve su entrada, para alargarla con `sustain` si se sostiene.
func add(trick: Trick) -> Entry:
	var entry := Entry.new()
	entry.trick = trick
	entries.append(entry)
	time_left = window
	trick_added.emit(entry)
	return entry


## Alarga un truco que se sostiene: cuenta sus segundos y mantiene abierta la línea.
func sustain(entry: Entry, delta: float) -> void:
	if entry in entries:
		entry.seconds += delta
		time_left = window


## Vacía la línea (caída, choque, vuelta al punto de aparición).
func clear() -> void:
	if entries.is_empty():
		return
	entries.clear()
	time_left = 0.0
	cleared.emit()


func is_open() -> bool:
	return not entries.is_empty()
