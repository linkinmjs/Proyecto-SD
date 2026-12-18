class_name SkateGroundPhysics
extends RefCounted
## Física de la patineta en piso, compartida por SkateBoarding, SkateBoardingSprint y Crouch.
##
## Trabaja con la velocidad TANGENCIAL 3D (velocity proyectada al plano del piso): en plano es
## exactamente la horizontal de siempre; en una pared curva sigue la superficie.
##
## Pendientes en terreno sin marcar (ver docs/pendientes.md): la pendiente empuja cuesta abajo con
## GRAVITY * sin(ángulo) * `Params.slope_gravity`. Parado se siente solo una parte: subir cuesta
## (menos empuje y menos velocidad máxima) y bajar suma velocidad por encima del máximo en plano;
## sin tocar nada, la fricción de rodadura gana y la tabla se queda. Agachado se siente entera y
## casi sin fricción: siempre se baja, y cada vez más rápido.
##
## El peso `w` (0 en plano, 1 en "vert") pasa de ese modelo a gravedad tangencial real, sin
## empuje ni freno: en las superficies marcadas "vert" en casi todo su arco, y en el resto solo
## al acercarse a Player.VERT_ANGLE_DEG (rampas rectas que ya son casi una pared).


## Parámetros que cambian según el estado. Los estados los rellenan en cada tick.
class Params:
	var base_max: float = 10.0          # techo de velocidad en plano
	var accel: float = 0.0              # push (W)
	var brake: float = 0.0              # freno (S)
	var reverse_max_speed: float = 3.0
	var friction: float = 4.0
	var friction_always: bool = false   # crouch: fricción aunque haya steer
	var slope_friction: float = -1.0    # fricción en pendiente (reemplaza a `friction`); < 0 = la misma
	var turn_factor := 1.0             # cuánto dobla según la postura
	var slope_gravity: float = 0.5      # fracción de la gravedad tangencial que empuja en pendiente
	var uphill_scale: float = 1.0       # 1 = subir cuesta (Player.SKATE_UPHILL_DIFFICULTY); 0 = no se penaliza


## Entre estos ángulos la fricción pasa de `Params.friction` a `Params.slope_friction`
const SLOPE_FRICTION_START_DEG := 2.0
const SLOPE_FRICTION_FULL_DEG := 8.0
## Lomas (ver `_hold_crest`): un quiebre mayor que esto ya no es una curva hecha de caras, es un borde
const CREST_MAX_BEND_DEG := 8.0
## Cuánto más que la gravedad aguanta la tabla pegada a una loma: lo que absorben las rodillas
const CREST_HOLD := 1.5
## Distancia desde el centro de la tabla hasta las ruedas delanteras.
const FRONT_AXLE := 0.36
const DECK_TOLERANCE := 0.105
const DOWNHILL_MARGIN := 0.0035
## En cuánto tiempo (s) se promedia lo que gira el piso, para que cada cara no cuente como un golpe
const CREST_SMOOTHING := 0.1

# Valores con signo (-1 izquierda, +1 derecha) para animar la tabla y la vista.
var lean := 0.0
var _edge := 0.0
var slide := 0.0
var sliding := false
var push_weight := 0.0
var _push_phase := 0.0
var _braking := false

var player: Player
var _last_normal := Vector3.UP
var _last_tick := -1
## Cuánto se curva hacia abajo el piso que se viene pisando (rad/s), promediado
var _turn_rate := 0.0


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


func reset_steering() -> void:
	_edge = 0.0
	lean = 0.0
	slide = 0.0
	sliding = false
	_braking = false
	push_weight = 0.0
	_push_phase = 0.0


