class_name TrickHud
extends CanvasLayer
## Lo que se ve de los trucos: la cadena abierta (nombres, puntos en juego por el
## multiplicador y cuánto falta para cobrarla), el resultado al cobrarla o perderla y el
## puntaje total.
##
## Observa una o varias cadenas (`watch`): la del skate y la del dron. Muestra la que tuvo el
## último evento; el total es la suma de todas.

## Del centro de la pantalla al borde de arriba del bloque de la cadena: queda debajo del
## medidor de equilibrio y arriba de la barra de velocidad y de los sticks del dron
const BLOCK_TOP := 228.0
const BLOCK_WIDTH := 640.0
## Más ancha, la línea de nombres pisaría las cintas laterales del dron
const NAMES_MAX_WIDTH := 600.0
const NAMES_FONT_SIZE := 26
const POINTS_FONT_SIZE := 48
const BAR_SIZE := Vector2(220, 4)
const SCORE_TOP := 22.0
const SCORE_KEY_FONT_SIZE := 18
const SCORE_FONT_SIZE := 24

const SEPARATOR := " + "
const ELLIPSIS := "…"
const HIGHLIGHT := Color("#FFD23F")
const BANKED_COLOR := Color("#5BE09A")
const LOST_COLOR := Color("#FF5A4E")
const RESULT_SECONDS := 1.2
const RESULT_RISE := 18.0
const POP_SCALE := 1.18
const POP_SECONDS := 0.2

const HUD_THEME := preload("res://gui/theme/hud_theme.tres")

var _chains: Array[TrickChain] = []
## La cadena del último evento
var _shown: TrickChain = null
var _names_dirty := true
var _score := -1

var _root: Control
var _block: VBoxContainer
var _names_previous: Label
var _names_last: Label
var _points: Label
var _bar_back: ColorRect
var _bar_fill: ColorRect
var _result: VBoxContainer
var _result_title: Label
var _result_points: Label
var _score_box: HBoxContainer
var _score_key: Label
var _score_value: Label
var _pop_tween: Tween
var _result_tween: Tween


func _init() -> void:
	layer = 3


func _ready() -> void:
	_build()
	_update_score()


## Empieza a mostrar una cadena. Se puede llamar con varias, antes o después de `_ready`.
func watch(chain: TrickChain) -> void:
	if chain == null or chain in _chains:
		return
	_chains.append(chain)
	var _discard := chain.trick_added.connect(_on_trick_added.bind(chain))
	_discard = chain.banked.connect(_on_banked.bind(chain))
	_discard = chain.lost.connect(_on_lost.bind(chain))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_names_dirty = true
		_score = -1


func _process(_delta: float) -> void:
	for i in range(_chains.size() - 1, -1, -1):
		if not is_instance_valid(_chains[i]):
			_chains.remove_at(i)
	if not is_instance_valid(_shown):
		_shown = null
	# Si la del último evento ya se cerró y hay otra abierta, se muestra esa (después del
	# resultado de la que se cerró)
	if (_shown == null or not _shown.is_open()) and not _result.visible:
		for chain in _chains:
			if chain.is_open():
				_set_shown(chain)
				break
	_update_block()
	_update_score()


func _set_shown(chain: TrickChain) -> void:
	if chain != _shown:
		_shown = chain
		_names_dirty = true


# --- Eventos ---------------------------------------------------------------------------------

func _on_trick_added(_entry: TrickChain.Entry, chain: TrickChain) -> void:
	_set_shown(chain)
	_names_dirty = true
	if not is_node_ready():
		return
	_hide_result()
	_update_block()
	_pop()


func _on_banked(points: int, _count: int, chain: TrickChain) -> void:
	_set_shown(chain)
	if is_node_ready():
		_update_block()
		_show_result("", "+" + format_points(points), BANKED_COLOR)


func _on_lost(points: int, _count: int, chain: TrickChain) -> void:
	_set_shown(chain)
	if is_node_ready():
		_update_block()
		_show_result(tr("HUD_CHAIN_LOST"), format_points(points), LOST_COLOR)


# --- Cadena abierta ----------------------------------------------------------------------------

func _update_block() -> void:
	var open := _shown != null and _shown.is_open()
	_block.visible = open
	if not open:
		return
	if _names_dirty:
		_update_names()
	_points.text = "%s x %d" % [format_points(_shown.get_base_points()), _shown.get_multiplier()]
	var fraction := 1.0
	if not _shown.held and _shown.window > 0.0:
		fraction = clampf(_shown.time_left / _shown.window, 0.0, 1.0)
	_bar_fill.size = Vector2(BAR_SIZE.x * fraction, BAR_SIZE.y)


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
	if groups.is_empty():
		_names_previous.text = ""
		_names_last.text = ""
		return
	var last: String = groups.pop_back()
	var font := _names_previous.get_theme_font(&"font")
	var budget := NAMES_MAX_WIDTH - _text_width(font, last)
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


# --- Resultado ---------------------------------------------------------------------------------

