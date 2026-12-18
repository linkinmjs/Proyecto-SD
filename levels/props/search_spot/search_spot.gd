@tool
class_name SearchSpot
extends StaticBody3D
## Algo que se revisa orbitándolo con el dron: una pila de escombros o un cuerpo. Se carga con cada
## vuelta (ver OrbitScan) y, si escondía una memoria SD, aparece ahí.
##
## El aro del piso muestra hasta dónde se puede orbitar y se va llenando. En uno vacío la carga se
## corta enseguida: equivocarse cuesta segundos, no la órbita entera.

signal searched(found: bool)

enum Look {RUBBLE, BODY}

const CIVILIAN := preload("res://levels/props/civilian/civilian.tscn")
const SD_CARD := preload("res://levels/props/sd_card/sd_card.tscn")
const RING_SHADER := preload("res://levels/props/search_spot/scan_ring.gdshader")
const SCAN := preload("res://assets/audio/game/scan_loop.wav")
const DONE := preload("res://assets/audio/game/scan_done.wav")
const EMPTY := preload("res://assets/audio/game/scan_empty.wav")
## Cuántas vueltas alcanzan para saber que no hay nada
const EMPTY_TURNS := 0.25
## El aro aparece cuando un dron está a menos de esto de poder orbitar (m)
const RING_MARGIN := 8.0

@export var look := Look.RUBBLE:
	set(value):
		look = value
		if is_node_ready():
			_build_look()
## Si esconde una memoria SD
@export var has_card := true
## Las vueltas que hay que dar
@export_range(0.5, 10.0, 0.5) var turns := 2.0
## Hasta qué distancia del centro se puede orbitar
@export_range(2.0, 40.0, 0.5, "suffix:m") var orbit_radius := 8.0

## En Posición, al encuadrar el sitio y mover sólo roll, ayuda a mantener el radio.
@export var assist_orbit := false

## El id de la memoria que esconde. Se lo pone Mission.
var card_id := ""
var done := false
var scan := OrbitScan.new()

var _shown: Node3D = null
var _shapes: Array[CollisionShape3D] = []
var _ring: MeshInstance3D = null
var _ring_material: ShaderMaterial = null
var _ring_alpha := 0.0
var _guide_alpha := 0.0
var _tracking: Drone
var _hum: AudioStreamPlayer = null


func _ready() -> void:
	_build_look()
	set_physics_process(not Engine.is_editor_hint())
	if Engine.is_editor_hint():
		return
	if has_card:
		add_to_group(Mission.CARDS)
	scan.turns = turns
	scan.max_radius = orbit_radius
	scan.min_radius = 0.8
	_build_ring()
	_hum = AudioStreamPlayer.new()
	_hum.stream = SCAN
	_hum.volume_db = -8.0
	add_child(_hum)


func _physics_process(delta: float) -> void:
	if done:
		_update_ring(false, delta)
		if not _ring.visible:
			set_physics_process(false)
		return
	var drone := _nearest_drone()
	if _tracking != null and _tracking != drone:
		_stop_tracking()
	var near := drone != null and drone.global_position.distance_to(global_position) <= orbit_radius + RING_MARGIN
	_update_ring(near, delta)
	var orbiting := false
	if near and Sight.clear(get_world_3d(), drone.global_position, _center() + Vector3.UP * 0.75):
		orbiting = scan.track(drone.global_position - _center(), -drone.global_basis.z, delta)
		if orbiting and assist_orbit and drone.flight_controller.flight_mode is FlightModeTrack:
			(drone.flight_controller.flight_mode as FlightModeTrack).offer_center(_center())
	else:
		scan.leave(delta)
	if orbiting and scan.turns_done() > 0.02:
		_tracking = drone
		drone.scan = self
		if not _hum.playing:
			_hum.play()
		_hum.pitch_scale = 1.0 + scan.progress() * 0.6
	else:
		_stop_tracking()
	_ring_material.set_shader_parameter(&"progress", scan.progress())
	if scan.progress() >= 1.0 or (not has_card and scan.turns_done() >= EMPTY_TURNS):
		_finish(drone)


