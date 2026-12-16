class_name GroundEffects
extends RefCounted
## Lo que le hace al jugador el terreno que pisa: agua, pasto o escombros (ver Ground).
##
## A pie va más lento. En la patineta las ruedas se clavan: no se puede empujar, doblar ni saltar, la
## tabla pierde la velocidad que traía y, al llegar a paso de hombre, el jugador la guarda y sigue
## caminando. No la puede volver a sacar hasta salir. Cuánto frena cada uno está en Player.

## El punto que se consulta queda apenas sobre los pies: así, lo que está a ras de la capa (una
## piedra en el agua) ya es piso seco
const FEET_OFFSET := 0.02
## Al aterrizar, el cuerpo se hunde en el piso por un instante: hasta 11 cm cayendo de 8 m. El piso de
## verdad se busca desde esta altura, porque si no los pies quedarían abajo de la capa.
const SINK := 0.3
## Qué parte de la velocidad se siente como golpe al clavarse
const JOLT := 0.5

## El terreno bajo los pies. En el aire queda el último pisado: saltar adentro del agua no puede ser
## una forma de cruzarla más rápido.
var current := Ground.Type.NONE
var player: Player


func _init(p: Player) -> void:
	player = p


## Un tick, antes que los estados.
func update() -> void:
	if player.grinding or player.wallride_active:
		current = Ground.Type.NONE
		return
	if not player.is_on_floor():
		return
	var was_stuck := stops_board()
	current = touched()
	if not (player.on_board and stops_board()):
		return
	var speed := player.get_ground_speed()
	if speed <= player.WALK_SPEED * foot_speed():
		player.step_off_board()
	elif not was_stuck:
		player.landing_feedback(speed * JOLT)
		player.skate_kick_landing()


## El terreno que tocan los pies, también en el aire.
func touched() -> Ground.Type:
	return Ground.at(player.get_world_3d(), _floor_point() + Vector3.UP * FEET_OFFSET)


## Dónde están los pies o, si el cuerpo se hundió, el piso que tienen encima.
func _floor_point() -> Vector3:
	var feet := player.global_position
	var query := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * SINK, feet, player.collision_mask)
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return feet if hit.is_empty() else hit.position


## El pozo no cuenta: el que lo toca ya se cayó (ver PlayerLimits).
func stops_board() -> bool:
	return current != Ground.Type.NONE and current != Ground.Type.PIT


## Qué fracción de la velocidad a pie queda.
func foot_speed() -> float:
	match current:
		Ground.Type.WATER:
			return player.WATER_FOOT_SPEED
		Ground.Type.GRASS:
			return player.GRASS_FOOT_SPEED
		Ground.Type.RUBBLE:
			return player.RUBBLE_FOOT_SPEED
	return 1.0


## Cuánto frena a la patineta, en m/s².
func brake() -> float:
	match current:
		Ground.Type.WATER:
			return player.WATER_BRAKE
		Ground.Type.GRASS:
			return player.GRASS_BRAKE
		Ground.Type.RUBBLE:
			return player.RUBBLE_BRAKE
	return 0.0
