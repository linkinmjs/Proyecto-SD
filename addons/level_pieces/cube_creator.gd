@tool
extends ConfirmationDialog
## Guarda una escena independiente que se puede editar con las herramientas de Piezas.

const BLOCK := preload("res://levels/blocks/block.tscn")

var _name := LineEdit.new()
var _layout := OptionButton.new()
var _theme := OptionButton.new()
var _hint := Label.new()


func _ready() -> void:
	title = "Nuevo cubo"
	ok_button_text = "Crear y abrir"
	cancel_button_text = "Cancelar"
	dialog_hide_on_ok = false
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 410 * EditorInterface.get_editor_scale()
	column.add_theme_constant_override(&"separation", 8)
	add_child(column)
	_name.placeholder_text = "Ej. 02 Patio de saltos"
	_name.max_length = 44
	_field(column, "Nombre", _name)
	for option in ["Piso completo", "Islas con saltos", "Sólo entrada y salida"]:
		_layout.add_item(option)
	_field(column, "Punto de partida", _layout)
	for option in ["Piscina", "Castillo", "Galería"]:
		_theme.add_item(option)
	_field(column, "Ambiente", _theme)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.y = 58 * EditorInterface.get_editor_scale()
	column.add_child(_hint)
	_name.text_changed.connect(func(_text: String) -> void: _validate())
	_name.text_submitted.connect(func(_text: String) -> void: _create())
	confirmed.connect(_create)


func _field(column: Control, caption: String, field: Control) -> void:
	var label := Label.new()
	label.text = caption
	label.theme_type_variation = &"HeaderSmall"
	column.add_child(label)
	column.add_child(field)


func open() -> void:
	_name.clear()
	_validate()
	popup_centered()
	_name.grab_focus.call_deferred()


func _validate() -> String:
	var slug := _name.text.strip_edges().to_snake_case()
	var path := CubeLayout.DIRECTORY + slug + ".tscn"
	get_ok_button().disabled = true
	_hint.modulate = Color.WHITE
	if slug.is_empty():
		_hint.text = "Se crea como borrador de 32 × 48 m. Activá Incluir en circuito en Ajustes cuando esté listo."
		return ""
	if not slug.is_valid_filename() or "." in slug:
		_hint.text = "Usá un nombre sin puntos, barras ni caracteres reservados."
		return ""
	if FileAccess.file_exists(path):
		_hint.text = "Ese cubo ya existe. Elegí otro nombre."
		return ""
	_hint.text = path
	_hint.modulate = BlockKit.MINT
	get_ok_button().disabled = false
	return path


func _create() -> void:
	var path := _validate()
	if path.is_empty():
		return
	var cube := CubeLayout.new()
	cube.name = "Cubo"
	cube.tema = _theme.selected as CubeLayout.Tema
	var blocks := Node3D.new()
	blocks.name = "Blocks"
	cube.add_child(blocks)
	blocks.owner = cube
	if _layout.selected == 0:
		_floor(cube, "Piso", Vector3(0, -0.5, -24), Vector3(32, 1, 48))
	else:
		_floor(cube, "Inicio", Vector3(0, -0.5, -5), Vector3(32, 1, 10))
		_floor(cube, "Llegada", Vector3(0, -0.5, -43), Vector3(32, 1, 10))
		if _layout.selected == 1:
			for i in 3:
				_floor(cube, "Isla%d" % (i + 1), Vector3(-2 if i != 1 else 2, 0, -15 - 9 * i), Vector3(10, 1, 7))
	var goal := Marker3D.new()
	goal.name = "Meta"
	goal.position = Vector3(0, 0, -44)
	cube.add_child(goal)
	goal.owner = cube
	var packed := PackedScene.new()
	var err := packed.pack(cube)
	cube.free()
	if err == OK:
		err = ResourceSaver.save(packed, path)
	if err != OK:
		_hint.text = "No se pudo crear el archivo. " + error_string(err)
		return
	hide()
	EditorInterface.get_resource_filesystem().scan()
	EditorInterface.open_scene_from_path(path)


func _floor(cube: CubeLayout, title_text: String, at: Vector3, dimensions: Vector3) -> void:
	var floor_piece := BLOCK.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Block
	floor_piece.name = title_text
	floor_piece.size = dimensions
	floor_piece.position = at
	floor_piece.acabado = cube.default_finish()
	cube.get_node("Blocks").add_child(floor_piece)
	floor_piece.owner = cube
