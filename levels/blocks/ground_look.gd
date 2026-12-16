@tool
class_name GroundLook
extends GeometryInstance3D
## El aspecto de un terreno (agua, pasto, escombros, pozo) para una caja de `size` centrada en el origen.
##
## La caja lleva un material por tipo, compartido por todas las capas. El pasto y los escombros
## suman matas o cascotes en un MultiMesh: uno por celda de una grilla fija al mundo
## (girada como la capa), con la posición y la forma sacadas de la celda. Al estirar la capa
## aparecen celdas nuevas y las que ya estaban no se mueven.
##
## En una capa grande las celdas se agrandan al doble hasta que entran en MAX_INSTANCES. Cada celda
## grande se queda con una de sus cuatro chicas: la mayoría desaparece y el resto no se mueve.

const WATER_SHADER := preload("res://levels/blocks/ground_water.gdshader")
const GRASS_SHADER := preload("res://levels/blocks/ground_grass.gdshader")
const RUBBLE_SHADER := preload("res://levels/blocks/ground_rubble.gdshader")
const PIT_SHADER := preload("res://levels/blocks/ground_pit.gdshader")
const BLADES_SHADER := preload("res://levels/blocks/ground_blades.gdshader")
const STONES_SHADER := preload("res://levels/blocks/ground_stones.gdshader")

## Tope de matas o cascotes por capa: más que eso pesa al estirar una capa grande en el editor
const MAX_INSTANCES := 12000
## Floats por instancia en el buffer del MultiMesh: la transformación (3 × 4) y el color
const STRIDE := 16
## Lo que se aleja cada mata o cascote de los bordes, además de lo que ocupa: lo que el viento
## corre las briznas
const EDGE_MARGIN := 0.04

# --- Pasto ---
## Lado de la celda (m): una mata por celda
const GRASS_CELL := 0.25
## Radio de una mata (m), de menor a mayor
const CLUMP_RADIUS := Vector2(0.07, 0.15)
## Cuánto sobresalen las briznas de la capa (m)
const BLADE_HEIGHT := Vector2(0.04, 0.15)
## Briznas por mata
const BLADES := 9
## De verde apagado a seco
const CLUMP_GREEN := Color(0.24, 0.31, 0.12)
const CLUMP_DRY := Color(0.4, 0.37, 0.2)

# --- Escombros ---
## Lado de la celda (m): un cascote por celda
const RUBBLE_CELL := 0.25
## Largo de un cascote (m): la mayoría, cerca del mínimo
const STONE_SIZE := Vector2(0.06, 0.42)
## Qué parte de los cascotes es ladrillo
const BRICK_SHARE := 0.25
const CONCRETE_COLOR := Color(0.36, 0.355, 0.34)
const BRICK_COLOR := Color(0.34, 0.22, 0.18)
## Inclinación máxima de un cascote (rad)
const STONE_TILT := 0.45

## Las caras del cubo de un cascote: las cuatro esquinas de cada una, en orden alrededor. La
## esquina k tiene x, y, z según sus bits 1, 2 y 4.
const STONE_FACES := [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]

static var _box_materials: Dictionary[Ground.Type, Material] = {}
static var _clump_mesh: ArrayMesh = null
static var _stone_mesh: ArrayMesh = null

# Lo dibuja este mismo nodo. Con un MultiMeshInstance3D, al exportar el nivel a glTF cada mata y
# cada cascote saldría como un objeto suelto.
var _multimesh: MultiMesh = null
var _rng := RandomNumberGenerator.new()
# La instancia que armó _grass_clump() o _stone(): sin un Array por instancia, que se nota en
# las capas grandes
var _shape := Basis.IDENTITY
var _height := 0.0
var _color := Color.WHITE


func refresh(type: Ground.Type, size: Vector3) -> void:
	var mesh := _instance_mesh(type)
	visible = mesh != null
	if mesh == null:
		return
	if _multimesh == null:
		_multimesh = MultiMesh.new()
		_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		_multimesh.use_colors = true
		set_base(_multimesh.get_rid())
	# Los cascotes dan sombra; las briznas, finas y muchas, solo ensuciarían
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if type == Ground.Type.RUBBLE \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_multimesh.mesh = mesh
	_fill(type, size)


