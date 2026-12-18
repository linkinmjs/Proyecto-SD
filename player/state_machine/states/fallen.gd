extends PlayerState
# Estado cuando el player se cayó del skate

func sm_ready() -> void:
	pass

func sm_enter(msg: Dictionary) -> void:
	var dir := Vector3.ZERO
	if msg.has("knockback"):
		var raw: Vector3 = msg["knockback"]
		if not raw.is_zero_approx():
			dir = raw

	# Soltar la tabla pasando la dirección para el spawn
	player_owner.fall_from_board(dir)

	# Pequeño knockback al jugador
	if not dir.is_zero_approx():
		player_owner.rotate.play()
		player_owner.velocity = dir * 5.0

func sm_input(event: InputEvent) -> void:
	# Estando caído, se "levanta"
	if player_owner.is_on_floor() and event.is_action_pressed("jump"):
		# Cuando se levanta, enderezamos al player y la tabla
		player_owner.reset_air_rotation()
		state_machine.transition_to("Idle")

func sm_physics_process(delta: float) -> void:
	# Se desliza un poco y frena
	player_owner.velocity.x = lerp(player_owner.velocity.x, 0.0, player_owner.fall_friction(delta))
	player_owner.velocity.z = lerp(player_owner.velocity.z, 0.0, player_owner.fall_friction(delta))
	# Si se cayó sin piso debajo (choque en el aire, rampa demasiado empinada para estar de pie), cae
	if not player_owner.is_on_floor():
		player_owner.velocity.y -= player_owner.GRAVITY * delta
	player_owner.move_and_slide()
