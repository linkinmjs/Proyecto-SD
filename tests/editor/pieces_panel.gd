@tool
# Panel de piezas del editor: crear, abrir huecos y marcar con clics en la vista 3D, cambiar
# medidas, escalar con la herramienta de Godot, estirar una zona de juego, poner objetivos y
# peligros, deshacer y guardar.
# Correr con: tests/run_editor.sh tests/editor/pieces_panel.gd (ver tests/README.md)
extends EditorPlugin

const SCENE := "res://levels/_editor_test.tscn"
const TEMPLATE := "res://levels/template/level_template.tscn"
const PiecesPanel := preload("res://addons/level_pieces/pieces_panel.gd")
const PieceShape := preload("res://addons/level_pieces/piece_shape.gd")
## Las medidas que muestra el panel de los objetivos y peligros que se estiran; las demás son fijas
const GOAL_MEASURES := {
	"Salida": ["Ancho", "Largo"],
	"Compuerta": ["Ancho", "Alto", "Largo"],
	"Francotirador": ["Ancho", "Largo"],
}

var fails := 0
var root: Viewport = null
var holder: Control = null
var camera: Camera3D = null
var panel: PiecesPanel = null
## Un objetivo o peligro de cada uno, que quedan para guardar (ver _goals y _save)
var kept: Dictionary[String, Node3D] = {}
## Dónde se dejó el nido del francotirador
var nest_at := Vector3.INF


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _enter_tree() -> void:
	get_tree().create_timer(240.0).timeout.connect(func() -> void:
		print("  FAIL se colgó")
		get_tree().quit(99))
	_run.call_deferred()


# =========================
# Entrada simulada
# =========================
func to_screen(point: Vector3) -> Vector2:
	return holder.get_global_rect().position + camera.unproject_position(point)


