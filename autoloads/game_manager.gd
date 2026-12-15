extends Node

signal player_fall_off


# Func used to shake camera
func fall_off_player() -> void:
	player_fall_off.emit()
