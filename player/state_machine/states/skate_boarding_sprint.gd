extends PlayerState
# SKATE BOARDING SPRINT

var _params := SkateGroundPhysics.Params.new()

func sm_enter(_msg: Dictionary) -> void:
	player_owner.on_board = true
	player_owner.skate_pivot.visible = true


func sm_process(_delta: float) -> void:
	if not player_owner.is_running:
		state_machine.transition_to("SkateBoarding")
		return

	if not player_owner.is_on_floor():
		state_machine.transition_to("InAir")
		return


func sm_input(_event: InputEvent) -> void:
	if player_owner.action_just_pressed("mount"):
		player_owner.on_board = false
		player_owner.skate_pivot.visible = false
		state_machine.transition_to("Sprint")
		return

	if player_owner.action_just_released("jump") and player_owner.is_on_floor() and player_owner.jump_velocity > 0.0:
		player_owner.mark_jumped()
		state_machine.transition_to("InAir", {"doJump": true})
		return

	if player_owner.action_just_pressed("debug_force_fall"):
		state_machine.transition_to("Fallen", {"knockback": player_owner.get_flat_forward()})

	if player_owner.action_just_pressed("crouch"):
		state_machine.transition_to("Crouch")

func sm_physics_process(delta: float) -> void:
	# Push completo, freno fuerte, menos control lateral, menos fricción; no se pushea en pendientes >20°
	var accel := player_owner.SKATE_PUSH_ACCEL
	_params.base_max = player_owner.SKATE_MAX_SPRINT_SPEED + player_owner._trick_boost
	_params.accel = accel
	_params.brake = player_owner.SKATE_PUSH_ACCEL * 1.2
	_params.friction = player_owner.SKATE_ROLL_FRICTION * 0.7
	_params.friction_always = false
	_params.lateral_factor = 0.8
	_params.lateral_accel = accel * 0.9
	_params.push_max_slope_deg = player_owner.SKATE_MAX_PUSH_SLOPE_DEG
	_params.use_slope_cap = true
	_params.flat_slope_accel = 0.0

	var fall := player_owner.skate_physics.step(delta, _params)
	if fall["fell"]:
		state_machine.transition_to("Fallen", {"knockback": fall["knockback"]})
