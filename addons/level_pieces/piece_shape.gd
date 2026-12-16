@tool
extends RefCounted
## Las medidas y la forma de cada tipo de pieza, para el panel.
##
## No modifica nada: los cambios se devuelven como una lista de [objeto, propiedad, valor] y el
## plugin los hace de un modo que se pueda deshacer.

const MIN_MEASURE := 0.1
## Escalar desde el centro exacto da números enormes: la herramienta divide por la distancia a él
const MAX_MEASURE := 1000.0
## Las medidas que salen de escalar se redondean a esto
const ROUNDING := 0.01
## Ancho y alto de un hueco nuevo, y cuánto sobresale de cada lado
const HOLE_SIZE := Vector3(1.5, 2.0, 1.5)
const HOLE_MARGIN := 0.1


static func is_piece(node: Node) -> bool:
	return is_box(node) or node is HalfPipe or node is GrindRail


## Las que son una caja: sus medidas son `size` (Block, sus variantes y los terrenos).
static func is_box(node: Node) -> bool:
	return node is Block or node is GroundPatch


## Si dos piezas tienen las mismas medidas y se pueden cambiar juntas.
static func same_measures(a: Node, b: Node) -> bool:
	return (is_box(a) and is_box(b)) or (a is HalfPipe and b is HalfPipe) or (a is GrindRail and b is GrindRail)


# =========================
# Medidas
# =========================
## Las medidas de la pieza: [nombre, valor en metros]. El orden es el que usa `resize`.
static func measures(piece: Node3D) -> Array[Array]:
	if is_box(piece):
		var size := (piece as CSGBox3D).size
		return [["Ancho", size.x], ["Alto", size.y], ["Largo", size.z]]
	if piece is HalfPipe:
		var pipe := piece as HalfPipe
		return [["Ancho", pipe.width], ["Radio", pipe.radius], ["Fondo plano", pipe.flat_length], ["Plataforma", pipe.deck_length]]
	if piece is GrindRail:
		var from := _marker(piece, "Start").position
		var to := _marker(piece, "End").position
		return [["Largo", (to - from).slide(Vector3.UP).length()], ["Alto al inicio", from.y], ["Alto al final", to.y]]
	return []


## Cambia una medida. Al cambiar el alto, la base queda donde estaba.
static func resize(piece: Node3D, index: int, value: float) -> Array[Array]:
	value = clampf(value, MIN_MEASURE, MAX_MEASURE)
	if is_box(piece):
		var size := (piece as CSGBox3D).size
		var grown := value - size[index]
		size[index] = value
		var changes: Array[Array] = [[piece, &"size", size]]
		if index == Vector3.AXIS_Y:
			changes.append([piece, &"position", piece.position + piece.basis.y.normalized() * grown * 0.5])
		return changes
	if piece is HalfPipe:
		return [[piece, [&"width", &"radius", &"flat_length", &"deck_length"][index], value]]
	var start := _marker(piece, "Start")
	var end := _marker(piece, "End")
	if index == 0:
		var middle := (start.position + end.position) * 0.5
		var along := (end.position - start.position).slide(Vector3.UP).normalized() * value * 0.5
		if along == Vector3.ZERO:
			along = Vector3.FORWARD * value * 0.5
		return [
			[start, &"position", Vector3(middle.x - along.x, start.position.y, middle.z - along.z)],
			[end, &"position", Vector3(middle.x + along.x, end.position.y, middle.z + along.z)],
		]
	var marker := start if index == 1 else end
	return [[marker, &"position", Vector3(marker.position.x, value, marker.position.z)]]


## Pasa la escala del nodo a medidas de la pieza y lo deja en escala 1, con la base donde estaba.
## `before` es la transformación de antes de escalar: de ahí sale el giro, que la escala deforma.
static func absorb_scale(piece: Node3D, before: Transform3D) -> Array[Array]:
	var factor := piece.basis.get_scale().abs().min(Vector3.ONE * MAX_MEASURE)
	var rotation := before.basis.orthonormalized()
	var position := piece.position
	var changes: Array[Array] = []
	if is_box(piece):
		var old := (piece as CSGBox3D).size
		var size := _rounded(old * factor)
		changes.append([piece, &"size", size])
		position += rotation.y * (size.y - old.y) * 0.5
	elif piece is HalfPipe:
		var pipe := piece as HalfPipe
		changes.append([piece, &"width", _rounded_length(pipe.width * factor.z)])
		changes.append([piece, &"radius", _rounded_length(pipe.radius * factor.y)])
		changes.append([piece, &"flat_length", _rounded_length(pipe.flat_length * factor.x)])
		changes.append([piece, &"deck_length", _rounded_length(pipe.deck_length * factor.x)])
	elif piece is GrindRail:
		for marker: Marker3D in [_marker(piece, "Start"), _marker(piece, "End")]:
			changes.append([marker, &"position", (marker.position * factor).snapped(Vector3.ONE * ROUNDING)])
	changes.append([piece, &"transform", Transform3D(rotation, position)])
	return changes


