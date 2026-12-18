class_name Player
extends CharacterBody3D

# =========================
# Core State / Flags
# =========================
var player_is_tricking: bool = false

var input_direction: Vector3 = Vector3.ZERO
var is_running: bool = false
## Una pista de skate puede esperar con la tabla lista en la largada.
var auto_step_off := true
# Lo manejan Crouch.sm_enter/sm_exit: sigue en true aunque se suelte la tecla bajo un techo
var is_crouching: bool = false

# Debug: si está activo, ni los choques ni los trucos sin terminar tumban al jugador
var debug_disable_falls: bool = false
# Falso mientras la vista está en el dron (visor FPV puesto): el jugador no lee teclado ni mouse,
# pero su física sigue corriendo. Lo maneja set_view_active().
var input_enabled: bool = true
# Las direcciones sostenidas al sacarse el visor vuelven al soltar cada tecla.
var _held_on_return: Array[StringName] = []
# Murió y todavía no reapareció: su cuerpo sigue en el mundo, pero nadie lo maneja
var dead: bool = false
# Nada lo mata: al extraer, y con la opción del panel de debug
var invulnerable: bool = false
var debug_invulnerable: bool = false
# Punto al que vuelve el jugador con respawn() (se toma de la posición inicial)
var respawn_transform: Transform3D

# Superficie: los escribe SkateGroundPhysics en cada tick de piso
var vert_weight: float = 0.0        # 0 = plano (modelo del spec), 1 = vert (gravedad tangencial)
var surface_angle_deg: float = 0.0
# Normal del piso suavizada: up_direction, snap y cámara. Las fuerzas usan la normal cruda.
var surface_normal_smoothed: Vector3 = Vector3.UP
# 1 mientras se está en contacto con geometría marcada (capa "vert", o "wallride" con el ride activo)
var vert_flag_weight: float = 0.0
var on_vert_surface: bool = false
const VERT_LAYER_BIT := Layers.VERT          # transiciones, se patinan desde el piso
const WALLRIDE_LAYER_BIT := Layers.WALLRIDE  # muros, solo desde el aire
const VERT_PROBE_LENGTH := 1.0      # desde el centro de la cápsula (0.91) hasta 9 cm bajo los pies
var skate_physics: SkateGroundPhysics
var ground_effects: GroundEffects
var stones: StoneThrower
# Los enemigos que lo tienen en la mira (los muestra AlertHud)
var threats := Threats.new()
const FLOOR_SNAP_LENGTH := 0.4      # probar 0.2–0.8

# =========================
# Tuneables (editables en vivo desde DebugTools)
# =========================
@export var WALK_SPEED: float = 3.0
@export var SPRINT_SPEED: float = 8.0
@export var FOOT_JUMP_FORCE: float = 5.0
@export var FOOT_ACCEL := 32.0        # m/s² hasta el paso elegido
@export var FOOT_BRAKE := 52.0        # soltar o bajar de sprint
@export var FOOT_TURN_ACCEL := 56.0   # cambio de dirección
@export var FOOT_JUMP_BUFFER := 0.11  # segundos de anticipo al aterrizar
# Pendientes a pie (ver docs/pendientes.md)
@export var FOOT_FLOOR_MAX_ANGLE_DEG: float = 60.0  # más empinado que esto es una pared: no se sube
@export var FOOT_SLOPE_EASY_DEG: float = 30.0       # hasta acá se sube sin perder velocidad
@export var FOOT_STEEP_SPEED_FACTOR: float = 0.4    # fracción de la velocidad al subir una pendiente en el límite

# Terrenos donde no se patina (ver GroundEffects): fracción de la velocidad a pie, y cuánto frenan a
# la patineta en m/s² (a 10 m/s, 12 la paran en 4 m)
@export var WATER_FOOT_SPEED: float = 0.6
@export var WATER_BRAKE: float = 14.0
@export var GRASS_FOOT_SPEED: float = 0.8
@export var GRASS_BRAKE: float = 12.0
@export var RUBBLE_FOOT_SPEED: float = 0.65
@export var RUBBLE_BRAKE: float = 22.0

# Piedras (ver StoneThrower)
@export var STONE_SPEED: float = 22.0
@export var STONE_AIM_RANGE: float = 20.0           # hasta acá (m) pega donde se mira; más lejos, cae antes
@export var STONE_COOLDOWN: float = 4.0

@export var MOUSE_SENSITIVITY: float = 0.08
@export var CAMERA_SURFACE_FOLLOW: float = 0.5      # 0 = horizonte fijo, 1 = la vista sigue la normal entera
@export var CAMERA_TILT_SMOOTH: float = 8.0
## Al caer de la tabla, pérdida de velocidad por paso de 1/60 s.
const FALL_FRICTION := 0.1
@export var GRAVITY: float = 10.0

# Movimiento visual independiente del giro del mouse y del contacto.
var camera_motion := 1.0
@export var CAMERA_SPEED_FOV := 13.0
@export var CAMERA_CARVE_DEG := 3.25
@export var CAMERA_STEP_HEIGHT := 0.019
var motion: PlayerMotion

# =========================
# Air control (movement)
# =========================
@export var AIR_ACCEL_FOOT: float = 18.0          # aceleración horizontal en aire (a pie)
@export var AIR_ACCEL_SKATE: float = 12.0         # aceleración horizontal en aire (en skate)
@export var AIR_CTRL_FACTOR_FOOT: float = 0.85    # % de (walk/sprint) que podés "recuperar" en aire
@export var AIR_CTRL_FACTOR_SKATE: float = 0.35   # % de (SKATE_MAX_FLAT_SPEED) que podés "recuperar" en aire
@export var AIR_DRAG_NO_INPUT: float = 0.0        # si querés que pierda velocidad sin input (0 = sin drag)

# =========================
# Skate air tilt (visual)
# =========================
@export var AIR_NOSE_UP_DEG: float = 50.0         # trompa arriba al subir
@export var AIR_NOSE_DOWN_DEG: float = 80.0       # trompa abajo al caer
@export var AIR_VY_REF_UP: float = 6.0            # referencia de vy para tilt (subida)
@export var AIR_VY_REF_DOWN: float = 12.0         # referencia de vy para tilt (bajada)

@export var LAND_TAIL_UP_KICK_DEG: float = 50.0   # "golpe" al tocar piso (cola arriba)
@export var PITCH_KICK_DECAY: float = 14.0        # qué tan rápido vuelve a 0

var _pitch_kick_rad: float = 0.0

# =========================
# Crouch Parameters
# =========================
const STAND_HEIGHT: float = 1.8
const CROUCH_HEIGHT: float = 1.2 # Suficiente para pasar obstáculos bajos
const TWEEN_CROUCH_TIME: float = 0.2
var _crouch_tween: Tween

# =========================
# Nodes
# =========================
@onready var tilt: Node3D = $Tilt                   # inclinación parcial de la vista con la superficie
@onready var head: Node3D = $Tilt/Head              # yaw del mouse
@onready var camera: Camera3D = $Tilt/Head/Camera3D # pitch del mouse
@onready var skate_pivot: Node3D = $Skate
@onready var skate_visual: Node3D = $Skate/Skateboard
@onready var shaker: Node3D = $Tilt/Head/Shaker
@onready var mesh_instance: MeshInstance3D = $MeshInstance3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var head_check: ShapeCast3D = $HeadCheck
@onready var vert_probe: RayCast3D = $VertProbe
@onready var grind_sensor: Area3D = $GrindSensor
@onready var interactor: Interactor = $Interactor
@onready var trick_feed: TrickFeed = $TrickFeed

# Audios
@onready var skating: AudioStreamPlayer3D = $Sfx/Skating
@onready var skating_jump_start: AudioStreamPlayer3D = $Sfx/SkatingJumpStart
@onready var skating_jump_end: AudioStreamPlayer3D = $Sfx/SkatingJumpEnd
@onready var slide_start: AudioStreamPlayer3D = $Sfx/SlideStart
@onready var slide_mid: AudioStreamPlayer3D = $Sfx/SlideMid
@onready var slide_end: AudioStreamPlayer3D = $Sfx/SlideEnd
@onready var rotate: AudioStreamPlayer3D = $Sfx/Rotate