## El material de la caja.
static func box_material(type: Ground.Type) -> Material:
	if not _box_materials.has(type):
		var material: Material = null
		match type:
			Ground.Type.WATER:
				material = _shader_material(WATER_SHADER)
			Ground.Type.GRASS:
				material = _shader_material(GRASS_SHADER)
			Ground.Type.RUBBLE:
				material = _shader_material(RUBBLE_SHADER)
			Ground.Type.PIT:
				material = _shader_material(PIT_SHADER)
			_:
				material = StandardMaterial3D.new()
		_box_materials[type] = material
	return _box_materials[type]


static func _shader_material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


# =========================
# Ubicación
# =========================
## Pone en _multimesh las matas o cascotes que entran en la caja.
func _fill(type: Ground.Type, size: Vector3) -> void:
	var bounds := _multimesh.mesh.get_aabb()
	var grass := type == Ground.Type.GRASS
	var base_cell := GRASS_CELL if grass else RUBBLE_CELL
	var half := size * 0.5
	# La grilla va con los ejes de la capa y el origen del mundo: no depende de dónde está el
	# centro, que se corre al estirar la capa de un solo lado
	var frame := global_basis.orthonormalized() if is_inside_tree() else Basis.IDENTITY
	var center := frame.inverse() * (global_position if is_inside_tree() else Vector3.ZERO)
	var level := 0
	var cell := base_cell
	while (size.x / cell + 1.0) * (size.z / cell + 1.0) > MAX_INSTANCES:
		level += 1
		cell *= 2.0
	var first := Vector2i(floori((center.x - half.x) / cell), floori((center.z - half.z) / cell))
	var last := Vector2i(floori((center.x + half.x) / cell), floori((center.z + half.z) / cell))

	var buffer := PackedFloat32Array()
	var _discard := buffer.resize((last.x - first.x + 1) * (last.y - first.y + 1) * STRIDE)
	var count := 0
	for i in range(first.x, last.x + 1):
		for j in range(first.y, last.y + 1):
			var fine := _pick_fine_cell(Vector2i(i, j), level, type)
			_rng.seed = hash(Vector3i(fine.x, fine.y, type))
			var x := (fine.x + _rng.randf()) * base_cell - center.x
			var z := (fine.y + _rng.randf()) * base_cell - center.z
			if grass:
				_grass_clump(half)
			else:
				_stone(half)
			# Que no se salga de los bordes de la capa
			var box := Transform3D(_shape, Vector3.ZERO) * bounds
			var reach := Vector2(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z))
			if absf(x) + reach.x + EDGE_MARGIN > half.x or absf(z) + reach.y + EDGE_MARGIN > half.z:
				continue
			var at := count * STRIDE
			buffer[at] = _shape.x.x
			buffer[at + 1] = _shape.y.x
			buffer[at + 2] = _shape.z.x
			buffer[at + 3] = x
			buffer[at + 4] = _shape.x.y
			buffer[at + 5] = _shape.y.y
			buffer[at + 6] = _shape.z.y
			buffer[at + 7] = _height
			buffer[at + 8] = _shape.x.z
			buffer[at + 9] = _shape.y.z
			buffer[at + 10] = _shape.z.z
			buffer[at + 11] = z
			buffer[at + 12] = _color.r
			buffer[at + 13] = _color.g
			buffer[at + 14] = _color.b
			buffer[at + 15] = 1.0
			count += 1
	_discard = buffer.resize(count * STRIDE)
	_multimesh.instance_count = count
	if count > 0:
		_multimesh.buffer = buffer


## La celda de la grilla más chica que representa a `cell` de la grilla `level` veces más grande.
## Se baja de a un nivel, eligiendo uno de los cuatro cuartos: así lo que queda al agrandar las
## celdas es parte de lo que había.
func _pick_fine_cell(cell: Vector2i, level: int, salt: int) -> Vector2i:
	for step in range(level, 0, -1):
		var quarter := hash(Vector4i(cell.x, cell.y, step, salt))
		cell = cell * 2 + Vector2i(quarter & 1, (quarter >> 1) & 1)
	return cell


