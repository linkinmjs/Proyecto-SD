@tool
extends EditorNode3DGizmoPlugin
## Los puntos rojos de una zona de juego (PlayZone), para estirarla como cualquier pieza: el lado
## opuesto queda quieto. Haciendo clic en una de sus líneas se la selecciona.

## Hacia dónde mira cada punto, en coordenadas de la zona (x = ancho, y = largo)
const SIDES: Array[Vector2] = [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]
const LINE_COLOR := Color(0.9, 0.67, 0.36)
const MIN_SIZE := 1.0

var _undo: EditorUndoRedoManager = null


func _init(undo: EditorUndoRedoManager = null) -> void:
	_undo = undo
	create_material("line", LINE_COLOR)
	create_handle_material("handle")


func _get_gizmo_name() -> String:
	return "Zona de juego"


func _has_gizmo(node: Node3D) -> bool:
	return node is PlayZone


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var zone := gizmo.get_node_3d() as PlayZone
	var h := zone.size * 0.5
	var corners := [Vector3(-h.x, 0, -h.y), Vector3(h.x, 0, -h.y), Vector3(h.x, 0, h.y), Vector3(-h.x, 0, h.y)]
	var up := Vector3.UP * PlayZone.EDITOR_HEIGHT
	var lines := PackedVector3Array()
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		lines.append_array([a, b, a + up, b + up, a, a + up])
	gizmo.add_lines(lines, get_material("line", gizmo))
	gizmo.add_collision_segments(lines)
	var handles := PackedVector3Array()
	for side in SIDES:
		handles.append(Vector3(side.x * h.x, 0.0, side.y * h.y))
	gizmo.add_handles(handles, get_material("handle", gizmo), PackedInt32Array())


func _get_handle_name(_gizmo: EditorNode3DGizmo, id: int, _secondary: bool) -> String:
	return "Ancho" if SIDES[id].x else "Largo"


func _get_handle_value(gizmo: EditorNode3DGizmo, _id: int, _secondary: bool) -> Variant:
	var zone := gizmo.get_node_3d() as PlayZone
	return [zone.size, zone.position]


func _set_handle(gizmo: EditorNode3DGizmo, id: int, _secondary: bool, camera: Camera3D, screen: Vector2) -> void:
	var zone := gizmo.get_node_3d() as PlayZone
	var ground := Plane(zone.global_basis.y.normalized(), zone.global_position)
	var hit: Variant = ground.intersects_ray(camera.project_ray_origin(screen), camera.project_ray_normal(screen))
	if hit == null:
		return
	var side := SIDES[id]
	var axis := 0 if side.x else 1
	var local := zone.to_local(hit)
	var reach := Vector2(local.x, local.z).dot(side)
	if EditorInterface.is_node_3d_snap_enabled():
		reach = snappedf(reach, EditorInterface.get_node_3d_translate_snap())
	# El lado opuesto no se mueve: el centro se corre la mitad de lo que creció
	var length := maxf(reach + zone.size[axis] * 0.5, MIN_SIZE)
	var shift := side * (length - zone.size[axis]) * 0.5
	var size := zone.size
	size[axis] = length
	zone.position += zone.basis * Vector3(shift.x, 0.0, shift.y)
	zone.size = size


func _commit_handle(gizmo: EditorNode3DGizmo, id: int, _secondary: bool, restore: Variant, cancel: bool) -> void:
	var zone := gizmo.get_node_3d() as PlayZone
	if cancel:
		zone.size = restore[0]
		zone.position = restore[1]
		return
	_undo.create_action("Cambiar %s de la zona" % _get_handle_name(gizmo, id, false).to_lower(), UndoRedo.MERGE_DISABLE, zone)
	_undo.add_do_property(zone, &"size", zone.size)
	_undo.add_do_property(zone, &"position", zone.position)
	_undo.add_undo_property(zone, &"size", restore[0])
	_undo.add_undo_property(zone, &"position", restore[1])
	_undo.commit_action()
