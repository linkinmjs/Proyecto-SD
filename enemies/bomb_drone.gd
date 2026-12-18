@tool
class_name BombDrone
extends EnemyDrone
## El dron perseguidor vigila en el aire o hace una ronda. Si ve a un jugador, lo corre para explotarle
## encima.
##
## Persigue sin mapa de navegación: mientras no lo ve, sigue las huellas que el jugador fue dejando
## (`_trail`), o sea que pasa por donde pasó él. A pie lo alcanza; una patineta con envión se le
## escapa. Si lo pierde, se queda vigilando donde está.

signal acquired(player: Player)
signal lost

enum State {WATCH, CHASE}

## Cada cuánto anota por dónde pasó el jugador (m), y cuántas huellas recuerda
const CRUMB_SPACING := 0.8
const MAX_CRUMBS := 80
## Cuándo da una huella por alcanzada (m)
const CRUMB_REACHED := 0.6
## Cuánto se agrega hacia arriba cuando una pared lo frena (m/s)
const CLIMB_SPEED := 4.0
const HOVER_HEIGHT := 0.12
## A qué altura lo pone el panel de piezas (m)
const WATCH_HEIGHT := 2.5

@export_group("Vigilancia")
## Recorrido cíclico en coordenadas del punto de aparición. Vacío para vigilar quieto.
@export var patrol := PackedVector3Array():
	set(value):
		patrol = value
		_waypoint = 0
		update_gizmos()
@export_range(0.5, 8.0, 0.1, "suffix:m/s") var patrol_speed := 2.0
@export_range(1.0, 20.0, 0.1, "suffix:m/s") var speed := 8.6
@export_range(1.0, 60.0, 0.5, "suffix:m/s²") var acceleration := 16.0
## Hasta dónde ve cuando está vigilando, para todos lados
@export_range(0.0, 60.0, 0.5, "suffix:m") var sight_range := 12.0:
	set(value):
		sight_range = value
		update_gizmos()
## Cuánto tiene que verlo para salir a perseguirlo
@export_range(0.0, 5.0, 0.1, "suffix:s") var notice_seconds := 0.5
## Cuánto sigue las huellas sin volver a verlo
@export_range(0.5, 30.0, 0.5, "suffix:s") var lose_seconds := 6.0

var state := State.WATCH
var prey: Player = null

var _home: Transform3D
var _waypoint := 0
var _observing: Player
var _trail: PackedVector3Array = []
var _unseen := 0.0
var _noticed := 0.0
var _time := randf() * TAU
var _hum: AudioStreamPlayer3D = null


func _ready() -> void:
	super()
	if not Engine.is_editor_hint():
		_home = global_transform
		_hum = _add_loop(HUM, 6.0)


func _physics_process(delta: float) -> void:
	super(delta)
	if _gone:
		return
	match state:
		State.WATCH:
			_watch(delta)
		State.CHASE:
			_chase(delta)
	move_and_slide()
	_hum.pitch_scale = lerpf(0.9, 1.35, clampf(velocity.length() / speed, 0.0, 1.0))


## Llega hasta el piso, para que el panel de piezas lo ponga ya en el aire.
func piece_bounds() -> AABB:
	return AABB(Vector3(-BODY_RADIUS, -WATCH_HEIGHT, -BODY_RADIUS),
			Vector3(BODY_RADIUS * 2.0, WATCH_HEIGHT + BODY_RADIUS, BODY_RADIUS * 2.0))


## Sale a perseguir a ese jugador, lo esté viendo o no.
func chase(player: Player) -> void:
	prey = player
	state = State.CHASE
	_unseen = 0.0
	_trail = [_aim_at(player)]
	_observing = null
	_noticed = 0.0
	acquired.emit(player)


func _watch(delta: float) -> void:
	_time += delta
	var wanted := Vector3.UP * cos(_time * 2.0) * HOVER_HEIGHT
	if not patrol.is_empty():
		var to := _home * patrol[_waypoint] - global_position
		wanted += (to * 3.0).limit_length(patrol_speed)
		if to.length() < 0.3:
			_waypoint = (_waypoint + 1) % patrol.size()
	velocity = velocity.move_toward(wanted, acceleration * delta)
	set_light(fmod(_time, 1.2) < 0.15)
	var seen: Player = null
	for player in Sight.players(get_tree()):
		if player.global_position.distance_to(global_position) <= sight_range \
				and Sight.visible_point(get_world_3d(), global_position, player).is_finite():
			seen = player
			break
	if seen == null:
		_noticed = maxf(_noticed - delta, 0.0)
		return
	if _observing != seen:
		_observing = seen
		_noticed = 0.0
	_noticed += delta
	set_light(true)
	if _noticed >= notice_seconds:
		_noticed = 0.0
		chase(seen)


func _chase(delta: float) -> void:
	if not is_instance_valid(prey) or prey.dead:
		_give_up()
		return
	var goal := _aim_at(prey)
	var distance := goal.distance_to(global_position)
	if _trail.is_empty() or _trail[-1].distance_to(goal) >= CRUMB_SPACING:
		_trail.append(goal)
		if _trail.size() > MAX_CRUMBS:
			_trail.remove_at(0)
	if Sight.clear(get_world_3d(), global_position, goal):
		_unseen = 0.0
		_trail = [goal]
		if distance <= trigger_distance:
			light_fuse()
	else:
		_unseen += delta
		if _unseen >= lose_seconds:
			_give_up()
			return
		goal = _next_crumb()
	if not is_fuse_lit():
		set_light(fmod(_time, 0.3) < 0.15)
	_time += delta
	prey.threats.report(self, &"THREAT_DRONE", clampf(1.0 - distance / maxf(sight_range, 0.1), 0.1, 1.0))

	var wanted := (goal - global_position).normalized() * speed
	if is_on_wall():
		wanted.y = maxf(wanted.y, CLIMB_SPEED)
	velocity = velocity.move_toward(wanted, acceleration * delta)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() > 0.5:
		global_basis = global_basis.slerp(Basis.looking_at(flat), minf(8.0 * delta, 1.0)).orthonormalized()


## La huella más reciente que tiene a la vista. Las anteriores ya no sirven.
func _next_crumb() -> Vector3:
	for i in range(_trail.size() - 1, 0, -1):
		if Sight.clear(get_world_3d(), global_position, _trail[i]):
			_trail = _trail.slice(i)
			break
	if _trail.size() > 1 and _trail[0].distance_to(global_position) < CRUMB_REACHED:
		_trail.remove_at(0)
	return _trail[0]


func _give_up() -> void:
	state = State.WATCH
	prey = null
	_trail.clear()
	lost.emit()


func _aim_at(player: Player) -> Vector3:
	return player.get_sight_points()[0]
