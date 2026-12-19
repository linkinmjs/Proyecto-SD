class_name BlockProgress
extends RefCounted
## Estado compacto de una vuelta. Sólo lo avanza el anfitrión, incluso jugando solo.
## El número absoluto de bloque descarta mensajes tardíos de vueltas anteriores.

enum Kind {POOL, TRICKS, SENTRIES, CROSSING, CUSTOM}
const NAMES := ["BLOCK_POOL", "BLOCK_TRICKS", "BLOCK_SENTRIES", "BLOCK_CROSSING"]
const SKATE := 1
const DRONE := 2
const BOTH := SKATE | DRONE
const ALL := 0b111
const TARGET := 600
const SECONDS := 45.0
const HOOP_POINTS := 150
const SEAL_SECONDS := 1.25

var number := 0
var switches := 0
var collected := 0
var points := 0
var remaining := 0.0
var attempt := 0
var sealing := false
var seal_left := 0.0
var cubes: Array[PackedScene] = []
var preview := false
var card_total := 0


func next_room() -> BlockProgress:
	var next := BlockProgress.new()
	next.number = number + 1
	next.cubes = cubes
	next.preview = preview
	return next


func _index(n: int) -> int:
	if preview:
		return NAMES.size()
	return n % (NAMES.size() + cubes.size())


func kind() -> Kind:
	return mini(_index(number), Kind.CUSTOM) as Kind


func cube() -> PackedScene:
	return cubes[_index(number) - NAMES.size()]


func room_name(n: int) -> String:
	var index := _index(n)
	if index < NAMES.size():
		return NAMES[index]
	return cubes[index - NAMES.size()].resource_path.get_file().get_basename().capitalize()


func complete() -> bool:
	match kind():
		Kind.POOL:
			return switches == BOTH and collected == ALL
		Kind.TRICKS:
			return points >= TARGET
		Kind.SENTRIES:
			return collected == ALL
		Kind.CROSSING:
			return collected == 1
		Kind.CUSTOM:
			return count() == card_total and switches == 1
	return false


func count() -> int:
	var bits := collected
	var total := 0
	while bits > 0:
		bits &= bits - 1
		total += 1
	return total


## El primer truco dispara el reloj. Al expirar, el próximo empieza otro intento.
func award(trick: StringName, event: int) -> void:
	if kind() != Kind.TRICKS or complete() or event != attempt:
		return
	var value := 0
	match trick:
		&"ollie":
			value = 100
		&"big_air", &"kickflip", &"heelflip", &"pop_shove_it", &"tre_flip", &"fifty_fifty", &"boardslide", &"wallride":
			value = 200
		&"roll", &"front_flip", &"back_flip", &"yaw_spin", &"dive", &"split_s", &"immelmann", &"orbit", &"power_loop":
			value = 250
		_:
			return
	_score(value)


## Cada aro paga una sola vez por intento, aunque haya varios drones adentro.
func fly_through(index: int) -> void:
	if kind() != Kind.TRICKS or complete() or switches & (1 << index):
		return
	switches |= 1 << index
	_score(HOOP_POINTS)


func _score(value: int) -> void:
	if remaining <= 0.0:
		remaining = SECONDS
	points += value


## Devuelve true una sola vez cuando ya se puede sustituir la sala.
func tick(delta: float, everyone_inside: bool) -> bool:
	if sealing:
		seal_left -= delta
		return seal_left <= 0.0
	if complete() and everyone_inside:
		sealing = true
		seal_left = SEAL_SECONDS
	elif not complete() and remaining > 0.0:
		remaining = maxf(remaining - delta, 0.0)
		if remaining == 0.0:
			points = 0
			switches = 0
			attempt += 1
	return false


func snapshot() -> PackedInt32Array:
	return PackedInt32Array([number, switches, collected, points, attempt, int(sealing)])


func sync(data: PackedInt32Array, seconds: float) -> void:
	number = data[0]
	switches = data[1]
	collected = data[2]
	points = data[3]
	attempt = data[4]
	sealing = bool(data[5])
	remaining = seconds