## Con empuje se busca una línea respecto a la vista. Sin empujar se puede cerrar
## la curva más allá de esa línea. Girar en reposo nunca mueve al patinador.
func _steer(v: Vector3, n: Vector3, fwd: Vector3, steer: float, throttle: float,
		vert: float, dt: float, p: Params) -> Vector3:
	var speed := v.length()
	var fast := smoothstep(2.0, maxf(player.SKATE_MAX_SPRINT_SPEED, 3.0), speed)
	var rate := deg_to_rad(lerpf(player.SKATE_TURN_DEG, player.SKATE_FAST_TURN_DEG, fast))
	rate *= p.turn_factor * lerpf(1.0, player.VERT_STEER_FACTOR, vert)
	sliding = p.brake > 0.0 and throttle < -0.2 and absf(steer) > 0.3 and vert < 0.1 \
			and speed >= (1.5 if sliding else player.SKATE_SLIDE_SPEED)
	var side := steer if sliding else 0.0
	slide = lerpf(slide, side, 1.0 - exp(-16.0 * dt))
	# El giro cambia de canto más despacio al ganar velocidad.
	# Frenar o enderezar sigue dando control inmediato.
	var settle := lerpf(44.0, 17.0, fast)
	if is_zero_approx(steer) or sliding:
		_edge = steer
	else:
		_edge = lerpf(_edge, steer, 1.0 - exp(-settle * dt))
	steer = _edge
	var limit := rate * dt
	var turn := 0.0
	if speed > 0.1:
		if throttle > 0.01 and p.accel > 0.0 and vert < 0.1 and v.dot(fwd) >= 0.0:
			var desired := fwd.rotated(n, -deg_to_rad(player.SKATE_CARVE_ANGLE) * steer)
			turn = clampf(v.signed_angle_to(desired, n), -limit, limit)
		else:
			turn = -steer * limit * (0.55 if sliding else 1.0)
	var pressure := -turn / maxf(limit, 0.0001) * smoothstep(0.0, 7.0, speed)
	lean = lerpf(lean, pressure, 1.0 - exp(-10.0 * dt))
	return v.rotated(n, turn) if turn != 0.0 else v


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

	# Con las ruedas clavadas en agua, pasto o escombros no se empuja ni se dobla (ver GroundEffects)
	var stuck := pl.ground_effects.stops_board()
	var throttle := 0.0 if stuck else pl.input_axis("down", "up")
	var steer := 0.0 if stuck else pl.input_axis("left", "right")

	# --- 0. Pendiente: subir baja el techo y el empuje; bajar sube el techo ---
	var slope_sin := sin(deg_to_rad(angle)) if downhill != Vector3.ZERO else 0.0
	# 1 en terreno sin marcar, 0 en superficies "vert" (ahí manda la gravedad real, sin bonus)
	var plain := 1.0 - pl.vert_flag_weight
	# Hacia dónde se rueda: -1 derecho cuesta arriba, +1 derecho cuesta abajo, 0 quieto o de costado
	var travel := v_t.normalized().dot(downhill) if speed_pre > 0.1 else 0.0
	# 1 en plano; cae con (1 - cos ángulo): casi nada en pendientes suaves, mucho en las empinadas
	var up_factor := clampf(1.0 - pl.SKATE_UPHILL_DIFFICULTY * p.uphill_scale * (1.0 - n.dot(Vector3.UP)), 0.0, 1.0)
	# Hasta dónde empuja la pierna, y el techo: cuesta abajo la pendiente suma por encima del máximo
	var push_max := p.base_max * lerpf(1.0, up_factor, clampf(-travel, 0.0, 1.0))
	var effective_max := push_max + p.base_max * pl.SKATE_DOWNHILL_SPEED_GAIN * slope_sin * clampf(travel, 0.0, 1.0) * plain
	# En vert no hay techo de pendiente: manda VERT_MAX_SPEED (en terreno sin marcar nunca lo baja)
	var vert_cap := lerpf(maxf(pl.VERT_MAX_SPEED, effective_max), pl.VERT_MAX_SPEED, pl.vert_flag_weight)
	var cap_soft := lerpf(effective_max, vert_cap, w)
	var cap_push := lerpf(push_max, vert_cap, w)
	var cap_hard := maxf(lerpf(p.base_max, pl.VERT_MAX_SPEED, w), cap_soft)

	# --- 1. Girar rota la tangente y no agrega energía. El empuje sigue la tabla.
	v_t = _steer(v_t, n, fwd, steer, throttle, w, delta, p)
	var input_scale := 1.0 - w
	var pushing := throttle > 0.01 and p.accel > 0.0 and speed_pre < cap_push and input_scale > 0.0
	if pushing:
		var climbing := clampf(-fwd.dot(downhill), 0.0, 1.0)
		var accel := p.accel * lerpf(1.0, up_factor, climbing) * input_scale
		var cadence := 2.5 if pl.is_running else 1.85
		_push_phase = fposmod(_push_phase + delta * cadence, 1.0)
		push_weight = cos(_push_phase * TAU)
		var push := accel * (1.0 + pl.SKATE_PUSH_PULSE * push_weight) * throttle * delta
		if v_t.dot(fwd) < -0.1:
			v_t = v_t.move_toward(Vector3.ZERO, push)
		else:
			var dir := v_t.normalized() if v_t.length_squared() > 0.01 else fwd
			v_t += dir * minf(push, cap_push - speed_pre)
	else:
		_push_phase = 0.0
		push_weight = 0.0
	if throttle < -0.01 and p.brake > 0.0:
		if _braking or v_t.dot(fwd) > 0.0 or sliding:
			# Una frenada termina en reposo. Para ir hacia atrás hay que soltar y pulsar S.
			_braking = true
			var brake := pl.SKATE_SLIDE_BRAKE if sliding else p.brake
			v_t = v_t.move_toward(Vector3.ZERO, brake * input_scale * delta)
		elif v_t.dot(fwd) > -p.reverse_max_speed:
			v_t -= fwd * p.accel * input_scale * delta
	else:
		_braking = false

	# El vector combinado no supera el techo blando, sin clipear el momentum previo
	if v_t.length() > cap_soft:
		v_t = v_t.limit_length(maxf(cap_soft, speed_pre))

	# --- 2. Gravedad ---
	var slope_accel := 0.0
	if on_floor:
		# Superficies marcadas "vert": gravedad real 3D. La componente normal la cancela el piso,
		# pero en un borde convexo (labio del deck) tira al jugador contra la pared: drop-in.
		var g_full := pl.vert_flag_weight
		if g_full > 0.0:
			# En wallride la gravedad baja para poder sostener el ride
			var g_scale := pl.VERT_GRAVITY_SCALE * lerpf(1.0, pl.WALLRIDE_GRAVITY_SCALE, wr)
			v_t += Vector3.DOWN * pl.GRAVITY * g_scale * g_full * delta
		# Resto de superficies: solo la componente tangencial, en la fracción que da la postura
		# (parado, una parte; agachado, entera) y completa al acercarse al ángulo vert
		if plain > 0.0 and downhill != Vector3.ZERO:
			slope_accel = pl.GRAVITY * lerpf(p.slope_gravity, pl.VERT_GRAVITY_SCALE, w) * slope_sin * plain
			v_t += downhill * slope_accel * delta

	# --- 3. Fricción de rodadura (reducida en vert y en toda superficie marcada, fondo y deck incluidos) ---
	var has_input := absf(throttle) > 0.01
	if p.friction_always or not has_input:
		var marked_factor := lerpf(pl.VERT_FRICTION_FACTOR, pl.WALLRIDE_FRICTION_FACTOR, wr)
		var base_friction := p.friction
		if p.slope_friction >= 0.0:
			var on_slope := smoothstep(SLOPE_FRICTION_START_DEG, SLOPE_FRICTION_FULL_DEG, angle) * plain
			base_friction = lerpf(p.friction, p.slope_friction, on_slope)
		var friction := base_friction * lerpf(1.0, marked_factor, maxf(w, pl.vert_flag_weight))
		friction = maxf(friction, pl.ground_effects.brake())
		# Quieto sobre una pendiente, si la fricción le gana a la gravedad la tabla no se mueve
		v_t = v_t.move_toward(Vector3.ZERO, friction * delta)

	# --- 4. Techos: freno gradual hacia el blando (en vert tiende a la fricción base) y techo duro ---
	if v_t.length() > cap_soft:
		# El freno compensa lo que empuja la pendiente y suma la fricción base: por encima del
		# techo siempre se pierde velocidad, al mismo ritmo en plano que cuesta abajo
		var slope_push := maxf(slope_accel * v_t.normalized().dot(downhill), 0.0)
		var brake_step := (pl.SKATE_ROLL_FRICTION + slope_push) * delta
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
	# Sobre una bajada lisa ya seguimos la tangente. Un margen de 2 cm
	# amplifica el ajuste vertical del snap cuando la pendiente es empinada.
	var margin := pl.safe_margin
	if on_floor and plain > 0.99 and pre_vel.y < 0.0:
		pl.safe_margin = lerpf(margin, minf(margin, DOWNHILL_MARGIN), smoothstep(0.0, 1.0, -pre_vel.y))
	pl.move_and_slide()
	pl.safe_margin = margin
	if on_floor and not lip_release and plain > 0.5:
		_hold_crest(n, delta)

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
		# Pie de una rampa (quiebre cóncavo entre dos pisos, terreno sin marcar): las ruedas siguen
		# rodando y la velocidad se conserva, igual que al entrar a la rampa desde el plano. Sin esto
		# al llegar abajo se perdía (1 - cos ángulo) y, en las rampas más empinadas, contaba como choque.
		if on_floor and plain > 0.0 and not pl.is_on_wall() and not pl.is_on_ceiling():
			var kink_pre := pre_vel.length()
			var kink_post := pl.velocity.slide(n_post)
			if pre_vel.dot(n_post) < -0.02 * kink_pre and kink_post.length() > 0.01 and kink_post.length() < kink_pre:
				pl.velocity = kink_post.normalized() * lerpf(kink_post.length(), kink_pre, pl.SKATE_KINK_KEEP * plain)

	var fall := pl.check_collision_fall(pre_vel)
	if not fall["fell"]:
		if on_floor and not pl.is_on_floor() and pl.on_vert_surface and not pl.wallride_active:
			limit_air()
		pl.update_skate_surface_alignment(delta)
		if stuck:
			pl.stop_rolling_sound()
		else:
			pl.update_rolling_sound(delta)
	return fall


