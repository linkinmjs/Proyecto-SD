class_name Interactor
extends Area3D
## El lado del actor en una interacción: un área alrededor del jugador que ve los
## `Interactable` cercanos y elige uno, el "foco".
##
## Gana el que mejor queda frente a la vista (en planta, así no hay que mirar al piso para
## levantar algo). Lo que está pegado al actor entra aunque le dé la espalda, y lo que queda
## detrás de una pared no cuenta.
##
## El dueño llama a `setup()` una vez y a `interact()` cuando se aprieta la acción. El cartel
## del HUD se entera por `focus_changed`.

signal focus_changed(target: Interactable)

## Coseno del medio ángulo (en planta) del cono frente a la vista donde algo se puede enfocar
@export_range(-1.0, 1.0) var min_facing := 0.5
## A menos de esta distancia en planta se puede enfocar sin mirarlo
@export var close_range := 1.0
## Capas que tapan la línea de visión
@export_flags_3d_physics var sight_mask := Layers.TERRAIN

## El Interactable elegido, o null
var focus: Interactable = null

var _actor: Node3D = null
var _eye: Node3D = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.INTERACTABLE
	monitoring = true
	monitorable = false


## `actor` es quien interactúa (se le pasa al Interactable); `eye`, desde dónde mira.
func setup(actor: Node3D, eye: Node3D) -> void:
	_actor = actor
	_eye = eye


func _physics_process(_delta: float) -> void:
	var best := _pick()
	if best != focus:
		focus = best
		focus_changed.emit(focus)


## Usa lo que está enfocado. Devuelve true si había algo y se pudo usar.
func interact() -> bool:
	return focus != null and is_instance_valid(focus) and focus.interact(_actor)


## Cartel de lo enfocado (clave de traducción), o vacío.
func get_prompt() -> StringName:
	if focus == null or not is_instance_valid(focus):
		return &""
	return focus.get_prompt(_actor)


func _pick() -> Interactable:
	if _actor == null or _eye == null:
		return null
	var eye_pos := _eye.global_position
	var look := -_eye.global_basis.z
	look.y = 0.0
	look = look.normalized() if look.length_squared() > 0.0001 else Vector3.FORWARD
	var best: Interactable = null
	var best_score := -INF
	for area in get_overlapping_areas():
		var target := area as Interactable
		if target == null or not target.is_available_to(_actor):
			continue
		var flat := target.global_position - _actor.global_position
		flat.y = 0.0
		var distance := flat.length()
		var facing := flat.normalized().dot(look) if distance > 0.01 else 1.0
		if distance > close_range and facing < min_facing:
			continue
		if not _has_line_of_sight(eye_pos, target.global_position):
			continue
		# De frente y cerca gana; entre dos igual de centradas, la más cercana
		var score := facing - distance * 0.1
		if score > best_score:
			best_score = score
			best = target
	return best


func _has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, sight_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	# Lo que está apoyado en el piso tiene su centro a centímetros de la superficie
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(to) < 0.35
