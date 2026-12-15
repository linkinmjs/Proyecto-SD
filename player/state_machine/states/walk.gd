extends PlayerState
#WALK

func sm_ready() -> void:
	pass

func sm_process(delta: float) -> void:
	if player_owner.input_direction.is_zero_approx():
		state_machine.transition_to("Idle")
	elif !player_owner.is_on_floor():
		state_machine.transition_to("InAir")
	elif player_owner.is_running:
		state_machine.transition_to("Sprint")

func sm_physics_process(delta: float) -> void:
	var speed := player_owner.WALK_SPEED * player_owner.foot_slope_factor()
	player_owner.velocity.x = lerp(player_owner.velocity.x, speed * player_owner.input_direction.x, player_owner.foot_friction(delta))
	player_owner.velocity.z = lerp(player_owner.velocity.z, speed * player_owner.input_direction.z, player_owner.foot_friction(delta))
	player_owner.move_and_slide()

func sm_input(event: InputEvent) -> void:
	# A PIE: salto al PRESIONAR
	if event.is_action_pressed("jump"):
		if not player_owner.on_board and player_owner.is_on_floor():
			player_owner.mark_jumped()
			state_machine.transition_to("InAir", {
				"doJump": true,
				"jump_force": player_owner.FOOT_JUMP_FORCE
			})
			return

	if player_owner.action_just_pressed("crouch"):
		state_machine.transition_to("Crouch")
	elif player_owner.action_just_pressed("mount"):
		if not player_owner.has_board_equipped:
			return
		state_machine.transition_to("SkateBoarding")

func sm_enter(msg: Dictionary) -> void:
	player_owner.stop_rolling_sound()
