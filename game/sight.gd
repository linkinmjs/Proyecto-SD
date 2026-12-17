class_name Sight
## Qué ve un enemigo. Los que se pueden ver (Player, Drone) dicen qué partes suyas asoman con
## `get_sight_points()`: alcanza con que una quede a la vista. Solo tapa lo sólido del nivel.


static func clear(world: World3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Layers.TERRAIN)
	return world.direct_space_state.intersect_ray(query).is_empty()


## La parte de `target` que se ve desde `from`, o Vector3.INF si no se ve ninguna.
static func visible_point(world: World3D, from: Vector3, target: Node3D) -> Vector3:
	for point: Vector3 in target.call(&"get_sight_points"):
		if clear(world, from, point):
			return point
	return Vector3.INF


## Los jugadores vivos del nivel.
static func players(tree: SceneTree) -> Array[Player]:
	var found: Array[Player] = []
	for node in tree.get_nodes_in_group(&"player"):
		var player := node as Player
		if player and not player.dead:
			found.append(player)
	return found


## Los drones de los jugadores que están en el mundo (no guardados ni rotos).
static func drones(tree: SceneTree) -> Array[Drone]:
	var found: Array[Drone] = []
	for node in tree.get_nodes_in_group(&"drone"):
		var drone := node as Drone
		if drone and not drone.stowed:
			found.append(drone)
	return found
