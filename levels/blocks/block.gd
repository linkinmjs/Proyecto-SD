@tool
class_name Block
extends CSGBox3D
## Caja para bocetar niveles: ya trae la grilla y la colisión con el jugador, el dron y la
## patineta, y cada cara y cada borde de arriba se marca por separado.
##
## Se estira con los puntos rojos del editor, que cambian `size`. Con el panel de piezas
## (addons/level_pieces) también sirve la herramienta de escala: la pasa a `size` al soltar.
## Los colores muestran las marcas: rojo = wallride, violeta = transición, franja turquesa =
## borde con grind y slide. Para abrirle un hueco (puerta, ventana) se le agrega otro Block como
## hijo, con `operation` en Subtraction; si es un Tube, el hueco es redondo.
##
## "Derecha", "atrás" y demás son mirando la pieza de frente, como en la vista frontal del editor:
## derecha = +X, izquierda = -X, atrás = -Z, frente = +Z.
##
## Ramp, QuarterPipe, Tube y Arch son un Block recortado (`_outline` y `_cut_profiles`).

## Los colores para las caras sin marcar. Rojo, violeta y turquesa quedan para las marcas.
enum GridColor {LIGHT, GREY, DARK, BLUE, GREEN, LIME, ORANGE, YELLOW}
enum Side {RIGHT, LEFT, BACK, FRONT}
## Arriba y abajo: no se marcan
const NO_SIDE := -1

const SHADER := preload("res://levels/blocks/block.gdshader")
const RAIL_SCENE := preload("res://levels/props/grind_rail/grind_rail.tscn")
const GRIDS: Dictionary[GridColor, Texture2D] = {
	GridColor.LIGHT: preload("res://assets/textures/greybox_light_grid.png"),
	GridColor.GREY: preload("res://assets/textures/greybox_grey_grid.png"),
	GridColor.DARK: preload("res://assets/textures/greybox_dark_grid.png"),
	GridColor.BLUE: preload("res://assets/textures/greybox_blue_grid.png"),
	GridColor.GREEN: preload("res://assets/textures/greybox_green_grid.png"),
	GridColor.LIME: preload("res://assets/textures/greybox_lime_grid.png"),
	GridColor.ORANGE: preload("res://assets/textures/greybox_orange_grid.png"),
	GridColor.YELLOW: preload("res://assets/textures/greybox_yellow_grid.png"),
}
const WALLRIDE_GRID := preload("res://assets/textures/greybox_red_grid.png")
const VERT_GRID := preload("res://assets/textures/greybox_purple_grid.png")
const EDGE_GRID := preload("res://assets/textures/greybox_teal_grid.png")
enum Finish {GRILLA, BALDOSAS, PIEDRA, ALFOMBRA, MADERA, METAL, AJEDREZ}
const FINISHES := [null, BlockKit.TILE, BlockKit.FLOOR, BlockKit.CARPET, BlockKit.WOOD, BlockKit.METAL, BlockKit.TILES]

## Una cara mira hacia un lado si su normal está a menos de 45° de ese lado
const SIDE_COS := 0.7071
## Cuánto sobresale el recorte de la caja, para que no queden caras pegadas
const CUT_MARGIN := 0.5
## Cuánto más adentro que una arista o una cara de la caja pasa un corte que termina justo ahí (m).
## Exacto, el redondeo deja triángulos de altura casi nula, y la física empuja al que los pisa hasta
## la otra punta del triángulo: al pie de una rampa, un salto de más de un metro al costado.
const EDGE_INSET := 0.001
## Dónde quedan los polígonos de los recortes según el eje por el que se extruyen (`_cut_axis`):
## las dos primeras columnas son los ejes x e y del polígono en la pieza y la tercera, el eje de la
## extrusión. Por X, x = Z e y = Y (de perfil); por Y, x = X e y = Z; por Z, x = X e y = Y.
const CUT_PLANES: Array[Basis] = [
	Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT),
	Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN),
	Basis.IDENTITY,
]
## Lo que maneja este script: no se muestra en el inspector ni se guarda en la escena
const OWN_PROPERTIES: Array[StringName] = [&"material", &"use_collision", &"collision_layer", &"collision_mask"]

