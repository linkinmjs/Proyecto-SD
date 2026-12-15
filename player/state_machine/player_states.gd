class_name PlayerState
extends StateSM

var player_owner : Player

func _ready() -> void:
	await owner.ready
	player_owner = owner.player as Player
	assert(player_owner != null, "La variable player no funciona, [PlayerState - func _ready] ")
	
	
