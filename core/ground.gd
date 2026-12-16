class_name Ground
## Qué terreno se pisa. Le contesta al jugador sin que conozca los objetos del nivel.
##
## Un terreno es un área en la capa Layers.GROUND con su tipo en el metadato META (ver GroundPatch).
## No es sólido: es una capa apoyada sobre el piso de siempre, y se pisa con los pies adentro.

enum Type {
	NONE,    ## piso común
	WATER,
	GRASS,
	RUBBLE,
	PIT,     ## pozo: el que lo toca se cayó y vuelve a empezar (ver PlayerLimits)
}

const META := &"ground"


## El terreno que hay en ese punto. Si hay varios encimados, gana el último de la lista.
static func at(world: World3D, point: Vector3) -> Type:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = point
	query.collision_mask = Layers.GROUND
	query.collide_with_areas = true
	var found := Type.NONE
	for hit in world.direct_space_state.intersect_point(query):
		found = maxi(found, (hit.collider as Object).get_meta(META, Type.NONE)) as Type
	return found