## Color de las caras sin marcar
@export var color := GridColor.LIGHT:
	set(value):
		color = value
		_refresh()

## Las caras y los bordes de skate conservan sus marcas con cualquier acabado.
@export var acabado := Finish.GRILLA:
	set(value):
		acabado = value
		_refresh()

@export_group("Caras", "face_")
## Cara derecha (+X)
@export var face_right := Surface.Type.PLAIN:
	set(value):
		face_right = value
		_refresh()
## Cara izquierda (-X)
@export var face_left := Surface.Type.PLAIN:
	set(value):
		face_left = value
		_refresh()
## Cara de atrás (-Z)
@export var face_back := Surface.Type.PLAIN:
	set(value):
		face_back = value
		_refresh()
## Cara de frente (+Z). En una rampa es la pendiente.
@export var face_front := Surface.Type.PLAIN:
	set(value):
		face_front = value
		_refresh()

@export_group("Bordes con grind y slide", "edge_")
## Borde de arriba a la derecha (+X)
@export var edge_right := false:
	set(value):
		edge_right = value
		_refresh()
## Borde de arriba a la izquierda (-X)
@export var edge_left := false:
	set(value):
		edge_left = value
		_refresh()
## Borde de arriba atrás (-Z)
@export var edge_back := false:
	set(value):
		edge_back = value
		_refresh()
## Borde de arriba al frente (+Z). En un quarter pipe es el coping.
@export var edge_front := false:
	set(value):
		edge_front = value
		_refresh()

var _own_material: ShaderMaterial = null
var _cuts: Array[CSGPolygon3D] = []
var _rails: Array[GrindRail] = []
## Los avisos se revisan al cuadro siguiente: hasta que no arma la malla, Godot avisa que está vacía
var _stale_warnings := false
# Con qué se armó la última vez, para notar los cambios que hace el editor
var _built_size := Vector3.ZERO
var _built_scale := Vector3.ONE
var _built_parent: Node = null


func _ready() -> void:
	set_process(Engine.is_editor_hint())
	_refresh()


func _process(_delta: float) -> void:
	if _stale_warnings:
		_stale_warnings = false
		update_configuration_warnings()
	# Solo en el editor: `size` es de CSGBox3D y no avisa cuando se estira la caja
	if size != _built_size or scale != _built_scale or get_parent() != _built_parent:
		_refresh()


func _validate_property(property: Dictionary) -> void:
	if property.name in OWN_PROPERTIES or property.name in _hidden_properties():
		property.usage = PROPERTY_USAGE_NONE


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not scale.is_equal_approx(Vector3.ONE):
		warnings.append("Tiene escala: la colisión puede fallar. Volvé la escala a 1 y cambiá el tamaño con los puntos rojos, con `size` o desde el panel de piezas.")
	if _is_nested() and (_marked_layers() != 0 or not _marked_edges().is_empty()):
		warnings.append("Dentro de otra pieza solo cuenta la forma: las caras y los bordes se marcan en la de afuera.")
	return warnings


# =========================
# Superficie (ver Surface)
# =========================
## Las capas de la cara que mira hacia `normal` (global).
func surface_layers_at(normal: Vector3) -> int:
	var local := global_basis.orthonormalized().inverse() * normal
	var side := _side_at(local)
	return Layers.TERRAIN | (0 if side == NO_SIDE else Surface.LAYERS[get(face_property(side))])


## El lado al que mira una cara, por su normal en coordenadas de la pieza.
## Es la misma cuenta que hace block.gdshader para pintar: si se toca una, se toca la otra.
func _side_at(n: Vector3) -> int:
	if absf(n.x) > SIDE_COS:
		return Side.RIGHT if n.x > 0.0 else Side.LEFT
	if n.z < -SIDE_COS:
		return Side.BACK
	if n.y < -SIDE_COS:
		return NO_SIDE
	return Side.FRONT if n.z > _front_from() else NO_SIDE


