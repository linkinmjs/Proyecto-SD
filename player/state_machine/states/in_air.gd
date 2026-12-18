extends PlayerState
# INAIR

var trick_tween: Tween = null

# Tiempo tras un salto en el que no se evalúa el aterrizaje: al saltar desde una pared el
# cuerpo sigue en contacto un instante y se leería como "aterrizó". Va en segundos para no
# depender del tick de física; a 60 Hz equivale a los 3 ticks que tenía antes.
const TAKEOFF_GRACE_TIME := 0.045
var _takeoff_grace: float = 0.0
var _brace_left := 0.0

func sm_enter(msg: Dictionary) -> void:
	player_owner.stop_rolling_sound()
	_brace_left = 0.0
	_takeoff_grace = TAKEOFF_GRACE_TIME if (msg.has("doJump") or msg.has("takeoff")) else 0.0
	# Estado "limpio" al entrar
	# (si venís de un bug o transición rara, esto evita flags pegados)
	if player_owner.player_is_tricking and (trick_tween == null):
		player_owner.player_is_tricking = false

	# Aplicar salto (skate: cargado / a pie: fijo)
	if msg.has("doJump"):
		if player_owner.on_board:
			# SALTO CARGADO (skate)
			var jump_force: float = clampf(
				player_owner.jump_velocity,
				player_owner.MIN_JUMP_VELOCITY,
				player_owner.MAX_JUMP_VELOCITY
			)

			player_owner.jump_velocity = 0.0
			player_owner.apply_jump(jump_force)
			player_owner.skate_kick_takeoff()
		else:
			# SALTO FIJO (a pie)
			var fixed_force: float = float(msg.get("jump_force", player_owner.FOOT_JUMP_FORCE))
			player_owner.apply_jump(fixed_force)
		
		if player_owner.on_board:
			player_owner.skating_jump_start.play()


func sm_process(_delta: float) -> void:
	if _takeoff_grace > 0.0 or not player_owner.is_on_floor():
		return

	# Si aterriza con truco todavía en curso => caída
	var trick_in_progress: bool = (
		player_owner.on_board
		and (
			player_owner.player_is_tricking
			or (trick_tween != null and trick_tween.is_valid() and trick_tween.is_running())
		)
	)

	if trick_in_progress and player_owner.debug_disable_falls:
		# Debug: aterrizaje limpio aunque el truco no haya terminado
		_cancel_trick()
		player_owner.reset_skate_pose()
	elif trick_in_progress:
		# Cortamos el tween para que no siga "peleando" en Fallen
		_cancel_trick()

		var vel := player_owner.velocity
		var horiz := Vector3(vel.x, 0.0, vel.z)
		var knock_dir := horiz.normalized() if horiz.length() > 0.1 else -player_owner.get_floor_normal()
		state_machine.transition_to("Fallen", {"knockback": knock_dir})
		return

	# Aterrizaje limpio
	player_owner.straighten_after_landing()

	# Volver a un estado coherente según si estaba en skate o a pie
	if player_owner.on_board:
		player_owner.skate_kick_landing()
	# Si sigue apretando agacharse (p. ej. salió agachado de un borde), vuelve agachado
	if player_owner.action_pressed("crouch"):
		state_machine.transition_to("Crouch")
	elif player_owner.on_board:
		if player_owner.is_running:
			state_machine.transition_to("SkateBoardingSprint")
		else:
			state_machine.transition_to("SkateBoarding")
	else:
		if player_owner.input_direction.is_zero_approx():
			state_machine.transition_to("Idle")
		elif player_owner.is_running:
			state_machine.transition_to("Sprint")
		else:
			state_machine.transition_to("Walk")


func sm_physics_process(delta: float) -> void:
	_takeoff_grace = maxf(_takeoff_grace - delta, 0.0)
	var vel := player_owner.velocity

	var horiz: Vector3 = Vector3(vel.x, 0.0, vel.z)

	var dir: Vector3 = player_owner.input_direction
	dir.y = 0.0

	if dir.is_zero_approx():
		# opcional: drag si no hay input
		if player_owner.AIR_DRAG_NO_INPUT > 0.0:
			horiz = horiz.move_toward(Vector3.ZERO, player_owner.AIR_DRAG_NO_INPUT * delta)
	else:
		dir = dir.normalized()

		var accel: float
		var base_speed: float
		var factor: float

		if player_owner.on_board:
			accel = player_owner.AIR_ACCEL_SKATE
			base_speed = player_owner.SKATE_MAX_FLAT_SPEED
			factor = player_owner.AIR_CTRL_FACTOR_SKATE
		else:
			accel = player_owner.AIR_ACCEL_FOOT
			base_speed = (player_owner.SPRINT_SPEED if player_owner.is_running else player_owner.WALK_SPEED) \
					* player_owner.ground_effects.foot_speed()
			factor = player_owner.AIR_CTRL_FACTOR_FOOT

		var current_spd: float = horiz.length()

		# target speed: si estás alineado con la velocidad actual, preservás inercia;
		# si invertís dirección, permitimos "recuperar" un mínimo control (arcade) para caer donde querés.
		var target_spd: float = base_speed * factor
		if current_spd > 0.05:
			var align: float = horiz.normalized().dot(dir)
			if align > 0.0:
				target_spd = maxf(target_spd, current_spd)

		var desired: Vector3 = dir * target_spd
		horiz = horiz.move_toward(desired, accel * delta)

	vel.x = horiz.x
	vel.z = horiz.z

	# Gravedad
	vel.y -= player_owner.GRAVITY * delta

	player_owner.velocity = vel
	var pre_vel := player_owner.velocity
	player_owner.move_and_slide()

	if _takeoff_grace <= 0.0:
		if player_owner.on_board and not player_owner.is_on_floor() and player_owner.is_on_wall():
			# Chocar una pared en el aire sigue la misma regla que en piso (de frente a velocidad, tumba)
			var fall := player_owner.check_collision_fall(pre_vel)
			if fall["fell"]:
				state_machine.transition_to("Fallen", {"knockback": fall["knockback"]})
				return
			# De costado contra un muro "wallride": el muro pasa a ser el piso
			player_owner.try_attach_wallride()

	# Enganche a un riel: en física, antes de que sm_process lea el piso
	var grind := player_owner.find_grind_candidate()
	if not grind.is_empty():
		state_machine.transition_to("Grind", grind)
		return

	if _takeoff_grace <= 0.0 and player_owner.is_on_floor():
		player_owner.on_landed(pre_vel, _brace_left > 0.0)
	_brace_left = maxf(0.0, _brace_left - delta)
	if player_owner.on_board:
		player_owner.update_skate_air_alignment(delta)


