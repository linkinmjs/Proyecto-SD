@tool
extends PanelContainer
## Herramientas de construcción y medidas de la selección. Al abrir un cubo
## muestra los objetivos y comentarios del circuito.

## Cambió la herramienta. `data`: la escena de la pieza en ADD, la de la forma del hueco en HOLE, el
## Surface.Type en FACE.
signal tool_changed(tool: Tool, data: Variant)
signal measure_changed(index: int, value: float)
signal create_cube
signal play_cube
signal edit_cube
signal select_item(path: NodePath)

enum Tool {NONE, ADD, HOLE, FACE, EDGE}

const PIECES: Array[Array] = [
	["Bloque", "res://levels/blocks/block.tscn"],
	["Rampa", "res://levels/blocks/ramp.tscn"],
	["Quarter pipe", "res://levels/blocks/quarter_pipe.tscn"],
	["Half-pipe", "res://levels/blocks/half_pipe.tscn"],
	["Riel", "res://levels/props/grind_rail/grind_rail.tscn"],
	["Poste", "res://levels/blocks/post.tscn", "Un cilindro. En Medidas se cambia el diámetro"],
	["Tubo", "res://levels/blocks/tube.tscn", "Acostado y hueco. El espesor va en Medidas"],
	["Anillo", "res://levels/blocks/ring.tscn", "Una pared redonda con un hueco redondo"],
	["Puente", "res://levels/blocks/arch.tscn", "Un arco que se cruza por arriba o por abajo"],
]
## Recetas de Urban Asset Factory. Las mismas escenas se pueden instanciar a mano.
const URBAN: Array[Array] = [
	["Vivienda", "res://levels/urban/housing.tscn", "Edificio con locales, ventanas y medianeras. Cambiá Variation y Destruction para variar el derrumbe."],
	["Casco viejo", "res://levels/urban/quarter.tscn", "Portones, celosías, azoteas y plantas con la fachada arrancada. Ajustá Destruction y Variation."],
	["Pasaje", "res://levels/urban/passage.tscn", "Deja libre un paso a nivel del piso. Opening controla la luz libre."],
	["Ventana", "res://levels/urban/screen.tscn", "Muro con abertura para el dron. Ajustá Opening para encuadrar el vuelo."],
	["Parada", "res://levels/urban/shelter.tscn", "Marquesina, banco y panel para cubrirse."],
	["Banco", "res://levels/urban/ledge.tscn", "Canto delantero con grind. También sirve de barrera."],
	["Subida", "res://levels/urban/bank.tscn", "Acceso desde +Z. Se puede activar el grind en el labio."],
	["Farol", "res://levels/urban/light.tscn", "Luminaria con color configurable."],
	["Arco", "res://levels/urban/goal.tscn", "De cancha. Pasá por debajo con la tabla o el dron."],
]
## Lo que se le puede sacar a una pieza: [nombre, escena de la forma, ayuda]
const HOLES: Array[Array] = [
	["Hueco", "res://levels/blocks/block.tscn", "Puerta, ventana o paso para el dron. En el piso, un pozo"],
	["Hueco redondo", "res://levels/blocks/post.tscn", "Un ojo de buey, o un pozo redondo en el piso"],
]
## Capas que se apoyan sobre el piso, donde no se patina: [nombre, escena, ayuda]
const GROUNDS: Array[Array] = [
	["Agua", "res://levels/blocks/water.tscn", "Se cruza a pie, más lento. Frena la patineta"],
	["Pasto", "res://levels/blocks/grass.tscn", "Se cruza a pie. Frena la patineta"],
	["Escombros", "res://levels/blocks/rubble.tscn", "Se cruzan a pie, despacio. Clavan la patineta"],
]
## Hasta dónde puede ir el jugador: [nombre, escena, ayuda]
const LIMITS: Array[Array] = [
	["Zona", "res://levels/blocks/zone.tscn", "El que sale tiene unos segundos para volver"],
	["Pozo", "res://levels/blocks/pit.tscn", "El que lo toca vuelve a empezar"],
]
## Lo que hay que conseguir y lo que se acciona: [nombre, escena, ayuda]
const GOALS: Array[Array] = [
	["Memoria SD", "res://levels/props/sd_card/sd_card.tscn", "Se agarra con E. Para que cuente, el nivel lleva un nodo Mission"],
	["Salida", "res://levels/blocks/extraction.tscn", "Por dónde se extrae: quedarse adentro con al menos una memoria"],
	["Escombros SD", "res://levels/props/search_spot/rubble_spot.tscn", "Se revisan orbitándolos con el dron. `has_card`: si esconden una memoria"],
	["Cuerpo", "res://levels/props/search_spot/body_spot.tscn", "Se revisa orbitándolo con el dron, como los escombros"],
	["Civil", "res://levels/props/civilian/civilian.tscn", "Cuerpo con rostro censurado. Sólo ambientación, sin memoria ni colisión."],
	["Blanco", "res://levels/props/stone_switch/stone_switch.tscn", "Se acciona de una pedrada. En `opens` va lo que abre"],
	["Compuerta", "res://levels/blocks/gate.tscn", "Un bloque que se hunde cuando un Blanco la acciona"],
]
## Lo que mata: [nombre, escena, ayuda]
const DANGERS: Array[Array] = [
	["Francotirador", "res://enemies/sniper_zone.tscn", "La zona que cubre. Tira desde su nodo Nest"],
	["Cámara", "res://enemies/security_camera.tscn", "Si ve al jugador, manda un dron bomba desde su nodo DroneSpawn"],
	["Dron bomba", "res://enemies/bomb_drone.tscn", "Vigila quieto y persigue al que ve"],
	["Dron bebé", "res://enemies/lure_drone.tscn", "Llora para atraer y explota si se le acercan"],
]
const PRESETS: Array[Array] = [
	["Ronda", "res://enemies/presets/patrol.tscn", "Vigila un circuito de puntos locales de Patrol."],
	["Vigía", "res://enemies/presets/watch.tscn", "Cámara fija. Manda un perseguidor con la configuración de Ronda."],
	["Señuelo", "res://enemies/presets/decoy.tscn", "Trampa menos sensible. Cambiá la grabación o dejala vacía."],
	["Cruce", "res://enemies/presets/crossing.tscn", "Da prioridad al dron. Se puede distraer desde una posición segura."],
]
const COLORS: Dictionary[Surface.Type, Color] = {
	Surface.Type.PLAIN: Color("#C2C2C2"),
	Surface.Type.WALLRIDE: Color("#D5002E"),
	Surface.Type.VERT: Color("#930E88"),
}
const EDGE_COLOR := Color("#1FC6CA")
const MAX_MEASURES := 4

