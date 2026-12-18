class_name SkateState
extends PlayerState
## Controles comunes al crucero y al sprint en tabla.


func sm_input(event: InputEvent) -> void:
	var pl := player_owner
	if event.is_action_pressed("mount"):
		pl.step_off_board()
	elif event.is_action_pressed("jump") and pl.is_on_floor() and not pl.ground_effects.stops_board():
		# Incluso un toque completo entre dos ticks alcanza para el ollie mínimo.
		pl.jump_velocity = pl.MIN_JUMP_VELOCITY
	elif event.is_action_released("jump") and pl.is_on_floor() and pl.jump_velocity > 0.0:
		pl.mark_jumped()
		state_machine.transition_to("InAir", {"doJump": true})
	elif event.is_action_pressed("debug_force_fall"):
		state_machine.transition_to("Fallen", {"knockback": pl.get_flat_forward()})
	elif event.is_action_pressed("crouch"):
		pl.jump_velocity = 0.0
		state_machine.transition_to("Crouch")
