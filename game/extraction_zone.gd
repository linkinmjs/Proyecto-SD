@tool
class_name ExtractionZone
extends AreaRect
## Por dónde se sale del nivel. Con al menos una memoria SD encima, el jugador que se queda adentro
## `seconds` se las lleva (lo cuenta Mission).

const GROUP := &"extraction_zone"
const COLOR := Color(0.45, 0.8, 0.5)
const HEIGHT := 1.2

## Cuánto hay que quedarse adentro
@export_range(0.0, 30.0, 0.5, "suffix:s") var seconds := 3.0


func _ready() -> void:
	super()
	add_to_group(GROUP)
	if not Engine.is_editor_hint():
		# Siempre a la vista, pero bajita: el jugador arranca adentro y no tiene que taparle nada
		_material.set_shader_parameter(&"alarm_height", HEIGHT)
		_material.set_shader_parameter(&"fade_from", 0.02)
		_material.set_shader_parameter(&"fade_to", 0.01)


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	for player in Sight.players(get_tree()):
		if player.is_multiplayer_authority():
			show_border(Vector3(player.global_position.x, global_position.y, player.global_position.z), true)


func _border_color() -> Color:
	return COLOR
