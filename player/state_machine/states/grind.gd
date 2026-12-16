extends PlayerState
# GRIND: deslizar sobre un GrindRail. El estado es dueño del movimiento (posición sobre la
# curva + velocidad escalar), sin move_and_slide. Se entra solo desde InAir, cuando
# Player.find_grind_candidate() encuentra un riel bajo los pies.

var _rail: GrindRail
var _offset: float = 0.0
var _dir: float = 1.0      # +1 avanza sobre la curva, -1 retrocede
var _speed: float = 0.0


func sm_enter(msg: Dictionary) -> void:
	_rail = msg["rail"]
	_offset = msg["offset"]
	_dir = msg["dir"]
	var s: Dictionary = _rail.sample(_offset)
	var t: Vector3 = s["tangent"] * _dir
	var approach := player_owner.velocity.slide(Vector3.UP)
	player_owner.grind_sideways = approach.length() > 0.5 and \
			rad_to_deg(approach.angle_to(t.slide(Vector3.UP))) > player_owner.GRIND_BOARDSLIDE_ANGLE_DEG
	# Caer descentrado sobre el riel arranca desequilibrado hacia ese lado
	var off_center := (player_owner.global_position - (s["position"] as Vector3)).dot(_right_of(t))
	player_owner.grind_balance.start(off_center / maxf(player_owner.GRIND_SNAP_RADIUS, 0.01))
	# Velocidad inicial: la que traía proyectada en el riel, con un mínimo para no quedar clavado
	_speed = maxf(player_owner.velocity.dot(t), player_owner.GRIND_MIN_SPEED)

	player_owner.grinding = true
	player_owner.jump_velocity = 0.0
	player_owner.stop_rolling_sound()
	player_owner.slide_start.play()
	player_owner.slide_mid.play()
	_place(s, t, 0.0)
	player_owner.reset_physics_interpolation()
	player_owner.grind_started.emit(_rail)


func sm_exit() -> void:
	player_owner.grinding = false
	player_owner.slide_mid.stop()
	player_owner.slide_end.play()
	player_owner.grind_ended.emit()


func sm_physics_process(delta: float) -> void:
	if not is_instance_valid(_rail):
		# El riel salió del nivel a mitad del grind: sigue en el aire con lo que traía
		_exit_to_air(player_owner.velocity)
		return
	var s: Dictionary = _rail.sample(_offset)
	var t: Vector3 = s["tangent"] * _dir
	# Riel inclinado: bajar acelera, subir frena
	_speed += (Vector3.DOWN * player_owner.GRAVITY).dot(t) * player_owner.GRIND_GRAVITY_SCALE * delta
	_speed -= player_owner.GRIND_FRICTION * delta

	if not _balance_step(delta):
		# Se cae del riel hacia el lado al que se inclinó, sin perder el avance
		var side := _right_of(t) * player_owner.grind_balance.value
		state_machine.transition_to("Fallen", {"knockback": (t + side).normalized()})
		return
	if _speed < player_owner.GRIND_EXIT_MIN_SPEED:
		_exit_to_air(t * maxf(_speed, 0.0))
		return

	_offset += _dir * _speed * delta
	if _rail.is_past_end(_offset, _dir):
		_exit_to_air(t * _speed)
		return
	s = _rail.sample(_offset)
	t = s["tangent"] * _dir
	_place(s, t, delta)


func sm_input(event: InputEvent) -> void:
	if not is_instance_valid(_rail):
		return
	if event.is_action_pressed("jump"):
		var t: Vector3 = _rail.sample(_offset)["tangent"] * _dir
		player_owner.velocity = t * (_speed + player_owner.GRIND_JUMP_FORWARD) + Vector3.UP * player_owner.GRIND_JUMP_UP
		player_owner.mark_jumped()
		player_owner.skate_kick_takeoff()
		player_owner.skating_jump_start.play()
		player_owner.grind_cooldown = player_owner.GRIND_REENTER_COOLDOWN
		state_machine.transition_to("InAir", {"takeoff": true})
	elif event.is_action_pressed("debug_force_fall"):
		state_machine.transition_to("Fallen", {"knockback": _rail.sample(_offset)["tangent"] * _dir})


## Minijuego de equilibrio: A y D mantienen al jugador centrado. Devuelve false si se cae.
func _balance_step(delta: float) -> bool:
	var balanced := player_owner.grind_balance.step(delta, player_owner.input_axis("left", "right"))
	return balanced or player_owner.debug_disable_falls


static func _right_of(tangent: Vector3) -> Vector3:
	return tangent.cross(Vector3.UP).normalized()


func _place(s: Dictionary, t: Vector3, delta: float) -> void:
	player_owner.global_position = s["position"] + Vector3.UP * player_owner.GRIND_FEET_OFFSET
	player_owner.velocity = t * _speed   # HUD, FOV y pitch del sonido siguen funcionando
	if delta > 0.0:
		player_owner.update_skate_grind_alignment(t, delta)


func _exit_to_air(vel: Vector3) -> void:
	player_owner.velocity = vel
	player_owner.grind_cooldown = player_owner.GRIND_REENTER_COOLDOWN
	state_machine.transition_to("InAir")