static func _rounded(size: Vector3) -> Vector3:
	return Vector3(_rounded_length(size.x), _rounded_length(size.y), _rounded_length(size.z))


static func _rounded_length(value: float) -> float:
	return clampf(snappedf(value, ROUNDING), MIN_MEASURE, MAX_MEASURE)


static func _marker(rail: Node3D, marker: String) -> Marker3D:
	return rail.get_node(marker) as Marker3D


# =========================
# Lugar que ocupa y forma
# =========================
## El lugar que ocupa, en coordenadas de la pieza. La cara de abajo es la que se apoya.
static func bounds(piece: Node3D) -> AABB:
	if is_box(piece):
		var size := (piece as CSGBox3D).size
		return AABB(-size * 0.5, size)
	if piece is HalfPipe:
		var pipe := piece as HalfPipe
		var angle := deg_to_rad(pipe.transition_deg)
		var half := pipe.flat_length * 0.5 + pipe.radius * sin(angle) + pipe.deck_length
		return AABB(Vector3(-half, 0.0, -pipe.width), Vector3(half * 2.0, pipe.radius * (1.0 - cos(angle)), pipe.width))
	var from := _marker(piece, "Start").position
	var to := _marker(piece, "End").position
	var box := AABB(Vector3(from.x, 0.0, from.z), Vector3.ZERO).expand(from).expand(to)
	return box.expand(box.position - Vector3(0.1, 0.0, 0.0)).expand(box.end + Vector3(0.1, 0.0, 0.0))


## La malla de la pieza sin agregarla a la escena, para mostrar dónde va a quedar.
static func ghost_mesh(piece: Node3D) -> Mesh:
	var box := bounds(piece)
	if piece is HalfPipe:
		return _extrude([(piece as HalfPipe).polygon], func(p: Vector2, end: bool) -> Vector3:
				return Vector3(p.x, p.y, box.end.z if end else box.position.z))
	# De perfil, como Block._cut_profile(): x del punto = Z de la pieza, y = Y
	var profile := PackedVector2Array([Vector2(box.position.z, box.position.y), Vector2(box.end.z, box.position.y),
			Vector2(box.end.z, box.end.y), Vector2(box.position.z, box.end.y)])
	var profiles: Array[PackedVector2Array] = [profile]
	if piece is Block and not (piece as Block)._cut_profile().is_empty():
		profiles = Geometry2D.clip_polygons(profile, (piece as Block)._cut_profile())
	return _extrude(profiles, func(p: Vector2, end: bool) -> Vector3:
			return Vector3(box.end.x if end else box.position.x, p.y, p.x))


static func _extrude(profiles: Array, to_3d: Callable) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for points: PackedVector2Array in profiles:
		for end: bool in [false, true]:
			for i in Geometry2D.triangulate_polygon(points):
				tool.add_vertex(to_3d.call(points[i], end))
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			for corner: Array in [[a, false], [b, false], [b, true], [a, false], [b, true], [a, true]]:
				tool.add_vertex(to_3d.call(corner[0], corner[1]))
	return tool.commit()


# =========================
# Huecos
# =========================
## Tamaño y posición (en coordenadas de la pieza) de un hueco que la atraviesa de lado a lado
## por el punto `at`, entrando por la cara que mira hacia `normal`. Queda dentro de la pieza.
static func hole(piece: Block, at: Vector3, normal: Vector3, step: float) -> AABB:
	var through := normal.abs().max_axis_index()
	var size := HOLE_SIZE.min(piece.size * 0.8)
	size[through] = piece.size[through] + HOLE_MARGIN * 2.0
	var center := at.snapped(Vector3.ONE * step)
	var room := (piece.size - size) * 0.5
	center = center.clamp(-room.abs(), room.abs())
	center[through] = 0.0
	return AABB(center - size * 0.5, size)
