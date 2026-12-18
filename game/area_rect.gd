@tool
class_name AreaRect
extends Node3D
## Un rectángulo del nivel que se marca en el editor: hasta dónde se juega (PlayZone), qué cubre un
## francotirador (SniperZone), por dónde se sale (ExtractionZone).
##
## La altura no cuenta. El borde se ve siempre en el editor. En el juego aparece cuando el jugador se
## acerca, o entero si quien lo maneja lo pide con `show_border`.

const SHADER := preload("res://game/area_rect.gdshader")
## Alto del borde en el editor, y cuánto se extiende en el juego hacia arriba y hacia abajo para que
## se vea a cualquier altura (m)
const EDITOR_HEIGHT := 3.0
const GAME_REACH := 200.0

## Ancho (X) y largo (Z)
@export_custom(PROPERTY_HINT_NONE, "suffix:m") var size := Vector2(40, 40):
	set(value):
		size = value.max(Vector2.ONE * 0.1)
		_refresh()

var _border: ArrayMesh = null
var _material: ShaderMaterial = null


func _ready() -> void:
	_border = ArrayMesh.new()
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"line_color", _border_color())
	_material.set_shader_parameter(&"always_visible", Engine.is_editor_hint())
	# No es un MeshInstance3D porque en el editor un clic en cualquier lado de adentro elegiría la
	# zona en vez de la pieza que se quiere
	var drawing := GeometryInstance3D.new()
	drawing.layers = FieldCamera.MARKS
	drawing.set_base(_border.get_rid())
	drawing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drawing, false, Node.INTERNAL_MODE_BACK)
	_refresh()


func _get_configuration_warnings() -> PackedStringArray:
	if scale.is_equal_approx(Vector3.ONE):
		return []
	return ["Tiene escala: volvela a 1 y cambiá el tamaño con los puntos rojos, con `size` o desde el panel de piezas."]


func contains(point: Vector3) -> bool:
	var local := to_local(point)
	return absf(local.x) <= size.x * 0.5 and absf(local.z) <= size.y * 0.5


## Muestra el borde cerca de `point`, o entero con `alarm`.
func show_border(point: Vector3, alarm: bool) -> void:
	_material.set_shader_parameter(&"player_position", point)
	_material.set_shader_parameter(&"always_visible", alarm)


## Las líneas con que se la ve y se la selecciona en el editor, de a pares de puntos (ver
## addons/level_pieces/zone_gizmo.gd).
func editor_lines() -> PackedVector3Array:
	var h := size * 0.5
	var corners := [Vector3(-h.x, 0, -h.y), Vector3(h.x, 0, -h.y), Vector3(h.x, 0, h.y), Vector3(-h.x, 0, h.y)]
	var up := Vector3.UP * EDITOR_HEIGHT
	var lines := PackedVector3Array()
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		lines.append_array([a, b, a + up, b + up, a, a + up])
	return lines


func _border_color() -> Color:
	return Color(0.9, 0.67, 0.36)


func _refresh() -> void:
	if _border == null:
		return
	var h := size * 0.5
	var bottom := 0.0 if Engine.is_editor_hint() else -GAME_REACH
	var top := EDITOR_HEIGHT if Engine.is_editor_hint() else GAME_REACH
	var corners := [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]
	var vertices := PackedVector3Array()
	# En metros, para que las rayas midan lo mismo con cualquier tamaño (ver area_rect.gdshader)
	var uvs := PackedVector2Array()
	var along := 0.0
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var quad := [Vector3(a.x, bottom, a.y), Vector3(b.x, bottom, b.y), Vector3(b.x, top, b.y), Vector3(a.x, top, a.y)]
		var next := along + a.distance_to(b)
		var quad_uv := [Vector2(along, bottom), Vector2(next, bottom), Vector2(next, top), Vector2(along, top)]
		along = next
		for k: int in [0, 1, 2, 0, 2, 3]:
			vertices.append(quad[k])
			uvs.append(quad_uv[k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	_border.clear_surfaces()
	_border.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_border.surface_set_material(0, _material)
	update_gizmos()
	update_configuration_warnings()