# HUD
@onready var hud_speed_label: Label = $CanvasLayer/HUD/SpeedContainer/SpeedHudLabel
@onready var hud_speed_bar: ProgressBar = $CanvasLayer/HUD/SpeedContainer/SpeedBar
@onready var hud_board_status: Label = $CanvasLayer/HUD/BoardStatus
@onready var hud_interact_prompt: Label = $CanvasLayer/HUD/InteractPrompt
var _balance_meter: GrindBalanceMeter

# =========================
# Exports
# =========================
@export var speed_lbl: Label
@export var player_state_machine: PlayerStateMachine
@export var SKATE_CAP_CHANGE_RATE: float = 4.0 #probar 6..14


# Skateboarding variables
var skate_max_speed_current: float = 10.0
var on_board: bool = false
var has_board_equipped: bool = true

const SKATE_ALIGN_SPEED := 12.0   # qué tan rápido la tabla sigue al piso / a la velocidad en el aire
var _skate_pivot_rest: Transform3D
var _skate_visual_rest: Transform3D
var _skate_visual_rest_scale: Vector3

@export var SKATE_MAX_FLAT_SPEED: float = 10.0
@export var SKATE_MAX_SPRINT_SPEED: float = 16.0
@export var SKATE_PUSH_ACCEL: float = 22.0
@export var SKATE_ROLL_FRICTION: float = 4.0
@export var SKATE_TURN_DEG := 155.0       # grados por segundo a baja velocidad
@export var SKATE_FAST_TURN_DEG := 90.0   # al máximo de sprint
@export var SKATE_CARVE_ANGLE := 52.0     # rumbo respecto a la vista con W + A/D
@export var SKATE_PUSH_PULSE := 0.22      # variación de empuje durante la patada
@export var SKATE_SLIDE_SPEED := 5.5      # entrada a derrape con freno + giro
@export var SKATE_SLIDE_BRAKE := 15.0     # m/s² durante un derrape

# Pendientes en skate, terreno sin marcar (ver docs/pendientes.md y SkateGroundPhysics)
@export var SKATE_STAND_SLOPE_GRAVITY: float = 0.5   # parado: fracción de la gravedad tangencial que se siente
@export var SKATE_CROUCH_SLOPE_GRAVITY: float = 1.0  # agachado: entera
@export var SKATE_CROUCH_SLOPE_FRICTION: float = 0.5 # agachado: fricción de rodadura en pendiente (en plano, la base)
@export var SKATE_UPHILL_DIFFICULTY: float = 1.2     # parado: cuánto bajan empuje y máximo al subir (× (1 - cos ángulo))
@export var SKATE_DOWNHILL_SPEED_GAIN: float = 0.6   # cuánto sube el máximo al bajar (× sin ángulo)
@export var SKATE_KINK_KEEP: float = 1.0             # velocidad que se conserva al pie de una rampa (0 = se pierde 1 - cos)

# Downhill mode (crouch en skate)
@export var SKATE_DOWNHILL_MAX_SPEED: float = 18.0
@export var DOWNHILL_TURN_FACTOR := 0.55

# =========================
# Vert (transiciones curvas: half-pipe, quarters, bowls)
# =========================
@export var VERT_ANGLE_DEG: float = 62.0            # en superficies sin marcar: ángulo donde manda la gravedad tangencial
@export var VERT_BLEND_DEG: float = 8.0             # ancho del blend con el modelo de pendientes
@export var VERT_FLAG_MIN_ANGLE_DEG: float = 4.0    # en superficies "vert": por debajo de este ángulo (deck, pie) modelo plano
@export var VERT_GRAVITY_SCALE: float = 1.0
@export var VERT_MAX_SPEED: float = 18.0
@export var VERT_FRICTION_FACTOR: float = 0.25      # fricción de rodadura en superficies vert (× la base)
@export var VERT_STEER_FACTOR: float = 0.5          # carving lateral en la pared (× el normal)
@export var VERT_FLOOR_MAX_ANGLE_DEG: float = 85.0  # floor_max_angle en superficies "vert" (contra la normal suavizada)
@export var SKATE_FLOOR_MAX_ANGLE_DEG: float = 70.0 # floor_max_angle en el resto del terreno en skate (contra UP: rampas sí, paredes no)
@export var SURFACE_NORMAL_SMOOTH: float = 20.0     # suavizado de la normal para up_direction/cámara
@export var AIR_UP_DECAY: float = 4.0               # cuánto tarda up_direction en volver a UP en el aire
@export var VERT_LIP_RELEASE_VY: float = 2.0        # vy subiendo a partir de la cual no hay snap (salida por el labio)
## Altura máxima sobre la salida de una transición, antes del extra por ollie.
@export_range(0.25, 4.0, 0.05, "suffix:m") var VERT_AIR_HEIGHT := 1.35
@export var VERT_ENERGY_KEEP: float = 1.0           # cuánta velocidad se devuelve tras cada cara del trimesh
@export var VERT_JUMP_ALONG_NORMAL: float = 1.0     # 0 = salto vertical, 1 = salto a lo largo de la normal

# =========================
# Grind (rieles: estado Grind + GrindRail)
# =========================
@export var GRIND_SNAP_HEIGHT: float = 0.6          # pies hasta este alto por encima del riel
@export var GRIND_SNAP_HEIGHT_BELOW: float = 0.15   # o hasta esto por debajo
@export var GRIND_SNAP_RADIUS: float = 0.45         # distancia horizontal máxima al riel
@export var GRIND_SNAP_MAX_VY: float = 0.5          # solo cayendo (o cerca del ápice)
@export var GRIND_MIN_SPEED: float = 4.0
@export var GRIND_FRICTION: float = 0.6
@export var GRIND_GRAVITY_SCALE: float = 1.0        # rieles inclinados: bajar acelera, subir frena
@export var GRIND_JUMP_UP: float = 5.0
@export var GRIND_JUMP_FORWARD: float = 1.0
@export var GRIND_EXIT_MIN_SPEED: float = 1.0
@export var GRIND_REENTER_COOLDOWN: float = 0.25
@export var GRIND_FEET_OFFSET: float = 0.02
## Entrar al riel más cruzado que esto es un boardslide; más derecho, un 50-50
@export var GRIND_BOARDSLIDE_ANGLE_DEG: float = 30.0
# Minijuego de equilibrio (ver GrindBalance). Aceleraciones en anchos de medidor por s²
@export var GRIND_BALANCE_INSTABILITY: float = 1.0  # cuánto se va hacia el lado al que ya está inclinado
@export var GRIND_BALANCE_GROWTH: float = 1.5       # cuánto crece lo anterior por cada segundo de grind
@export var GRIND_BALANCE_CONTROL: float = 6.0      # empuje de A y D
@export var GRIND_BALANCE_DAMPING: float = 0.5
@export var GRIND_BALANCE_WOBBLE: float = 0.4       # vaivén que lo saca del centro
@export var GRIND_BALANCE_START_OFFSET: float = 0.3 # desequilibrio inicial al caer en el borde del enganche
@export var GRIND_BALANCE_TILT_DEG: float = 12.0    # inclinación de la vista y la tabla al borde de caerse
var grinding: bool = false
var grind_balance: GrindBalance
# La tabla va cruzada sobre el riel (boardslide). Lo escribe Grind al entrar
var grind_sideways: bool = false
var grind_cooldown: float = 0.0
signal grind_started(rail: GrindRail)
signal grind_ended
## Saltó (a pie, en skate o desde un riel)
signal landed(impact: float, perfect: bool)
signal jumped
## La tabla completó el giro de un truco de aire
signal flip_finished(flip: SkateTricks.Flip)

# Jump charge variables (consumidas por InAir.sm_enter)
@export var MAX_JUMP_VELOCITY: float = 6.5
@export var MIN_JUMP_VELOCITY: float = 2.0
var jump_velocity: float = 0.0
@export var jump_charge_velocity: float = 13.0

# Coyote time
@export var COYOTE_TIME: float = 0.2
var _coyote_timer: float = 0.0
var _was_on_floor: bool = false
var _jumped: bool = false  # para no activar coyote al saltar

