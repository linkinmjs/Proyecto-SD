class_name WorldBoard
extends RigidBody3D
## La patineta suelta en el mundo después de una caída.
##
## Pertenece al jugador que la perdió (`board_owner`): solo él la puede levantar con
## `interact`, y si no va a buscarla vuelve sola a los `auto_return_timeout` segundos
## (parpadea en los últimos `blink_start`).

@export var auto_return_timeout: float = 20.0
@export var blink_start: float = 5.0

## Lo asigna el jugador al soltarla (Player.spawn_world_board)
var board_owner: Player = null

var _elapsed: float = 0.0

@onready var interactable: Interactable = $Interactable
@onready var outline: Outline = $Outline


func _ready() -> void:
	add_to_group("world_board")
	interactable.filter = func(by: Node3D) -> bool: return by == board_owner
	interactable.interacted.connect(_on_interacted)


func _process(delta: float) -> void:
	_elapsed += delta
	var time_left := auto_return_timeout - _elapsed
	if time_left <= blink_start:
		outline.strength = 1.0 if fmod(time_left, 0.6) < 0.3 else 0.0
	if time_left <= 0.0:
		_return_to_owner()


## Cuánto falta para que vuelva sola.
func time_left() -> float:
	return maxf(auto_return_timeout - _elapsed, 0.0)


func _on_interacted(_by: Node3D) -> void:
	_return_to_owner()


func _return_to_owner() -> void:
	if is_instance_valid(board_owner):
		# El jugador la recupera y descarta este nodo
		board_owner.obtain_world_board()
	else:
		queue_free()
