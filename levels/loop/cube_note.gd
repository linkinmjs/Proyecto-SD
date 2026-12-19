@tool
class_name CubeNote
extends Marker3D
## Punto de diseño. La descripción queda en el .tscn junto a su posición.
## Sin colisión ni lógica de juego. Sólo se dibuja en el editor y en la prueba con F6.

@export_multiline var descripcion := "TODO: ":
	set(value):
		descripcion = value
		if is_instance_valid(_label):
			_update_text()

var preview := false
var _label: Label3D


func piece_bounds() -> AABB:
	return AABB(Vector3(-0.25, 0, -0.25), Vector3(0.5, 0.85, 0.5))


func _ready() -> void:
	if not Engine.is_editor_hint() and not (preview and OS.is_debug_build()):
		return
	var pin := BlockKit.new()
	add_child(pin, false, INTERNAL_MODE_BACK)
	pin.stripe(Vector3(0, 0.26, 0), Vector3(0.045, 0.52, 0.045), BlockKit.GOLD)
	var diamond := pin.stripe(Vector3(0, 0.65, 0), Vector3.ONE * 0.32, BlockKit.GOLD)
	diamond.rotation_degrees = Vector3(0, 45, 45)
	_label = pin.sign_at(Vector3(0, 1, 0), "", BlockKit.WHITE, 0.28, true)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.width = 1500
	_label.outline_size = 18
	if Engine.is_editor_hint():
		_label.fixed_size = true
		_label.pixel_size = 0.00042
		_label.offset.y = 160
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_update_text()


func _update_text() -> void:
	var text := descripcion.strip_edges()
	_label.text = "TODO · Escribí en Descripción" if text in ["", "TODO:"] else text