# Collision fall detection
@export var COLLISION_FALL_SPEED: float = 8.0
@export var COLLISION_FALL_RATIO: float = 0.5   # caída si la velocidad 3D queda por debajo de este % tras el choque

# Trick impulse
@export var TRICK_SPEED_BOOST: float = 1.5
@export var TRICK_BOOST_DECAY: float = 0.5   # m/s² — a 1.5 boost dura ~3s
var _trick_boost: float = 0.0

# =========================
# Wallride (muros de la capa 5; solo se engancha desde el aire)
# =========================
@export var WALLRIDE_GRAVITY_SCALE: float = 0.3     # gravedad mientras se patina de costado sobre una pared casi vertical
@export var WALLRIDE_MIN_ANGLE_DEG: float = 60.0    # desde este ángulo de superficie empieza a contar como wallride
@export var WALLRIDE_FULL_ANGLE_DEG: float = 80.0
@export var WALLRIDE_MIN_LATERAL_SPEED: float = 3.0 # velocidad horizontal sobre la pared para el ride pleno
@export var WALLRIDE_FRICTION_FACTOR: float = 0.25  # × la fricción base
@export var WALLRIDE_JUMP_UP_MIX: float = 0.5       # 0 = saltar perpendicular a la pared, 1 = recto hacia arriba
@export var WALLRIDE_CAMERA_FOLLOW: float = 0.3     # inclinación de la vista durante el ride
@export var WALLRIDE_REENTER_COOLDOWN: float = 0.25
var wallride_active: bool = false   # el muro tocado cuenta como piso hasta tocar piso común o saltar
var wallride_weight: float = 0.0    # 0..1: de costado sobre pared marcada (lo escribe SkateGroundPhysics)
var _wallride_cooldown: float = 0.0
var _slide_sound_on: bool = false

# Aterrizaje: la velocidad tangencial se conserva; el peso se transmite con cámara
@export var LANDING_SHAKE_PER_MS: float = 0.15     # shake por cada m/s de impacto contra la superficie
@export var LANDING_DIP_PER_MS: float = 0.02       # metros que baja la cámara por cada m/s de impacto
@export var LANDING_DIP_MAX: float = 0.25
@export var LANDING_DIP_RECOVER: float = 1.0       # m/s con los que la cámara vuelve
@export var LANDING_HEAVY := 8.0
@export var LANDING_WINDOW := 0.16   # Ctrl antes de apoyar las ruedas
@export var LANDING_MIN_IMPACT: float = 2.0        # por debajo no hay feedback
var _landing_dip: float = 0.0

# Jump charge feedback
@export var jump_charge_shake_intensity: float = 0.5
@export var charge_flash_color: Color = Color(1.0, 1.0, 0.8, 0.045)
@export var charge_crouch_dip: float = -0.15  # cuánto baja la cámara al cargar
var jump_fully_charged: bool = false
var _charge_flash: ColorRect
signal jump_charge_full
## Volvió a su punto de aparición
signal respawned
## Lo mataron. `cause`: qué fue (sniper, blast, time). Qué pasa después lo decide el nivel.
signal killed(cause: StringName)


# Escena de la tabla suelta que aparece al caerse
@export var world_board_scene: PackedScene
# La tabla de este jugador tirada en el mundo (null mientras la tiene encima)
var _world_board: WorldBoard = null

# -------------------------
# Interacción y objetos que lleva encima
# -------------------------
## Cambió lo que el jugador lleva encima (hoy, el dron)
signal carried_changed
# Para apoyar algo en el piso frente al jugador (ver get_drop_transform)
const DROP_MIN_DISTANCE := 0.9     # nunca más cerca que esto: no se le apoya encima
const DROP_HEIGHT := 0.1           # sobre el piso
const DROP_CLEARANCE := 0.3        # radio libre que necesita lo que se apoya
const DRONE_DEPLOY_DISTANCE := 1.5 # a cuánto queda el dron al sacarlo
## El dron que lleva encima, o null si está en el mundo. Cuando exista el inventario pasa a
## ser uno de sus slots.
var carried_drone: Drone = null


# =========================
# Lifecycle
# =========================
func _ready() -> void:
	add_to_group("player")
	# Las explosiones lo alcanzan (ver Blast)
	add_to_group(&"blast_target")
	respawn_transform = global_transform
	interactor.setup(self, camera)
	skate_physics = SkateGroundPhysics.new(self)
	motion = PlayerMotion.new(self)
	ground_effects = GroundEffects.new(self)
	grind_balance = GrindBalance.new(self)
	stones = StoneThrower.new(self)
	floor_snap_length = FLOOR_SNAP_LENGTH
	safe_margin = 0.02            # probar 0.01–0.05
	skate_max_speed_current = SKATE_MAX_FLAT_SPEED

	_skate_pivot_rest = skate_pivot.transform
	_skate_visual_rest = skate_visual.transform
	_skate_visual_rest_scale = skate_visual.scale
	# Rodadura y deslizamiento se sostienen hasta que termina el contacto.
	for sound: AudioStreamPlayer3D in [skating, slide_mid]:
		if sound.stream is AudioStreamMP3:
			(sound.stream as AudioStreamMP3).loop = true
	
	skate_pivot.visible = false

	# La sensibilidad del mouse es un ajuste del juego (Opciones > Juego)
	_apply_game_settings()
	GameSettings.game_settings_updated.connect(_apply_game_settings)

	# Overlay de carga completa
	_charge_flash = ColorRect.new()
	_charge_flash.color = charge_flash_color
	_charge_flash.color.a = 0.0
	_charge_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_charge_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_charge_flash.visible = false
	$CanvasLayer.add_child(_charge_flash)
	motion.reset()

	_balance_meter = GrindBalanceMeter.new()
	_balance_meter.name = "BalanceMeter"
	$CanvasLayer/HUD.add_child(_balance_meter)


func _apply_game_settings() -> void:
	MOUSE_SENSITIVITY = GameSettings.get_mouse_sensitivity()
	camera_motion = GameSettings.get_camera_motion()
	if camera_motion == 0.0:
		shaker.reset()


func _unhandled_input(event: InputEvent) -> void:
	for i in range(_held_on_return.size() - 1, -1, -1):
		if event.is_action_released(_held_on_return[i]):
			_held_on_return.remove_at(i)
	# Con el mouse libre (menú de debug abierto) o con la vista en el dron no se mueve la cámara
	if event is InputEventMouseMotion and _is_listening() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Yaw SOLO en Head (no en el cuerpo)
		head.rotate_y(deg_to_rad(-event.relative.x * MOUSE_SENSITIVITY))

		# Pitch en cámara
		camera.rotate_x(deg_to_rad(-event.relative.y * MOUSE_SENSITIVITY))
		camera.rotation.x = clampf(camera.rotation.x, deg_to_rad(-76.0), deg_to_rad(68.0))


func _process(_delta: float) -> void:
	_update_hud()
	_update_speed_label()


func _physics_process(delta: float) -> void:
	# Antes que los estados (el padre procesa primero): normal suavizada y perfil de piso
	_update_surface_frame(delta)
	ground_effects.update()
	# La inclinación afecta la dirección proyectada del movimiento.
	motion.update_tilt(delta)
	is_running = action_pressed("sprint")

	# Determinístico: no dependemos de eventos para sprint / input
	var target_cap := SKATE_MAX_SPRINT_SPEED if (on_board and is_running) else SKATE_MAX_FLAT_SPEED
	skate_max_speed_current = move_toward(skate_max_speed_current, target_cap, SKATE_CAP_CHANGE_RATE * delta)

	# Trick boost decay
	_trick_boost = move_toward(_trick_boost, 0.0, TRICK_BOOST_DECAY * delta)
	grind_cooldown = maxf(grind_cooldown - delta, 0.0)

	# Coyote time tracking
	var on_floor_now := is_on_floor()
	if _was_on_floor and not on_floor_now and not _jumped:
		_coyote_timer = COYOTE_TIME
	if on_floor_now:
		_coyote_timer = 0.0
		# Solo al aterrizar: en el tick que sigue a un salto is_on_floor() todavía es el de antes, y
		# borrarlo ahí habilitaba un coyote jump que le cortaba la altura al salto
		if not _was_on_floor:
			_jumped = false
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)
	_was_on_floor = on_floor_now

	_update_input_direction()
	_update_jump_charge(delta)
	_update_interaction()
	stones.update(delta)
	threats.tick(delta)

	motion.step(delta)


