extends SkateState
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


func sm_physics_process(delta: float) -> void:
	# Push completo, freno fuerte, menos control lateral, menos fricción
	var accel := player_owner.SKATE_PUSH_ACCEL
	_params.base_max = player_owner.SKATE_MAX_SPRINT_SPEED + player_owner._trick_boost
	_params.accel = accel
	_params.brake = player_owner.SKATE_PUSH_ACCEL * 1.2
	_params.friction = player_owner.SKATE_ROLL_FRICTION * 0.7
	_params.friction_always = false
	_params.turn_factor = 0.85
	_params.slope_gravity = player_owner.SKATE_STAND_SLOPE_GRAVITY

	var fall := player_owner.skate_physics.step(delta, _params)
	if fall["fell"]:
		state_machine.transition_to("Fallen", {"knockback": fall["knockback"]})