## En los sitios asistidos una luz recorre la cancha antes de empezar.
## Se puede descubrir a pie, aunque la búsqueda sólo avanza en vuelo.
func _update_ring(near: bool, delta: float) -> void:
	var guide := 0.0
	if assist_orbit and not done and scan.turns_done() < 0.08:
		if near:
			guide = 0.78
		else:
			for player in Sight.players(get_tree()):
				if player.global_position.distance_to(global_position) <= orbit_radius + 2.0:
					guide = 0.42
					break
	_ring_alpha = move_toward(_ring_alpha, 1.0 if near else 0.0, delta * 2.0)
	_guide_alpha = move_toward(_guide_alpha, guide, delta * 2.0)
	_ring.visible = _ring_alpha > 0.0 or _guide_alpha > 0.0
	if _ring.visible:
		_ring_material.set_shader_parameter(&"alpha", _ring_alpha)
		_ring_material.set_shader_parameter(&"guide", _guide_alpha)


func _stop_tracking() -> void:
	if is_instance_valid(_tracking) and _tracking.scan == self:
		_tracking.scan = null
	_tracking = null
	if _hum.playing:
		_hum.stop()


## Lo llama Mission si la memoria de acá ya se extrajo en un intento anterior.
func empty_out() -> void:
	done = true


func _finish(drone: Drone) -> void:
	done = true
	_stop_tracking()
	Sfx.play(self, DONE if has_card else EMPTY)
	if has_card:
		var card := SD_CARD.instantiate() as SdCard
		card.card_id = card_id
		get_parent().add_child(card)
		card.global_position = global_position + global_basis * _card_offset()
	searched.emit(has_card)
	if drone:
		drone.notice.emit(&"SCAN_FOUND" if has_card else &"SCAN_EMPTY")


func _nearest_drone() -> Drone:
	var best: Drone = null
	for drone in Sight.drones(get_tree()):
		if drone.is_flying() and (best == null or drone.global_position.distance_squared_to(global_position)
				< best.global_position.distance_squared_to(global_position)):
			best = drone
	return best


func _center() -> Vector3:
	return global_position + Vector3.UP * 0.5


## La memoria queda al costado, donde se la puede agarrar sin treparse.
func _card_offset() -> Vector3:
	return Vector3(0.0, 0.0, 2.0 if look == Look.RUBBLE else 1.0)


## Lo que ocupa, para el panel de piezas del editor.
func piece_bounds() -> AABB:
	if look == Look.BODY:
		return AABB(Vector3(-0.52, 0.0, -0.97), Vector3(1.04, 0.36, 1.94))
	return AABB(Vector3(-1.4, 0.0, -1.4), Vector3(2.8, 1.1, 2.8))


# --- Armado ------------------------------------------------------------------------------------

func _build_look() -> void:
	if _shown:
		_shown.free()
	for shape in _shapes:
		shape.free()
	_shapes.clear()
	_shown = Node3D.new()
	add_child(_shown, false, Node.INTERNAL_MODE_BACK)
	if look == Look.BODY:
		_shown.add_child(CIVILIAN.instantiate())
		_add_solid(Vector3(0.45, 0.23, 1.75), Vector3.UP * 0.115, Vector3.ZERO)
		return
	var random := RandomNumberGenerator.new()
	# Siempre la misma pila
	random.seed = 7
	for i in 16:
		var side := random.randf_range(0.35, 0.95)
		var away := random.randf_range(0.0, 1.0)
		var angle := random.randf() * TAU
		var at := Vector3(cos(angle) * away, maxf(0.75 * (1.0 - away), 0.12), sin(angle) * away)
		var turn := Vector3(random.randf_range(-0.5, 0.5), random.randf() * TAU, random.randf_range(-0.5, 0.5))
		_add_box(Vector3(side, side * 0.4, side * 0.7), at, turn, Color(0.5, 0.48, 0.45) * random.randf_range(0.7, 1.1))


func _add_box(box_size: Vector3, at: Vector3, turn: Vector3, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color, 1.0)
	var box := BoxMesh.new()
	box.size = box_size
	box.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position = at
	mesh.rotation = turn
	_shown.add_child(mesh)
	_add_solid(box_size, at, turn)


func _add_solid(box_size: Vector3, at: Vector3, turn: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = box_size
	shape.shape = solid
	shape.position = at
	shape.rotation = turn
	add_child(shape, false, Node.INTERNAL_MODE_BACK)
	_shapes.append(shape)


func _build_ring() -> void:
	_ring_material = ShaderMaterial.new()
	_ring_material.shader = RING_SHADER
	_ring_material.set_shader_parameter(&"color", UIPalette.ACCENT)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * orbit_radius * 2.0
	plane.material = _ring_material
	_ring = MeshInstance3D.new()
	_ring.layers = FieldCamera.MARKS
	_ring.mesh = plane
	_ring.position.y = 0.06
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring, false, Node.INTERNAL_MODE_BACK)
