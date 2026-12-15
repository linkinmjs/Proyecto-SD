@tool
class_name GrindRail
extends Node3D
## Riel/borde para grindear. El player decide cuándo engancharse (ver Player.find_grind_candidate)
## y el estado Grind mueve al jugador a lo largo de la curva; este nodo solo expone la geometría.
##
## Autoría: mover los Marker3D `Start` y `End`; con `auto_build` el Path, el área de detección y
## (si `auto_visual`) un cilindro visual se regeneran solos. Con `auto_build` apagado, la curva
## del `Path` se puede editar a mano (rieles curvos); la detección sigue siendo la cápsula entre
## los extremos de la curva, así que la flecha del arco debe ser menor que `detect_radius`.
##
## Nodos: Start, End (Marker3D) · Path (Path3D) · Detect (Area3D, capa 3 "grindable") > Shape ·
## Visual (Node3D: CSG del riel, capa 8 "terrain", sigue siendo obstáculo sólido).

const TANGENT_STEP := 0.05

@export var auto_build: bool = true:
	set(value):
		auto_build = value
		_rebuild()
## Radio de la cápsula de detección alrededor del riel
@export_range(0.1, 3.0, 0.05, "suffix:m") var detect_radius: float = 0.7:
	set(value):
		detect_radius = value
		_rebuild()
## Genera un cilindro CSG entre Start y End si Visual no tiene hijos propios
@export var auto_visual: bool = true:
	set(value):
		auto_visual = value
		_rebuild()
@export_range(0.01, 0.5, 0.01, "suffix:m") var visual_radius: float = 0.04:
	set(value):
		visual_radius = value
		_rebuild()

@onready var start: Marker3D = $Start
@onready var end: Marker3D = $End
@onready var path: Path3D = $Path
@onready var detect_shape: CollisionShape3D = $Detect/Shape
@onready var visual: Node3D = $Visual

var _cache_start := Vector3.INF
var _cache_end := Vector3.INF
var _auto_rail: CSGCylinder3D


func _ready() -> void:
	_rebuild()


func _process(_delta: float) -> void:
	# Solo en el editor: regenerar cuando se mueven los markers
	if Engine.is_editor_hint() and (start.position != _cache_start or end.position != _cache_end):
		_rebuild()


# =========================
# API para el estado Grind (todo en coordenadas globales)
# =========================
func get_length() -> float:
	return path.curve.get_baked_length() if path.curve else 0.0


func get_closest_offset(global_pos: Vector3) -> float:
	return path.curve.get_closest_offset(path.to_local(global_pos))


## Punto y tangente unitaria de la curva en `offset` (clampeado al largo).
func sample(offset: float) -> Dictionary:
	var curve := path.curve
	var length := curve.get_baked_length()
	var o := clampf(offset, 0.0, length)
	var pos := path.to_global(curve.sample_baked(o, true))
	var p0 := path.to_global(curve.sample_baked(maxf(o - TANGENT_STEP, 0.0), true))
	var p1 := path.to_global(curve.sample_baked(minf(o + TANGENT_STEP, length), true))
	var tangent := p1 - p0
	tangent = tangent.normalized() if tangent.length() > 0.0001 else -global_transform.basis.z
	return {"position": pos, "tangent": tangent}


func is_past_end(offset: float, dir: float) -> bool:
	return offset >= get_length() if dir > 0.0 else offset <= 0.0


# =========================
# Construcción
# =========================
func _rebuild() -> void:
	if not is_node_ready():
		return
	_cache_start = start.position
	_cache_end = end.position

	if auto_build or path.curve == null:
		var curve := Curve3D.new()
		curve.add_point(path.to_local(start.global_position))
		curve.add_point(path.to_local(end.global_position))
		path.curve = curve

	var curve := path.curve
	if curve.point_count < 2:
		return
	var a := path.to_global(curve.get_point_position(0))
	var b := path.to_global(curve.get_point_position(curve.point_count - 1))
	var dir := b - a
	var length := dir.length()
	if length < 0.01:
		return
	var basis := _basis_along(dir / length)
	var mid := (a + b) * 0.5

	# Cápsula de detección a lo largo del riel (eje Y de la cápsula = dirección del riel)
	var shape := detect_shape.shape as CapsuleShape3D
	if shape == null or not shape.resource_local_to_scene:
		shape = CapsuleShape3D.new()
		shape.resource_local_to_scene = true
		detect_shape.shape = shape
	shape.radius = detect_radius
	shape.height = length + 2.0 * detect_radius
	detect_shape.global_transform = Transform3D(basis, mid)

	# Visual automático (no se guarda en la escena: sin owner), solo si Visual no tiene geometría propia
	var has_custom_visual := false
	for child in visual.get_children():
		if child != _auto_rail and not child is Label3D:
			has_custom_visual = true
			break
	if auto_visual and not has_custom_visual:
		if _auto_rail == null:
			_auto_rail = CSGCylinder3D.new()
			_auto_rail.name = "AutoRail"
			_auto_rail.sides = 12
			_auto_rail.smooth_faces = true
			_auto_rail.use_collision = true
			_auto_rail.collision_layer = Layers.TERRAIN
			_auto_rail.collision_mask = 0
			visual.add_child(_auto_rail)
		_auto_rail.radius = visual_radius
		_auto_rail.height = length
		_auto_rail.global_transform = Transform3D(basis, mid)
	elif _auto_rail != null:
		_auto_rail.queue_free()
		_auto_rail = null


## Base ortonormal con Y = dir (para cilindros y cápsulas, cuyo eje es Y).
static func _basis_along(dir: Vector3) -> Basis:
	var side := dir.cross(Vector3.FORWARD)
	if side.length() < 0.01:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var fwd := side.cross(dir).normalized()
	return Basis(side, dir, fwd)
