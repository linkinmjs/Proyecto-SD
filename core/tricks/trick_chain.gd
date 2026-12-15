class_name TrickChain
extends Node
## Acumulador y encadenador de puntos. No sabe de skate ni de vuelo: quien reconoce los trucos
## (`SkateTrickDetector`, `ManeuverDetector`) se los pasa y le avisa cuándo se cortó.
##
## Una cadena vale la suma de sus trucos por la cantidad de trucos. Mientras está abierta los
## puntos están en juego: si pasan `window` segundos sin otro truco se cobran (`bank`), y si
## hay una caída o un choque se pierden (`drop`). Repetir un truco en la misma cadena rinde
## cada vez menos (REPEAT_FACTORS).

## Se sumó un truco a la cadena
signal trick_added(entry: Entry)
## La cadena se cobró: puntos ganados y cuántos trucos tenía
signal banked(points: int, count: int)
## La cadena se perdió: puntos que estaban en juego y cuántos trucos tenía
signal lost(points: int, count: int)

## Cuánto vale un truco la 1.ª, 2.ª, 3.ª... vez que aparece en la cadena
const REPEAT_FACTORS: Array[float] = [1.0, 0.75, 0.5, 0.25, 0.1]


## Un truco dentro de la cadena.
class Entry:
	var trick: Trick
	## Cuánto se sostuvo (grind, wallride)
	var seconds := 0.0
	var factor := 1.0

	func get_points() -> int:
		return roundi((trick.points + trick.points_per_second * seconds) * factor)


## Segundos sin trucos hasta que la cadena se cobra
@export_range(0.5, 10.0, 0.1, "suffix:s") var window := 2.0

var entries: Array[Entry] = []
## Con esto en true el tiempo no corre (en el aire, a mitad de una maniobra)
var held := false
var time_left := 0.0
## Puntos cobrados desde que empezó la partida
var total := 0
var best := 0


func _physics_process(delta: float) -> void:
	if held or entries.is_empty():
		return
	time_left -= delta
	if time_left <= 0.0:
		bank()


## Suma un truco. Devuelve su entrada, para alargarla con `sustain` si se sostiene.
func add(trick: Trick) -> Entry:
	var entry := Entry.new()
	entry.trick = trick
	var repeats := 0
	for other in entries:
		if other.trick.id == trick.id:
			repeats += 1
	entry.factor = REPEAT_FACTORS[mini(repeats, REPEAT_FACTORS.size() - 1)]
	entries.append(entry)
	time_left = window
	trick_added.emit(entry)
	return entry


## Alarga un truco que se sostiene: suma puntos y mantiene abierta la cadena.
func sustain(entry: Entry, delta: float) -> void:
	if entry in entries:
		entry.seconds += delta
		time_left = window


func is_open() -> bool:
	return not entries.is_empty()


func get_base_points() -> int:
	var sum := 0
	for entry in entries:
		sum += entry.get_points()
	return sum


func get_multiplier() -> int:
	return entries.size()


func get_points() -> int:
	return get_base_points() * get_multiplier()


## Cobra la cadena: los puntos pasan al total.
func bank() -> void:
	if entries.is_empty():
		return
	var points := get_points()
	var count := entries.size()
	entries.clear()
	total += points
	best = maxi(best, points)
	banked.emit(points, count)


## Pierde la cadena (caída, choque).
func drop() -> void:
	if entries.is_empty():
		return
	var points := get_points()
	var count := entries.size()
	entries.clear()
	lost.emit(points, count)
