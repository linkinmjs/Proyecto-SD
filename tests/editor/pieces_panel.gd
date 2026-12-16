@tool
# Panel de piezas del editor: crear, abrir huecos y marcar con clics en la vista 3D, cambiar
# medidas, escalar con la herramienta de Godot, deshacer y guardar.
# Correr con: tests/run_editor.sh tests/editor/pieces_panel.gd (ver tests/README.md)
extends EditorPlugin

const SCENE := "res://levels/_editor_test.tscn"
const TEMPLATE := "res://levels/template/level_template.tscn"
const PiecesPanel := preload("res://addons/level_pieces/pieces_panel.gd")

var fails := 0
var root: Viewport = null
var holder: Control = null
var camera: Camera3D = null
var panel: PiecesPanel = null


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
	await _light()
	await _save()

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
			["Agua", "GroundPatch"], ["Pasto", "GroundPatch"], ["Escombros", "GroundPatch"]]:
		await pick(kind[0])
		await click(at)
		var piece := last()
		check(piece != block and String((piece.get_script() as Script).get_global_name()) == kind[1], "%s" % kind[0])
		check(holder.size == view_size, "sin cambiar el tamaño de la vista 3D")
		await undo_once()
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
	print("== 6. Sin destellos")
	var window := root as Window
	var full := window.size
	var normal := _burnt()
	# La altura justa para que el panel entre entero sin las medidas y con ellas necesite su barra
	var scroll: ScrollContainer = panel.find_children("*", "ScrollContainer", true, false)[0]
	var column := scroll.get_child(0) as Control
	await select(blocks().get_child(0))
	var height := column.get_combined_minimum_size().y
	EditorInterface.get_selection().clear()
	await wait(6)
	height = (height + column.get_combined_minimum_size().y) * 0.5
	var worst := 0.0
	window.size.y -= int(scroll.size.y - height)
	worst = await _worst_burnt(10)
	print("  quemado: %.0f %% quieta, %.0f %% al bajar la ventana" % [normal * 100.0, worst * 100.0])
	check(normal < 0.3 and worst < normal + 0.1, "cambiar el alto de la vista 3D no la quema")
	var view_size := holder.size
	check(not scroll.get_v_scroll_bar().visible, "el panel entra entero")
	EditorInterface.get_selection().add_node(blocks().get_child(0))
	worst = await _worst_burnt(10)
	check(scroll.get_v_scroll_bar().visible and holder.size == view_size, "con las medidas aparece la barra, sin cambiar el tamaño de la vista")
	check(worst < normal + 0.1, "seleccionar una pieza tampoco la quema (%.0f %%)" % (worst * 100.0))
	worst = 0.0
	for i in 8:
		window.size.x -= 20
		worst = maxf(worst, await _worst_burnt(2))
	print("  quemado: %.0f %% al achicar la vista de %.0f a %.0f px" % [worst * 100.0, view_size.x, holder.size.x])
	check(holder.size.x < view_size.x and worst < normal + 0.1, "ni cambiar el ancho")
	check((scene().get_node("WorldEnvironment") as WorldEnvironment).camera_attributes.auto_exposure_enabled, "y el nivel sigue con su exposición automática")
	window.size = full
	await wait(10)


func _save() -> void:
	print("== 7. Guardar")
	check(EditorInterface.save_scene() == OK, "guarda")
	await wait(10)
	var saved := FileAccess.get_file_as_string(SCENE)
	check(not "CSGPolygon3D" in saved and not "ShaderMaterial" in saved and not "Marker3D" in saved.get_slice("[node", 99), "sin nada de lo que se arma solo")
	var copy := (ResourceLoader.load(SCENE, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var rail: GrindRail = null
	for node in copy.get_node("Blocks").get_children():
		rail = node as GrindRail if node is GrindRail else rail
	check(rail != null and is_equal_approx((rail.get_node("End") as Marker3D).position.y, 1.5), "y el largo del riel queda guardado")
	copy.free()
	DirAccess.remove_absolute(SCENE)
