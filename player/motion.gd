class_name PlayerMotion
extends RefCounted
## Vista y respuesta al contacto. Los cambios de la cámara no aceleran al cuerpo.
## Tilt inclina la referencia del mouse. El balanceo de pasos y tabla sólo mueve la lente.

enum Landing {NONE, SOFT, PERFECT, HEAVY}

const BASE_FOV := 75.0
const STEPS := [preload("res://assets/audio/game/step_0.wav"), preload("res://assets/audio/game/step_1.wav")]
var last_landing := Landing.NONE
var clean_landing_left := 0.0
var _pl: Player
var stride_phase := 0.0
var _bob := 0.0
var _crouch := 0.0
var _charge_dip := 0.0
var _push := 0.0


func _init(player: Player) -> void:
	_pl = player


func reset() -> void:
	stride_phase = 0.0
	_bob = 0.0
	_crouch = 0.0
	_charge_dip = 0.0
	_push = 0.0
	last_landing = Landing.NONE
	clean_landing_left = 0.0
	_pl.camera.position = Vector3.ZERO
	_pl.camera.fov = BASE_FOV
	_pl.shaker.reset()
	_pl._charge_flash.color.a = 0.0
	_pl._charge_flash.visible = false


func update_tilt(dt: float) -> void:
	var pl := _pl
	var follow := lerpf(pl.CAMERA_SURFACE_FOLLOW, pl.WALLRIDE_CAMERA_FOLLOW, pl.wallride_weight)
	var up := Vector3.UP.lerp(pl.surface_normal_smoothed, follow).normalized()
	var t := 1.0 - exp(-pl.CAMERA_TILT_SMOOTH * dt)
	pl.tilt.quaternion = pl.tilt.quaternion.slerp(Quaternion(Vector3.UP, up), t)
	var bank := pl.get_balance_lean() + pl.skate_physics.lean * deg_to_rad(pl.CAMERA_CARVE_DEG)
	pl.camera.rotation.z = lerp_angle(pl.camera.rotation.z, -bank * pl.camera_motion, t)


func step(dt: float) -> void:
	var pl := _pl
	var speed := pl.get_ground_speed()
	var amount := pl.camera_motion
	clean_landing_left = maxf(0.0, clean_landing_left - dt) if pl.on_board and pl.is_on_floor() else 0.0
	var speed_ratio := smoothstep(2.0, maxf(pl.SKATE_MAX_SPRINT_SPEED, 4.0), speed)
	var fov := BASE_FOV + pl.CAMERA_SPEED_FOV * speed_ratio * amount
	pl.camera.fov = lerpf(pl.camera.fov, fov, 1.0 - exp(-7.5 * dt))

	# Dos apoyos por ciclo. La zancada se alarga corriendo, el horizonte sigue estable.
	var walking := not pl.on_board and pl.is_on_floor() and not pl.dead and speed > 0.1
	var stride := lerpf(1.35, 2.1, smoothstep(3.0, 8.0, speed))
	if walking:
		var old_side := stride_phase >= PI
		stride_phase = fposmod(stride_phase + PI * minf(speed, pl.SPRINT_SPEED) * dt / stride, TAU)
		if old_side != (stride_phase >= PI):
			var gain := lerpf(-22.0, -14.0, smoothstep(1.0, 8.0, speed))
			Sfx.play_at(pl, STEPS[int(old_side)], pl.global_position, 2.2, gain - (7.0 if pl.is_crouching else 0.0))
	var gait := smoothstep(0.0, 3.0, speed) * (0.45 if pl.is_crouching else 1.0)
	var t := 1.0 - exp(-13.0 * dt)
	_bob = lerpf(_bob, gait * pl.CAMERA_STEP_HEIGHT if walking else 0.0, t)
	_push = lerpf(_push, pl.skate_physics.push_weight * 0.018, t)

	var ratio := 0.0
	if pl.on_board and pl.is_on_floor() and pl.jump_velocity > pl.MIN_JUMP_VELOCITY:
		ratio = clampf((pl.jump_velocity - pl.MIN_JUMP_VELOCITY) / maxf(
				pl.MAX_JUMP_VELOCITY - pl.MIN_JUMP_VELOCITY, 0.001), 0.0, 1.0)
	var flash := pl._charge_flash
	flash.color.a = move_toward(flash.color.a, pl.charge_flash_color.a * ratio * amount, dt * 2.0)
	flash.visible = flash.color.a > 0.001
	_charge_dip = lerpf(_charge_dip, pl.charge_crouch_dip * ratio, t)
	_crouch = move_toward(_crouch, 1.0 if pl.is_crouching else 0.0, dt / Player.TWEEN_CROUCH_TIME)
	var eye_height := -0.4 * smoothstep(0.0, 1.0, _crouch)
	var sway := _bob * sin(stride_phase) + pl.skate_physics.lean * 0.035
	var bounce := _bob * sin(2.0 * stride_phase) + _push + _charge_dip - pl._landing_dip
	pl.camera.position = Vector3(sway * amount, eye_height + bounce * amount, 0.0)
	pl._landing_dip = move_toward(pl._landing_dip, 0.0, dt * pl.LANDING_DIP_RECOVER)


## La componente normal, no la velocidad total, determina la dureza.
func land(impact: float, braced: bool) -> void:
	if impact < _pl.LANDING_MIN_IMPACT:
		return
	last_landing = Landing.SOFT
	if impact >= _pl.LANDING_HEAVY:
		last_landing = Landing.HEAVY
	elif braced and _pl.on_board and _pl.get_ground_speed() >= 3.0:
		last_landing = Landing.PERFECT
	var perfect := last_landing == Landing.PERFECT
	var heavy := last_landing == Landing.HEAVY
	clean_landing_left = 0.7 if perfect else 0.0
	_pl.landed.emit(impact, perfect)
	impact_feedback(impact, 0.4 if perfect else (1.25 if heavy else 1.0))
	if _pl.on_board:
		var hit := _pl.skating_jump_end
		hit.pitch_scale = 1.13 if perfect else (0.86 if heavy else 1.0)
		hit.volume_db = clampf(-14.0 + impact * 1.4, -13.0, -1.0)
		hit.play()


func impact_feedback(impact: float, scale := 1.0) -> void:
	var pl := _pl
	if impact < pl.LANDING_MIN_IMPACT:
		return
	pl.shaker.shake(0.23, impact * scale * pl.LANDING_SHAKE_PER_MS * pl.camera_motion)
	pl._landing_dip = minf(pl._landing_dip + impact * scale * pl.LANDING_DIP_PER_MS, pl.LANDING_DIP_MAX)