const HINTS: Dictionary[Tool, String] = {
	Tool.NONE: "Elegí una pieza o una marca y hacé clic en la vista 3D.",
	Tool.ADD: "Clic para ponerla. Con Shift, seguís poniendo. Esc para soltar.",
	Tool.HOLE: "Clic en una cara para abrirle un hueco de lado a lado. Esc para soltar.",
	Tool.FACE: "Clic en cada cara que quieras marcar. Esc para soltar.",
	Tool.EDGE: "Clic cerca de un borde de arriba. Otro clic lo desmarca. Esc para soltar.",
}

## La grilla a la que se ajustan las piezas nuevas, en metros
var step: float:
	get:
		return _step.value if _step else 0.5

var _tools := ButtonGroup.new()
## Qué hace cada botón: [herramienta, dato]
var _tool_of: Dictionary[BaseButton, Array] = {}
var _hint: Label = null
var _step: SpinBox = null
var _selected: Label = null
var _rows: Array[HBoxContainer] = []
var _campaign := VBoxContainer.new()
var _cube_actions := GridContainer.new()
var _cards := GridContainer.new()
var _notes := MenuButton.new()
var _cubes := MenuButton.new()
var _urban := VBoxContainer.new()
var _cube: CubeLayout


func _init() -> void:
	name = "Piezas"


