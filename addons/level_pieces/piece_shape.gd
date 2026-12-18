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
## Lo que mide un hueco nuevo en una pared (una puerta) y en un piso (un pozo), y cuánto sobresale
## de cada lado
const HOLE_SIZE := Vector3(1.5, 2.0, 1.5)
const FLOOR_HOLE_SIZE := Vector3(4.0, 4.0, 4.0)
const HOLE_MARGIN := 0.1


static func is_piece(node: Node) -> bool:
	return node is UrbanAsset or is_box(node) or node is HalfPipe or node is GrindRail or node is AreaRect or is_fixed(node)


## Las que ocupan la caja de `size` (Block, sus variantes y los terrenos). En casi todas, las
## medidas son las de esa caja; Tube y Arch tienen las suyas.
static func is_box(node: Node) -> bool:
	return node is Block or node is GroundPatch


## Las que vienen con su tamaño y no se estiran (drones, cámaras, memorias): dicen ellas mismas cuánto
## ocupan. No tienen medidas.
static func is_fixed(node: Node) -> bool:
	return node.has_method(&"piece_bounds")


## Si dos piezas tienen las mismas medidas y se pueden cambiar juntas.
static func same_measures(a: Node, b: Node) -> bool:
	if a is UrbanAsset or b is UrbanAsset:
		return a is UrbanAsset and b is UrbanAsset
	if a is Tube or b is Tube:
		return a is Tube and b is Tube and (a as Tube).lying == (b as Tube).lying
	if a is Arch or b is Arch:
		return a is Arch and b is Arch
	return (is_box(a) and is_box(b)) or (a is HalfPipe and b is HalfPipe) or (a is GrindRail and b is GrindRail) \
			or (a is AreaRect and b is AreaRect)


# =========================
# Medidas
# =========================
## Las medidas de la pieza: [nombre, valor en metros], o [nombre, valor, mínimo] si el mínimo no
## es MIN_MEASURE. El orden es el que usa `resize`.
static func measures(piece: Node3D) -> Array[Array]:
	if piece is UrbanAsset:
		var asset := piece as UrbanAsset
		var minimum := asset.minimum_size()
		return [["Ancho", asset.size.x, minimum.x], ["Alto", asset.size.y, minimum.y], ["Largo", asset.size.z, minimum.z]]
	if piece is Tube:
		var tube := piece as Tube
		return [["Diámetro", tube.size.x], ["Largo" if tube.lying else "Alto", tube.size[tube.axis()]], ["Pared", tube.wall, 0.0]]
	if piece is Arch:
		var arch := piece as Arch
		return [["Ancho", arch.size.x], ["Alto", arch.size.y], ["Largo", arch.size.z], ["Espesor", arch.wall, 0.0]]
	if is_box(piece):
		var size := (piece as CSGBox3D).size
		return [["Ancho", size.x], ["Alto", size.y], ["Largo", size.z]]
	if piece is HalfPipe:
		var pipe := piece as HalfPipe
		return [["Ancho", pipe.width], ["Radio", pipe.radius], ["Fondo plano", pipe.flat_length], ["Plataforma", pipe.deck_length]]
	if piece is AreaRect:
		var zone := (piece as AreaRect).size
		return [["Ancho", zone.x], ["Largo", zone.y]]
	if piece is GrindRail:
		var from := _marker(piece, "Start").position
		var to := _marker(piece, "End").position
		return [["Largo", (to - from).slide(Vector3.UP).length()], ["Alto al inicio", from.y], ["Alto al final", to.y]]
	return []