## Una mata que nace en la cara de arriba. Sale de _rng.
func _grass_clump(half: Vector3) -> void:
	var radius := lerpf(CLUMP_RADIUS.x, CLUMP_RADIUS.y, _rng.randf())
	var height := lerpf(BLADE_HEIGHT.x, BLADE_HEIGHT.y, _rng.randf())
	_shape = Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(radius, height, radius))
	# Apenas abajo de la cara de arriba, para que no quede una rendija
	_height = half.y - 0.01
	var tint := CLUMP_GREEN.lerp(CLUMP_DRY, _rng.randf() ** 2.0) * _rng.randf_range(0.8, 1.1)
	_color = tint.srgb_to_linear()


## Un cascote medio enterrado en la capa. Sale de _rng.
func _stone(half: Vector3) -> void:
	var length := lerpf(STONE_SIZE.x, STONE_SIZE.y, _rng.randf() ** 3.0)
	var brick := _rng.randf() < BRICK_SHARE
	var extents := Vector3(length, length * 0.45, length * 0.55) if brick \
			else Vector3(length, length * _rng.randf_range(0.35, 0.8), length * _rng.randf_range(0.55, 1.0))
	var tilt := Vector3(_rng.randf_range(-STONE_TILT, STONE_TILT), _rng.randf() * TAU,
			_rng.randf_range(-STONE_TILT, STONE_TILT))
	_shape = Basis.from_euler(tilt) * Basis.from_scale(extents)
	_height = half.y + extents.y * _rng.randf_range(-0.3, 0.15)
	var tint := (BRICK_COLOR if brick else CONCRETE_COLOR) * _rng.randf_range(0.7, 1.15)
	_color = tint.srgb_to_linear()


# =========================
# Mallas, compartidas por todas las capas
# =========================
static func _instance_mesh(type: Ground.Type) -> Mesh:
	match type:
		Ground.Type.GRASS:
			if _clump_mesh == null:
				_clump_mesh = _build_clump_mesh()
			return _clump_mesh
		Ground.Type.RUBBLE:
			if _stone_mesh == null:
				_stone_mesh = _build_stone_mesh()
			return _stone_mesh
	return null


## Una mata de radio 1 y alto 1: briznas de un triángulo, abiertas hacia afuera.
static func _build_clump_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	for blade in BLADES:
		var angle := TAU * blade / BLADES + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-out.z, 0.0, out.x) * rng.randf_range(0.1, 0.16)
		var root := out * rng.randf_range(0.0, 0.6)
		var tip := root + out * rng.randf_range(0.2, 0.5) + Vector3.UP * rng.randf_range(0.6, 1.0)
		vertices.append_array(PackedVector3Array([root - side, root + side, tip]))
		uvs.append_array(PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.5, 1.0)]))
	# Todas para arriba: el shader las ilumina como al piso
	var normals := PackedVector3Array()
	var _discard := normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var mesh := _array_mesh(vertices, normals, uvs)
	mesh.surface_set_material(0, _shader_material(BLADES_SHADER))
	return mesh


## Un cascote de lado 1: un cubo con las esquinas corridas y las caras planas.
static func _build_stone_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var corners := PackedVector3Array()
	for k in 8:
		var corner := Vector3(0.5 if k & 1 else -0.5, 0.5 if k & 2 else -0.5, 0.5 if k & 4 else -0.5)
		var _discard := corners.append(corner * rng.randf_range(0.75, 1.1) + Vector3(
				rng.randf_range(-0.1, 0.1), rng.randf_range(-0.1, 0.1), rng.randf_range(-0.1, 0.1)))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for face: Array in STONE_FACES:
		for triangle: Array in [[face[0], face[1], face[2]], [face[0], face[2], face[3]]]:
			var a := corners[triangle[0]]
			var b := corners[triangle[1]]
			var c := corners[triangle[2]]
			var normal := (b - a).cross(c - a).normalized()
			# Godot dibuja el frente de un triángulo cuando se lo ve en sentido horario
			if normal.dot(a + b + c) > 0.0:
				vertices.append_array(PackedVector3Array([a, c, b]))
			else:
				normal = -normal
				vertices.append_array(PackedVector3Array([a, b, c]))
			normals.append_array(PackedVector3Array([normal, normal, normal]))
	var mesh := _array_mesh(vertices, normals, PackedVector2Array())
	mesh.surface_set_material(0, _shader_material(STONES_SHADER))
	return mesh


static func _array_mesh(vertices: PackedVector3Array, normals: PackedVector3Array,
		uvs: PackedVector2Array) -> ArrayMesh:
	var arrays := []
	var _discard := arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not uvs.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
