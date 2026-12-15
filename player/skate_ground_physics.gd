class_name SkateGroundPhysics
extends RefCounted
## Física de la patineta en piso, compartida por SkateBoarding, SkateBoardingSprint y Crouch.
##
## Trabaja con la velocidad TANGENCIAL 3D (velocity proyectada al plano del piso): en plano es
## exactamente la horizontal de siempre; en una pared curva sigue la superficie. El peso `w`
## (0 en plano, 1 en "vert") mezcla el modelo de pendientes del spec (cap de velocidad, sin
## gravedad parado) con gravedad tangencial real por encima de Player.VERT_ANGLE_DEG.


## Parámetros que cambian según el estado. Los estados los rellenan en cada tick.
class Params:
	var base_max: float = 10.0          # techo de velocidad en plano
	var accel: float = 0.0              # push (W)
	var brake: float = 0.0              # freno (S)
	var reverse_max_speed: float = 3.0
	var friction: float = 4.0
	var friction_always: bool = false   # crouch: fricción aunque haya steer
	var lateral_factor: float = 1.0     # % del techo blando como lateral máximo
	var lateral_accel: float = 0.0
	var push_max_slope_deg: float = 90.0
	var use_slope_cap: bool = true      # modelo del spec: parado, la pendiente reduce el máximo
	var flat_slope_accel: float = 0.0   # crouch: gravedad arcade en pendientes suaves
	var pump_impulse: float = 0.0       # gancho para el pump (sin uso todavía)


var player: Player


func _init(p: Player) -> void:
	player = p


## move_and_slide, al estar en piso y no ir hacia arriba, aplana la velocidad contra
## `up` (le borra esa componente). Esto la devuelve al plano de la superficie `n`:
## si `v` ya era tangencial no cambia; si fue aplanada, recupera exactamente la original.
## `max_speed` acota el resultado: reconstruir nunca puede inventar energía (p. ej. en el
## labio, donde la normal salta de la pared al deck y up·n se achica).
static func unflatten(v: Vector3, up: Vector3, n: Vector3, max_speed: float) -> Vector3:
	var un := up.dot(n)
	if absf(un) < 0.05:
		return v.slide(n)
	return (v - up * (v.dot(n) / un)).limit_length(max_speed)