func _marked_layers() -> int:
	return Surface.LAYERS[face_right] | Surface.LAYERS[face_left] \
			| Surface.LAYERS[face_back] | Surface.LAYERS[face_front]


func _marked_edges() -> Array[Side]:
	var edges: Array[Side] = []
	for side: Side in Side.values():
		if can_mark(edge_property(side)) and get(edge_property(side)):
			edges.append(side)
	return edges


# =========================
# Para marcar desde el panel del editor
# =========================
static func face_property(side: int) -> StringName:
	return [&"face_right", &"face_left", &"face_back", &"face_front"][side]


static func edge_property(side: int) -> StringName:
	return [&"edge_right", &"edge_left", &"edge_back", &"edge_front"][side]


## Si esa marca existe en esta pieza.
func can_mark(property: StringName) -> bool:
	return not property in _hidden_properties()


## La cara que mira hacia `normal` (global), o NO_SIDE si no se puede marcar.
func face_at(normal: Vector3) -> int:
	var side := _side_at(global_basis.orthonormalized().inverse() * normal)
	return side if side != NO_SIDE and can_mark(face_property(side)) else NO_SIDE


## El borde marcable más cercano a `point` (global), o NO_SIDE si la pieza no tiene.
func edge_at(point: Vector3) -> int:
	var local := to_local(point)
	var nearest := NO_SIDE
	var nearest_distance := INF
	for side: Side in Side.values():
		if not can_mark(edge_property(side)):
			continue
		var line := _edge_line(side)
		var distance := local.distance_to(Geometry3D.get_closest_point_to_segment(local, line[0], line[1]))
		if distance < nearest_distance:
			nearest = side
			nearest_distance = distance
	return nearest


## Resalta una cara o un borde con `tint`, o nada con NO_SIDE. Solo cambia el dibujo.
func highlight(face: int, edge: int, tint := Color.WHITE) -> void:
	var paint := _block_material() as ShaderMaterial
	if paint == null:
		return
	paint.set_shader_parameter(&"hover_face", face)
	paint.set_shader_parameter(&"hover_edge", edge != NO_SIDE)
	paint.set_shader_parameter(&"hover_color", tint)
	if edge != NO_SIDE:
		var line := _edge_line(edge as Side)
		paint.set_shader_parameter(&"hover_from", line[0])
		paint.set_shader_parameter(&"hover_to", line[1])


# =========================
# Lo que cambia cada pieza
# =========================
## Las propiedades que no tienen sentido en esta pieza.
func _hidden_properties() -> Array[StringName]:
	return []


## El eje por el que se extruyen el contorno y los recortes, de lado a lado de la caja.
func _cut_axis() -> int:
	return Vector3.AXIS_X


## El contorno de la pieza en el plano de los recortes (ver CUT_PLANES): se le saca a la caja todo
## lo que quede afuera. Vacío = la caja entera.
func _outline() -> PackedVector2Array:
	return PackedVector2Array()


## Lo que se le saca a la caja, en el plano de los recortes (ver CUT_PLANES).
func _cut_profiles() -> Array[PackedVector2Array]:
	return []


## Desde qué Z de la normal una cara cuenta como la de frente.
func _front_from() -> float:
	return SIDE_COS


## Los extremos de un borde, en coordenadas de la pieza.
func _edge_line(side: Side) -> PackedVector3Array:
	var h := size * 0.5
	match side:
		Side.RIGHT:
			return [Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)]
		Side.LEFT:
			return [Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z)]
		Side.BACK:
			return [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z)]
		_:
			return [Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z)]


