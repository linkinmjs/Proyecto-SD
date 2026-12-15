extends PlayerState
#IDLE

func sm_ready() -> void:
	pass

func sm_process(delta: float) -> void:
	if !player_owner.input_direction.is_zero_approx():
		if player_owner.on_board:
			if !player_owner.has_board_equipped:
				return
			state_machine.transition_to("SkateBoarding")
		else:
			state_machine.transition_to("Walk")
	elif !player_owner.is_on_floor():
		state_machine.transition_to("InAir")


func sm_physics_process(delta: float) -> void:
	player_owner.velocity = lerp(player_owner.velocity, Vector3.ZERO, player_owner.foot_friction(delta))
	player_owner.move_and_slide()

func sm_input(event: InputEvent) -> void:
	if event.is_action_pressed("jump"):
		if not player_owner.on_board and player_owner.is_on_floor():
			player_owner.mark_jumped()
			state_machine.transition_to("InAir", {
				"doJump": true,
				"jump_force": player_owner.FOOT_JUMP_FORCE
			})
			return
	
	if player_owner.action_just_pressed("mount"):
		if not player_owner.has_board_equipped:
			return
		state_machine.transition_to("SkateBoarding")
	
	if player_owner.action_just_pressed("crouch"):
		state_machine.transition_to("Crouch")
			
func sm_enter(msg: Dictionary) -> void:
	player_owner.stop_rolling_sound()
