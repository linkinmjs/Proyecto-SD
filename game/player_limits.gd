class_name PlayerLimits
extends CanvasLayer
## Hasta dónde puede ir el jugador. Lo lleva de vuelta a su punto de aparición cuando toca un pozo
## (Ground.Type.PIT) y cuando pasa demasiado tiempo afuera de la zona de juego (PlayZone), con una
## cuenta regresiva en pantalla.
##
## Por ahora el único castigo es volver; el que necesite algo más se conecta a `sent_back`.

signal sent_back(reason: Reason)

enum Reason {PIT, OUT_OF_ZONE}

const HUD_THEME := preload("res://gui/theme/hud_theme.tres")
## Si cae por un lugar sin pozo no llegaría nunca a nada: más abajo que esto también se cayó (m,
## desde el punto de aparición)
const LOST_DEPTH := 100.0
## Cuánto tarda en volver la imagen después de reaparecer
const FADE_SECONDS := 0.6
const BLOCK_TOP := 150.0
const TITLE_FONT_SIZE := 30
const COUNT_FONT_SIZE := 84
## El rojo de los avisos: la cuenta regresiva para volver a la zona
const WARNING_COLOR := Color("#FF5A4E")

var player: Player
## Cuánto le queda para volver a la zona. INF si está adentro o si no hay zona.
var time_left := INF

## La zona de la que salió. Vacía hasta que entra a una: aparecer afuera no es haberse ido.
var _zone: PlayZone = null
var _shade: ColorRect
var _message: VBoxContainer
var _count: Label
var _fade: Tween


func _init(p: Player) -> void:
	player = p
	name = "PlayerLimits"
	# Sobre los trucos y la ayuda de teclas, debajo del panel de debug y los menús
	layer = 4


func _ready() -> void:
	_build()
	var _discard := player.respawned.connect(_on_respawned)


func _physics_process(delta: float) -> void:
	var feet := player.global_position
	if player.ground_effects.touched() == Ground.Type.PIT \
			or feet.y < player.respawn_transform.origin.y - LOST_DEPTH:
		_send_back(Reason.PIT)
		return
	var inside := PlayZone.at(get_tree(), feet)
	if inside:
		_zone = inside
		time_left = INF
	elif is_instance_valid(_zone):
		time_left = minf(time_left, _zone.seconds) - delta
		if time_left <= 0.0:
			_send_back(Reason.OUT_OF_ZONE)
	else:
		time_left = INF


func _process(_delta: float) -> void:
	var outside := is_finite(time_left)
	_message.visible = outside
	if outside:
		_count.text = str(ceili(time_left))
	for zone: PlayZone in get_tree().get_nodes_in_group(PlayZone.GROUP):
		zone.show_border(player.global_position, outside)


func _send_back(reason: Reason) -> void:
	player.trick_feed.clear()
	# Vuelve como estaba: arriba de la patineta o a pie
	player.respawn(player.on_board)
	_shade.color.a = 1.0
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_shade, ^"color:a", 0.0, FADE_SECONDS).set_trans(Tween.TRANS_SINE)
	sent_back.emit(reason)


## También cuando lo mueve el panel de debug: en el lugar nuevo se empieza de cero.
func _on_respawned() -> void:
	_zone = null
	time_left = INF


# --- Armado ------------------------------------------------------------------------------------

func _build() -> void:
	_shade = ColorRect.new()
	_shade.name = "Shade"
	_shade.color = Color(0, 0, 0, 0)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_message = VBoxContainer.new()
	_message.name = "Message"
	_message.theme = HUD_THEME
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.add_theme_constant_override(&"separation", -8)
	_message.visible = false
	add_child(_message)
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.offset_top = BLOCK_TOP
	_add_label("HUD_ZONE_RETURN", TITLE_FONT_SIZE)
	_count = _add_label("", COUNT_FONT_SIZE)


func _add_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override(&"font", load(UIPalette.HUD_FONT_BOLD) as Font)
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", WARNING_COLOR)
	label.add_theme_constant_override(&"outline_size", 8)
	_message.add_child(label)
	return label
