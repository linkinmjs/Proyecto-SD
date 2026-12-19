@tool
extends EditorPlugin
## Panel para bocetar niveles con las piezas de levels/blocks/: crearlas, abrirles huecos y
## marcarlas con clics en la vista 3D, y cambiarles las medidas. También hace que la herramienta
## de escala de Godot sirva con las piezas: al soltarla, la escala pasa a medidas.
##
## Solo existe en el editor; el juego no lo usa. La guía está en docs/niveles.md.

const PieceShape := preload("res://addons/level_pieces/piece_shape.gd")
const PiecesPanel := preload("res://addons/level_pieces/pieces_panel.gd")
const CubeCreator := preload("res://addons/level_pieces/cube_creator.gd")
const ZoneGizmo := preload("res://addons/level_pieces/zone_gizmo.gd")
const DroneGizmo := preload("res://addons/level_pieces/drone_gizmo.gd")
const Tool := PiecesPanel.Tool

## El nodo donde van las piezas nuevas, si la escena lo tiene (ver level_template.tscn)
const PARENT_NAME := "Blocks"
const RAY_LENGTH := 4000.0
const GHOST_COLOR := Color(0.35, 0.75, 1.0, 0.5)
## Una superficie menos inclinada que esto (coseno) es piso: la pieza se apoya encima
const FLOOR_COS := 0.7

var _panel: PiecesPanel = null
var _toggle: Button = null
var _drone_gizmo: DroneGizmo
var _zone_gizmo: ZoneGizmo = null

var _tool := Tool.NONE
var _tool_data: Variant = null
## La pieza que se está por poner, fuera de la escena, y su dibujo
var _template: Node3D = null
var _ghost_mesh: Mesh = null
var _ghost := RID()
var _hovered: Block = null
## Cómo estaba cada pieza seleccionada antes del último cambio (ver _absorb_scales)
var _before: Dictionary[Node, Transform3D] = {}


func _enter_tree() -> void:
	_panel = PiecesPanel.new()
	var creator := CubeCreator.new()
	creator.name = "NuevoCubo"
	_panel.create_cube.connect(creator.open)
	_panel.play_cube.connect(_play_cube)
	_panel.edit_cube.connect(func() -> void: _select_node(_scene()))
	_panel.select_item.connect(func(path: NodePath) -> void: _select_node(_scene().get_node_or_null(path)))
	_panel.tool_changed.connect(_on_tool_changed)
	_panel.measure_changed.connect(_on_measure_changed)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _panel)
	_panel.add_child(creator)
	_toggle = Button.new()
	_toggle.text = "Piezas"
	_toggle.tooltip_text = "Mostrar u ocultar el panel de piezas de nivel"
	_toggle.toggle_mode = true
	_toggle.button_pressed = true
	_toggle.flat = true
	_toggle.toggled.connect(_on_toggled)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _toggle)

	_zone_gizmo = ZoneGizmo.new(get_undo_redo())
	add_node_3d_gizmo_plugin(_zone_gizmo)
	_drone_gizmo = DroneGizmo.new()
	add_node_3d_gizmo_plugin(_drone_gizmo)
	set_input_event_forwarding_always_enabled()
	scene_changed.connect(_panel.set_scene)
	EditorInterface.get_selection().selection_changed.connect(_remember_transforms)
	get_undo_redo().history_changed.connect(_on_history_changed)
	RenderingServer.frame_pre_draw.connect(_settle_exposure)


func _exit_tree() -> void:
	_drop_tool()
	remove_node_3d_gizmo_plugin(_zone_gizmo)
	remove_node_3d_gizmo_plugin(_drone_gizmo)
	RenderingServer.frame_pre_draw.disconnect(_settle_exposure)
	EditorInterface.get_selection().selection_changed.disconnect(_remember_transforms)
	get_undo_redo().history_changed.disconnect(_on_history_changed)
	for control: Control in [_panel, _toggle]:
		control.get_parent().remove_child(control)
		control.queue_free()


func _process(_delta: float) -> void:
	if _panel.is_visible_in_tree():
		var pieces := _selected_pieces()
		if pieces.is_empty():
			_panel.show_measures("", [])
		else:
			var title := String(pieces[0].name) if pieces.size() == 1 else "%s y %d más" % [pieces[0].name, pieces.size() - 1]
			_panel.show_measures(title, PieceShape.measures(pieces[0]))


func _on_toggled(on: bool) -> void:
	_panel.visible = on
	if not on:
		_panel.release_tool()


# =========================
# Escena
# =========================
func _scene() -> Node3D:
	return EditorInterface.get_edited_scene_root() as Node3D