# =========================
# Marco de superficie (surface-following)
# =========================
func _update_surface_frame(delta: float) -> void:
	var contact := _detect_marked_contact()
	# El wallride termina al tocar piso común o al perder el contacto con el muro
	if wallride_active and (contact["ground_plain"] or not (contact["wallride"] or contact["vert"])):
		wallride_active = false
	on_vert_surface = contact["vert"] or (contact["wallride"] and wallride_active)
	# Sube al instante (para no frenar con el modelo plano justo tras aterrizar) y baja suave
	vert_flag_weight = 1.0 if on_vert_surface else move_toward(vert_flag_weight, 0.0, delta * 10.0)
	_wallride_cooldown = maxf(_wallride_cooldown - delta, 0.0)
	if grinding or not (on_board and is_on_floor()):
		wallride_weight = 0.0

	var target := Vector3.UP
	var in_contact := false
	if grinding:
		pass   # sin move_and_slide, el estado de piso es viejo: la vista vuelve a nivel
	elif is_on_floor():
		target = get_floor_normal()
		in_contact = true
	elif on_vert_surface and is_on_wall():
		# Tocando una pared marcada desde el aire: apuntar up_direction hacia ella para que cuente como piso
		target = get_wall_normal()
		in_contact = true

	if not on_board:
		surface_normal_smoothed = Vector3.UP
	else:
		# En contacto sigue la normal rápido; en el aire vuelve a UP despacio
		var rate := SURFACE_NORMAL_SMOOTH if in_contact else AIR_UP_DECAY
		var t := 1.0 - exp(-rate * delta)
		# nlerp: slerp tira un error con normales casi paralelas
		surface_normal_smoothed = surface_normal_smoothed.lerp(target, t).normalized()
	_apply_floor_profile()
	if not on_board or not is_on_floor() or grinding:
		skate_physics.reset_steering()
	_update_slide_sound()


## Contactos del último move_and_slide (+ el rayo bajo los pies si está en piso, para el contacto
## que solo mantiene el snap): {"vert": bool, "wallride": bool, "ground_plain": bool}.
## ground_plain = collider sin marcar con normal a menos de 45° de UP (piso común).
func _detect_marked_contact() -> Dictionary:
	var contact := {"vert": false, "wallride": false, "ground_plain": false}
	if not on_board:
		return contact
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var layer := Surface.layers_of(col.get_collider(), col.get_normal())
		if layer & VERT_LAYER_BIT:
			contact["vert"] = true
		elif layer & WALLRIDE_LAYER_BIT:
			contact["wallride"] = true
		elif col.get_normal().dot(Vector3.UP) > 0.7071:
			contact["ground_plain"] = true
	if is_on_floor() and not (contact["vert"] or contact["wallride"]):
		# Al entrar cerca de la coronación el centro de la cápsula puede estar
		# por encima del muro aunque las ruedas sigan apoyadas en la cara.
		var capsule := collision_shape.shape as CapsuleShape3D
		vert_probe.position.y = capsule.radius if wallride_active else collision_shape.position.y
		vert_probe.target_position = -surface_normal_smoothed * VERT_PROBE_LENGTH
		vert_probe.force_raycast_update()
		if vert_probe.is_colliding():
			var layer := Surface.layers_of(vert_probe.get_collider(), vert_probe.get_collision_normal())
			if layer & VERT_LAYER_BIT:
				contact["vert"] = true
			elif layer & WALLRIDE_LAYER_BIT:
				contact["wallride"] = true
	return contact


## Solo desde el aire (lo llama InAir tras move_and_slide, sin piso): si el cuerpo tocó un muro
## de la capa "wallride", ese muro pasa a ser el piso: la normal suavizada salta a la del muro y
## un snap lo pega. Devuelve true si quedó en piso.
func try_attach_wallride() -> bool:
	if not on_board or wallride_active or _wallride_cooldown > 0.0:
		return false
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		if (Surface.layers_of(col.get_collider(), col.get_normal()) & WALLRIDE_LAYER_BIT) == 0:
			continue
		var n := col.get_normal()
		if n.dot(Vector3.UP) > 0.7071:
			continue   # es su cara de arriba, no la pared
		surface_normal_smoothed = n
		wallride_active = true
		on_vert_surface = true
		vert_flag_weight = 1.0
		_apply_floor_profile()
		floor_snap_length = FLOOR_SNAP_LENGTH
		apply_floor_snap()
		if is_on_floor():
			return true
		wallride_active = false
		on_vert_surface = false
		return false
	return false


func _update_slide_sound() -> void:
	var want := on_board and not grinding and (wallride_weight > 0.5 or skate_physics.sliding)
	if want and not _slide_sound_on:
		_slide_sound_on = true
		slide_start.play()
		slide_mid.play()
	elif not want and _slide_sound_on:
		_slide_sound_on = false
		if not grinding:
			slide_mid.stop()
			slide_end.play()


## A pie: piso hasta FOOT_FLOOR_MAX_ANGLE_DEG contra UP. En skate sobre superficie "vert": el piso es cualquier cosa
## hasta VERT_FLOOR_MAX_ANGLE_DEG contra la normal suavizada (sigue paredes curvas). En el resto
## del terreno en skate: contra UP hasta SKATE_FLOOR_MAX_ANGLE_DEG (rampas empinadas sí, paredes no).
func _apply_floor_profile() -> void:
	if not on_board:
		up_direction = Vector3.UP
		floor_max_angle = deg_to_rad(FOOT_FLOOR_MAX_ANGLE_DEG)
		floor_stop_on_slope = true
	elif on_vert_surface:
		up_direction = surface_normal_smoothed
		floor_max_angle = deg_to_rad(VERT_FLOOR_MAX_ANGLE_DEG)
		floor_stop_on_slope = false
	else:
		up_direction = Vector3.UP
		floor_max_angle = deg_to_rad(SKATE_FLOOR_MAX_ANGLE_DEG)
		# true: evita saltitos de un tick subiendo rampas con velocidad tangencial; no bloquea la
		# gravedad tangencial (solo frena velocidades que apuntan recto hacia abajo)
		floor_stop_on_slope = true


# =========================
# Coyote time
# =========================
func can_coyote_jump() -> bool:
	return _coyote_timer > 0.0

func consume_coyote_jump() -> void:
	mark_jumped()

func mark_jumped() -> void:
	_jumped = true
	_coyote_timer = 0.0
	jumped.emit()


# =========================
# Input / Movement helpers
# =========================
func fall_friction(delta: float) -> float:
	return 1.0 - pow(1.0 - FALL_FRICTION, delta * 60.0)