func sm_input(event: InputEvent) -> void:
	if player_owner.is_on_floor():
		return

	# Evitar "re-disparo" por echo de teclado
	if event is InputEventKey and event.echo:
		return

	if player_owner.on_board and event.is_action_pressed("crouch"):
		_brace_left = player_owner.LANDING_WINDOW
		return

	# Coyote jump: saltar dentro de la ventana después de caer de un borde
	if player_owner.can_coyote_jump():
		# Skate: coyote al SOLTAR jump (carga), A pie: coyote al PRESIONAR
		if player_owner.on_board and player_owner.jump_velocity > 0.0 and event.is_action_released("jump"):
			player_owner.consume_coyote_jump()
			var jump_force: float = clampf(
				player_owner.jump_velocity,
				player_owner.MIN_JUMP_VELOCITY,
				player_owner.MAX_JUMP_VELOCITY
			)
			player_owner.jump_velocity = 0.0
			player_owner.apply_jump(jump_force)
			_takeoff_grace = TAKEOFF_GRACE_TIME
			player_owner.skate_kick_takeoff()
			player_owner.skating_jump_start.play()
			return
		elif not player_owner.on_board and event.is_action_pressed("jump"):
			player_owner.consume_coyote_jump()
			player_owner.apply_jump(player_owner.FOOT_JUMP_FORCE)
			_takeoff_grace = TAKEOFF_GRACE_TIME
			return

	# Truco en aire: solo arriba del skate
	if event.is_action_pressed("jump") and player_owner.on_board:
		_try_air_trick()

func sm_exit() -> void:
	# Si salimos del aire por un respawn a mitad de truco, el tween no debe seguir
	if trick_tween != null and trick_tween.is_valid() and trick_tween.is_running():
		_cancel_trick()


func _cancel_trick() -> void:
	if trick_tween != null and trick_tween.is_valid():
		trick_tween.kill()
	trick_tween = null
	player_owner.player_is_tricking = false


func _try_air_trick() -> void:
	if trick_tween != null and trick_tween.is_valid() and trick_tween.is_running():
		return

	player_owner.player_is_tricking = true

	var visual: Node3D = player_owner.skate_visual
	var start_basis: Basis = visual.transform.basis

	# La dirección que se mantiene al apretar elige el truco
	var flip := SkateTricks.pick_flip(
			player_owner.input_axis("left", "right"), player_owner.input_axis("down", "up"))

	trick_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	trick_tween.set_trans(Tween.TRANS_LINEAR)
	trick_tween.set_ease(Tween.EASE_IN_OUT)

	trick_tween.tween_method(
		_apply_trick_rotation.bind(visual, start_basis, flip),
		0.0,
		1.0,
		flip.duration
	)

	trick_tween.finished.connect(_on_trick_tween_finished.bind(flip), CONNECT_ONE_SHOT)


## `progress` va de 0 a 1. La tabla rueda sobre su eje largo y a la vez gira en horizontal.
func _apply_trick_rotation(progress: float, visual: Node3D, start_basis: Basis, flip: SkateTricks.Flip) -> void:
	var t: Transform3D = visual.transform
	t.basis = Basis(Vector3.UP, deg_to_rad(flip.yaw_deg) * progress) \
			* Basis(Vector3.BACK, deg_to_rad(flip.roll_deg) * progress) * start_basis
	visual.transform = t


func _on_trick_tween_finished(flip: SkateTricks.Flip) -> void:
	player_owner.player_is_tricking = false
	trick_tween = null
	player_owner.flip_finished.emit(flip)
	# Impulso instantáneo (se siente en el aire)
	var horiz := Vector3(player_owner.velocity.x, 0.0, player_owner.velocity.z)
	if horiz.length() > 0.1:
		player_owner.velocity += horiz.normalized() * player_owner.TRICK_SPEED_BOOST
	# Subir el speed cap temporalmente para que el boost persista al aterrizar
	player_owner.apply_trick_boost()