func _select_node(node: Node) -> void:
	if node == null:
		return
	_panel.release_tool()
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(node)
	EditorInterface.edit_node(node)


func _play_cube() -> void:
	_panel.release_tool()
	var cube := _scene() as CubeLayout
	if not cube:
		return
	if not cube.is_valid_layout():
		_warn(cube._get_configuration_warnings()[0])
		return
	if EditorInterface.save_scene() != OK:
		_warn("Guardá el cubo antes de probarlo.")
		return
	EditorInterface.play_current_scene()


## Las piezas seleccionadas. Un extremo de un riel cuenta como el riel.
func _selected_pieces() -> Array[Node3D]:
	var pieces: Array[Node3D] = []
	for node in EditorInterface.get_selection().get_selected_nodes():
		var piece := node.get_parent() if node is Marker3D and node.get_parent() is GrindRail else node
		if PieceShape.is_piece(piece) and not piece in pieces:
			pieces.append(piece)
	return pieces


## Si los cambios en ese nodo se guardan en la escena abierta.
func _is_saved_here(node: Node) -> bool:
	var scene := _scene()
	return node == scene or node.owner == scene or (node.owner != null and scene.is_editable_instance(node.owner))


func _warn(message: String) -> void:
	EditorInterface.get_editor_toaster().push_toast(message, EditorToaster.SEVERITY_WARNING)


func _raycast(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, Layers.TERRAIN)
	return _scene().get_world_3d().direct_space_state.intersect_ray(query)