# =========================
# Construcción
# =========================
func _refresh() -> void:
	if not is_node_ready():
		return
	_built_size = size
	_built_scale = scale
	_built_parent = get_parent()

	use_collision = true
	collision_layer = Layers.TERRAIN | _marked_layers()
	collision_mask = 0
	material = _block_material()
	_update_cuts()
	if not _is_nested() and material == _own_material:
		_paint()
	if not Engine.is_editor_hint():
		_build_rails()
	_stale_warnings = true


## Dentro de otra pieza CSG la malla y la colisión son de la de afuera.
func _is_nested() -> bool:
	return get_parent() is CSGShape3D


func _block_material() -> Material:
	var outer := get_parent() as Block
	if outer:
		return outer._block_material()
	if _own_material == null:
		_own_material = ShaderMaterial.new()
		_own_material.shader = SHADER
		_own_material.set_shader_parameter(&"wallride_grid", WALLRIDE_GRID)
		_own_material.set_shader_parameter(&"vert_grid", VERT_GRID)
		_own_material.set_shader_parameter(&"edge_grid", EDGE_GRID)
	return _own_material


func _paint() -> void:
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	for side in _marked_edges():
		var line := _edge_line(side)
		from.append(line[0])
		to.append(line[1])
	_own_material.set_shader_parameter(&"plain_grid", GRIDS[color] if acabado == Finish.GRILLA else FINISHES[acabado])
	_own_material.set_shader_parameter(&"plain_scale", 1.0 if acabado == Finish.GRILLA else 1.0 / 3.0)
	_own_material.set_shader_parameter(&"faces", Vector4i(face_right, face_left, face_back, face_front))
	_own_material.set_shader_parameter(&"front_from", _front_from())
	_own_material.set_shader_parameter(&"edge_count", from.size())
	from.resize(Side.size())
	to.resize(Side.size())
	_own_material.set_shader_parameter(&"edge_from", from)
	_own_material.set_shader_parameter(&"edge_to", to)


## El contorno es una intersección y cada recorte, una resta. Los nodos se reusan: estirar la pieza
## no los multiplica.
func _update_cuts() -> void:
	var outline := _outline()
	var shapes: Array[PackedVector2Array] = []
	if not outline.is_empty():
		shapes.append(outline)
	shapes.append_array(_cut_profiles())
	while _cuts.size() > shapes.size():
		_cuts.pop_back().free()
	while _cuts.size() < shapes.size():
		var cut := CSGPolygon3D.new()
		cut.smooth_faces = true
		# Antes que los hijos: lo que se le agregue anidado no se recorta con la pieza
		add_child(cut, false, Node.INTERNAL_MODE_FRONT)
		_cuts.append(cut)
	var plane := CUT_PLANES[_cut_axis()]
	var depth: float = size[_cut_axis()] + 2.0 * CUT_MARGIN
	for i in shapes.size():
		var cut := _cuts[i]
		var keep := i == 0 and not outline.is_empty()
		cut.operation = CSGShape3D.OPERATION_INTERSECTION if keep else CSGShape3D.OPERATION_SUBTRACTION
		cut.material = _block_material()
		cut.polygon = shapes[i]
		cut.depth = depth
		# CSGPolygon3D extruye hacia su -Z: arranca en una punta y llega a la otra
		cut.transform = Transform3D(plane, plane.z * depth * 0.5)


## Cada borde marcado es un GrindRail sin dibujo propio. Solo en el juego: en el editor alcanza
## con la franja turquesa.
func _build_rails() -> void:
	for rail in _rails:
		rail.queue_free()
	_rails.clear()
	if _is_nested():
		return
	for side in _marked_edges():
		var line := _edge_line(side)
		var rail := RAIL_SCENE.instantiate() as GrindRail
		rail.name = "Edge" + (Side.find_key(side) as String).capitalize()
		rail.auto_visual = false
		(rail.get_node("Start") as Marker3D).position = line[0]
		(rail.get_node("End") as Marker3D).position = line[1]
		add_child(rail, false, Node.INTERNAL_MODE_BACK)
		_rails.append(rail)
