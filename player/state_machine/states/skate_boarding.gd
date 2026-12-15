extends PlayerState
# SKATE BOARDING

const AUTO_UNMOUNT_DELAY: float = 3.0
const AUTO_UNMOUNT_MIN_SPEED: float = 0.2

var _auto_unmount_elapsed: float = 0.0
var _params := SkateGroundPhysics.Params.new()

func sm_enter(_msg: Dictionary) -> void:
	_auto_unmount_elapsed = 0.0
	player_owner.on_board = true
	player_owner.skate_pivot.visible = true

func sm_process(delta: float) -> void:
	# Si está en el aire, no evaluamos auto-unmount
	if not player_owner.is_on_floor():
		_auto_unmount_elapsed = 0.0
		state_machine.transition_to("InAir")
		return

	if player_owner.is_running:
		_auto_unmount_elapsed = 0.0
		state_machine.transition_to("SkateBoardingSprint")
		return

	# Auto-unmount con demora cuando está realmente quieto
	var is_idle: bool = player_owner.input_direction.is_zero_approx() and player_owner.get_ground_speed() < AUTO_UNMOUNT_MIN_SPEED

	if is_idle:
		_auto_unmount_elapsed += delta
		if _auto_unmount_elapsed >= AUTO_UNMOUNT_DELAY:
			player_owner.on_board = false
			player_owner.skate_pivot.visible = false
			state_machine.transition_to("Idle")
			return
	else:
		_auto_unmount_elapsed = 0.0

func sm_input(_event: InputEvent) -> void:
	if player_owner.action_just_pressed("mount"):
		_auto_unmount_elapsed = 0.0
		player_owner.on_board = false
		player_owner.skate_pivot.visible = false
		state_machine.transition_to("Walk")
		return

	# Salto cargado: se "consume" al soltar jump (solo si la carga arrancó en el piso)
	if player_owner.action_just_released("jump") and player_owner.is_on_floor() and player_owner.jump_velocity > 0.0:
		_auto_unmount_elapsed = 0.0
		player_owner.mark_jumped()
		state_machine.transition_to("InAir", {"doJump": true})
		return

	if player_owner.action_just_pressed("debug_force_fall"):
		_auto_unmount_elapsed = 0.0
		state_machine.transition_to("Fallen", {"knockback": player_owner.get_flat_forward()})

	if player_owner.action_just_pressed("crouch"):
		state_machine.transition_to("Crouch")

func sm_physics_process(delta: float) -> void:
	# Push a media potencia, freno completo, steer amplio (crucero)
	var accel := player_owner.SKATE_PUSH_ACCEL * 0.5
	_params.base_max = player_owner.skate_max_speed_current + player_owner._trick_boost
	_params.accel = accel
	_params.brake = player_owner.SKATE_PUSH_ACCEL
	_params.friction = player_owner.SKATE_ROLL_FRICTION
	_params.friction_always = false
	_params.lateral_factor = 1.15
	_params.lateral_accel = accel * 1.8
	_params.push_max_slope_deg = 90.0
	_params.use_slope_cap = true
	_params.flat_slope_accel = 0.0

	var fall := player_owner.skate_physics.step(delta, _params)
	if fall["fell"]:
		state_machine.transition_to("Fallen", {"knockback": fall["knockback"]})
