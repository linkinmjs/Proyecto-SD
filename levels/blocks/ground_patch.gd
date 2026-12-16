@tool
class_name GroundPatch
extends CSGBox3D
## Capa de agua, pasto o escombros para bocetar niveles: se apoya sobre el piso y en ella no se
## patina. El jugador la cruza a pie, más lento (ver GroundEffects). Con el tipo PIT es un pozo: el
## que lo toca vuelve a empezar (ver PlayerLimits).
##
## No es sólida: se pisa el piso de abajo, con los pies adentro de la capa. Lo que sobresale de ella
## (una piedra, un cajón, un riel) queda seco y se puede usar para cruzar.
##
## Se estira igual que un Block: con los puntos rojos, con `size` o desde el panel de piezas.

## Lo que maneja este script: no se muestra en el inspector ni se guarda en la escena
const OWN_PROPERTIES: Array[StringName] = [&"material", &"use_collision", &"collision_layer",
		&"collision_mask", &"operation", &"calculate_tangents", &"flip_faces"]

@export var type := Ground.Type.WATER:
	set(value):
		type = value
		_refresh()

var _look: GroundLook = null
var _area: Area3D = null
## Los avisos se revisan al cuadro siguiente: hasta que no arma la malla, Godot avisa que está vacía
var _stale_warnings := false
var _built_size := Vector3.ZERO
var _built_scale := Vector3.ONE


func _ready() -> void:
	set_process(Engine.is_editor_hint())
	_refresh()


func _process(_delta: float) -> void:
	if _stale_warnings:
		_stale_warnings = false
		update_configuration_warnings()
	# Solo en el editor: `size` es de CSGBox3D y no avisa cuando se estira la caja
	if size != _built_size or scale != _built_scale:
		_refresh()


func _validate_property(property: Dictionary) -> void:
	if property.name in OWN_PROPERTIES:
		property.usage = PROPERTY_USAGE_NONE


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not scale.is_equal_approx(Vector3.ONE):
		warnings.append("Tiene escala: volvela a 1 y cambiá el tamaño con los puntos rojos, con `size` o desde el panel de piezas.")
	if get_parent() is CSGShape3D:
		warnings.append("Está dentro de otra pieza y le cambia la forma. Sacala afuera.")
	return warnings


func _refresh() -> void:
	if not is_node_ready():
		return
	_built_size = size
	_built_scale = scale
	use_collision = false
	material = GroundLook.box_material(type)
	if _look == null:
		_look = GroundLook.new()
		add_child(_look, false, Node.INTERNAL_MODE_BACK)
	_look.refresh(type, size)
	if not Engine.is_editor_hint():
		_build_area()
	_stale_warnings = true


func _build_area() -> void:
	if _area == null:
		_area = Area3D.new()
		_area.collision_layer = Layers.GROUND
		_area.collision_mask = 0
		_area.monitoring = false
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		_area.add_child(shape)
		add_child(_area, false, Node.INTERNAL_MODE_BACK)
	((_area.get_child(0) as CollisionShape3D).shape as BoxShape3D).size = size
	_area.set_meta(Ground.META, type)
