extends PlayerState
# CROUCH

var _params := SkateGroundPhysics.Params.new()

func sm_enter(_msg: Dictionary) -> void:
	player_owner.is_crouching = true
	# Bajamos la cámara
	state_machine.camera_3d.position.y = -0.4
	# Activamos la geometría de agachado
	player_owner.toggle_crouch_geometry(true)
	player_owner.head_check.force_shapecast_update()

func sm_exit() -> void:
	player_owner.is_crouching = false
	# Restauramos la cámara
	state_machine.camera_3d.position.y = 0.0
	# Restauramos la geometría de pie
	player_owner.toggle_crouch_geometry(false)

func sm_physics_process(delta: float) -> void:
	# Sin piso (borde, labio): el aire lo maneja InAir
	if not player_owner.is_on_floor():
		state_machine.transition_to("InAir")
		return

	if _check_uncrouch():
		return

	# Lógica diferenciada: Skate vs Pie
	if player_owner.on_board:
		_process_skate_physics(delta)
	else:
		player_owner.velocity.y -= player_owner.GRAVITY * delta
		_process_foot_physics(delta)
		player_owner.move_and_slide()


func _process_foot_physics(delta: float) -> void:
	# Movimiento lento y controlado (tu lógica original)
	# Usamos un factor bajo (0.4) de WALK_SPEED
	var speed := player_owner.WALK_SPEED * 0.4 * player_owner.foot_speed_factor()
	var target_x := speed * player_owner.input_direction.x
	var target_z := speed * player_owner.input_direction.z

	player_owner.velocity.x = lerp(player_owner.velocity.x, target_x, player_owner.foot_friction(delta))
	player_owner.velocity.z = lerp(player_owner.velocity.z, target_z, player_owner.foot_friction(delta))


func _process_skate_physics(delta: float) -> void:
	# DOWNHILL MODE: sin push ni freno, steer limitado, cap alto. La pendiente empuja con toda la
	# gravedad y casi sin fricción: agachado siempre se baja, y subir no se penaliza (se llega
	# hasta donde alcance el impulso)
	_params.base_max = player_owner.SKATE_DOWNHILL_MAX_SPEED
	_params.accel = 0.0
	_params.brake = 0.0
	_params.friction = player_owner.SKATE_ROLL_FRICTION
	_params.friction_always = true
	_params.slope_friction = player_owner.SKATE_CROUCH_SLOPE_FRICTION
	_params.lateral_factor = player_owner.DOWNHILL_LATERAL_FACTOR
	_params.lateral_accel = player_owner.DOWNHILL_LATERAL_ACCEL
	_params.slope_gravity = player_owner.SKATE_CROUCH_SLOPE_GRAVITY
	_params.uphill_scale = 0.0

	var fall := player_owner.skate_physics.step(delta, _params)
	if fall["fell"]:
		state_machine.transition_to("Fallen", {"knockback": fall["knockback"]})

func sm_input(_event: InputEvent) -> void:
	if player_owner.action_just_pressed("mount"):
		player_owner.on_board = false
		player_owner.skate_pivot.visible = false
		return


func _return_to_prev_state() -> void:
	# Lógica de salida "inteligente"
	if player_owner.on_board:
		# Si estamos en skate, volvemos a SkateBoarding o SprintBoarding
		if player_owner.is_running:
			state_machine.transition_to("SkateBoardingSprint")
		else:
			state_machine.transition_to("SkateBoarding")
	else:
		# A pie: evaluamos si nos movemos
		if player_owner.input_direction.is_zero_approx():
			state_machine.transition_to("Idle")
		else:
			if player_owner.is_running:
				state_machine.transition_to("Sprint")
			else:
				state_machine.transition_to("Walk")


## Devuelve true si salió del estado (no seguir procesando este tick).
func _check_uncrouch() -> bool:
	if player_owner.head_check.is_colliding():
		return false

	if player_owner.action_pressed("crouch"):
		return false

	_return_to_prev_state()
	return true
