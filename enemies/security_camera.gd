@tool
class_name SecurityCamera
extends StaticBody3D
## Una cámara que barre de lado a lado con un cono de visión. Si ve a un jugador el tiempo suficiente
## da la alarma: sale un dron bomba (desde el nodo hijo `DroneSpawn`) a perseguirlo.
##
## Mira hacia su frente (+Z). Una piedra la deja ciega un rato.

signal alarm_raised(player: Player)

enum State {WATCHING, ALARMED, BLIND}

const BOMB_DRONE := preload("res://enemies/bomb_drone.tscn")
const ALERT := preload("res://assets/audio/enemies/camera_alert.wav")
## A qué altura la pone el panel de piezas (m)
const MOUNT_HEIGHT := 3.0
const CALM_COLOR := Color(0.95, 0.85, 0.45)
const ALARM_COLOR := Color(0.9, 0.22, 0.16)

@export_group("Respuesta")
## Escena de BombDrone a enviar. Vacía para controlar otra cosa con alarm_raised.
@export var reinforcement: PackedScene = BOMB_DRONE
@export_group("Detección")
## Hasta dónde ve
@export_range(1.0, 60.0, 0.5, "suffix:m") var sight_range := 14.0:
	set(value):
		sight_range = value
		_fit_cone()
## Qué tan abierto es el cono
@export_range(5.0, 120.0, 1.0, "suffix:°") var fov := 40.0:
	set(value):
		fov = value
		_fit_cone()
## Cuánto gira en total, de un lado al otro. Con 0 queda fija.
@export_range(0.0, 300.0, 1.0, "suffix:°") var sweep := 80.0
## Cuánto tarda en ir de una punta a la otra, y cuánto espera en cada una
@export_range(0.5, 30.0, 0.1, "suffix:s") var sweep_seconds := 4.0
@export_range(0.0, 10.0, 0.1, "suffix:s") var pause_seconds := 1.0
## Cuánto mira hacia abajo
@export_range(-30.0, 80.0, 1.0, "suffix:°") var tilt := 20.0:
	set(value):
		tilt = value
		if _head:
			_head.rotation.x = deg_to_rad(tilt)
## Cuánto tiene que verlo para dar la alarma
@export_range(0.0, 5.0, 0.1, "suffix:s") var notice_seconds := 0.8
## Cuánto dura la alarma. Mientras viva el dron que mandó, no manda otro.
@export_range(1.0, 60.0, 0.5, "suffix:s") var alarm_seconds := 8.0
## Cuánto queda ciega por una piedra
@export_range(1.0, 60.0, 0.5, "suffix:s") var blind_seconds := 10.0

var state := State.WATCHING
## De 0 a 1: en 1, da la alarma
var notice := 0.0
## El dron que mandó, mientras exista
var bomb_drone: BombDrone = null

var _left := 0.0
var _sweep_time := 0.0
var _head: Node3D = null
var _cone: MeshInstance3D = null
var _lens: StandardMaterial3D
var _cone_material: StandardMaterial3D = null

@onready var drone_spawn := $DroneSpawn as Marker3D


func _ready() -> void:
	_build()
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(delta: float) -> void:
	match state:
		State.WATCHING:
			_watch(delta)
		_:
			_left -= delta
			if _left <= 0.0:
				_set_state(State.WATCHING)


func _watch(delta: float) -> void:
	var seen := _find_player()
	if seen == null:
		notice = maxf(notice - delta / maxf(notice_seconds, 0.01), 0.0)
		# Se queda mirando mientras duda
		if notice <= 0.0:
			_sweep_time += delta
			_head.rotation.y = _yaw_at(_sweep_time)
	else:
		notice += delta / maxf(notice_seconds, 0.01)
		seen.threats.report(self, &"THREAT_CAMERA", clampf(notice, 0.0, 1.0))
		if notice >= 1.0:
			_raise_alarm(seen)
	if state == State.WATCHING:
		_tint(CALM_COLOR.lerp(ALARM_COLOR, notice))


