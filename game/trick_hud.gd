class_name TrickHud
extends CanvasLayer
## Lo que se ve de los trucos: la línea de los últimos que se hicieron, por nombre. Es solo
## informativa. Si el último se sostiene (grind, wallride) lleva al lado cuántos segundos va, y
## cuando la línea se vacía, se desvanece.
##
## Observa una o varias líneas (`watch`): la del skate y la del dron. Muestra la del último truco.

## Del centro de la pantalla al borde de arriba de la línea: queda debajo del medidor de
## equilibrio y arriba de la barra de velocidad y de los sticks del dron
const BLOCK_TOP := 228.0
const BLOCK_WIDTH := 640.0
## Más ancha, la línea de nombres pisaría las cintas laterales del dron
const NAMES_MAX_WIDTH := 600.0
const NAMES_FONT_SIZE := 26
## Al recortar la línea se reserva el ancho de este valor para los segundos, que siguen
## creciendo mientras se sostiene el truco
const SECONDS_SAMPLE := 88.8

const SEPARATOR := " + "
const ELLIPSIS := "…"
const HIGHLIGHT := Color("#FFD23F")
const POP_SCALE := 1.18
const POP_SECONDS := 0.2
const FADE_SECONDS := 0.6

const HUD_THEME := preload("res://gui/theme/hud_theme.tres")

var _feeds: Array[TrickFeed] = []
## La línea del último truco
var _shown: TrickFeed = null
var _names_dirty := true

var _root: Control
var _block: HBoxContainer
var _names_previous: Label
var _names_last: Label
var _seconds: Label
var _pop_tween: Tween
var _fade_tween: Tween


func _init() -> void:
	layer = 3


func _ready() -> void:
	_build()


## Empieza a mostrar una línea. Se puede llamar con varias, antes o después de `_ready`.
func watch(feed: TrickFeed) -> void:
	if feed == null or feed in _feeds:
		return
	_feeds.append(feed)
	var _discard := feed.trick_added.connect(_on_trick_added.bind(feed))
	_discard = feed.cleared.connect(_on_cleared.bind(feed))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_names_dirty = true


func _process(_delta: float) -> void:
	for i in range(_feeds.size() - 1, -1, -1):
		if not is_instance_valid(_feeds[i]):
			_feeds.remove_at(i)
	if not is_instance_valid(_shown):
		_shown = null
		_block.visible = false
	# Si la del último truco ya se vació y hay otra abierta, se muestra esa (después de que la
	# que se vació termine de desvanecerse)
	if (_shown == null or not _shown.is_open()) and not _block.visible:
		for feed in _feeds:
			if feed.is_open():
				_set_shown(feed)
				break
	if _shown != null and _shown.is_open():
		if not _block.visible:
			_appear()
		_update_line()


func _set_shown(feed: TrickFeed) -> void:
	if feed != _shown:
		_shown = feed
		_names_dirty = true


# --- Eventos ---------------------------------------------------------------------------------

func _on_trick_added(_entry: TrickFeed.Entry, feed: TrickFeed) -> void:
	_set_shown(feed)
	_names_dirty = true
	if not is_node_ready():
		return
	_appear()
	_update_line()
	_pop()


func _on_cleared(feed: TrickFeed) -> void:
	if feed == _shown and is_node_ready():
		_fade_out()


# --- Línea -------------------------------------------------------------------------------------

func _update_line() -> void:
	var last := _shown.entries[-1]
	var sustained := last.seconds > 0.0
	if sustained != _seconds.visible:
		_seconds.visible = sustained
		_names_dirty = true
	if sustained:
		_seconds.text = _format_seconds(last.seconds)
	if _names_dirty:
		_update_names()


## Los nombres traducidos unidos por " + "; los repetidos seguidos van juntos ("Roll x2").
## Si no entran se muestran los últimos con "…" adelante. El último va destacado.
func _update_names() -> void:
	_names_dirty = false
	var groups: Array[String] = []
	var last_id := &""
	var repeats := 0
	for entry in _shown.entries:
		var trick_name := tr(entry.trick.name_key)
		if entry.trick.id == last_id:
			repeats += 1
			groups[-1] = "%s x%d" % [trick_name, repeats]
		else:
			last_id = entry.trick.id
			repeats = 1
			groups.append(trick_name)
	var last: String = groups.pop_back()
	var font := _names_previous.get_theme_font(&"font")
	var budget := NAMES_MAX_WIDTH - _text_width(font, last)
	if _seconds.visible:
		budget -= _text_width(font, _format_seconds(SECONDS_SAMPLE))
	var previous := ""
	var cut := false
	for i in range(groups.size() - 1, -1, -1):
		var candidate := groups[i] + SEPARATOR + previous
		var prefix := (ELLIPSIS + SEPARATOR) if i > 0 else ""
		if _text_width(font, prefix + candidate) > budget:
			cut = true
			break
		previous = candidate
	if cut:
		previous = ELLIPSIS + SEPARATOR + previous
	_names_previous.text = previous
	_names_previous.visible = not previous.is_empty()
	_names_last.text = last


## 1.84 -> " 1.8 s", pegado al nombre del truco
func _format_seconds(seconds: float) -> String:
	return " %.1f %s" % [seconds, tr("HUD_UNIT_S")]


func _text_width(font: Font, text: String) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAMES_FONT_SIZE).x


func _pop() -> void:
	if _pop_tween:
		_pop_tween.kill()
	_block.pivot_offset = Vector2(_block.size.x, _block.get_combined_minimum_size().y) / 2.0
	_block.scale = Vector2.ONE * POP_SCALE
	_pop_tween = create_tween()
	_pop_tween.tween_property(_block, ^"scale", Vector2.ONE, POP_SECONDS) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _appear() -> void:
	if _fade_tween:
		_fade_tween.kill()
		_fade_tween = null
	_block.modulate.a = 1.0
	_block.visible = true


## La línea se vació: se apaga mostrando lo último que tuvo.
func _fade_out() -> void:
	if _fade_tween:
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_block, ^"modulate:a", 0.0, FADE_SECONDS) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_fade_tween.tween_callback(_block.hide)


# --- Armado ------------------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.theme = HUD_THEME
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bold := load(UIPalette.HUD_FONT_BOLD) as Font

	_block = HBoxContainer.new()
	_block.name = "Line"
	_block.alignment = BoxContainer.ALIGNMENT_CENTER
	_block.add_theme_constant_override(&"separation", 0)
	_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_block)
	_block.anchor_left = 0.5
	_block.anchor_right = 0.5
	_block.anchor_top = 0.5
	_block.anchor_bottom = 0.5
	_block.offset_left = -BLOCK_WIDTH / 2.0
	_block.offset_right = BLOCK_WIDTH / 2.0
	_block.offset_top = BLOCK_TOP
	_block.offset_bottom = BLOCK_TOP
	_block.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_names_previous = _make_label("Previous", bold)
	_block.add_child(_names_previous)
	_names_last = _make_label("Last", bold)
	_names_last.add_theme_color_override(&"font_color", HIGHLIGHT)
	_block.add_child(_names_last)
	_seconds = _make_label("Seconds", bold)
	_seconds.add_theme_color_override(&"font_color", HIGHLIGHT)
	_seconds.visible = false
	_block.add_child(_seconds)
	_block.visible = false


func _make_label(label_name: String, font: Font) -> Label:
	var label := Label.new()
	label.name = label_name
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", NAMES_FONT_SIZE)
	label.add_theme_constant_override(&"outline_size", 6)
	return label