## Aceleración, frenado y cambios de dirección independientes. Al bajar de la
## tabla se conserva la velocidad de entrada, incluso por encima del sprint.
func walk_step(speed: float, delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var target := input_direction * speed * foot_speed_factor()
	var rate := FOOT_ACCEL
	if target.is_zero_approx():
		rate = FOOT_BRAKE
	elif not flat.is_zero_approx():
		var turn := 1.0 - clampf(flat.normalized().dot(target.normalized()), 0.0, 1.0)
		rate = lerpf(FOOT_BRAKE if flat.length_squared() > target.length_squared() else FOOT_ACCEL,
				FOOT_TURN_ACCEL, turn)
	flat = flat.move_toward(target, delta * rate)
	velocity.x = flat.x
	velocity.z = flat.z
	move_on_foot()


## Mueve el cuerpo a pie, apoyado en el piso. Cuesta abajo la velocidad sigue la pendiente: si fuera
## horizontal, el cuerpo quedaría en el aire y `move_and_slide()` lo bajaría de a escalones de
## `safe_margin`, que se ven como un temblor. Cuesta arriba ya sube solo, y con velocidad hacia
## arriba despegaría al final de la rampa.
func move_on_foot() -> void:
	var fall := velocity.y
	if is_on_floor() and fall <= 0.0:
		var n := get_floor_normal()
		velocity.y = minf(-(n.x * velocity.x + n.z * velocity.z) / n.y, 0.0)
	move_and_slide()
	# Al pasarse de un borde la normal es la del borde, casi de costado: no es una caída
	if not is_on_floor():
		velocity.y = fall


## Factor de la velocidad a pie según la pendiente: 1 en plano, de costado, bajando y subiendo
## hasta FOOT_SLOPE_EASY_DEG; subiendo algo más empinado baja hasta FOOT_STEEP_SPEED_FACTOR en
## el límite caminable (más allá es una pared y directamente no se sube).
func foot_slope_factor() -> float:
	if not is_on_floor() or input_direction.is_zero_approx():
		return 1.0
	var n := get_floor_normal()
	var angle := rad_to_deg(acos(clampf(n.dot(Vector3.UP), -1.0, 1.0)))
	if angle <= FOOT_SLOPE_EASY_DEG:
		return 1.0
	# La normal se inclina hacia abajo de la pendiente: cuesta arriba es su horizontal invertida
	var uphill := Vector3(-n.x, 0.0, -n.z).normalized()
	var climbing := clampf(input_direction.dot(uphill), 0.0, 1.0)
	var steep := clampf(inverse_lerp(FOOT_SLOPE_EASY_DEG, FOOT_FLOOR_MAX_ANGLE_DEG, angle), 0.0, 1.0)
	return lerpf(1.0, FOOT_STEEP_SPEED_FACTOR, steep * climbing)


## Factor total de la velocidad a pie: la pendiente y el terreno que se pisa.
func foot_speed_factor() -> float:
	return foot_slope_factor() * ground_effects.foot_speed()


## Lectura de acciones del jugador. Todo el código del jugador pasa por acá (y no por Input
## directo) para que la entrada se pueda apagar mientras la vista está en el dron o está muerto.
func _is_listening() -> bool:
	return input_enabled and not dead


func action_pressed(action: StringName) -> bool:
	return _is_listening() and Input.is_action_pressed(action)


func action_just_pressed(action: StringName) -> bool:
	return _is_listening() and Input.is_action_just_pressed(action)


func action_just_released(action: StringName) -> bool:
	return _is_listening() and Input.is_action_just_released(action)


func input_axis(negative: StringName, positive: StringName) -> float:
	if not _is_listening():
		return 0.0
	if _held_on_return.is_empty():
		return Input.get_axis(negative, positive)
	var plus := 0.0 if positive in _held_on_return else Input.get_action_strength(positive)
	var minus := 0.0 if negative in _held_on_return else Input.get_action_strength(negative)
	return plus - minus


## Activa o desactiva la vista del jugador: su cámara, su HUD y la lectura de teclado y mouse.
## Con la vista apagada (visor del dron puesto) el cuerpo sigue simulándose sin entrada:
## rueda hasta frenar, cae si estaba en el aire, etc.
func set_view_active(active: bool) -> void:
	if active != input_enabled:
		_held_on_return.clear()
		if active:
			for action: StringName in [&"up", &"down", &"left", &"right"]:
				if Input.is_action_pressed(action):
					_held_on_return.append(action)
	input_enabled = active
	$CanvasLayer.visible = active
	if active:
		camera.make_current()
	else:
		player_state_machine.reset_input()
		# Una carga de salto a medias no debe dispararse al volver
		jump_velocity = 0.0
		jump_fully_charged = false


## Hacia dónde mira el jugador en el plano horizontal. El cuerpo no rota: el yaw vive en Head.
func get_flat_forward() -> Vector3:
	var fwd := -head.global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized() if not fwd.is_zero_approx() else Vector3.FORWARD


func _update_input_direction() -> void:
	# Un menú o el cambio de foco pueden consumir el evento de soltar.
	for i in range(_held_on_return.size() - 1, -1, -1):
		if not Input.is_action_pressed(_held_on_return[i]):
			_held_on_return.remove_at(i)
	var x := input_axis("left", "right")
	var z := input_axis("up", "down")
	if x == 0.0 and z == 0.0:
		input_direction = Vector3.ZERO
		return
	# Sobre el plano horizontal a partir del forward aplanado (con el Tilt inclinado, el Euler yaw no sirve)
	var f := get_flat_forward()
	var r := f.cross(Vector3.UP)
	input_direction = (r * x - f * z).normalized()


func _update_jump_charge(delta: float) -> void:
	# Carga de salto determinística (con delta).
	# Importante: NO reseteamos jump_velocity al soltar acá,
	# porque el StateMachine (ej InAir.sm_enter) lo consume y lo pone en 0.
	# Si NO está en skate (o está grindeando, o con las ruedas clavadas), no hay carga
	if not on_board or grinding or ground_effects.stops_board():
		jump_velocity = 0.0
		jump_fully_charged = false
		return

	# Una carga sólo se conserva durante la tolerancia de salida del borde.
	if not is_on_floor():
		if not can_coyote_jump():
			jump_velocity = 0.0
		jump_fully_charged = false
		return

	# Solo carga si arrancó con un press en el piso: aterrizar con Space apretado
	# (p. ej. tras saltar de un riel) no carga ni dispara un salto al soltar
	if action_pressed("jump") and jump_velocity > 0.0:
		jump_velocity = min(
			jump_velocity + jump_charge_velocity * delta,
			MAX_JUMP_VELOCITY
		)
		# Shake proporcional a la carga
		var charge_ratio := (jump_velocity - MIN_JUMP_VELOCITY) / maxf(MAX_JUMP_VELOCITY - MIN_JUMP_VELOCITY, 0.001)
		shaker.shake(0.05, camera_motion * charge_ratio * jump_charge_shake_intensity)
		# Flag de carga completa
		if not jump_fully_charged and jump_velocity >= MAX_JUMP_VELOCITY:
			jump_fully_charged = true
			jump_charge_full.emit()
	else:
		jump_fully_charged = false


func _update_speed_label() -> void:
	if speed_lbl == null:
		return
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var slope := get_slope_data()
	var angle_deg: float = float(slope["angle_deg"])
	var tangent: Vector3 = slope["tangent"]

	# Descomponer velocidad en ejes de cámara
	var cam_basis := head.global_transform.basis
	var fwd := -cam_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var rt := cam_basis.x
	rt.y = 0.0
	rt = rt.normalized()

	var fwd_spd := horiz.dot(fwd)
	var lat_spd := horiz.dot(rt)

	speed_lbl.text = "Spd: %.1f  fwd: %.1f  lat: %.1f\nSlope: %.1f°  tan: %s" % [
		get_ground_speed(), fwd_spd, lat_spd,
		angle_deg, str(tangent.snapped(Vector3(0.01, 0.01, 0.01)))
	]


func _update_hud() -> void:
	# El Label traduce la clave; vacío = nada para usar
	hud_interact_prompt.text = String(interactor.get_prompt())
	var speed := get_ground_speed()
	hud_speed_label.text = "%.1f %s" % [speed, tr("HUD_UNIT_MPS")]
	hud_speed_bar.max_value = SKATE_MAX_SPRINT_SPEED
	hud_speed_bar.value = speed
	if grinding:
		_balance_meter.show_balance(grind_balance.value, grind_balance.get_difficulty())
	else:
		_balance_meter.hide_balance()
	# Claves de traducción: el Label las traduce
	if grinding:
		hud_board_status.text = "PLAYER_STATE_GRIND"
	elif wallride_weight > 0.5:
		hud_board_status.text = "PLAYER_STATE_WALLRIDE"
	elif on_board and skate_physics.sliding:
		hud_board_status.text = "PLAYER_STATE_SLIDE"
	elif on_board and is_on_floor() and motion.clean_landing_left > 0.0 and not ground_effects.stops_board():
		hud_board_status.text = "PLAYER_STATE_CLEAN"
	else:
		hud_board_status.text = "PLAYER_STATE_SKATE" if on_board else "PLAYER_STATE_FOOT"
		# Explica por qué va más lento y no puede subirse a la patineta
		if ground_effects.stops_board():
			hud_board_status.text = "%s · %s" % [tr(hud_board_status.text), tr("GROUND_" + (Ground.Type.find_key(ground_effects.current) as String))]


# =========================
# Skate surface alignment
# =========================
func update_skate_surface_alignment(delta: float) -> void:
	# Solo si estamos arriba y visible
	if not on_board or not skate_pivot.visible:
		return
	# Si está trickeando, no interferimos
	#if player_is_tricking:
	#	return

	# Up deseado: normal del piso (si estamos en suelo), sino UP
	var up := Vector3.UP
	if is_on_floor():
		up = get_floor_normal().normalized()

	# Forward deseado: dirección de movimiento sobre la superficie (si hay), sino forward de la cámara (head)
	var move := velocity.slide(up)
	var fwd := move
	if fwd.length() < 0.05:
		fwd = -head.global_transform.basis.z

	# Proyectar forward sobre el plano del piso para evitar "clavarse" en la normal
	var fwd_on_plane := fwd - up * fwd.dot(up)
	if fwd_on_plane.length() < 0.001:
		return
	fwd_on_plane = fwd_on_plane.normalized()

	# Construir una base ortonormal donde:
	#  - Y = up (normal del piso)
	#  - -Z = forward (Godot: -Z es "forward")
	var z := -fwd_on_plane
	var x := up.cross(z).normalized()
	z = x.cross(up).normalized()

	var target_basis := Basis(x, up, z)

	# Suavizado por slerp (evita snaps en superficies curvas)
	var t: float = clampf(SKATE_ALIGN_SPEED * delta, 0.0, 1.0)

	# La tabla se inclina al cargar el canto y se cruza al derrapar. La trayectoria
	# física ya se resolvió en el plano del suelo.
	target_basis *= Basis(Vector3.UP, -skate_physics.slide * deg_to_rad(62.0))
	target_basis *= Basis(Vector3.BACK, -skate_physics.lean * deg_to_rad(9.0))

	# aplicar kick de aterrizaje en suelo y decaerlo
	_pitch_kick_rad = move_toward(_pitch_kick_rad, 0.0, PITCH_KICK_DECAY * delta)
	target_basis = target_basis * Basis(Vector3.RIGHT, _pitch_kick_rad)

	var current_q: Quaternion = skate_pivot.global_transform.basis.get_rotation_quaternion()
	var target_q: Quaternion = target_basis.get_rotation_quaternion()
	var q: Quaternion = current_q.slerp(target_q, t)

	var gt := skate_pivot.global_transform
	gt.basis = Basis(q)
	skate_pivot.global_transform = gt


# =========================
# Board management
# =========================
## Si puede subirse a la patineta ahí donde está.
func can_mount() -> bool:
	return has_board_equipped and not ground_effects.stops_board()


## Guarda la patineta y sigue a pie con la velocidad que traía.
func step_off_board() -> void:
	on_board = false
	skate_pivot.visible = false
	jump_velocity = 0.0
	jump_fully_charged = false
	stop_rolling_sound()
	# Agachado (puede ser bajo un techo) sigue agachado: Crouch también sirve a pie
	if not is_crouching:
		player_state_machine.transition_to("Sprint" if is_running else "Walk")


func skate_kick_takeoff() -> void:
	# opcional: ayuda a que se note incluso con vy bajo
	_pitch_kick_rad = deg_to_rad(-AIR_NOSE_UP_DEG) * 0.35

func skate_kick_landing() -> void:
	# cola arriba = trompa abajo (pitch positivo en Godot)
	_pitch_kick_rad = deg_to_rad(LAND_TAIL_UP_KICK_DEG)

func update_skate_air_alignment(delta: float) -> void:
	if not on_board or not skate_pivot.visible:
		return
#	if player_is_tricking:
#		return

	# Up fijo en aire
	var up: Vector3 = Vector3.UP

	# Forward deseado: velocidad horizontal (si hay), sino input/cámara
	var move := Vector3(velocity.x, 0.0, velocity.z)
	var fwd: Vector3 = move
	if fwd.length() < 0.05:
		fwd = input_direction
		fwd.y = 0.0
	if fwd.length() < 0.05:
		fwd = -head.global_transform.basis.z
		fwd.y = 0.0

	if fwd.length() < 0.001:
		return
	fwd = fwd.normalized()

	# Base mirando a fwd con up = UP
	var z: Vector3 = -fwd
	var x: Vector3 = up.cross(z).normalized()
	z = x.cross(up).normalized()
	var target_basis: Basis = Basis(x, up, z)

	# Pitch dinámico por vy (subida = trompa arriba / bajada = trompa abajo)
	var vy: float = velocity.y
	var pitch_air: float = 0.0
	if vy > 0.1:
		var k_up: float = clampf(vy / AIR_VY_REF_UP, 0.0, 1.0)
		pitch_air = lerpf(0.0, deg_to_rad(AIR_NOSE_UP_DEG), k_up)
	elif vy < -0.1:
		var k_down: float = clampf((-vy) / AIR_VY_REF_DOWN, 0.0, 1.0)
		pitch_air = lerpf(0.0, deg_to_rad(-AIR_NOSE_DOWN_DEG), k_down)

	# Sumar kick (takeoff/landing) y decaerlo suavemente
	var pitch_total: float = pitch_air + _pitch_kick_rad
	_pitch_kick_rad = move_toward(_pitch_kick_rad, 0.0, PITCH_KICK_DECAY * delta)

	target_basis = target_basis * Basis(Vector3.RIGHT, pitch_total)

	# Slerp suave
	var t: float = clampf(SKATE_ALIGN_SPEED * delta, 0.0, 1.0)

	var current_q: Quaternion = skate_pivot.global_transform.basis.get_rotation_quaternion()
	var target_q: Quaternion = target_basis.get_rotation_quaternion()
	var q: Quaternion = current_q.slerp(target_q, t)

	var gt: Transform3D = skate_pivot.global_transform
	gt.basis = Basis(q)
	skate_pivot.global_transform = gt


## Deja la tabla suelta en el mundo, lanzada hacia launch_dir. Queda a nombre de este
## jugador: solo él la levanta y, si no va a buscarla, vuelve sola.
func spawn_world_board(launch_dir: Vector3 = Vector3.ZERO) -> void:
	if world_board_scene == null:
		push_warning("Player: world_board_scene no está asignada, la tabla no aparece al caer.")
		return
	_discard_world_board()

	_world_board = world_board_scene.instantiate() as WorldBoard
	_world_board.board_owner = self
	# Hermana del jugador: vive en el nivel, no cuelga de él
	get_parent().add_child(_world_board)
	var dir := launch_dir if not launch_dir.is_zero_approx() else get_flat_forward()
	# Offset para que no aparezca dentro del muro, más un pequeño kick hacia arriba
	_world_board.global_transform = global_transform.translated(dir * 0.8 + Vector3.UP * 0.3)
	_world_board.linear_velocity = dir * 6.0 + Vector3.UP * 2.0


func fall_from_board(launch_dir: Vector3 = Vector3.ZERO) -> void:
	if not on_board:
		return

	on_board = false
	has_board_equipped = false
	skate_pivot.visible = false
	spawn_world_board(launch_dir)


## El jugador recupera su tabla (la levantó o volvió sola).
func obtain_world_board() -> void:
	_discard_world_board()
	has_board_equipped = true
	reset_skate_pose()


## La tabla perdida: vuelve sola cuando termina su cuenta. null si la tiene.
func get_lost_board() -> WorldBoard:
	return _world_board if is_instance_valid(_world_board) else null


func _discard_world_board() -> void:
	if is_instance_valid(_world_board):
		_world_board.queue_free()
	_world_board = null


# =========================
# Interacción
# =========================
## `interact` usa lo que el Interactor tiene enfocado (el dron, la tabla). Sin nada
## enfocado, apoya en el piso el dron que lleva encima.
func _update_interaction() -> void:
	if not action_just_pressed("interact"):
		return
	if not interactor.interact():
		deploy_drone()


## Guarda el dron (tiene que estar desarmado). Devuelve false si no se pudo.
func pick_up_drone(drone: Drone) -> bool:
	if carried_drone != null or not drone.stow():
		return false
	receive_drone(drone)
	return true


## Pasa a llevar encima un dron que ya está fuera del mundo: lo guardó, o se terminó de recargar.
func receive_drone(drone: Drone) -> void:
	carried_drone = drone
	# El dron manda: si vuelve al mundo por otro camino, el jugador deja de llevarlo
	drone.stowed_changed.connect(_on_carried_drone_stowed_changed)
	carried_changed.emit()


## Apoya en el piso, frente al jugador, el dron que lleva encima.
func deploy_drone() -> bool:
	if carried_drone == null:
		return false
	carried_drone.deploy(get_drop_transform(DRONE_DEPLOY_DISTANCE))
	return true


func _on_carried_drone_stowed_changed(stowed: bool) -> void:
	if stowed or carried_drone == null:
		return
	carried_drone.stowed_changed.disconnect(_on_carried_drone_stowed_changed)
	carried_drone = null
	carried_changed.emit()


## Dónde apoyar algo en el piso frente al jugador, mirando hacia donde mira él: a
## `distance` metros si hay lugar; contra una pared, hacia el costado que tenga más lugar.
## Necesita una bola libre de DROP_CLEARANCE de radio desde el pecho hasta donde apoya.
func get_drop_transform(distance: float) -> Transform3D:
	var forward := get_flat_forward()
	var right := forward.cross(Vector3.UP)
	var chest := global_position + Vector3.UP * 1.0
	var space := get_world_3d().direct_space_state

	var probe := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = DROP_CLEARANCE
	probe.shape = ball
	probe.transform = Transform3D(Basis.IDENTITY, chest)
	probe.collision_mask = Layers.TERRAIN
	var min_distance := minf(DROP_MIN_DISTANCE, distance)
	var offset := forward * min_distance
	var best_room := -1.0
	for direction: Vector3 in [forward, right, -right, -forward]:
		probe.motion = direction * distance
		var room := space.cast_motion(probe)[0] * distance
		if room > best_room:
			best_room = room
			offset = direction * maxf(room, min_distance)
		if room >= min_distance:
			break

	var above := chest + offset
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			above, above + Vector3.DOWN * 100.0, Layers.TERRAIN))
	var landing: Vector3 = ground["position"] if not ground.is_empty() else global_position + offset
	return Transform3D(Basis.looking_at(forward, Vector3.UP), landing + Vector3.UP * DROP_HEIGHT)

