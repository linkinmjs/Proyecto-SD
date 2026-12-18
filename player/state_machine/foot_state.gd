class_name FootState
extends PlayerState
## Idle, Walk y Sprint comparten los controles y la misma respuesta al contacto.


func sm_enter(_msg: Dictionary) -> void:
	player_owner.stop_rolling_sound()


func sm_process(_delta: float) -> void:
	var pl := player_owner
	if not pl.is_on_floor():
		state_machine.transition_to("InAir")
		return
	var next := "Idle" if pl.input_direction.is_zero_approx() else ("Sprint" if pl.is_running else "Walk")
	if next != name:
		state_machine.transition_to(next)


func sm_input(event: InputEvent) -> void:
	var pl := player_owner
	if event.is_action_pressed("jump"):
		jump()
	elif event.is_action_pressed("crouch"):
		state_machine.transition_to("Crouch")
	elif event.is_action_pressed("mount") and pl.can_mount():
		state_machine.transition_to("SkateBoardingSprint" if pl.is_running else "SkateBoarding")


func jump() -> void:
	if player_owner.is_on_floor():
		player_owner.mark_jumped()
		state_machine.transition_to("InAir", {"doJump": true, "jump_force": player_owner.FOOT_JUMP_FORCE})