## El jugador que queda dentro del cono y sin nada en el medio, o null.
func _find_player() -> Player:
	var eye := _head.global_position
	var forward := _head.global_basis.z
	for player in Sight.players(get_tree()):
		for point in player.get_sight_points():
			var to := point - eye
			if to.length() <= sight_range and forward.angle_to(to) <= deg_to_rad(fov) * 0.5 \
					and Sight.clear(get_world_3d(), eye, point):
				return player
	return null


func _raise_alarm(player: Player) -> void:
	_set_state(State.ALARMED)
	Sfx.play_at(self, ALERT, global_position, 25.0)
	if reinforcement:
		if not is_instance_valid(bomb_drone):
			var instance := reinforcement.instantiate()
			if instance is BombDrone:
				bomb_drone = instance as BombDrone
				bomb_drone.transform = transform * drone_spawn.transform
				get_parent().add_child(bomb_drone)
			else:
				instance.free()
				push_warning("El refuerzo de la cámara debe tener un BombDrone como raíz.")
		if is_instance_valid(bomb_drone):
			bomb_drone.chase(player)
	alarm_raised.emit(player)


## Lo llama la piedra que la golpea (ver Stone).
func hit_by_stone() -> void:
	_set_state(State.BLIND)


func _set_state(new_state: State) -> void:
	state = new_state
	notice = 0.0
	_left = alarm_seconds if state == State.ALARMED else blind_seconds
	_cone.visible = state != State.BLIND
	_tint(ALARM_COLOR if state == State.ALARMED else CALM_COLOR)
	_head.rotation.x = deg_to_rad(70.0 if state == State.BLIND else tilt)


## Va y viene, con una espera en cada punta.
func _yaw_at(time: float) -> float:
	var leg := sweep_seconds + pause_seconds
	var phase := fmod(time + sweep_seconds * 0.5, leg * 2.0)
	var going := minf(fmod(phase, leg) / sweep_seconds, 1.0)
	var side := going if phase < leg else 1.0 - going
	return deg_to_rad(sweep) * (side - 0.5)


## Lo que ocupa, para el panel de piezas del editor. Llega hasta el piso, así la pone ya en altura.
func piece_bounds() -> AABB:
	return AABB(Vector3(-0.15, -MOUNT_HEIGHT, -0.2), Vector3(0.3, MOUNT_HEIGHT + 0.15, 0.6))


# --- Armado ------------------------------------------------------------------------------------

func _build() -> void:
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	# Bastante más grande que la caja: hay que poder pegarle de lejos con una piedra
	ball.radius = 0.4
	shape.shape = ball
	add_child(shape, false, Node.INTERNAL_MODE_BACK)

	_head = Node3D.new()
	_head.rotation.x = deg_to_rad(tilt)
	add_child(_head, false, Node.INTERNAL_MODE_BACK)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.16, 0.18)
	var box := BoxMesh.new()
	box.size = Vector3(0.24, 0.2, 0.5)
	box.material = dark
	var body := MeshInstance3D.new()
	body.mesh = box
	_head.add_child(body)
	var lens := SphereMesh.new()
	lens.radius = 0.08
	lens.height = 0.16
	var glass := MeshInstance3D.new()
	glass.mesh = lens
	glass.position.z = 0.24
	_head.add_child(glass)
	_lens = StandardMaterial3D.new()
	_lens.emission_enabled = true
	glass.material_override = _lens

	_cone_material = StandardMaterial3D.new()
	_cone_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cone_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cone_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cone = MeshInstance3D.new()
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_head.add_child(_cone)
	_fit_cone()
	_tint(CALM_COLOR)


func _fit_cone() -> void:
	if _cone == null:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = tan(deg_to_rad(minf(fov, 160.0)) * 0.5) * sight_range
	mesh.height = sight_range
	mesh.rings = 1
	mesh.cap_bottom = false
	mesh.material = _cone_material
	_cone.mesh = mesh
	# El cilindro está parado: se lo acuesta con la punta en la cámara, abriéndose hacia +Z
	_cone.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.0, 0.0, sight_range * 0.5))


func _tint(color: Color) -> void:
	_cone_material.albedo_color = Color(color, 0.1)
	_lens.emission = Color.BLACK if state == State.BLIND else color
	_lens.albedo_color = _lens.emission