## Al dejar la transición se absorbe el exceso de velocidad vertical con las piernas.
## El límite sale de v² = 2gh. La curva es gradual para distinguir la entrada suave
## de la rápida, sin tocar la trayectoria lateral, la bajada ni el fondo del tubo.
func limit_air(jump_force := 0.0) -> void:
	var charge := clampf(jump_force / maxf(player.MAX_JUMP_VELOCITY, 0.01), 0.0, 1.0)
	var height := player.VERT_AIR_HEIGHT + 0.75 * charge
	var cap := sqrt(maxf(0.001, 2.0 * player.GRAVITY * height))
	var knee := cap * 0.75
	if player.velocity.y > knee:
		var span := cap - knee
		player.velocity.y = cap - span * exp(-(player.velocity.y - knee) / span)


## Subiendo una loma. move_and_slide solo pega al piso si no se va hacia arriba: en un arco, que
## está hecho de caras, la tabla daría un saltito en cada una. La deja apoyada mientras la curva no
## sea tan cerrada, para la velocidad que trae, como para despegar de verdad. `n` es la normal de antes
## de moverse. Al final de una rampa sólo sigue un piso que continúe a esa altura.
func _hold_crest(n: Vector3, delta: float) -> void:
	var pl := player
	var tick := Engine.get_physics_frames()
	if tick != _last_tick + 1:
		# Viene de estar en el aire: la curva empieza acá
		_last_normal = n
		_turn_rate = 0.0
	_last_tick = tick
	var blend := 1.0 - exp(-delta / CREST_SMOOTHING)
	# Un quiebre para el otro lado (el pie de la subida) aprieta contra el piso: no cuenta
	var opening := (n - _last_normal).dot(pl.velocity) >= -0.001
	_turn_rate = lerpf(_turn_rate, n.angle_to(_last_normal) / delta, blend) if opening else 0.0
	_last_normal = n
	if pl.is_on_floor():
		return
	var below := KinematicCollision3D.new()
	if not pl.test_move(pl.global_transform, -pl.up_direction * Player.FLOOR_SNAP_LENGTH, below):
		return
	# La cápsula redondea el último canto de la subida. Mirar el apoyo de adelante
	# distingue la unión con un andén de un labio que da al vacío. El contacto
	# bajo el centro todavía puede ser la arista de la rampa, no el plano alto.
	if pl.velocity.y > 0.0 and n.y > 0.80 and below.get_normal().y > 0.80 \
			and absf(below.get_travel().y) < DECK_TOLERANCE and _deck_ahead():
		pl.apply_floor_snap()
		if pl.is_on_floor():
			var along := pl.velocity.slide(pl.get_floor_normal())
			pl.velocity = along.normalized() * pl.velocity.length()
			_turn_rate = 0.0
			return
	var bend := n.angle_to(below.get_normal())
	if bend > deg_to_rad(CREST_MAX_BEND_DEG):
		return
	# Lo que haría falta para seguir la curva (v²/r) contra lo que aprieta contra el piso
	var turn_rate := lerpf(_turn_rate, bend / delta, blend)
	if turn_rate * pl.velocity.length() <= pl.GRAVITY * n.y * CREST_HOLD:
		pl.apply_floor_snap()


func _deck_ahead() -> bool:
	var front := player.global_position + player.velocity.slide(Vector3.UP).normalized() * FRONT_AXLE
	var margin := Vector3.UP * DECK_TOLERANCE
	var query := PhysicsRayQueryParameters3D.create(front + margin, front - margin, Layers.TERRAIN)
	var surface := player.get_world_3d().direct_space_state.intersect_ray(query)
	return not surface.is_empty() and (surface.normal as Vector3).y > 0.999