func _ready() -> void:
	var ui_scale := EditorInterface.get_editor_scale()
	# El ancho no tiene que depender de lo que se muestra: si no, la vista 3D se corre al seleccionar
	# una pieza (ver también _add_row)
	custom_minimum_size.x = 224.0 * ui_scale
	var layout := VBoxContainer.new()
	add_child(layout)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Con el lugar de la barra siempre reservado: aparece según el alto de la ventana
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	_tools.allow_unpress = true

	_add_title(column, "Cubos")
	var library := _add_grid(column)
	_action(library, "Nuevo…", "Crear un cubo de 32 × 48 m", create_cube.emit)
	_menu(library, _cubes, "Abrir", _list_cubes)
	_cubes.get_popup().index_pressed.connect(func(index: int) -> void:
		release_tool()
		EditorInterface.open_scene_from_path(_cubes.get_popup().get_item_metadata(index)))
	_cube_actions.columns = 2
	column.add_child(_cube_actions)
	_action(_cube_actions, "Ajustes", "Elegir ambiente e incluir en el circuito", edit_cube.emit)
	_action(_cube_actions, "Probar · F6", "Guardar y jugar este cubo", play_cube.emit)
	var planning := _add_grid(column)
	_add_tool(planning, "Genérico", Tool.ADD, "res://levels/loop/cube_note.tscn",
			"Dejá una descripción en el Inspector. Con F enfocás la nota.", BlockKit.GOLD)
	_menu(planning, _notes, "Notas", _list_notes)
	_notes.get_popup().index_pressed.connect(func(index: int) -> void:
		release_tool()
		select_item.emit(_notes.get_popup().get_item_metadata(index)))
	_cards.columns = 2
	column.add_child(_cards)
	_add_tool(_cards, "Agregar SD", Tool.ADD, "res://levels/props/sd_card/sd_card.tscn",
			"Recolectá todas las memorias antes de alcanzar B.", BlockKit.MINT)
	_action(_cards, "Meta · B", "Seleccionar la meta para moverla", func() -> void: select_item.emit(^"Meta"))

	_add_title(column, "Agregar")
	var pieces := _add_grid(column)
	for piece in PIECES:
		_add_tool(pieces, piece[0], Tool.ADD, piece[1], piece[2] if piece.size() > 2 else "")
	_step = SpinBox.new()
	_step.min_value = 0.05
	_step.max_value = 10.0
	_step.step = 0.05
	_step.custom_arrow_step = 0.5
	_step.value = 0.5
	_step.suffix = "m"
	_add_row(column, "Grilla", _step).tooltip_text = "A qué se ajusta una pieza nueva"

	column.add_child(_urban)
	_add_title(_urban, "Ciudad")
	var urban := _add_grid(_urban)
	for piece in URBAN:
		_add_tool(urban, piece[0], Tool.ADD, piece[1], piece[2])

	_add_title(column, "Abrir")
	var holes := _add_grid(column)
	for hole in HOLES:
		_add_tool(holes, hole[0], Tool.HOLE, hole[1], hole[2])

	_add_title(column, "Terrenos")
	var grounds := _add_grid(column)
	for ground in GROUNDS:
		_add_tool(grounds, ground[0], Tool.ADD, ground[1], ground[2])

	column.add_child(_campaign)
	_add_title(_campaign, "Límites")
	var limits := _add_grid(_campaign)
	for limit in LIMITS:
		_add_tool(limits, limit[0], Tool.ADD, limit[1], limit[2])

	_add_title(_campaign, "Objetivo")
	var goals := _add_grid(_campaign)
	for goal in GOALS:
		_add_tool(goals, goal[0], Tool.ADD, goal[1], goal[2])

	_add_title(_campaign, "Peligros")
	var dangers := _add_grid(_campaign)
	for danger in DANGERS:
		_add_tool(dangers, danger[0], Tool.ADD, danger[1], danger[2])

	_add_title(_campaign, "Variantes")
	var presets := _add_grid(_campaign)
	for preset in PRESETS:
		_add_tool(presets, preset[0], Tool.ADD, preset[1], preset[2])

	_add_title(column, "Marcar")
	var marks := _add_grid(column)
	_add_tool(marks, "Wallride", Tool.FACE, Surface.Type.WALLRIDE, "Se patina de costado, llegando desde el aire", COLORS[Surface.Type.WALLRIDE])
	_add_tool(marks, "Transición", Tool.FACE, Surface.Type.VERT, "Se patina desde el piso, con gravedad real", COLORS[Surface.Type.VERT])
	_add_tool(marks, "Borde", Tool.EDGE, null, "Grind y slide en un borde de arriba", EDGE_COLOR)
	_add_tool(marks, "Normal", Tool.FACE, Surface.Type.PLAIN, "Le saca la marca a una cara", COLORS[Surface.Type.PLAIN])

	# Afuera de la parte que se desliza: las medidas se usan todo el tiempo. Con el lugar de todas
	# reservado, así los botones no se corren al seleccionar una pieza.
	layout.add_child(HSeparator.new())
	var measures := VBoxContainer.new()
	layout.add_child(measures)
	_add_title(measures, "Medidas")
	_selected = Label.new()
	_selected.clip_text = true
	_selected.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	measures.add_child(_selected)
	for i in MAX_MEASURES:
		var field := SpinBox.new()
		field.min_value = 0.1
		field.max_value = 1000.0
		field.step = 0.01
		field.custom_arrow_step = 0.5
		field.suffix = "m"
		field.value_changed.connect(func(value: float) -> void: measure_changed.emit(i, value))
		# Con varias piezas, el campo muestra la primera: Enter sobre el mismo valor no cambia el
		# campo, pero sí tiene que llegar a las demás
		field.get_line_edit().text_submitted.connect(func(_text: String) -> void: measure_changed.emit(i, field.value))
		_rows.append(_add_row(measures, "", field))
	measures.custom_minimum_size.y = measures.get_combined_minimum_size().y

	# Al pie y con alto fijo: siempre a la vista, y no corre los botones al cambiar
	layout.add_child(HSeparator.new())
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.custom_minimum_size.y = 84.0 * ui_scale
	_hint.modulate.a = 0.7
	_hint.text = HINTS[Tool.NONE]
	layout.add_child(_hint)
	_tools.pressed.connect(_on_tool_pressed)
	show_measures("", [])
	set_scene(EditorInterface.get_edited_scene_root())