# =========================
# Slope helpers
# =========================
func get_slope_data() -> Dictionary:
	if not is_on_floor():
		return {
			"angle_deg": 0.0,
			"normal": Vector3.UP,
			"tangent": Vector3.ZERO
		}

	var n: Vector3 = get_floor_normal()
	var dot_up: float = clamp(n.dot(Vector3.UP), -1.0, 1.0)
	var angle_rad := acos(dot_up)
	var angle_deg := rad_to_deg(angle_rad)

	# proyectar la gravedad sobre el plano de la rampa
	var gravity_vec := Vector3.DOWN * GRAVITY
	var tangent := gravity_vec - n * gravity_vec.dot(n)
	if not tangent.is_zero_approx():
		tangent = tangent.normalized()

	return {
		"angle_deg": angle_deg,
		"normal": n,
		"tangent": tangent
	}


# =========================
# Trick boost
# =========================
func apply_trick_boost() -> void:
	_trick_boost = TRICK_SPEED_BOOST


# =========================
# Collision fall detection
# =========================
## Compara la velocidad 3D previa a move_and_slide con la posterior: si se perdió más de
## (1 - COLLISION_FALL_RATIO) fue un choque. En 3D para que subir una pared (la horizontal
## se vuelve vertical) no cuente como choque.
func check_collision_fall(pre_vel: Vector3) -> Dictionary:
	var pre_speed := pre_vel.length()
	if debug_disable_falls or pre_speed < COLLISION_FALL_SPEED:
		return {"fell": false, "knockback": Vector3.ZERO}
	if velocity.length() < pre_speed * COLLISION_FALL_RATIO:
		# Knockback negado: el jugador rebota HACIA ATRÁS, alejándose del muro
		var knockback := -pre_vel.slide(Vector3.UP)
		if knockback.length() < 0.5:
			knockback = -pre_vel   # choque casi vertical: rebote hacia atrás en 3D
		return {"fell": true, "knockback": knockback.normalized()}
	return {"fell": false, "knockback": Vector3.ZERO}


