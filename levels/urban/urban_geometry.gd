@tool
extends RefCounted
## Una sola malla por pieza. El mismo llamado que dibuja una parte estructural crea
## su sólido. El detalle superficial se dibuja sin colisión para dejar lisas las caras.

const PAINT := preload("res://levels/urban/urban_material.tres")
const RAIL := preload("res://levels/props/grind_rail/grind_rail.tscn")
const MASONRY := Vector2.ZERO
const METAL := Vector2(1.0, 0.0)
const LIT := Vector2(0.0, 2.0)

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _finish := PackedVector2Array()
var _indices := PackedInt32Array()
var _body: StaticBody3D
var _generated: Array[Node] = []


func _init(body: StaticBody3D = null) -> void:
	_body = body


func mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _finish
	arrays[Mesh.ARRAY_INDEX] = _indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, PAINT)
	return result


func build() -> Array[Node]:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh()
	_attach(visual)
	return _generated


func _attach(node: Node) -> void:
	_body.add_child(node, false, Node.INTERNAL_MODE_BACK)
	_generated.append(node)


func light(at: Vector3, tint: Color) -> void:
	if _body == null:
		return
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = 8.0
	lamp.light_color = tint
	lamp.light_energy = 18.0
	lamp.light_intensity_lumens = 9000.0
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 32.0
	lamp.distance_fade_length = 14.0
	_attach(lamp)


func rail(a: Vector3, b: Vector3) -> void:
	if not _body:
		return
	var edge := RAIL.instantiate() as GrindRail
	edge.auto_visual = false
	(edge.get_node("Start") as Marker3D).position = a
	(edge.get_node("End") as Marker3D).position = b
	_attach(edge)


func solid(at: Vector3, size: Vector3, color: Color, finish := MASONRY, turn := Basis.IDENTITY) -> void:
	box(at, size, color, finish, turn)
	box_collider(at, size, turn)


## El remate reemplaza una franja del bloque. Las dos cajas comparten la junta
## interior, nunca una cara exterior. La colisión sigue siendo una sola caja.
func trimmed_solid(at: Vector3, size: Vector3, color: Color, trim: Color,
		height: float, overhang: Vector2, bottom := false) -> void:
	var axis := Vector3.DOWN if bottom else Vector3.UP
	var core := size.y - height
	var cap := Vector3(size.x + 2.0 * overhang.x, height, size.z + 2.0 * overhang.y)
	box(at - axis * (height * 0.5), Vector3(size.x, core, size.z), color)
	box(at + axis * (core * 0.5), cap, trim)
	box_collider(at, size)


func box_collider(at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	if _body:
		var shape := BoxShape3D.new()
		shape.size = size
		_collider(at, shape, turn)


func _collider(at: Vector3, shape: Shape3D, turn := Basis.IDENTITY) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.transform = Transform3D(turn, at)
	_attach(collider)


## Se usan cuatro vértices por cara para que la normal sea plana.
func box(at: Vector3, size: Vector3, color: Color, finish := MASONRY, turn := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var axes := turn * Basis.from_scale(h)
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var center := at + axes[axis] * side
			var u := axes[(axis + 1) % 3] * side
			var v := axes[(axis + 2) % 3]
			_face([center - u - v, center - u + v, center + u + v, center + u - v], color, finish)


## Tramo de sección elíptica. Se integra en la misma malla que el resto de la pieza.
func tube(a: Vector3, b: Vector3, radii: Vector2, color: Color, taper := 1.0, sides := 8, finish := MASONRY) -> void:
	var axis := (b - a).normalized()
	var ref := Vector3.UP if absf(axis.y) < 0.95 else Vector3.FORWARD
	var u := axis.cross(ref).normalized()
	var v := axis.cross(u)
	var last := u * radii.x
	for i in range(1, sides + 1):
		var angle := TAU * i / sides
		var next := u * cos(angle) * radii.x + v * sin(angle) * radii.y
		_face([a + last, b + last * taper, b + next * taper, a + next], color, finish)
		_face([a, a + last, a + next], color, finish)
		_face([b, b + next * taper, b + last * taper], color, finish)
		last = next


## Paño vertical. El orden de los puntos se corrige según el lado de la fachada.
func panel(points: Array[Vector3], side: float, color: Color) -> void:
	if (points[2] - points[0]).cross(points[1] - points[0]).z * side < 0.0:
		points.reverse()
	_face(points, color, MASONRY)


## Subida hacia -Z. Sin escalón en el pie ni contactos en las juntas del dibujo.
func wedge(x: float, size: Vector3, color: Color) -> void:
	var a := Vector3(x - size.x * 0.5, 0, size.z * 0.5)
	var b := a + Vector3.RIGHT * size.x
	var c := b + Vector3.FORWARD * size.z
	var d := a + Vector3.FORWARD * size.z
	var e := d + Vector3.UP * size.y
	var f := c + Vector3.UP * size.y
	_face([a, b, c, d], color, MASONRY)
	_face([a, e, f, b], color, MASONRY)
	_face([a, d, e], color, MASONRY)
	_face([b, f, c], color, MASONRY)
	_face([d, c, f, e], color, MASONRY)
	if _body:
		var shape := ConvexPolygonShape3D.new()
		shape.points = PackedVector3Array([a, b, c, d, e, f])
		_collider(Vector3.ZERO, shape)


func _face(points: Array[Vector3], color: Color, finish: Vector2) -> void:
	var first := _points.size()
	var normal := (points[2] - points[0]).cross(points[1] - points[0]).normalized()
	var linear := color.srgb_to_linear()
	for point in points:
		_points.append(point)
		_normals.append(normal)
		_colors.append(linear)
		_finish.append(finish)
	_indices.append_array([first, first + 1, first + 2])
	if points.size() == 4:
		_indices.append_array([first, first + 2, first + 3])
