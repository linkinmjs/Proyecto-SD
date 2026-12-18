extends FootState


func sm_physics_process(delta: float) -> void:
	player_owner.walk_step(player_owner.WALK_SPEED, delta)
