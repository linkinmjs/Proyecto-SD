class_name Threats
extends RefCounted
## Quién tiene en la mira a este jugador. Cada enemigo avisa en cada tick mientras lo ve; el que deja
## de avisar se olvida solo. Lo muestra AlertHud.

## Más que un tick de física, para que un aviso no parpadee
const MEMORY := 0.1


class Threat:
	## Clave de traducción de lo que se muestra
	var key: StringName
	## De 0 (recién lo vio) a 1 (ya está)
	var level: float
	var age := 0.0


var _by_source: Dictionary[int, Threat] = {}


func report(source: Object, key: StringName, level: float) -> void:
	var threat := Threat.new()
	threat.key = key
	threat.level = level
	_by_source[source.get_instance_id()] = threat


func tick(delta: float) -> void:
	for id: int in _by_source.keys():
		_by_source[id].age += delta
		if _by_source[id].age > MEMORY:
			var _existed := _by_source.erase(id)


func clear() -> void:
	_by_source.clear()


## La más cerca de concretarse, o null.
func worst() -> Threat:
	var found: Threat = null
	for threat: Threat in _by_source.values():
		if found == null or threat.level > found.level:
			found = threat
	return found