## Cambia una medida. Al cambiar el alto, la base queda donde estaba; en el piso del nivel, la cara
## de arriba, que es la que se pisa.
static func resize(piece: Node3D, index: int, value: float) -> Array[Array]:
	var measure := measures(piece)[index]
	value = clampf(value, measure[2] if measure.size() > 2 else MIN_MEASURE, MAX_MEASURE)
	if piece is UrbanAsset:
		var size := (piece as UrbanAsset).size
		size[index] = value
		return [[piece, &"size", size]]
	if piece is Tube:
		var tube := piece as Tube
		var axis := tube.axis()
		if index == 2:
			return [[piece, &"wall", value]]
		var size := tube.size
		if index == 0:
			# Los dos ejes de la sección, para que siga redondo
			size = Vector3.ONE * value
			size[axis] = tube.size[axis]
		else:
			size[axis] = value
		return _resized(tube, size)
	if piece is Arch and index == 3:
		return [[piece, &"wall", value]]
	if is_box(piece):
		var size := (piece as CSGBox3D).size
		size[index] = value
		return _resized(piece as CSGBox3D, size)
	if piece is HalfPipe:
		return [[piece, [&"width", &"radius", &"flat_length", &"deck_length"][index], value]]
	if piece is AreaRect:
		var zone := (piece as AreaRect).size
		zone[index] = value
		return [[piece, &"size", zone]]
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
	if piece is UrbanAsset:
		changes.append([piece, &"size", _rounded((piece as UrbanAsset).size * factor)])
	elif is_box(piece):
		var old := (piece as CSGBox3D).size
		var size := _rounded(old * factor)
		if piece is Tube:
			# Sigue redondo: el diámetro sale del eje de la sección que más se escaló
			var axis := (piece as Tube).axis()
			var stretch := (factor - Vector3.ONE).abs()
			stretch[axis] = -1.0
			var length := size[axis]
			size = Vector3.ONE * size[stretch.max_axis_index()]
			size[axis] = length
		changes.append([piece, &"size", size])
		position += rotation.y * (size.y - old.y) * 0.5
	elif piece is HalfPipe:
		var pipe := piece as HalfPipe
		changes.append([piece, &"width", _rounded_length(pipe.width * factor.z)])
		changes.append([piece, &"radius", _rounded_length(pipe.radius * factor.y)])
		changes.append([piece, &"flat_length", _rounded_length(pipe.flat_length * factor.x)])
		changes.append([piece, &"deck_length", _rounded_length(pipe.deck_length * factor.x)])
	elif piece is AreaRect:
		var zone := (piece as AreaRect).size * Vector2(factor.x, factor.z)
		changes.append([piece, &"size", Vector2(_rounded_length(zone.x), _rounded_length(zone.y))])
	elif piece is GrindRail:
		for marker: Marker3D in [_marker(piece, "Start"), _marker(piece, "End")]:
			changes.append([marker, &"position", (marker.position * factor).snapped(Vector3.ONE * ROUNDING)])
	changes.append([piece, &"transform", Transform3D(rotation, position)])
	return changes


static func _rounded(size: Vector3) -> Vector3:
	return Vector3(_rounded_length(size.x), _rounded_length(size.y), _rounded_length(size.z))


static func _rounded_length(value: float) -> float:
	return clampf(snappedf(value, ROUNDING), MIN_MEASURE, MAX_MEASURE)


## El cambio de `size`, con la base donde estaba (en el piso del nivel, la cara de arriba).
static func _resized(box: CSGBox3D, size: Vector3) -> Array[Array]:
	var changes: Array[Array] = [[box, &"size", size]]
	if size.y != box.size.y:
		var side := -0.5 if box is LevelFloor else 0.5
		changes.append([box, &"position", box.position + box.basis.y.normalized() * (size.y - box.size.y) * side])
	return changes


static func _marker(rail: Node3D, marker: String) -> Marker3D:
	return rail.get_node(marker) as Marker3D


# =========================
# Lugar que ocupa y forma
# =========================
## El lugar que ocupa, en coordenadas de la pieza. La cara de abajo es la que se apoya.
static func bounds(piece: Node3D) -> AABB:
	if piece is UrbanAsset:
		var size := (piece as UrbanAsset).size
		return AABB(Vector3(-size.x * 0.5, 0, -size.z * 0.5), size)
	if is_fixed(piece):
		return piece.call(&"piece_bounds")
	if is_box(piece):
		var size := (piece as CSGBox3D).size
		return AABB(-size * 0.5, size)
	if piece is HalfPipe:
		var pipe := piece as HalfPipe
		var angle := deg_to_rad(pipe.transition_deg)
		var half := pipe.flat_length * 0.5 + pipe.radius * sin(angle) + pipe.deck_length
		return AABB(Vector3(-half, 0.0, -pipe.width), Vector3(half * 2.0, pipe.radius * (1.0 - cos(angle)), pipe.width))
	if piece is AreaRect:
		var zone := (piece as AreaRect).size
		return AABB(Vector3(-zone.x * 0.5, 0.0, -zone.y * 0.5), Vector3(zone.x, AreaRect.EDITOR_HEIGHT, zone.y))
	var from := _marker(piece, "Start").position
	var to := _marker(piece, "End").position
	var box := AABB(Vector3(from.x, 0.0, from.z), Vector3.ZERO).expand(from).expand(to)
	return box.expand(box.position - Vector3(0.1, 0.0, 0.0)).expand(box.end + Vector3(0.1, 0.0, 0.0))