# =========================
# Aterrizaje
# =========================
## Llamado por InAir en el tick en que toca piso, con la velocidad previa a move_and_slide.
## En skate conserva toda la componente tangencial de llegada (lo que conservan las ruedas):
## Godot ya la había aplanado contra up_direction, que en el aire es ≈ UP, y sobre una pared
## eso borraba justo el movimiento a lo largo de la pared.
func on_landed(pre_vel: Vector3, braced := false) -> void:
	var n := get_floor_normal()
	var impact := maxf(-pre_vel.dot(n), 0.0)
	if on_board:
		var kept := pre_vel.slide(n)
		if kept.length() > velocity.length():
			velocity = kept
	if not wallride_active and not player_is_tricking:
		motion.land(impact, braced)


## Los terrenos usan la misma respuesta visual sin hacer sonar un aterrizaje.
func landing_feedback(impact: float) -> void:
	motion.impact_feedback(impact)


# =========================
# Salto y velocidad sobre la superficie
# =========================
## Salto que respeta la superficie: en plano es `velocity.y = force`; en vert empuja a lo largo
## de la normal conservando la velocidad tangencial (subiendo una pared no frena).
func apply_jump(force: float) -> void:
	var dir := Vector3.UP
	var from_curve := on_board and is_on_floor() and on_vert_surface and vert_weight > 0.0 and not wallride_active
	if on_board and is_on_floor():
		dir = Vector3.UP.lerp(get_floor_normal(), VERT_JUMP_ALONG_NORMAL * vert_weight).normalized()
		# En wallride la normal es horizontal: mezclar hacia arriba para que el salto tenga altura
		if wallride_weight > 0.0:
			dir = dir.lerp(Vector3.UP, WALLRIDE_JUMP_UP_MIX * wallride_weight).normalized()
	if wallride_active:
		wallride_active = false
		_wallride_cooldown = WALLRIDE_REENTER_COOLDOWN
	velocity = velocity - dir * velocity.dot(dir) + dir * force
	if from_curve:
		skate_physics.limit_air(force)


## Velocidad sobre la superficie (3D tangencial en skate y piso; horizontal en el resto).
func get_ground_speed() -> float:
	if on_board and is_on_floor():
		return velocity.slide(get_floor_normal()).length()
	return Vector3(velocity.x, 0.0, velocity.z).length()


## Sufijo para el label de estado del debug.
func get_debug_suffix() -> String:
	if grinding:
		return " %.1f m/s" % velocity.length()
	if wallride_weight > 0.0:
		return " wallride %d%% %d°" % [int(wallride_weight * 100.0), int(surface_angle_deg)]
	if vert_weight > 0.0:
		return " vert %d°" % int(surface_angle_deg)
	return ""


# =========================
# Grind
# =========================
## Riel al que engancharse, o {} si no hay. Solo desde el aire: lo llama InAir tras move_and_slide,
## así el enganche gana sobre "aterricé en el tope del ledge".
func find_grind_candidate() -> Dictionary:
	if not on_board or player_is_tricking or grind_cooldown > 0.0 or velocity.y > GRIND_SNAP_MAX_VY:
		return {}
	var feet := global_position
	var best := {}
	var best_score := INF
	var vel_h := velocity.slide(Vector3.UP)
	var approach := vel_h.normalized() if vel_h.length() > 0.5 else get_flat_forward()
	for area in grind_sensor.get_overlapping_areas():
		var rail := area.get_parent() as GrindRail
		if rail == null:
			continue
		var off := rail.get_closest_offset(feet)
		var s: Dictionary = rail.sample(off)
		var rail_pos: Vector3 = s["position"]
		var dy := feet.y - rail_pos.y
		if dy < -GRIND_SNAP_HEIGHT_BELOW or dy > GRIND_SNAP_HEIGHT:
			continue
		if (feet - rail_pos).slide(Vector3.UP).length() > GRIND_SNAP_RADIUS:
			continue
		# Sentido: el de la velocidad horizontal (o el de la vista si llega casi vertical)
		var tangent_h: Vector3 = (s["tangent"] as Vector3).slide(Vector3.UP).normalized()
		var along := approach.dot(tangent_h)
		var dir := 1.0 if along >= 0.0 else -1.0
		# Entraría por un extremo saliendo del riel: ignorar
		if rail.is_past_end(off + dir * 0.2, dir):
			continue
		# Entre dos apoyos cercanos favorecé la línea que ya se viene tomando.
		# En un cruce, entrar perpendicular equivale a estar 15 cm más lejos.
		var score := feet.distance_to(rail_pos) + (1.0 - absf(along)) * 0.15
		if score < best_score or (score == best_score and rail.is_greater_than(best["rail"])):
			best_score = score
			best = {"rail": rail, "offset": off, "dir": dir}
	return best


