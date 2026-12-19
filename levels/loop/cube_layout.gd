@tool
class_name CubeLayout
extends Node3D
## Escena editable del interior de una sala. El juego agrega el recinto y sus puertas.
## Las guías del editor no se guardan en el archivo.

enum Tema {PISCINA, CASTILLO, GALERIA}
const DIRECTORY := "res://levels/loop/cubos/"
const MAX_CARDS := 31 # Máscara positiva del estado de red en PackedInt32Array.

## Estilo de los muros y del pozo. En cada pieza podés elegir otro acabado.
@export var tema := Tema.PISCINA
## Agrega este cubo al final de la vuelta. Todos los participantes usan las mismas escenas.
@export var incluir_en_circuito := false


static func paths() -> PackedStringArray:
	var result := PackedStringArray()
	for file in ResourceLoader.list_directory(DIRECTORY):
		if file.get_extension() == "tscn":
			result.append(DIRECTORY + file)
	result.sort()
	return result


static func published() -> Array[PackedScene]:
	var result: Array[PackedScene] = []
	for path in paths():
		var packed := load(path) as PackedScene
		if not packed:
			continue
		var layout := packed.instantiate()
		if layout is CubeLayout and layout.incluir_en_circuito and layout.is_valid_layout():
			result.append(packed)
		layout.free()
	return result


func default_finish() -> Block.Finish:
	return [Block.Finish.BALDOSAS, Block.Finish.PIEDRA, Block.Finish.ALFOMBRA][tema]


func cards() -> Array[SdCard]:
	var result: Array[SdCard] = []
	for node in find_children("*", "Node3D", true, false):
		if node is SdCard:
			result.append(node)
	return result


func is_valid_layout() -> bool:
	return get_node_or_null("Meta") is Marker3D and cards().size() <= MAX_CARDS


func _get_configuration_warnings() -> PackedStringArray:
	if not is_valid_layout():
		return PackedStringArray(["El cubo necesita un Marker3D llamado Meta y admite hasta %d memorias SD." % MAX_CARDS])
	return PackedStringArray()


func _ready() -> void:
	if Engine.is_editor_hint():
		_guides()
	elif get_parent() == get_tree().root:
		# F6 desde cualquier cubo, incluso un borrador fuera del circuito.
		if not is_valid_layout():
			push_error(_get_configuration_warnings()[0])
			get_tree().quit(1)
			return
		var net := get_node("/root/BlockNet")
		net.preview_cube = scene_file_path
		get_tree().change_scene_to_file.call_deferred(net.RUN)


func _guides() -> void:
	# Contorno a ras del suelo para poder construir desde arriba sin que el
	# techo o los muros intercepten el mouse.
	var guide := BlockKit.new()
	add_child(guide, false, INTERNAL_MODE_BACK)
	for side in [-1, 1]:
		guide.stripe(Vector3(side * 16.0, 0.03, -24), Vector3(0.08, 0.06, BlockKit.LENGTH), BlockKit.MINT)
	for z: float in [0.0, -BlockKit.LENGTH]:
		var entry := z == 0.0
		var color := BlockKit.MINT if entry else BlockKit.GOLD
		guide.stripe(Vector3(0, 0.03, z), Vector3(32, 0.06, 0.08), color)
		guide.stripe(Vector3(0, 5, z), Vector3(7.1, 0.1, 0.1), color)
		for side in [-1, 1]:
			guide.stripe(Vector3(side * 3.5, 2.5, z), Vector3(0.1, 5, 0.1), color)
		guide.sign_at(Vector3(0, 5.8, z), "ENTRADA" if entry else "SALIDA", color, 0.72, true)
	guide.sign_at(Vector3(0, 1, -3), "A · INICIO", BlockKit.MINT, 0.44, true)
	var goal := get_node_or_null("Meta") as Marker3D
	if goal:
		var flag := BlockKit.new()
		goal.add_child(flag, false, INTERNAL_MODE_BACK)
		flag.ring(Vector3.UP * 0.08, 2, BlockKit.GOLD, true)
		flag.sign_at(Vector3.UP * 1.6, "B · META", BlockKit.GOLD, 0.55, true)