func move_mouse(at: Vector2, relative := Vector2.ZERO, dragging := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if dragging else 0
	root.push_input(event)
	await wait(2)


func mouse_button(at: Vector2, pressed: bool, shift := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.shift_pressed = shift
	root.push_input(event)
	await wait(2)


func click(point: Vector3, shift := false) -> void:
	var at := to_screen(point)
	await move_mouse(at)
	await mouse_button(at, true, shift)
	await mouse_button(at, false, shift)
	await wait(4)


func drag(from: Vector2, to: Vector2) -> void:
	await move_mouse(from)
	await mouse_button(from, true)
	for i in 10:
		await move_mouse(from.lerp(to, (i + 1) / 10.0), (to - from) / 10.0, true)
	await mouse_button(to, false)
	await wait(6)


func focus_view() -> void:
	for child in holder.get_parent().get_children():
		if child is Control and child != holder and (child as Control).focus_mode == Control.FOCUS_ALL:
			(child as Control).grab_focus()


func press_key(code: Key) -> void:
	focus_view()
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
	await wait(4)


func pick(text: String) -> void:
	for b: Button in panel.find_children("*", "Button", true, false):
		if b.text == text:
			(panel.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer).ensure_control_visible(b)
			await wait(2)
			var at := b.get_global_rect().get_center()
			await move_mouse(at)
			# Sin el foco en la ventana, el botón no se entera de que el mouse está encima y no responde
			b.notification(Control.NOTIFICATION_MOUSE_ENTER)
			await mouse_button(at, true)
			await mouse_button(at, false)
	await wait(2)


func picked() -> String:
	for b: Button in panel.find_children("*", "Button", true, false):
		if b.button_pressed:
			return b.text
	return ""


func field(text: String) -> SpinBox:
	for box: SpinBox in panel.find_children("*", "SpinBox", true, false):
		if (box.get_parent().get_child(0) as Label).text == text and box.is_visible_in_tree():
			return box
	return null


## Los nombres de las medidas que muestra el panel.
func shown_measures() -> Array:
	var names := []
	for box: SpinBox in panel.find_children("*", "SpinBox", true, false):
		var label := (box.get_parent().get_child(0) as Label).text
		if box.is_visible_in_tree() and label != "Grilla":
			names.append(label)
	return names


func button(text: String) -> Button:
	for b: Button in panel.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null


## La fila de ese nodo en el árbol de la escena, o null. El árbol se actualiza cada medio segundo.
func tree_item(node: Node) -> TreeItem:
	await get_tree().create_timer(0.8).timeout
	for tree: Tree in EditorInterface.get_base_control().find_children("*", "Tree", true, false):
		var pending: Array[TreeItem] = []
		if tree.get_root():
			pending.append(tree.get_root())
		while not pending.is_empty():
			var item: TreeItem = pending.pop_back()
			pending.append_array(item.get_children())
			if item.get_metadata(0) is NodePath and item.get_metadata(0) == node.get_path():
				return item
	return null


## El aviso que el árbol de la escena le muestra a ese nodo (el texto del triángulo), o "".
func warning(node: Node) -> String:
	var item: TreeItem = await tree_item(node)
	if item:
		for i in item.get_button_count(0):
			if item.get_button(0, i) == EditorInterface.get_editor_theme().get_icon(&"NodeWarning", &"EditorIcons"):
				var text := item.get_button_tooltip_text(0, i).strip_edges().replace("\n", " ")
				return text if text else "(sin texto)"
	return ""


func has_warning(node: Node) -> bool:
	return await warning(node) != ""


## Si la pieza se apoya en el piso: la cara de abajo del lugar que ocupa, en y = 0.
func on_floor(piece: Node3D) -> bool:
	return absf((piece.global_transform * PieceShape.bounds(piece)).position.y) < 0.001


func history() -> UndoRedo:
	var undo := get_undo_redo()
	return undo.get_history_undo_redo(undo.get_object_history_id(scene()))


func undo_once() -> void:
	history().undo()
	await wait(6)


func scene() -> Node3D:
	return EditorInterface.get_edited_scene_root() as Node3D


func blocks() -> Node3D:
	return scene().get_node("Blocks") as Node3D


func last() -> Node3D:
	return blocks().get_child(-1) as Node3D if blocks().get_child_count() > 0 else null


func select(node: Node) -> void:
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(node)
	EditorInterface.edit_node(node)
	await wait(6)


## La cámara del editor no se puede mover desde un script: se enfoca un punto con la tecla F y se
## aleja con la rueda.
func look(at: Vector3) -> void:
	var target := Marker3D.new()
	scene().add_child(target)
	target.owner = scene()
	target.global_position = at
	await select(target)
	await press_key(KEY_F)
	await wait(40)
	for i in 10:
		for pressed: bool in [true, false]:
			var wheel := InputEventMouseButton.new()
			wheel.position = holder.get_global_rect().get_center()
			wheel.global_position = wheel.position
			wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
			wheel.pressed = pressed
			root.push_input(wheel)
		await wait(2)
	await wait(40)
	EditorInterface.get_selection().clear()
	scene().remove_child(target)
	target.free()
	await wait(4)


## Deja el foco en otra ventana. Si no, pasar a otro programa durante la prueba le sacaría el foco
## al editor justo entre apretar y soltar, y ese clic se perdería.
func _give_up_focus() -> void:
	var other := Window.new()
	other.size = Vector2i(200, 100)
	other.position = (root as Window).position + Vector2i(50, 50)
	EditorInterface.get_base_control().add_child(other)
	other.show()
	other.grab_focus()
	await wait(20)


func shot(shot_name: String) -> void:
	var folder := OS.get_environment("SHOTS")
	if folder and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [folder, shot_name])


# =========================
# Pruebas
# =========================
func _run() -> void:
	while EditorInterface.get_resource_filesystem().is_scanning():
		await wait(1)
	# Recién abierto, el editor sigue procesando los scripts en otro hilo, y cargar una escena en ese
	# momento a veces lo deja trabado
	await get_tree().create_timer(5.0).timeout
	var base := (load(TEMPLATE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_MAIN_INHERITED)
	var packed := PackedScene.new()
	packed.pack(base)
	ResourceSaver.save(packed, SCENE)
	base.free()
	EditorInterface.open_scene_from_path(SCENE)
	await wait(30)
	EditorInterface.set_main_screen_editor("3D")
	root = EditorInterface.get_base_control().get_viewport()
	var sub := EditorInterface.get_editor_viewport_3d(0)
	holder = sub.get_parent() as Control
	camera = sub.get_camera_3d()
	for found in EditorInterface.get_base_control().find_children("Piezas", "PanelContainer", true, false):
		panel = found as PiecesPanel
	await wait(30)
	check(panel != null and panel.is_visible_in_tree(), "el panel está al lado de la vista 3D")
	await _give_up_focus()
	await look(Vector3(20, 0, -20))
	print("  cámara en %s mirando a %s" % [camera.global_position, -camera.global_basis.z])

	await _create()
	await _mark_and_hole()
	await _measures()
	await _scale()
	await _ground()
	await _round()
	await _limits()
	await _light()
	await _goals()
	await _save()
	await _cube()

	print("\nRESULTADO pieces_panel: %d fallas" % fails)
	get_tree().quit(fails)


func _create() -> void:
	print("== 1. Crear con un clic")
	var at := Plane.PLANE_XZ.intersects_ray(camera.global_position, -camera.global_basis.z) as Vector3
	await pick("Bloque")
	await move_mouse(to_screen(at))
	await shot("panel1")
	await click(at)
	await shot("panel1b")
	var block := last() as Block
	check(block != null and block.owner == scene(), "aparece un bloque en Blocks, guardable")
	if block == null:
		return
	var corner := block.global_position - Vector3(block.size.x, block.size.y, block.size.z) * 0.5
	if absf(block.global_basis.x.x) < 0.5:
		corner = block.global_position - Vector3(block.size.z, block.size.y, block.size.x) * 0.5
	print("  clic en %s: bloque en %s, esquina en %s" % [at.snapped(Vector3.ONE * 0.01), block.global_position, corner])
	check(absf(corner.y) < 0.001, "apoyado en el piso")
	check(corner.snapped(Vector3(0.5, 0.0, 0.5)).distance_to(Vector3(corner.x, 0, corner.z)) < 0.001, "con la esquina en la grilla de 0,5 m")
	check(EditorInterface.get_selection().get_selected_nodes() == [block], "y seleccionado")
	check(picked() == "", "la herramienta se suelta sola")
	await click(at + Vector3(6, 0, 0))
	check(blocks().get_child_count() == 1, "y otro clic ya no agrega nada")
	check(block.global_basis.z.dot(camera.global_basis.z) > 0.5, "con el frente hacia la cámara")

	# Encima de lo que haya
	await pick("Bloque")
	await click(block.global_position + Vector3.UP * block.size.y * 0.5)
	var upper := last() as Block
	check(upper != block and absf(upper.global_position.y - block.size.y * 1.5) < 0.001, "un clic sobre una pieza apila la nueva encima (y=%.2f)" % upper.global_position.y)
	await undo_once()
	check(last() == block, "Ctrl+Z la saca")
	var view_size := holder.size
	for kind: Array in [["Rampa", "Ramp"], ["Quarter pipe", "QuarterPipe"], ["Half-pipe", "HalfPipe"], ["Riel", "GrindRail"],
			["Poste", "Tube"], ["Tubo", "Tube"], ["Anillo", "Tube"], ["Puente", "Arch"],
			["Agua", "GroundPatch"], ["Pasto", "GroundPatch"], ["Escombros", "GroundPatch"],
			["Zona", "PlayZone"], ["Pozo", "GroundPatch"]]:
		await pick(kind[0])
		await click(at)
		var piece := last()
		check(piece != block and String((piece.get_script() as Script).get_global_name()) == kind[1], "%s" % kind[0])
		check(holder.size == view_size, "sin cambiar el tamaño de la vista 3D")
		await undo_once()
	for recipe: Array in PiecesPanel.URBAN + PiecesPanel.PRESETS:
		await pick(recipe[0])
		await click(at)
		var added := last()
		check(added != block and added.scene_file_path == recipe[1], "catálogo, %s" % recipe[0])
		if added is UrbanAsset:
			check(shown_measures() == ["Ancho", "Alto", "Largo"], "se edita desde el panel")
		await undo_once()
		check(last() == block, "se deshace sin dejar hijos")
	await pick("Bloque")
	await click(at + Vector3(0, 0, 0), true)
	await click(at, true)
	check(blocks().get_child_count() == 3, "con Shift se siguen poniendo")
	await press_key(KEY_ESCAPE)
	await click(at)
	check(blocks().get_child_count() == 3, "Esc suelta la herramienta")
	await undo_once()
	await undo_once()
	check(blocks().get_child_count() == 1, "y se deshacen de a una")
	await pick("Rampa")
	var was := picked()
	await pick("Rampa")
	await click(at)
	check(was == "Rampa" and picked() == "" and blocks().get_child_count() == 1, "otro clic en el botón también la suelta")

	# Contra una pared
	block.size = Vector3(6, 4, 1)
	await wait(10)
	await pick("Bloque")
	await click(block.to_global(Vector3(0.3, 0.5, 0.5)))
	var leaning := last() as Block
	var gap := block.to_local(leaning.global_position).z - 0.5 - leaning.size.z * 0.5
	check(leaning != block and absf(gap) < 0.001 and absf(leaning.global_position.y - leaning.size.y * 0.5) < 0.001, "un clic en una pared la deja pegada a ella y en el piso")
	await undo_once()


func _mark_and_hole() -> void:
	print("== 2. Marcar y abrir huecos")
	var block := last() as Block
	block.size = Vector3(3, 2, 3)
	block.position.y = 1.0
	await wait(10)
	var front := block.to_global(Vector3(0, 0, 1.5))
	await pick("Wallride")
	await move_mouse(to_screen(front))
	await shot("panel2")
	await click(front)
	check(block.face_front == Surface.Type.WALLRIDE, "clic en la cara de frente con Wallride")
	check(block.face_right == Surface.Type.PLAIN and block.face_left == Surface.Type.PLAIN, "y solo esa")
	await pick("Borde")
	await click(block.to_global(Vector3(0, 0.95, 1.5)))
	check(block.edge_front and not block.edge_right and not block.edge_left and not block.edge_back, "clic cerca del borde de frente")
	await shot("panel3")
	await undo_once()
	check(not block.edge_front, "Ctrl+Z lo desmarca")
	await pick("Normal")
	await click(front)
	check(block.face_front == Surface.Type.PLAIN, "Normal le saca la marca")
	await pick("Hueco")
	await click(front)
	var hole := block.get_child(-1) as Block if block.get_child_count() > 0 else null
	print("  hueco: ", (hole.size if hole else Vector3.ZERO), " en ", (hole.position if hole else Vector3.ZERO))
	check(hole != null and hole.owner == scene() and hole.operation == CSGShape3D.OPERATION_SUBTRACTION, "Hueco agrega un hijo que resta")
	if hole:
		await wait(6)
		var query := PhysicsRayQueryParameters3D.create(block.to_global(Vector3(0, 0, 5)), block.to_global(Vector3(0, 0, -5)), Layers.TERRAIN)
		check(scene().get_world_3d().direct_space_state.intersect_ray(query).is_empty(), "y atraviesa la pieza de lado a lado")
		await shot("panel4")
		await undo_once()
		check(block.get_child_count() == 0, "Ctrl+Z lo cierra")


func _measures() -> void:
	print("== 3. Medidas")
	var block := last() as Block
	await select(block)
	check(field("Ancho") != null and is_equal_approx(field("Ancho").value, 3.0) and is_equal_approx(field("Alto").value, 2.0), "muestra las de lo seleccionado")
	field("Alto").value = 5.0
	await wait(4)
	check(is_equal_approx(block.size.y, 5.0) and is_equal_approx(block.position.y, 2.5), "al cambiar el alto crece hacia arriba (y=%.2f)" % block.position.y)
	field("Largo").value = 6.0
	await wait(4)
	check(block.size == Vector3(3, 5, 6), "y el largo")
	await undo_once()
	await undo_once()
	check(block.size == Vector3(3, 2, 3) and is_equal_approx(block.position.y, 1.0), "Ctrl+Z vuelve a como estaba (%s)" % block.size)
	check(block.face_front == Surface.Type.PLAIN, "una medida por vez, sin tocar lo de antes")

	await pick("Rampa")
	await click(block.global_position + Vector3(5, -1, 0))
	var ramp := last() as Ramp
	EditorInterface.get_selection().add_node(block)
	await wait(6)
	field("Ancho").value = 5.0
	await wait(4)
	check(is_equal_approx(block.size.x, 5.0) and is_equal_approx(ramp.size.x, 5.0), "con dos seleccionadas cambian las dos")
	await undo_once()
	check(is_equal_approx(block.size.x, 3.0) and is_equal_approx(ramp.size.x, 4.0), "y un Ctrl+Z las vuelve a las dos")
	# El campo ya muestra 4, el de la rampa: Enter igual tiene que llegar al bloque
	field("Ancho").get_line_edit().text_submitted.emit("4")
	await wait(4)
	check(is_equal_approx(block.size.x, 4.0) and is_equal_approx(ramp.size.x, 4.0), "Enter sobre el mismo valor empareja las demás")
	await undo_once()
	check(is_equal_approx(block.size.x, 3.0), "y se deshace")
	await undo_once()

	await pick("Riel")
	await click(block.global_position + Vector3(0, 0, 0))
	var rail := last() as GrindRail
	check(scene().is_editable_instance(rail), "un riel nuevo tiene los extremos a mano")
	check(is_equal_approx(field("Largo").value, 8.0), "y muestra su largo")
	field("Largo").value = 12.0
	field("Alto al final").value = 1.5
	await wait(4)
	check(absf(rail.get_length() - sqrt(12.0 * 12.0 + 1.0)) < 0.01, "que se puede cambiar (%.2f m)" % rail.get_length())


func _scale() -> void:
	print("== 4. La herramienta de escala")
	var block := blocks().get_child(0) as Block
	block.scale.x = 1.1
	check(await has_warning(block), "una pieza con escala tiene su aviso")
	block.scale = Vector3.ONE
	check(not await has_warning(block), "que se va al sacársela")
	block.rotation.y = deg_to_rad(30)
	await wait(4)
	await select(block)
	var before := block.transform
	# Lo mismo que hace el editor al soltar la herramienta: una acción con la transformación nueva
	var undo := get_undo_redo()
	var scaled := Transform3D(before.basis * Basis.from_scale(Vector3(2, 1.5, 1)), before.origin)
	undo.create_action("Escalar", UndoRedo.MERGE_DISABLE, block)
	undo.add_do_property(block, &"transform", scaled)
	undo.add_undo_property(block, &"transform", before)
	undo.commit_action()
	await wait(6)
	print("  size %s, escala %s, y %.3f" % [block.size, block.scale, block.position.y])
	check(block.scale.is_equal_approx(Vector3.ONE), "la pieza queda en escala 1")
	check(block.size.is_equal_approx(Vector3(6, 3, 3)), "con las medidas escaladas")
	check(is_equal_approx(block.position.y - block.size.y * 0.5, 0.0), "apoyada donde estaba")
	check(absf(block.rotation.y - deg_to_rad(30)) < 0.001, "y con su giro")
	check(block._get_configuration_warnings().is_empty(), "sin el aviso de escala")
	await undo_once()
	check(block.size == Vector3(3, 2, 3) and block.transform.is_equal_approx(before), "un solo Ctrl+Z deshace todo")
	history().redo()
	await wait(6)
	check(block.size.is_equal_approx(Vector3(6, 3, 3)) and block.scale.is_equal_approx(Vector3.ONE), "y se puede rehacer")
	await undo_once()

	# Con la herramienta de verdad (tecla R) y el mouse
	block.rotation = Vector3.ZERO
	await select(block)
	await press_key(KEY_R)
	await wait(6)
	await shot("panel5")
	var center := to_screen(block.global_position)
	await drag(center + Vector2(12, 0), center + Vector2(24, 0))
	print("  arrastrando cerca del centro: size %s, escala %s" % [block.size, block.scale])
	check(block.scale.is_equal_approx(Vector3.ONE) and block.size.x > 4.0 and block.size.x < 9.0 and absf(block.size.x - block.size.z) < 0.02, "con el mouse, desde el centro, agranda parejo")
	await undo_once()
	check(block.size == Vector3(3, 2, 3), "y se deshace")
	await drag(center, center + Vector2(0, -90))
	check(block.scale.is_equal_approx(Vector3.ONE) and block.size.x <= 1000.0, "desde el centro exacto no se va al infinito (%.0f m)" % block.size.x)
	await undo_once()
	check(block.size == Vector3(3, 2, 3), "y también se deshace")
	await press_key(KEY_Q)

	await pick("Half-pipe")
	await click(block.global_position)
	var pipe := last() as HalfPipe
	var radius := pipe.radius
	before = pipe.transform
	undo.create_action("Escalar", UndoRedo.MERGE_DISABLE, pipe)
	undo.add_do_property(pipe, &"transform", Transform3D(before.basis * Basis.from_scale(Vector3.ONE * 1.5), before.origin))
	undo.add_undo_property(pipe, &"transform", before)
	undo.commit_action()
	await wait(6)
	check(pipe.scale.is_equal_approx(Vector3.ONE) and is_equal_approx(pipe.radius, radius * 1.5), "el half-pipe también (radio %.1f → %.1f)" % [radius, pipe.radius])
	await undo_once()
	await undo_once()


func _ground() -> void:
	print("== 5. Terrenos")
	var block := blocks().get_child(0) as Block
	var at := block.global_position + Vector3(0, -block.size.y * 0.5, 7)
	await pick("Pasto")
	await click(at)
	var ground := last() as GroundPatch
	check(ground != null and ground.type == Ground.Type.GRASS and ground.owner == scene(), "un clic pone la capa de pasto")
	if ground == null:
		return
	check(absf(ground.global_position.y - ground.size.y * 0.5) < 0.001, "apoyada en el piso")
	await shot("panel6")
	field("Largo").value = 9.0
	await wait(4)
	check(is_equal_approx(ground.size.z, 9.0), "con sus medidas en el panel")
	await undo_once()
	var old := ground.size
	var before := ground.transform
	var undo := get_undo_redo()
	undo.create_action("Escalar", UndoRedo.MERGE_DISABLE, ground)
	undo.add_do_property(ground, &"transform", Transform3D(before.basis * Basis.from_scale(Vector3(2, 1, 1.5)), before.origin))
	undo.add_undo_property(ground, &"transform", before)
	undo.commit_action()
	await wait(6)
	check(ground.scale.is_equal_approx(Vector3.ONE) and ground.size.is_equal_approx(old * Vector3(2, 1, 1.5)), "y la herramienta de escala también la estira (%s)" % ground.size)
	await undo_once()
	await pick("Bloque")
	await click(at)
	var stone := last() as Block
	check(stone != null and absf(stone.global_position.y - stone.size.y * 0.5) < 0.001, "una pieza encima se apoya en el piso, no en la capa")
	await undo_once()
	await undo_once()


## Si una línea entre esos dos puntos (en coordenadas de la pieza) no toca ninguna pieza.
func clear_path(piece: Node3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(piece.to_global(from), piece.to_global(to), Layers.TERRAIN)
	return scene().get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _round() -> void:
	print("== 6. Piezas y huecos redondos")
	var block := blocks().get_child(0) as Block
	# Lejos del riel: un clic ahí elegiría el riel
	var at := block.global_position + Vector3(5, -block.size.y * 0.5, 3)
	await pick("Anillo")
	await click(at)
	var ring := last() as Tube
	check(ring != null and ring.lying and is_equal_approx(field("Diámetro").value, 5.0), "un anillo muestra su diámetro")
	field("Diámetro").value = 4.0
	await wait(4)
	check(ring.size.is_equal_approx(Vector3(4.0, 4.0, ring.size.z)) and is_equal_approx(ring.global_position.y, 2.0), "al cambiarlo sigue redondo y apoyado (%s)" % ring.size)
	field("Pared").value = 0.0
	await wait(4)
	check(is_zero_approx(ring.wall), "con la pared en 0 queda macizo")
	await undo_once()
	check(is_equal_approx(ring.wall, 0.6), "y Ctrl+Z la devuelve")
	await undo_once()
	await undo_once()
	await pick("Puente")
	await click(at)
	var arch := last() as Arch
	field("Alto").value = 2.0
	field("Espesor").value = 0.5
	await wait(4)
	check(is_equal_approx(arch.size.y, 2.0) and is_equal_approx(arch.wall, 0.5) and is_equal_approx(arch.global_position.y, 1.0), "un puente cambia de alto y de espesor")
	await shot("panel7")
	for i in 3:
		await undo_once()
	check(last() != arch, "y se deshace")

	await pick("Hueco redondo")
	await click(block.to_global(Vector3(0, 0, 1.5)))
	var hole := block.get_child(-1) as Tube if block.get_child_count() > 0 else null
	check(hole != null and hole.owner == scene() and hole.operation == CSGShape3D.OPERATION_SUBTRACTION, "Hueco redondo agrega un tubo que resta")
	if hole:
		await wait(6)
		var r := hole.size.x * 0.5
		var c := hole.position
		check(clear_path(block, Vector3(c.x, c.y, 5), Vector3(c.x, c.y, -5)) and clear_path(block, Vector3(c.x, c.y + r * 0.9, 5), Vector3(c.x, c.y + r * 0.9, -5)), "atraviesa la pieza")
		check(not await has_warning(hole), "sin avisos en el árbol")
		check(not clear_path(block, Vector3(c.x + r * 0.85, c.y + r * 0.85, 5), Vector3(c.x + r * 0.85, c.y + r * 0.85, -5)), "y es redondo: en las esquinas sigue la pared")
		await shot("panel8")
		await undo_once()


func _limits() -> void:
	print("== 7. Zona, pozo y huecos en el piso")
	var block := blocks().get_child(0) as Block
	# Lejos del riel: un clic ahí elegiría el riel
	var at := block.global_position + Vector3(5, -block.size.y * 0.5, 3)
	var pieces := blocks().get_child_count()
	await pick("Zona")
	await click(at)
	var zone := last() as PlayZone
	check(zone != null and zone.owner == scene() and is_zero_approx(zone.global_position.y), "un clic pone la zona, a la altura del piso")
	await stretch(zone, "panel9")
	await undo_once()
	await undo_once()
	await undo_once()
	check(blocks().get_child_count() == pieces, "y se deshace")

	var ground := scene().get_node("Floor") as Block
	for kind: String in ["Hueco", "Hueco redondo"]:
		await pick(kind)
		await click(at)
		await wait(6)
		var hole := ground.get_child(-1) as Block if ground.get_child_count() > 0 else null
		check(hole != null and hole.owner == scene() and is_equal_approx(hole.size.x, 4.0), "%s en el piso abre un pozo de 4 m" % kind)
		if hole:
			check(not await has_warning(hole), "sin avisos en el árbol")
			var top := hole.position + Vector3.UP * ground.size.y * 0.5
			check(clear_path(ground, top + Vector3.UP, top + Vector3.DOWN * 5.0), "que lo atraviesa")
			check(clear_path(ground, top + Vector3(1.8, 1, 1.8), top + Vector3(1.8, -5, 1.8)) == (kind == "Hueco"), "con la forma que dice el botón")
			await shot("panel10" if kind == "Hueco" else "panel11")
		await undo_once()
		check(ground.get_child_count() == 0, "y Ctrl+Z lo cierra")


## Lo que se hace con una zona (AreaRect) seleccionada: cambiarle el ancho y el largo en el panel,
## estirarla con los puntos rojos y elegirla con un clic en el borde. Deja dos medidas para deshacer.
func stretch(zone: AreaRect, shot_name := "") -> void:
	field("Ancho").value = 8.0
	field("Largo").value = 6.0
	await wait(4)
	check(zone.size == Vector2(8, 6), "con sus medidas en el panel (%s)" % zone.size)
	if shot_name:
		await shot(shot_name)
	# Los puntos rojos: se tira del de la derecha y la izquierda queda quieta
	var left := zone.to_global(Vector3(-4, 0, 0))
	# Lo que lleva adentro, como el nido de un francotirador, tampoco se mueve
	var inside: Dictionary[Node3D, Vector3] = {}
	for child in zone.get_children():
		if child is Node3D:
			inside[child as Node3D] = (child as Node3D).global_position
	await drag(to_screen(zone.to_global(Vector3(4, 0, 0))), to_screen(zone.to_global(Vector3(6, 0, 0))))
	print("  estirada: ", zone.size, " en ", zone.position)
	check(absf(zone.size.x - 10.0) < 0.3 and is_equal_approx(zone.size.y, 6.0), "se estira con los puntos rojos")
	check(zone.to_global(Vector3(-zone.size.x * 0.5, 0, 0)).distance_to(left) < 0.01, "y el lado opuesto queda quieto")
	for child in inside:
		check(child.global_position.distance_to(inside[child]) < 0.01, "y %s, donde estaba (se corrió %.2f m)" % [child.name, child.global_position.distance_to(inside[child])])
	await undo_once()
	check(zone.size == Vector2(8, 6), "Ctrl+Z la vuelve")
	for child in inside:
		check(child.global_position.distance_to(inside[child]) < 0.01, "con %s en su lugar" % child.name)
	var selection := EditorInterface.get_selection()
	selection.clear()
	await wait(4)
	await click(zone.global_position)
	check(not zone in selection.get_selected_nodes(), "un clic adentro no la elige: se puede trabajar en lo que encierra (%s)" % [selection.get_selected_nodes()])
	await click(zone.to_global(Vector3(1.0, AreaRect.EDITOR_HEIGHT, 3.0)))
	check(selection.get_selected_nodes() == [zone], "y un clic en la línea de arriba del borde, sí (%s)" % [selection.get_selected_nodes()])


## Qué parte de la vista 3D está quemada (blanca), de 0 a 1.
func _burnt() -> float:
	var image := (holder.get_child(0) as SubViewport).get_texture().get_image()
	var white := 0
	for y in 18:
		for x in 32:
			var at := Vector2(x + 0.5, y + 0.5) / Vector2(32, 18) * Vector2(image.get_size())
			white += int(image.get_pixelv(Vector2i(at)).get_luminance() > 0.95)
	return white / 576.0


## Lo más quemada que estuvo la vista en los cuadros siguientes.
func _worst_burnt(frames: int) -> float:
	var worst := 0.0
	for i in frames:
		await RenderingServer.frame_post_draw
		worst = maxf(worst, _burnt())
	return worst


func _light() -> void:
	print("== 8. Sin destellos")
	var window := root as Window
	var full := window.size
	EditorInterface.get_selection().clear()
	await wait(6)
	var normal := _burnt()
	window.size.y -= 120
	var worst := await _worst_burnt(10)
	print("  quemado: %.0f %% quieta, %.0f %% al bajar la ventana" % [normal * 100.0, worst * 100.0])
	check(normal < 0.3 and worst < normal + 0.1, "cambiar el alto de la vista 3D no la quema")
	var scroll: ScrollContainer = panel.find_children("*", "ScrollContainer", true, false)[0]
	var view_size := holder.size
	var buttons_size := scroll.size
	EditorInterface.get_selection().add_node(blocks().get_child(0))
	worst = await _worst_burnt(10)
	check(field("Ancho") != null and holder.size == view_size and scroll.size == buttons_size, "al seleccionar una pieza aparecen las medidas, sin correr los botones ni la vista")
	check(worst < normal + 0.1, "ni quemarla (%.0f %%)" % (worst * 100.0))
	worst = 0.0
	for i in 8:
		window.size.x -= 20
		worst = maxf(worst, await _worst_burnt(2))
	print("  quemado: %.0f %% al achicar la vista de %.0f a %.0f px" % [worst * 100.0, view_size.x, holder.size.x])
	check(holder.size.x < view_size.x and worst < normal + 0.1, "ni cambiar el ancho")
	check((scene().get_node("WorldEnvironment") as WorldEnvironment).camera_attributes.auto_exposure_enabled, "y el nivel sigue con su exposición automática")
	window.size = full
	await wait(10)


func _goals() -> void:
	print("== 9. Objetivos y peligros")
	var block := blocks().get_child(0) as Block
	# Donde se probó la zona de juego: lejos del riel
	var at := block.global_position + Vector3(5, -block.size.y * 0.5, 3)
	var scroll: ScrollContainer = panel.find_children("*", "ScrollContainer", true, false)[0]
	var column := scroll.get_child(0) as Control
	print("  botones: %.0f px de alto, %.0f a la vista" % [column.size.y, scroll.size.y])
	check(column.size.y <= scroll.size.y or scroll.get_v_scroll_bar().is_visible_in_tree(), "el panel entra en su alto o se desplaza")
	var pieces := blocks().get_child_count()
	var kinds: Array = PiecesPanel.GOALS + PiecesPanel.DANGERS
	for kind: Array in kinds:
		await pick(kind[0])
		var reached := scroll.get_global_rect().encloses(button(kind[0]).get_global_rect())
		if kind[0] == "Francotirador":
			await move_mouse(to_screen(at))
			await shot("panel12")
		await click(at)
		var piece := last()
		var placed: bool = piece != null and piece.scene_file_path == kind[1] and piece.owner == scene()
		check(reached and placed and EditorInterface.get_selection().get_selected_nodes() == [piece], "%s: se llega al botón y un clic la pone en Blocks, seleccionada" % kind[0])
		if not placed:
			continue
		check(on_floor(piece), "apoyada en el piso (y=%.2f)" % piece.global_position.y)
		var expected: Array = GOAL_MEASURES.get(kind[0], [])
		var named := panel._selected.text == String(piece.name)
		if expected.is_empty():
			check(PieceShape.is_fixed(piece) and named and shown_measures().is_empty(), "fija, sin medidas (%s)" % [shown_measures()])
		else:
			check(not PieceShape.is_fixed(piece) and named and shown_measures() == expected, "con sus medidas: %s" % ", ".join(PackedStringArray(shown_measures())))
		var shown: String = await warning(piece)
		check(shown == "", "sin avisos en el árbol" + (" (%s)" % shown if shown else ""))
		var markers := piece.find_children("*", "Marker3D")
		if not markers.is_empty():
			var row: TreeItem = await tree_item(markers[0])
			check(scene().is_editable_instance(piece) and row != null, "con los hijos editables: %s está en el árbol" % markers[0].name)
		if piece is AreaRect:
			await stretch(piece as AreaRect)
			await undo_once()
			await undo_once()
		await undo_once()
		check(not piece.is_inside_tree() and blocks().get_child_count() == pieces, "Ctrl+Z la saca")

	# Una de cada, para guardarlas. Cada una en su lugar, detrás del bloque y lo bastante lejos para que
	# desde la cámara no queden tapadas por él ni por el riel
	var center := Vector3(block.global_position.x, 0.0, block.global_position.z)
	var spots := {
		"Memoria SD": Vector3(-8, 0, -11), "Escombros SD": Vector3(-4, 0, -11), "Cuerpo": Vector3(0, 0, -11),
		"Blanco": Vector3(4, 0, -11), "Compuerta": Vector3(8, 0, -11),
		"Cámara": Vector3(-8, 0, -17), "Dron bomba": Vector3(-4, 0, -17), "Dron bebé": Vector3(0, 0, -17),
		"Civil": Vector3(8, 0, -16), "Salida": Vector3(4, 0, -19), "Francotirador": Vector3(0, 0, -27),
	}
	var floating := []
	for kind: Array in kinds:
		await pick(kind[0])
		await click(center + (spots[kind[0]] as Vector3))
		var piece := last()
		if piece and piece.scene_file_path == kind[1] and not piece in kept.values():
			kept[kind[0]] = piece
			if not on_floor(piece):
				floating.append("%s en %s" % [kind[0], piece.global_position])
	check(kept.size() == kinds.size() and floating.is_empty(), "se ponen todas juntas, cada una apoyada en el piso (%d de %d) %s" % [kept.size(), kinds.size(), floating])
	if kept.size() < kinds.size():
		return
	for zone: String in ["Salida", "Francotirador"]:
		await select(kept[zone])
		field("Ancho").value = 7.0
		await wait(4)
	# Lo mismo que hace el editor al soltar la herramienta de mover
	var nest := kept["Francotirador"].get_node("Nest") as Marker3D
	await select(nest)
	nest_at = nest.position + Vector3(4, 3, 2)
	var undo := get_undo_redo()
	undo.create_action("Mover", UndoRedo.MERGE_DISABLE, nest)
	undo.add_do_property(nest, &"position", nest_at)
	undo.add_undo_property(nest, &"position", nest.position)
	undo.commit_action()
	await wait(6)
	check(nest.position == nest_at and nest_at in (kept["Francotirador"] as AreaRect).editor_lines(), "el nido se mueve, y las líneas a las esquinas salen de él")
	await shot("panel13")
	await select(kept["Cámara"])
	await shot("panel14")
	EditorInterface.get_selection().clear()


## Lo que la escena guardada dice de cada nodo: su ruta desde la raíz → los nombres de las
## propiedades que guarda, en orden alfabético.
func saved_nodes(text: String) -> Dictionary:
	var nodes := {}
	for section in text.split("\n["):
		if not section.begins_with("node "):
			continue
		var lines := section.split("\n")
		var node_name := lines[0].get_slice("name=\"", 1).get_slice("\"", 0)
		var parent := lines[0].get_slice("parent=\"", 1).get_slice("\"", 0) if "parent=\"" in lines[0] else ""
		var keys := PackedStringArray()
		for line in lines.slice(1):
			if " = " in line and line[0] != " " and line[0] != "\t":
				keys.append(line.get_slice(" = ", 0))
		keys.sort()
		nodes[node_name if parent in ["", "."] else parent + "/" + node_name] = Array(keys)
	return nodes


func _save() -> void:
	print("== 10. Guardar")
	check(EditorInterface.save_scene() == OK, "guarda")
	await wait(10)
	var saved := FileAccess.get_file_as_string(SCENE)
	check(not "CSGPolygon3D" in saved and not "ShaderMaterial" in saved and not "Marker3D" in saved.get_slice("[node", 99), "sin nada de lo que se arma solo")
	var copy := (ResourceLoader.load(SCENE, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var rail: GrindRail = null
	for node in copy.get_node("Blocks").get_children():
		rail = node as GrindRail if node is GrindRail else rail
	check(rail != null and is_equal_approx((rail.get_node("End") as Marker3D).position.y, 1.5), "y el largo del riel queda guardado")
	if kept.size() == PiecesPanel.GOALS.size() + PiecesPanel.DANGERS.size():
		# De los objetivos y peligros, solo dónde están y lo que se les cambió
		var nodes := saved_nodes(saved)
		var sniper := String(scene().get_path_to(kept["Francotirador"]))
		for kind: String in kept:
			var path := String(scene().get_path_to(kept[kind]))
			var expected := ["size", "transform"] if kept[kind] is AreaRect else ["transform"]
			var keys: Array = nodes.get(path, ["(no está)"])
			var inner := nodes.keys().filter(func(other: String) -> bool:
					return other.begins_with(path + "/") and other != sniper + "/Nest")
			var editable := ("[editable path=\"%s\"]" % path) in saved
			check(keys == expected and inner.is_empty() and editable == (kind in ["Francotirador", "Cámara"]),
					"%s guarda %s%s" % [kind, ", ".join(PackedStringArray(keys + inner)), ", con los hijos editables" if editable else ""])
		check(nodes.get(sniper + "/Nest") == ["transform"], "y del nido, solo su lugar (%s)" % [nodes.get(sniper + "/Nest")])
		var nest := copy.get_node_or_null(NodePath(sniper + "/Nest")) as Marker3D
		check(nest != null and nest.position.is_equal_approx(nest_at), "que se abre donde se lo dejó (%s)" % (nest.position if nest else Vector3.INF))
	copy.free()
	DirAccess.remove_absolute(SCENE)


func _cube() -> void:
	print("== 11. Cubos y notas")
	await pick("Nuevo…")
	await wait(4)
	var creator := panel.get_node_or_null("NuevoCubo") as ConfirmationDialog
	check(creator != null and creator.visible, "abre el creador de cubos")
	if not creator or not creator.visible:
		return
	creator._name.text = "primer_salto"
	check(creator._validate() == "", "no sobrescribe un cubo existente")
	creator._name.text = "Prueba piezas %d" % Time.get_ticks_usec()
	creator._theme.select(1)
	await shot("cubos_dialogo")
	creator.confirmed.emit()
	await wait(55)
	var cube := scene() as CubeLayout
	check(cube != null and cube.tema == CubeLayout.Tema.CASTILLO, "crea y abre el cubo de castillo")
	if not cube:
		return
	check(cube.is_valid_layout() and not cube.incluir_en_circuito, "meta en su lugar y borrador fuera del circuito")
	check(last() is Block and last().acabado == Block.Finish.PIEDRA, "el piso usa piedra")
	check(not button("Civil").is_visible_in_tree() and button("Probar · F6").is_visible_in_tree(), "herramientas para cubos")
	await look(Vector3(0, 0, -15))
	await pick("Genérico")
	await click(Vector3(1, 0, -15))
	var note := last() as CubeNote
	check(note != null and on_floor(note), "deja un genérico sobre el piso")
	if not note:
		return
	await undo_once()
	check(not note.is_inside_tree(), "deshace la nota")
	history().redo()
	await wait(8)
	note.descripcion = "TODO: poner una palanca\nAbrir la puerta A"
	panel._list_notes()
	var menu := panel._notes.get_popup()
	check(menu.item_count == 1 and "palanca" in menu.get_item_text(0), "lista el texto de la nota")
	menu.index_pressed.emit(0)
	await wait(8)
	check(EditorInterface.get_selection().get_selected_nodes().has(note), "la nota se puede volver a seleccionar")
	await shot("cubos_nota")
	await pick("Agregar SD")
	await click(Vector3(-1, 0, -15))
	check(cube.cards().size() == 1, "agrega una memoria SD")
	check(EditorInterface.save_scene() == OK, "guarda el cubo")
	await wait(10)
	var copy := (ResourceLoader.load(cube.scene_file_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var saved := copy.get_node(cube.get_path_to(note)) as CubeNote
	check(saved.descripcion == note.descripcion and saved.position == note.position, "la nota conserva ubicación y texto multilínea")
	check(saved.get_child_count(true) == 0 and copy.get_child_count(true) == 2, "sin mallas auxiliares en el archivo")
	copy.free()
	EditorInterface.get_selection().clear()
	await wait(10)