## Cuánto se ladean la vista y la tabla por el equilibrio, en radianes (positivo a la derecha).
func get_balance_lean() -> float:
	return grind_balance.value * deg_to_rad(GRIND_BALANCE_TILT_DEG) if grinding else 0.0


## Tabla alineada al riel: Y = UP, -Z = tangente de avance (o cruzada, en un boardslide),
## ladeada hacia donde se está perdiendo el equilibrio.
func update_skate_grind_alignment(tangent: Vector3, delta: float) -> void:
	if not skate_pivot.visible:
		return
	var z := -tangent.normalized()
	var x := Vector3.UP.cross(z)
	if x.length() < 0.001:
		return
	x = x.normalized()
	var y := z.cross(x).normalized()
	# El ladeo es alrededor del riel; el cruce, sobre el eje vertical de la tabla
	var target_basis := Basis(x, y, z) * Basis(Vector3.BACK, -get_balance_lean())
	if grind_sideways:
		target_basis *= Basis(Vector3.UP, PI / 2.0)
	var t: float = clampf(12.0 * delta, 0.0, 1.0)
	var q := skate_pivot.global_transform.basis.get_rotation_quaternion().slerp(target_basis.get_rotation_quaternion(), t)
	var gt := skate_pivot.global_transform
	gt.basis = Basis(q)
	skate_pivot.global_transform = gt


# =========================
# Enderezar después de un truco
# =========================
## Al levantarse de una caída: todo derecho, también la tabla y el giro de la cámara.
func reset_air_rotation() -> void:
	straighten_after_landing()
	mesh_instance.rotation.y = 0.0
	skate_pivot.rotation.y = 0.0
	camera.rotation.y = 0.0


## Al aterrizar: saca la inclinación (x/z) que dejó el truco. El yaw se conserva: el de la
## cabeza es hacia donde mira el jugador.
func straighten_after_landing() -> void:
	for node: Node3D in [self, mesh_instance, head, skate_pivot]:
		node.rotation.x = 0.0
		node.rotation.z = 0.0
	camera.rotation.z = 0.0

# =========================
# Misc
# =========================
func reset_skate_pose() -> void:
	player_is_tricking = false
	_pitch_kick_rad = 0.0

	# Restaurar pose local guardada
	skate_pivot.transform = _skate_pivot_rest

	# Importante: si el visual tiene escala (muy común), la restauramos también
	skate_visual.transform = _skate_visual_rest
	skate_visual.scale = _skate_visual_rest_scale


# =========================
# Crouch Helper
# =========================
func toggle_crouch_geometry(is_crouching: bool) -> void:
	# Si ya existe un tween corriendo, lo matamos para empezar el nuevo
	if _crouch_tween:
		_crouch_tween.kill()
	_crouch_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel(true).set_trans(Tween.TRANS_SINE)
	
	var target_h := CROUCH_HEIGHT if is_crouching else STAND_HEIGHT
	
	# Cálculo para mantener los pies en el suelo:
	# En Godot, las cápsulas crecen desde el centro. 
	# Si mides 2m, tu centro está a 1m. Si mides 1m, tu centro está a 0.5m.
	# Por ende, la posición Y debe ser target_h / 2.
	var target_y := target_h / 2.0

	# 1. Animar Colisión
	_crouch_tween.tween_property(collision_shape.shape, "height", target_h, TWEEN_CROUCH_TIME)
	_crouch_tween.tween_property(collision_shape, "position:y", target_y, TWEEN_CROUCH_TIME)
	
	# 2. Animar Mesh (Visual)
	# Asumiendo que tu Mesh también es una Cápsula o Cilindro
	if mesh_instance.mesh is CapsuleMesh or mesh_instance.mesh is CylinderMesh:
		_crouch_tween.tween_property(mesh_instance.mesh, "height", target_h, TWEEN_CROUCH_TIME)
		_crouch_tween.tween_property(mesh_instance, "position:y", target_y, TWEEN_CROUCH_TIME)

# =========================
# Sound helpers
# =========================
func update_rolling_sound(delta: float) -> void:
	# Solo reproducir si estamos en el suelo y hay velocidad real
	var speed_sq := velocity.length_squared()
	var is_moving := speed_sq > 0.25 and not skate_physics.sliding # umbral aprox 0.5 m/s

	if is_moving and is_on_floor():
		if not skating.playing:
			skating.play()
		
		# Pitch dinámico: 0.8 en baja velocidad, hasta 1.4 en sprint máximo
		var current_speed := sqrt(speed_sq)
		var pitch_target := remap(current_speed, 0.0, SKATE_MAX_SPRINT_SPEED, 0.8, 1.4)
		skating.pitch_scale = lerpf(skating.pitch_scale, pitch_target, delta * 5.0)
	else:
		# Si paramos o casi paramos, cortamos el loop
		if skating.playing:
			skating.stop()

func stop_rolling_sound() -> void:
	if skating.playing:
		skating.stop()


# =========================
# Muerte
# =========================
## Lo mata. Devuelve false si no se podía (ya estaba muerto, o es invulnerable).
func kill(cause: StringName) -> bool:
	if dead or invulnerable or debug_invulnerable:
		return false
	dead = true
	player_state_machine.reset_input()
	threats.clear()
	killed.emit(cause)
	return true


## Lo alcanzó una explosión (ver Blast).
func on_blast(_blast: Node3D) -> void:
	var _killed := kill(&"blast")


## Las partes que un enemigo tiene que ver para apuntarle: el pecho y la cabeza. Agachado bajan.
func get_sight_points() -> Array[Vector3]:
	return [collision_shape.global_position, camera.global_position]


# =========================
# Reaparición
# =========================
## Devuelve al jugador a respawn_transform: sin velocidad, con la patineta recuperada
## y, si mount_board es true, arriba de la patineta.
func respawn(mount_board: bool = true) -> void:
	dead = false
	player_state_machine.reset_input()
	_was_on_floor = false
	_jumped = false
	jump_fully_charged = false
	skate_max_speed_current = SKATE_MAX_FLAT_SPEED
	threats.clear()
	# Su tabla tirada en el mundo se descarta: el jugador vuelve con ella
	_discard_world_board()
	has_board_equipped = true
	jump_velocity = 0.0
	_trick_boost = 0.0
	_coyote_timer = 0.0
	grind_cooldown = 0.0
	_landing_dip = 0.0
	wallride_active = false
	wallride_weight = 0.0
	_wallride_cooldown = 0.0
	velocity = Vector3.ZERO
	vert_weight = 0.0
	vert_flag_weight = 0.0
	on_vert_surface = false
	surface_angle_deg = 0.0
	surface_normal_smoothed = Vector3.UP
	skate_physics.reset_steering()
	ground_effects.current = Ground.Type.NONE
	up_direction = Vector3.UP
	floor_snap_length = FLOOR_SNAP_LENGTH

	# Primero salir del estado actual (Crouch restaura geometría, InAir corta trucos), ya sin la
	# tabla: si no, volver desde el aire contaría como aterrizar un salto
	on_board = false
	player_state_machine.transition_to("Idle")
	skate_pivot.visible = false
	reset_skate_pose()

	global_position = respawn_transform.origin
	rotation = Vector3.ZERO
	tilt.quaternion = Quaternion.IDENTITY
	head.rotation = Vector3(0.0, respawn_transform.basis.get_euler().y, 0.0)
	camera.rotation = Vector3.ZERO
	motion.reset()
	reset_physics_interpolation()

	if mount_board:
		player_state_machine.transition_to("SkateBoarding")
	respawned.emit()
