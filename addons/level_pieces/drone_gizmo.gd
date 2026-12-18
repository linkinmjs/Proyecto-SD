@tool
extends EditorNode3DGizmoPlugin
## Los alcances sólo se ven al seleccionar el peligro. Nunca interceptan el clic.

func _init() -> void:
	create_material("fuse", Color("#ffb446"))
	create_material("blast", Color("#ed554c"))
	create_material("sight", Color("#70cde2"))


func _get_gizmo_name() -> String:
	return "Drones enemigos"


func _has_gizmo(node: Node3D) -> bool:
	return node is EnemyDrone


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	if not gizmo.get_node_3d() in EditorInterface.get_selection().get_selected_nodes():
		return
	var drone := gizmo.get_node_3d() as EnemyDrone
	_circle(gizmo, drone.trigger_distance, "fuse")
	_circle(gizmo, drone.blast_radius, "blast")
	if drone is BombDrone:
		var bomb := drone as BombDrone
		_circle(gizmo, bomb.sight_range, "sight")
		var lines := PackedVector3Array()
		var from := Vector3.ZERO
		for point in bomb.patrol:
			lines.append_array([from, point])
			from = point
		if not lines.is_empty():
			lines.append_array([from, bomb.patrol[0]])
			gizmo.add_lines(lines, get_material("sight", gizmo))


func _circle(gizmo: EditorNode3DGizmo, radius: float, paint: String) -> void:
	if radius <= 0:
		return
	var lines := PackedVector3Array()
	var prev := Vector3.RIGHT * radius
	for i in range(1, 49):
		var point := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 48.0) * radius
		lines.append_array([prev, point])
		prev = point
	gizmo.add_lines(lines, get_material(paint, gizmo))