func set_scene(root: Node) -> void:
	release_tool()
	_cube = root as CubeLayout
	_campaign.visible = _cube == null
	_urban.visible = _cube == null
	_cube_actions.visible = _cube != null
	_cards.visible = _cube != null
	_notes.visible = _cube != null


func _action(parent: Control, caption: String, tip: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.tooltip_text = tip
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)


func _menu(parent: Control, button: MenuButton, caption: String, populate: Callable) -> void:
	button.text = caption + "  ▾"
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.about_to_popup.connect(populate)
	parent.add_child(button)


func _list_cubes() -> void:
	var popup := _cubes.get_popup()
	popup.clear()
	for path in CubeLayout.paths():
		popup.add_item(path.get_file().get_basename().capitalize())
		popup.set_item_metadata(popup.item_count - 1, path)
	if not popup.item_count:
		popup.add_item("Todavía no hay cubos")
		popup.set_item_disabled(0, true)


func _list_notes() -> void:
	var popup := _notes.get_popup()
	popup.clear()
	if is_instance_valid(_cube):
		for node in _cube.find_children("*", "Marker3D", true, false):
			if node is CubeNote:
				var caption := (node as CubeNote).descripcion.strip_edges().replace("\n", " ")
				popup.add_item("%s · %s" % [node.name, caption.left(54)])
				popup.set_item_metadata(popup.item_count - 1, _cube.get_path_to(node))
				popup.set_item_tooltip(popup.item_count - 1, caption)
	if not popup.item_count:
		popup.add_item("Usá Genérico para dejar una nota")
		popup.set_item_disabled(0, true)


## Suelta la herramienta elegida.
func release_tool() -> void:
	var button := _tools.get_pressed_button()
	if button:
		button.button_pressed = false
		# El grupo solo avisa cuando se aprieta un botón, no cuando se lo suelta desde el código
		_on_tool_pressed(button)


## Muestra las medidas de lo seleccionado: [nombre, valor, mínimo si no es el común] (ver
## piece_shape.gd).
func show_measures(title: String, measures: Array[Array]) -> void:
	_selected.text = title if title else "Seleccioná una pieza"
	_selected.modulate.a = 1.0 if title else 0.5
	for i in _rows.size():
		_rows[i].visible = i < measures.size()
		if i >= measures.size():
			continue
		(_rows[i].get_child(0) as Label).text = measures[i][0]
		var field := _rows[i].get_child(1) as SpinBox
		field.set_block_signals(true)
		field.min_value = measures[i][2] if measures[i].size() > 2 else 0.1
		field.set_block_signals(false)
		# Mientras se está escribiendo un valor no se pisa
		if not field.get_line_edit().has_focus() or not is_equal_approx(field.value, snappedf(measures[i][1], field.step)):
			if not field.get_line_edit().is_editing():
				field.set_value_no_signal(measures[i][1])


func _on_tool_pressed(button: BaseButton) -> void:
	var tool: Tool = _tool_of[button][0] if button.button_pressed else Tool.NONE
	_hint.text = HINTS[tool]
	tool_changed.emit(tool, _tool_of[button][1])


# =========================
# Armado
# =========================
func _add_title(parent: Control, text: String) -> void:
	var title := Label.new()
	title.text = text
	title.theme_type_variation = &"HeaderSmall"
	parent.add_child(title)


func _add_grid(parent: Control) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	parent.add_child(grid)
	return grid


func _add_tool(parent: Control, text: String, tool: Tool, data: Variant, tooltip := "", color := Color.TRANSPARENT) -> void:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.toggle_mode = true
	button.button_group = _tools
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tool_of[button] = [tool, data]
	if color.a > 0.0:
		var side := int(12 * EditorInterface.get_editor_scale())
		var swatch := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
		swatch.fill(color)
		button.icon = ImageTexture.create_from_image(swatch)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# El tema del editor tiñe los íconos de los botones apretados
		for state: String in ["icon_pressed_color", "icon_hover_color", "icon_hover_pressed_color"]:
			button.add_theme_color_override(state, Color.WHITE)
	parent.add_child(button)


func _add_row(parent: Control, text: String, field: SpinBox) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(field)
	parent.add_child(row)
	return row
