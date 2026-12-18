@tool
class_name SniperZone
extends AreaRect
## Lo que cubre un francotirador: un rectángulo, y el nido desde donde tira (el nodo hijo `Nest`, que
## se mueve en el editor).
##
## Al que está adentro y a la vista del nido lo apunta. Si lo tiene en la mira `aim_seconds`, dispara
## y no falla: hay que taparse o salir antes. Al perderlo de vista la puntería se le va de a poco.
## Sin ningún jugador a la vista le apunta a un dron; un flip en el momento del tiro lo esquiva.

signal fired(target: Node3D)

const TICK := preload("res://assets/audio/enemies/sniper_tick.wav")
const SHOT := preload("res://assets/audio/enemies/sniper_shot.wav")
const RADIO := preload("res://assets/audio/enemies/radio_chatter.wav")
const COLOR := Color(0.9, 0.22, 0.16)
## Entre tic y tic: recién apuntado y a punto de disparar (s)
const TICK_SLOW := 0.55
const TICK_FAST := 0.07
const TRACER_SECONDS := 0.12
const RADIO_DB := -14.0

@export_group("Vigilancia")
## Velocidad relativa a la que pierde la mira al buscar cobertura.
@export_range(0.1, 8.0, 0.1) var lose_factor := 1.5
@export var aims_at_players := true
## Con ambas opciones activas se puede distraer al tirador con un dron.
@export var prefer_drones := false
## Cuánto tiene que tenerlo en la mira para disparar
@export_range(0.5, 15.0, 0.1, "suffix:s") var aim_seconds := 3.0
## Cuánto tarda en volver a apuntar después de un tiro
@export_range(0.0, 15.0, 0.1, "suffix:s") var reload_seconds := 2.0
## Si también le tira a los drones de los jugadores
@export var aims_at_drones := true

var target: Node3D = null
## De 0 a 1: en 1, dispara
var aim := 0.0

var _reload := 0.0
var _tick_in := 0.0
var _aimed_point := Vector3.ZERO
var _laser: MeshInstance3D = null
var _laser_material: StandardMaterial3D = null
var _tracer_left := 0.0
var _radio: AudioStreamPlayer = null
var _drawn_nest := Vector3.INF

@onready var nest := $Nest as Marker3D


func _ready() -> void:
	super()
	_build_nest()
	set_physics_process(not Engine.is_editor_hint())
	if Engine.is_editor_hint():
		return
	_build_laser()
	_radio = AudioStreamPlayer.new()
	_radio.stream = RADIO
	_radio.volume_db = -80.0
	add_child(_radio)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		if nest.position != _drawn_nest:
			_drawn_nest = nest.position
			update_gizmos()
		return
	# El borde y la radio son para el jugador de esta pantalla
	var listening := false
	for player in Sight.players(get_tree()):
		if player.is_multiplayer_authority():
			show_border(player.global_position, false)
			listening = contains(player.global_position)
	_radio.volume_db = move_toward(_radio.volume_db, RADIO_DB if listening else -80.0, 60.0 * delta)
	if listening and not _radio.playing:
		_radio.play()
	elif _radio.playing and _radio.volume_db <= -79.0:
		_radio.stop()


func _physics_process(delta: float) -> void:
	_reload = maxf(_reload - delta, 0.0)
	_tracer_left = maxf(_tracer_left - delta, 0.0)
	var seen := _pick_target() if _reload <= 0.0 else null
	if seen == null:
		aim = maxf(aim - delta * lose_factor / aim_seconds, 0.0)
	else:
		if seen != target:
			target = seen
			aim = 0.0
		aim += delta / aim_seconds
		_tick(delta)
	if is_zero_approx(aim) or not is_instance_valid(target):
		target = null
	if target is Player and aim > 0.0:
		(target as Player).threats.report(self, &"THREAT_SNIPER", aim)
	_show_laser(seen != null)
	if seen != null and aim >= 1.0:
		_fire()


## Conserva la mira entre objetivos de la misma prioridad.
func _pick_target() -> Node3D:
	var candidates: Array[Node3D] = []
	var aircraft: Array[Node3D] = []
	if aims_at_players:
		candidates.assign(Sight.players(get_tree()))
	if aims_at_drones:
		for drone in Sight.drones(get_tree()):
			if drone.is_flying():
				aircraft.append(drone)
	for group: Array[Node3D] in [candidates, aircraft]:
		if is_instance_valid(target) and group.has(target):
			group.erase(target)
			group.push_front(target)
	if prefer_drones:
		candidates = aircraft + candidates
	else:
		candidates.append_array(aircraft)
	for candidate in candidates:
		if not contains(candidate.global_position):
			continue
		var point := Sight.visible_point(get_world_3d(), nest.global_position, candidate)
		if point.is_finite():
			_aimed_point = point
			return candidate
	return null


func _fire() -> void:
	aim = 0.0
	_reload = reload_seconds
	_tracer_left = TRACER_SECONDS
	Sfx.play_at(self, SHOT, nest.global_position, 60.0, 4.0)
	var hit := target
	target = null
	if hit is Player:
		(hit as Player).kill(&"sniper")
	elif hit is Drone:
		var _broken := (hit as Drone).take_hit()
	fired.emit(hit)


func _tick(delta: float) -> void:
	_tick_in -= delta
	if _tick_in <= 0.0:
		_tick_in = lerpf(TICK_SLOW, TICK_FAST, aim)
		Sfx.play(self, TICK, lerpf(-10.0, 0.0, aim))


# --- Cómo se ve --------------------------------------------------------------------------------

func _border_color() -> Color:
	return COLOR


func editor_lines() -> PackedVector3Array:
	var lines := super()
	var from := ($Nest as Node3D).position
	var h := size * 0.5
	for corner: Vector3 in [Vector3(-h.x, 0, -h.y), Vector3(h.x, 0, -h.y), Vector3(h.x, 0, h.y), Vector3(-h.x, 0, h.y)]:
		lines.append_array([from, corner])
	return lines


func _build_nest() -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.12, 0.13)
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 0.5, 0.9)
	box.material = dark
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position.y = -0.5
	nest.add_child(mesh, false, Node.INTERNAL_MODE_BACK)


func _build_laser() -> void:
	_laser_material = StandardMaterial3D.new()
	_laser_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_material.albedo_color = COLOR
	var beam := BoxMesh.new()
	beam.size = Vector3(1.0, 1.0, 1.0)
	beam.material = _laser_material
	_laser = MeshInstance3D.new()
	_laser.mesh = beam
	_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser.top_level = true
	_laser.visible = false
	add_child(_laser)


## El láser se afirma a medida que apunta; el tiro es el mismo trazo, más grueso y blanco.
func _show_laser(aiming: bool) -> void:
	var shooting := _tracer_left > 0.0
	_laser.visible = aiming or shooting
	if not _laser.visible:
		return
	var from := nest.global_position
	# Un poco abajo del punto: de lleno en la cámara no se vería el trazo, solo un destello
	var to := _aimed_point + Vector3.DOWN * 0.25
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var width := 0.05 if shooting else lerpf(0.008, 0.02, aim)
	var direction := (to - from) / length
	var up := Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT
	_laser.global_transform = Transform3D(Basis.looking_at(direction, up) * Basis.from_scale(Vector3(width, width, length)),
			(from + to) * 0.5)
	_laser_material.albedo_color = Color.WHITE if shooting else Color(COLOR, lerpf(0.15, 0.9, aim))
