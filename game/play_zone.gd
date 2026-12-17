@tool
class_name PlayZone
extends AreaRect
## Hasta dónde se juega: un rectángulo del que el jugador no debería salir. Si sale, PlayerLimits
## le da unos segundos para volver y, si no, lo lleva al punto de aparición.
##
## La altura no cuenta: se puede saltar o caer adentro. Varias zonas que se tocan o se enciman valen
## como una sola, así se arman formas en L. Un nivel sin zonas no tiene límites.
##
## El borde aparece cuando el jugador se acerca, o entero mientras está afuera.

const GROUP := &"play_zone"

## Cuánto puede estar afuera antes de reaparecer
@export_range(1.0, 60.0, 0.5, "suffix:s") var seconds := 5.0


func _ready() -> void:
	super()
	add_to_group(GROUP)


## La zona que contiene ese punto, o null.
static func at(tree: SceneTree, point: Vector3) -> PlayZone:
	for node in tree.get_nodes_in_group(GROUP):
		var zone := node as PlayZone
		if zone.contains(point):
			return zone
	return null