## Un tick de física en piso. Devuelve {"fell": bool, "knockback": Vector3}.
func step(delta: float, p: Params) -> Dictionary:
	var pl := player
	var on_floor := pl.is_on_floor()
	# Normal CRUDA (exacta por cara) para las fuerzas; la suavizada queda para up_direction y cámara
	var n: Vector3 = pl.get_floor_normal() if on_floor else Vector3.UP
	var angle := rad_to_deg(acos(clampf(n.dot(Vector3.UP), -1.0, 1.0)))
	# Peso vert: superficies marcadas (capa "vert") en todo su arco salvo casi-plano (deck, pie);
	# superficies sin marcar solo por ángulo (rampas rectas empinadas)
	var w := 0.0
	if on_floor:
		var w_angle := smoothstep(pl.VERT_ANGLE_DEG - pl.VERT_BLEND_DEG, pl.VERT_ANGLE_DEG + pl.VERT_BLEND_DEG, angle)
		var w_flag := pl.vert_flag_weight * smoothstep(pl.VERT_FLAG_MIN_ANGLE_DEG, pl.VERT_FLAG_MIN_ANGLE_DEG + 4.0, angle)
		w = maxf(w_angle, w_flag)
	pl.vert_weight = w
	pl.surface_angle_deg = angle

	var g_t := (Vector3.DOWN * pl.GRAVITY).slide(n)
	var downhill := g_t.normalized() if g_t.length() > 0.001 else Vector3.ZERO
	var v_t := pl.velocity.slide(n)
	var speed_pre := v_t.length()

	# Wallride: con velocidad HORIZONTAL sobre una superficie marcada casi vertical (subir o caer
	# derecho no cuenta; caer mientras se avanza de costado sí, para que el ride no se corte solo)
	var lateral := v_t.slide(Vector3.UP).length()
	var sideways := clampf(lateral / pl.WALLRIDE_MIN_LATERAL_SPEED, 0.0, 1.0)
	var wr := pl.vert_flag_weight * smoothstep(pl.WALLRIDE_MIN_ANGLE_DEG, pl.WALLRIDE_FULL_ANGLE_DEG, angle) * sideways
	pl.wallride_weight = wr

	# Ejes de la cámara proyectados al plano (en plano: aplanados, como siempre)
	var fwd := (-pl.head.global_transform.basis.z).slide(n)
	fwd = fwd.normalized() if fwd.length() > 0.001 else Vector3.ZERO
	var rt := pl.head.global_transform.basis.x.slide(n)
	rt = rt.normalized() if rt.length() > 0.001 else Vector3.ZERO

	var throttle := pl.input_axis("down", "up")
	var steer := pl.input_axis("left", "right")

	# --- 0. Techo del modelo plano: parado, la pendiente reduce el máximo salvo yendo cuesta abajo ---
	var effective_max: float = p.base_max
	if p.use_slope_cap and on_floor and angle > 1.0 and downhill != Vector3.ZERO:
		var going_downhill := false
		if speed_pre > 0.1:
			going_downhill = v_t.normalized().dot(downhill) > 0.3
		if not going_downhill:
			effective_max = lerpf(p.base_max, pl.SKATE_MIN_UPHILL_SPEED, clampf(angle / 20.0, 0.0, 1.0))
	# En vert no hay cap de pendiente: manda VERT_MAX_SPEED
	var cap_soft := lerpf(effective_max, pl.VERT_MAX_SPEED, w)
	var cap_hard := lerpf(p.base_max, pl.VERT_MAX_SPEED, w)

	# --- 1. Input: push y freno se apagan en vert; el steer se reduce ---
	var input_scale := 1.0 - w
	var forward_speed := v_t.dot(fwd)
	if throttle > 0.01:
		if angle <= p.push_max_slope_deg and forward_speed < cap_soft:
			v_t += fwd * p.accel * input_scale * delta
	elif throttle < -0.01:
		if forward_speed > 0.0:
			v_t -= fwd * p.brake * input_scale * delta
			if v_t.dot(fwd) < 0.0:
				v_t -= fwd * v_t.dot(fwd)
		elif forward_speed > -p.reverse_max_speed:
			v_t -= fwd * p.accel * input_scale * delta

	if absf(steer) > 0.01:
		var steer_scale := lerpf(1.0, pl.VERT_STEER_FACTOR, w)
		var max_lateral := cap_soft * p.lateral_factor
		var lateral_speed := v_t.dot(rt)
		var lat_diff := steer * max_lateral - lateral_speed
		var lat_step := p.lateral_accel * steer_scale * delta
		v_t += rt * clampf(lat_diff, -lat_step, lat_step)

	# El vector combinado no supera el techo blando, sin clipear el momentum previo
	if v_t.length() > cap_soft:
		v_t = v_t.limit_length(maxf(cap_soft, speed_pre))

	# --- 2. Gravedad ---
	if on_floor:
		# Superficies marcadas "vert": gravedad real 3D. La componente normal la cancela el piso,
		# pero en un borde convexo (labio del deck) tira al jugador contra la pared: drop-in.
		var g_full := pl.vert_flag_weight
		if g_full > 0.0:
			# En wallride la gravedad baja para poder sostener el ride
			var g_scale := pl.VERT_GRAVITY_SCALE * lerpf(1.0, pl.WALLRIDE_GRAVITY_SCALE, wr)
			v_t += Vector3.DOWN * pl.GRAVITY * g_scale * g_full * delta
		# Resto de superficies: solo la componente tangencial, con peso w (vert por ángulo)
		# o siempre en crouch (gravedad arcade del downhill mode)
		var tan_weight := maxf(w, 1.0 if p.flat_slope_accel > 0.0 else 0.0) * (1.0 - g_full)
		if tan_weight > 0.0 and downhill != Vector3.ZERO:
			var slope_accel := lerpf(p.flat_slope_accel, pl.GRAVITY * pl.VERT_GRAVITY_SCALE, w)
			v_t += downhill * slope_accel * sin(deg_to_rad(angle)) * tan_weight * delta

	# --- 3. Fricción de rodadura (reducida en vert y en toda superficie marcada, fondo y deck incluidos) ---
	var has_input := absf(throttle) > 0.01 or absf(steer) > 0.01
	if (p.friction_always or not has_input) and v_t.length() > 0.01:
		var marked_factor := lerpf(pl.VERT_FRICTION_FACTOR, pl.WALLRIDE_FRICTION_FACTOR, wr)
		var friction := p.friction * lerpf(1.0, marked_factor, maxf(w, pl.vert_flag_weight))
		v_t = v_t.move_toward(Vector3.ZERO, friction * delta)

	# --- 4. Techos: freno gradual hacia el blando (en vert tiende a la fricción base) y techo duro ---
	if v_t.length() > cap_soft:
		var brake_step := maxf(pl.SKATE_SLOPE_ACCEL * sin(deg_to_rad(angle)) * (1.0 - w), pl.SKATE_ROLL_FRICTION) * delta
		v_t = v_t.normalized() * maxf(v_t.length() - brake_step, cap_soft)
	# Nunca clipear el momentum que ya se traía: el exceso lo consume el freno gradual
	v_t = v_t.limit_length(maxf(cap_hard, speed_pre))

	if on_floor:
		pl.velocity = v_t
	else:
		# Tick entre perder el piso y que el estado pase a InAir: conservar vy con gravedad
		pl.velocity = v_t + Vector3.UP * (pl.velocity.y - pl.GRAVITY * delta)

	# --- 5. Labio: subiendo rápido en vert no hay snap, así se despega por el borde en vez de pegarse al deck ---
	# (en un muro wallride no hay labio convexo: soltar el snap subiendo haría parpadear la salida)
	var lip_release := w > 0.5 and pl.velocity.y > pl.VERT_LIP_RELEASE_VY and not pl.wallride_active
	pl.floor_snap_length = 0.0 if lip_release else Player.FLOOR_SNAP_LENGTH
	if on_floor and not lip_release:
		pl.apply_floor_snap()

	var pre_vel := pl.velocity
	pl.move_and_slide()

	if pl.is_on_floor():
		var n_post := pl.get_floor_normal()
		# Recuperar la tangencial que move_and_slide aplanó contra up_direction (solo aplana si no iba hacia arriba)
		if pre_vel.dot(pl.up_direction) <= 0.0:
			pl.velocity = unflatten(pl.velocity, pl.up_direction, n_post, pre_vel.length())
		# Conservar energía en el trimesh facetado: cada cara "choca" unos grados y come velocidad
		if w > 0.0 and pl.VERT_ENERGY_KEEP > 0.0:
			var v2 := pl.velocity.slide(n_post)
			var pre_speed := pre_vel.length()
			if v2.length() > 0.01 and v2.length() >= pre_speed * 0.8:
				pl.velocity = v2.normalized() * lerpf(v2.length(), pre_speed, w * pl.VERT_ENERGY_KEEP)

	var fall := pl.check_collision_fall(pre_vel)
	if not fall["fell"]:
		pl.update_skate_surface_alignment(delta)
		pl.update_rolling_sound(delta)
	return fall
