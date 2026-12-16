class_name Outline
extends Node
## Contorno de color que late alrededor de un objeto, para encontrarlo en el mundo: la
## patineta suelta, el dron lejos de su piloto.
##
## Es un nodo hijo del objeto. Se dibuja encima de las mallas de su padre (`material_overlay`),
## así que no les cambia el material. Con `strength` en 0 no se dibuja nada.

const SHADER := preload("res://assets/shaders/outline.gdshader")
const SILHOUETTE_SHADER := preload("res://assets/shaders/outline_silhouette.gdshader")
const MASK_SHADER := preload("res://assets/shaders/outline_mask.gdshader")

@export var color := Color(1.0, 0.85, 0.0)
## Ancho en píxeles de pantalla: no cambia con la distancia
@export_range(0.0, 10.0, 0.5) var width := 2.0
## Cuánto se ve: 0 apagado, 1 entero
@export_range(0.0, 1.0) var strength := 1.0:
	set = set_strength
## Con esto el contorno rodea al objeto entero en vez de a cada una de sus mallas. Es para
## objetos de muchas piezas chicas, que si no quedan tapados por sus propias líneas.
@export var silhouette_only := false
## Nombres de las mallas que no llevan contorno
@export var ignored: Array[StringName] = []

var _material: ShaderMaterial = null
## Lo que se pone sobre las mallas: el contorno, o la máscara que lo dibuja después
var _overlay: ShaderMaterial = null
var _meshes: Array[MeshInstance3D] = []


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = SILHOUETTE_SHADER if silhouette_only else SHADER
	_material.set_shader_parameter(&"outline_width", width)
	_overlay = _material
	if silhouette_only:
		# Primero las máscaras de todas las mallas, después los contornos
		_overlay = ShaderMaterial.new()
		_overlay.shader = MASK_SHADER
		_overlay.next_pass = _material
		_material.render_priority = 1
	_collect(get_parent())
	_apply()


func set_strength(value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	if value == strength:
		return
	strength = value
	if is_node_ready():
		_apply()


func _collect(node: Node) -> void:
	if node is MeshInstance3D and not node.name in ignored:
		_meshes.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect(child)


func _apply() -> void:
	_material.set_shader_parameter(&"outline_color", Color(color, color.a * strength))
	var overlay := _overlay if strength > 0.0 else null
	for mesh in _meshes:
		if is_instance_valid(mesh) and mesh.material_overlay != overlay:
			mesh.material_overlay = overlay
