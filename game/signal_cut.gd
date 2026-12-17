class_name SignalCut
extends CanvasLayer
## La muerte, sin mostrarla: la imagen se corta como una señal de video que se pierde. Tapa todo
## menos los menús.

const SHADER := preload("res://drone/fpv_camera/analog_video.gdshader")
const SOUND := preload("res://assets/audio/game/signal_lost.wav")
const HUD_THEME := preload("res://gui/theme/hud_theme.tres")
## Sobre todos los HUD, debajo del panel de debug (50) y los menús (60)
const CUT_LAYER := 10
const CUT_SECONDS := 0.18
const FIELD_RATE := 30.0

var _material: ShaderMaterial = null
var _picture: ColorRect = null
var _message: Label = null
var _time := 0.0
var _tween: Tween = null


func _ready() -> void:
	layer = CUT_LAYER
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_picture = ColorRect.new()
	_picture.name = "Picture"
	_picture.material = _material
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_message = Label.new()
	_message.name = "Message"
	_message.theme = HUD_THEME
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_font_override(&"font", load(UIPalette.HUD_FONT_BOLD) as Font)
	_message.add_theme_font_size_override(&"font_size", 34)
	_message.add_theme_constant_override(&"outline_size", 10)
	add_child(_message)
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	visible = false
	set_process(false)


func _process(delta: float) -> void:
	_time += delta
	_material.set_shader_parameter(&"field", int(_time * FIELD_RATE) % (1 << 16))


## Corta la imagen y la deja en nieve, con un mensaje opcional (clave de traducción).
func cut(message_key := &"") -> void:
	_message.text = String(message_key)
	visible = true
	set_process(true)
	Sfx.play(self, SOUND)
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_set_loss, 0.25, 1.0, CUT_SECONDS)


## Vuelve la imagen.
func restore(seconds := 0.5) -> void:
	_message.text = ""
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_set_loss, 1.0, 0.0, seconds)
	_tween.tween_callback(func() -> void:
		visible = false
		set_process(false))


func is_cut() -> bool:
	return visible


func _set_loss(value: float) -> void:
	_material.set_shader_parameter(&"loss", value)
