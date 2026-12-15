class_name Interactable
extends Area3D
## Algo del mundo que un jugador puede usar con la acción `interact`: agarrar el dron, levantar
## la patineta y, más adelante, juntar insumos o activar un checkpoint.
##
## Es un Area3D en la capa "interactable". El `Interactor` del jugador detecta las que tiene
## cerca, elige la que mejor queda frente a la vista y muestra su cartel. Este nodo no sabe qué
## pasa al usarlo: el dueño se conecta a `interacted` y decide.
##
## Cómo se usa:
##   - Agregar un Interactable (con su CollisionShape3D) como hijo del objeto.
##   - Poner `prompt_key` con la clave de traducción del cartel.
##   - Conectar `interacted(by)`; `by` es el actor que lo usó (hoy siempre un Player).
##   - Opcional: `filter` para decidir quién lo ve y `condition` para decidir cuándo se puede.

signal interacted(by: Node3D)

## Clave de traducción del cartel, p. ej. "[E] Agarrar el dron"
@export var prompt_key := &""
## Clave del cartel cuando está a la vista pero todavía no se puede usar (ver `condition`)
@export var blocked_prompt_key := &""
## Apagado no aparece para nadie
@export var enabled := true

## Callable(by: Node3D) -> bool: quién lo puede usar (p. ej. solo el dueño). Sin asignar, todos.
var filter := Callable()
## Callable(by: Node3D) -> bool: si en este momento se puede usar (p. ej. el dron desarmado).
## Mientras devuelve false el cartel muestra `blocked_prompt_key` y `interact` no hace nada.
var condition := Callable()


func _ready() -> void:
	# Solo se deja detectar: el que mira es el Interactor
	collision_layer = Layers.INTERACTABLE
	collision_mask = 0
	monitoring = false
	monitorable = true


## Si `by` lo tiene como opción (aunque por ahora esté bloqueado).
func is_available_to(by: Node3D) -> bool:
	if not enabled or not is_visible_in_tree():
		return false
	return not filter.is_valid() or filter.call(by)


## Si `by` lo puede usar ahora mismo.
func is_usable_by(by: Node3D) -> bool:
	if not is_available_to(by):
		return false
	return not condition.is_valid() or condition.call(by)


func get_prompt(by: Node3D) -> StringName:
	return prompt_key if is_usable_by(by) else blocked_prompt_key


## Lo usa. Devuelve false si no se podía.
func interact(by: Node3D) -> bool:
	if not is_usable_by(by):
		return false
	interacted.emit(by)
	return true