func _raycast_mouse(camera: Camera3D, mouse: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(mouse)
	return _raycast(from, from + camera.project_ray_normal(mouse) * RAY_LENGTH)


# =========================
# Exposición
# =========================
## La exposición automática del nivel tarda en acomodarse, y al cambiar de tamaño la vista 3D
## arranca de cero: en el editor se ve como un destello. Apagarla y volver a prenderla hace que el
## cuadro use directamente la luz que mide, sin transición. Se hace en el servidor de dibujo para no
## tocar la escena, y en `frame_pre_draw` porque ahí no obliga al editor a dibujar de más.
func _settle_exposure() -> void:
	var scene := _scene()
	if scene == null or not scene.is_inside_tree():
		return
	var attributes := scene.get_world_3d().camera_attributes
	if attributes == null or not attributes.auto_exposure_enabled:
		return
	RenderingServer.camera_attributes_set_auto_exposure(attributes.get_rid(), false, 0.0, 0.0, 0.0, 0.0)
	# Asignarle un valor, aunque sea el mismo, le hace mandar de nuevo todos los suyos
	attributes.set_block_signals(true)
	attributes.auto_exposure_scale = attributes.auto_exposure_scale
	attributes.set_block_signals(false)


# =========================
# Herramientas con clic en la vista 3D
# =========================
func _on_tool_changed(tool: Tool, data: Variant) -> void:
	_drop_tool()
	_tool = tool
	_tool_data = data
	if tool == Tool.ADD:
		_template = _instantiate(data)
		_ghost_mesh = PieceShape.ghost_mesh(_template)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_color = GHOST_COLOR
		_ghost_mesh.surface_set_material(0, material)


func _drop_tool() -> void:
	_tool = Tool.NONE
	_hover(null)
	_hide_ghost()
	_ghost_mesh = null
	if _template:
		_template.free()
		_template = null


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if _tool == Tool.NONE or _scene() == null:
		return AFTER_GUI_INPUT_PASS
	var key := event as InputEventKey
	if key and key.pressed and key.keycode == KEY_ESCAPE:
		_panel.release_tool()
		return AFTER_GUI_INPUT_STOP
	var motion := event as InputEventMouseMotion
	if motion and motion.button_mask == 0:
		_preview(camera, motion.position)
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_use_tool(camera, click.position, click.shift_pressed)
		# También al soltar: si no, el editor seleccionaría lo que hay debajo
		return AFTER_GUI_INPUT_STOP
	return AFTER_GUI_INPUT_PASS


func _preview(camera: Camera3D, mouse: Vector2) -> void:
	if _tool == Tool.ADD:
		_show_ghost(_placement(camera, mouse))
		return
	var hit := _raycast_mouse(camera, mouse)
	var block := hit.get("collider") as Block
	if block == null:
		_hover(null)
	elif _tool == Tool.EDGE:
		_hover(block, Block.NO_SIDE, block.edge_at(hit.position), PiecesPanel.EDGE_COLOR)
	elif _tool == Tool.FACE:
		_hover(block, block.face_at(hit.normal), Block.NO_SIDE, PiecesPanel.COLORS[_tool_data])
	else:
		_hover(block, block.face_at(hit.normal))


func _hover(block: Block, face := Block.NO_SIDE, edge := Block.NO_SIDE, tint := Color.WHITE) -> void:
	if is_instance_valid(_hovered) and _hovered != block:
		_hovered.highlight(Block.NO_SIDE, Block.NO_SIDE)
	_hovered = block
	if block:
		block.highlight(face, edge, tint)


func _use_tool(camera: Camera3D, mouse: Vector2, keep: bool) -> void:
	if _tool == Tool.ADD:
		_add_piece(_tool_data, _placement(camera, mouse))
		if not keep:
			_panel.release_tool()
		return
	var hit := _raycast_mouse(camera, mouse)
	var block := hit.get("collider") as Block
	if block == null:
		return
	if not _is_saved_here(block):
		_warn("%s es parte de otra escena: abrila para cambiarla." % block.name)
		return
	match _tool:
		Tool.FACE:
			_mark_face(block, block.face_at(hit.normal))
		Tool.EDGE:
			_mark_edge(block, block.edge_at(hit.position))
		Tool.HOLE:
			_add_hole(block, hit.position, hit.normal)
			if not keep:
				_panel.release_tool()


func _mark_face(block: Block, side: int) -> void:
	if side == Block.NO_SIDE:
		_warn("Esa cara no se puede marcar.")
		return
	var property := Block.face_property(side)
	if block.get(property) != _tool_data:
		_commit("Marcar cara", block, [[block, property, _tool_data]])


func _mark_edge(block: Block, side: int) -> void:
	if side != Block.NO_SIDE:
		var property := Block.edge_property(side)
		_commit("Marcar borde", block, [[block, property, not block.get(property)]])


# =========================
# Piezas nuevas
# =========================
func _instantiate(path: String) -> Node3D:
	return (load(path) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D


## Dónde queda la pieza si se hace clic ahí, en coordenadas globales: apoyada en lo que haya, con
## el frente hacia la cámara y las esquinas en la grilla. Contra una pared queda pegada a ella.
func _placement(camera: Camera3D, mouse: Vector2) -> Transform3D:
	var box := PieceShape.bounds(_template)
	var basis := Basis(Vector3.UP, _yaw_towards(camera))
	# Medio ancho y medio largo, ya girados (los giros son de 90°)
	var half := (basis * (box.size * 0.5)).abs()
	var from := camera.project_ray_origin(mouse)
	var direction := camera.project_ray_normal(mouse)
	var hit := _raycast_mouse(camera, mouse)
	var base := from + direction * 10.0
	var snap := Vector3(1.0, 0.0, 1.0)
	if hit and (hit.normal as Vector3).y > FLOOR_COS:
		base = hit.position
	elif hit:
		var out := (hit.normal as Vector3).slide(Vector3.UP).normalized()
		var axis := out.abs().max_axis_index()
		base = hit.position + out * half[axis]
		snap[axis] = 0.0
		var floor_hit := _raycast(base, base + Vector3.DOWN * RAY_LENGTH)
		if floor_hit:
			base.y = floor_hit.position.y
	else:
		var on_ground: Variant = Plane.PLANE_XZ.intersects_ray(from, direction)
		if on_ground != null:
			base = on_ground
	for axis: int in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		if snap[axis] > 0.0:
			base[axis] = snappedf(base[axis] - half[axis], _panel.step) + half[axis]
	var support := box.get_center() - Vector3(0.0, box.size.y * 0.5, 0.0)
	return Transform3D(basis, base - basis * support)


## El giro, de a 90°, que deja el frente de la pieza (+Z) hacia la cámara.
func _yaw_towards(camera: Camera3D) -> float:
	var back := camera.global_basis.z
	if absf(back.y) > 0.95:
		# Mirando derecho hacia abajo, "hacia la cámara" es la parte de abajo de la pantalla
		back = -camera.global_basis.y * signf(back.y)
	return snappedf(atan2(back.x, back.z), PI / 2.0)


func _show_ghost(at: Transform3D) -> void:
	if not _ghost.is_valid():
		_ghost = RenderingServer.instance_create2(_ghost_mesh.get_rid(), _scene().get_world_3d().scenario)
	RenderingServer.instance_set_transform(_ghost, at)


func _hide_ghost() -> void:
	if _ghost.is_valid():
		RenderingServer.free_rid(_ghost)
		_ghost = RID()


func _add_piece(path: String, at: Transform3D) -> void:
	var scene := _scene()
	var parent := scene.get_node_or_null(PARENT_NAME) as Node3D
	if parent == null:
		parent = scene
	var piece := _instantiate(path)
	if scene is CubeLayout and piece is Block:
		piece.acabado = scene.default_finish()
	piece.transform = parent.global_transform.affine_inverse() * at
	_commit_new("Agregar pieza", piece, parent)
	if piece is CubeNote:
		EditorInterface.edit_node(piece)


func _add_hole(block: Block, at: Vector3, normal: Vector3) -> void:
	var local_normal := block.global_basis.orthonormalized().inverse() * normal
	var hole := _instantiate(_tool_data) as Block
	hole.name = "Hueco"
	hole.operation = CSGShape3D.OPERATION_SUBTRACTION
	PieceShape.fit_hole(hole, block, block.to_local(at), local_normal, _panel.step)
	_commit_new("Abrir hueco", hole, block)


# =========================
# Medidas y escala
# =========================
func _on_measure_changed(index: int, value: float) -> void:
	var pieces := _selected_pieces()
	if pieces.is_empty():
		return
	var changes: Array[Array] = []
	for piece in pieces:
		if not PieceShape.same_measures(piece, pieces[0]) or not _is_saved_here(piece):
			continue
		if not is_equal_approx(PieceShape.measures(piece)[index][1], value):
			changes.append_array(PieceShape.resize(piece, index, value))
	if changes.is_empty():
		return
	# Las flechas repetidas sobre una medida son un solo Ctrl+Z; dos medidas distintas, dos
	_commit("%s: %s" % [pieces[0].name, PieceShape.measures(pieces[0])[index][0]], pieces[0], changes, UndoRedo.MERGE_ENDS)


func _remember_transforms() -> void:
	_before.clear()
	for piece in _selected_pieces():
		_before[piece] = piece.transform


func _on_history_changed() -> void:
	# Después del cambio que se está guardando, pero antes de que se pueda hacer otro
	_absorb_scales.call_deferred()


## Si lo último que se hizo fue escalar piezas, pasa esa escala a medidas. Se suma a la misma
## acción del editor, para que un solo Ctrl+Z deshaga las dos cosas.
func _absorb_scales() -> void:
	var changes: Array[Array] = []
	var first: Node3D = null
	var undo := get_undo_redo()
	for piece in _selected_pieces():
		if piece.scale.is_equal_approx(Vector3.ONE) or not _before.has(piece) or not _is_saved_here(piece):
			continue
		# Con algo para rehacer, lo último fue un Ctrl+Z: no hay que tocar nada
		if undo.get_history_undo_redo(undo.get_object_history_id(piece)).has_redo():
			continue
		first = first if first else piece
		changes.append_array(PieceShape.absorb_scale(piece, _before[piece]))
	if first:
		var action := undo.get_history_undo_redo(undo.get_object_history_id(first)).get_current_action_name()
		_commit(action, first, changes, UndoRedo.MERGE_ALL)
	_remember_transforms()


# =========================
# Deshacer
# =========================
## Aplica una lista de [objeto, propiedad, valor] como una sola acción.
func _commit(action: String, context: Node, changes: Array[Array], merge := UndoRedo.MERGE_DISABLE) -> void:
	var undo := get_undo_redo()
	undo.create_action(action, merge, context)
	for change in changes:
		var object: Node = change[0]
		_make_editable(undo, object)
		undo.add_do_property(object, change[1], change[2])
		var old: Variant = object.get(change[1])
		if change[1] == &"transform" and _before.has(object):
			old = _before[object]
		undo.add_undo_property(object, change[1], old)
	undo.commit_action()


func _commit_new(action: String, node: Node3D, parent: Node) -> void:
	var scene := _scene()
	var undo := get_undo_redo()
	undo.create_action(action, UndoRedo.MERGE_DISABLE, scene)
	undo.add_do_method(parent, &"add_child", node, true)
	undo.add_do_property(node, &"owner", scene)
	# Las que tienen partes para mover a mano: los extremos del riel, el nido, de dónde sale el dron
	if not node.find_children("*", "Marker3D").is_empty():
		undo.add_do_method(scene, &"set_editable_instance", node, true)
	undo.add_do_reference(node)
	undo.add_undo_method(parent, &"remove_child", node)
	undo.commit_action()
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(node)


## Los extremos de un riel son de la escena del riel: para que se guarden, la copia tiene que
## tener los hijos editables.
func _make_editable(undo: EditorUndoRedoManager, node: Node) -> void:
	var scene := _scene()
	if node != scene and node.owner != scene and node.owner != null and not scene.is_editable_instance(node.owner):
		undo.add_do_method(scene, &"set_editable_instance", node.owner, true)
		undo.add_undo_method(scene, &"set_editable_instance", node.owner, false)
