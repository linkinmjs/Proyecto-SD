class_name Surface
## Cómo se patina una superficie. Le contesta al jugador qué tocó, sin que conozca los objetos
## del nivel.
##
## Un objeto entero de un solo tipo se marca con su capa de física (Layers). Uno que tiene caras
## de distinto tipo (ver Block) lleva las capas de todas y responde por la que se tocó con el
## método `surface_layers_at(normal)`, con la normal en coordenadas globales.

enum Type {
	PLAIN,     ## pared, piso o rampa común
	WALLRIDE,  ## muro que se patina de costado, llegando desde el aire
	VERT,      ## transición: se patina desde el piso, con gravedad real
}

## La capa que suma cada tipo a Layers.TERRAIN
const LAYERS: Dictionary[Type, int] = {
	Type.PLAIN: 0,
	Type.WALLRIDE: Layers.WALLRIDE,
	Type.VERT: Layers.VERT,
}


## Las capas de física de `collider` en el punto donde su superficie mira hacia `normal`.
static func layers_of(collider: Object, normal: Vector3) -> int:
	if collider == null:
		return 0
	if collider.has_method(&"surface_layers_at"):
		return collider.call(&"surface_layers_at", normal)
	var layer = collider.get(&"collision_layer")
	return int(layer) if layer != null else 0