## La malla de la pieza sin agregarla a la escena, para mostrar dónde va a quedar.
static func ghost_mesh(piece: Node3D) -> Mesh:
	if piece is UrbanAsset:
		return (piece as UrbanAsset).preview_mesh()
	var box := bounds(piece)
	if piece is HalfPipe:
		var profile: Array[PackedVector2Array] = [(piece as HalfPipe).polygon]
		return _extrude(profile, profile, func(p: Vector2, end: bool) -> Vector3:
				return Vector3(p.x, p.y, box.end.z if end else box.position.z))
	# En el plano de los recortes de la pieza (ver Block.CUT_PLANES), desde el centro de la caja
	var block := piece as Block
	var plane := Block.CUT_PLANES[block._cut_axis() if block else Vector3.AXIS_X]
	var half := (plane.transposed() * box.size * 0.5).abs()
	var walls := _carved(block, Rect2(-half.x, -half.y, half.x * 2.0, half.y * 2.0))
	# Las tapas van en dos mitades: lo que queda de una entera puede tener agujeros (un tubo hueco)
	# y triangulate_polygon no los admite
	var caps := _carved(block, Rect2(-half.x, -half.y, half.x, half.y * 2.0))
	caps.append_array(_carved(block, Rect2(0.0, -half.y, half.x, half.y * 2.0)))
	var center := box.get_center()
	return _extrude(caps, walls, func(p: Vector2, end: bool) -> Vector3:
			return center + plane * Vector3(p.x, p.y, half.z if end else -half.z))


## Lo que queda de `area` después del contorno y los recortes de la pieza.
static func _carved(block: Block, area: Rect2) -> Array[PackedVector2Array]:
	var corners := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end,
			Vector2(area.position.x, area.end.y)])
	var shapes: Array[PackedVector2Array] = [corners]
	if block == null:
		return shapes
	if not block._outline().is_empty():
		shapes = Geometry2D.intersect_polygons(corners, block._outline())
	for cut in block._cut_profiles():
		var left: Array[PackedVector2Array] = []
		for shape in shapes:
			left.append_array(Geometry2D.clip_polygons(shape, cut))
		shapes = left
	return shapes


## Las tapas se triangulan y las paredes salen de los bordes de `walls`.
static func _extrude(caps: Array[PackedVector2Array], walls: Array[PackedVector2Array], to_3d: Callable) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for points in caps:
		for end: bool in [false, true]:
			for i in Geometry2D.triangulate_polygon(points):
				tool.add_vertex(to_3d.call(points[i], end))
	for points in walls:
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			for corner: Array in [[a, false], [b, false], [b, true], [a, false], [b, true], [a, true]]:
				tool.add_vertex(to_3d.call(corner[0], corner[1]))
	return tool.commit()


# =========================
# Huecos
# =========================
## Deja a `hole`, que todavía no está en la escena, atravesando `piece` de lado a lado por el punto
## `at` (en coordenadas de la pieza), entrando por la cara que mira hacia `normal`. No se sale de
## esa cara. Si es un Tube, queda redondo.
static func fit_hole(hole: Block, piece: Block, at: Vector3, normal: Vector3, step: float) -> void:
	var through := normal.abs().max_axis_index()
	var size := (FLOOR_HOLE_SIZE if through == Vector3.AXIS_Y else HOLE_SIZE).min(piece.size * 0.8)
	if hole is Tube:
		size = Vector3.ONE * _round_hole_diameter(piece, through)
	var center := at.snapped(Vector3.ONE * step)
	var room := (piece.size - size) * 0.5
	center = center.clamp(-room.abs(), room.abs())
	center[through] = 0.0
	size[through] = piece.size[through] + HOLE_MARGIN * 2.0
	hole.position = center
	if hole is Tube and through != Vector3.AXIS_Y:
		# Acostado va a lo largo de su Z
		(hole as Tube).lying = true
		if through == Vector3.AXIS_X:
			hole.rotation.y = PI * 0.5
			size = Vector3(size.z, size.y, size.x)
	hole.size = size


static func _round_hole_diameter(piece: Block, through: int) -> float:
	var diameter := FLOOR_HOLE_SIZE.x if through == Vector3.AXIS_Y else HOLE_SIZE.y
	for axis in 3:
		if axis != through:
			diameter = minf(diameter, piece.size[axis] * 0.8)
	return diameter