func _show_result(title: String, points: String, color: Color) -> void:
	_result_title.text = title
	_result_title.add_theme_color_override(&"font_color", color)
	_result_points.text = points
	_result_points.add_theme_color_override(&"font_color", color)
	_result.visible = true
	_result.modulate.a = 1.0
	if _result_tween:
		_result_tween.kill()
	# Se desvanece mientras sube un poco
	_result_tween = create_tween().set_parallel()
	_result_tween.tween_property(_result, ^"modulate:a", 0.0, RESULT_SECONDS) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_result_tween.tween_method(_set_result_top, BLOCK_TOP, BLOCK_TOP - RESULT_RISE, RESULT_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_result_tween.chain().tween_callback(_result.hide)


func _set_result_top(top: float) -> void:
	_result.offset_top = top
	_result.offset_bottom = top


func _hide_result() -> void:
	if _result_tween:
		_result_tween.kill()
		_result_tween = null
	_result.visible = false


# --- Puntaje total -----------------------------------------------------------------------------

func _update_score() -> void:
	var score := 0
	for chain in _chains:
		score += chain.total
	if score == _score:
		return
	_score = score
	_score_box.visible = score > 0
	_score_key.text = tr("HUD_SCORE")
	_score_value.text = format_points(score)


## 1250 -> "1 250"
static func format_points(points: int) -> String:
	var digits := str(absi(points))
	var groups := PackedStringArray()
	while digits.length() > 3:
		groups.insert(0, digits.right(3))
		digits = digits.left(digits.length() - 3)
	groups.insert(0, digits)
	return ("-" if points < 0 else "") + " ".join(groups)


# --- Armado ------------------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.theme = HUD_THEME
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bold := load(UIPalette.HUD_FONT_BOLD) as Font

	# Bloque de la cadena abierta
	_block = _make_block("Chain")
	var names := HBoxContainer.new()
	names.name = "Names"
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override(&"separation", 0)
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_block.add_child(names)
	_names_previous = _make_label("Previous", NAMES_FONT_SIZE, bold)
	names.add_child(_names_previous)
	_names_last = _make_label("Last", NAMES_FONT_SIZE, bold)
	_names_last.add_theme_color_override(&"font_color", HIGHLIGHT)
	names.add_child(_names_last)
	_points = _make_label("Points", POINTS_FONT_SIZE, bold, 8)
	_block.add_child(_points)
	var bar := Control.new()
	bar.name = "Bar"
	bar.custom_minimum_size = BAR_SIZE + Vector2(0, 6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_block.add_child(bar)
	_bar_back = _make_rect(bar, Color(0, 0, 0, 0.35), BAR_SIZE + Vector2(2, 2))
	_bar_back.anchor_left = 0.5
	_bar_back.anchor_right = 0.5
	_bar_back.offset_left = -BAR_SIZE.x / 2.0 - 1.0
	_bar_back.offset_right = BAR_SIZE.x / 2.0 + 1.0
	_bar_back.offset_top = 2.0
	_bar_back.offset_bottom = BAR_SIZE.y + 4.0
	_bar_fill = _make_rect(_bar_back, Color(1, 1, 1, 0.9), BAR_SIZE)
	_bar_fill.position = Vector2.ONE
	_block.visible = false

	# Lo que queda al cobrar o perder: en el mismo lugar, con el mismo alto de línea
	_result = _make_block("Result")
	_result_title = _make_label("Title", NAMES_FONT_SIZE, bold)
	_result_title.custom_minimum_size.y = bold.get_height(NAMES_FONT_SIZE)
	_result.add_child(_result_title)
	_result_points = _make_label("Points", POINTS_FONT_SIZE, bold, 8)
	_result.add_child(_result_points)
	_result.visible = false

	# Puntaje total, arriba al centro (en la vista del dron queda sobre la brújula)
	_score_box = HBoxContainer.new()
	_score_box.name = "Score"
	_score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_box.add_theme_constant_override(&"separation", 10)
	_score_box.modulate.a = 0.85
	_root.add_child(_score_box)
	_score_key = _make_label("Key", SCORE_KEY_FONT_SIZE, bold)
	_score_key.modulate.a = 0.8
	_score_box.add_child(_score_key)
	_score_value = _make_label("Value", SCORE_FONT_SIZE, bold)
	_score_box.add_child(_score_value)
	_score_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_score_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_score_box.offset_top = SCORE_TOP
	_score_box.visible = false


func _make_block(block_name: String) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.name = block_name
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_theme_constant_override(&"separation", 0)
	_root.add_child(block)
	block.anchor_left = 0.5
	block.anchor_right = 0.5
	block.anchor_top = 0.5
	block.anchor_bottom = 0.5
	block.offset_left = -BLOCK_WIDTH / 2.0
	block.offset_right = BLOCK_WIDTH / 2.0
	block.offset_top = BLOCK_TOP
	block.offset_bottom = BLOCK_TOP
	block.grow_horizontal = Control.GROW_DIRECTION_BOTH
	return block


func _make_label(label_name: String, font_size: int, font: Font, outline := 6) -> Label:
	var label := Label.new()
	label.name = label_name
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_constant_override(&"outline_size", outline)
	return label


func _make_rect(parent: Control, color: Color, rect_size: Vector2) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.size = rect_size
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect
