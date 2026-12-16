class_name TapeLabel
extends Control
## A strip of masking tape with something written on it by hand, to identify a card. Never an
## option, a value or an instruction. The text is written as it is, without translation.


const PADDING := Vector2(30, 5)
## Depth and width of the teeth left by tearing the tape
const TOOTH := Vector2(4, 7)
## Extra space between characters: the marker font packs the digits together
const SPACING := 3

@export var text := "":
	set(value):
		text = value
		_fit()
@export var font_size := 52:
	set(value):
		font_size = value
		_fit()

static var _font: FontVariation = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = load(UIPalette.FONT_HAND)
		_font.spacing_glyph = SPACING
	var _discard := resized.connect(func() -> void: pivot_offset = size / 2.0)


func _fit() -> void:
	var written := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	custom_minimum_size = (written + PADDING * 2.0).ceil()
	size = custom_minimum_size
	queue_redraw()


func _draw() -> void:
	var tape := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0)])
	_tear(tape, size.x, 1.0)
	_tear(tape, 0.0, -1.0)
	draw_colored_polygon(tape, UIPalette.TAPE)
	tape.append_array([tape[0], tape[1]])
	draw_polyline(tape, UIPalette.TAPE, 1.5, true)
	# The light catches the fold of the tape
	draw_rect(Rect2(0.0, size.y * 0.5, size.x, size.y * 0.5), Color(UIPalette.TAPE_PRESSED, 0.18))
	var baseline := (size.y - _font.get_height(font_size)) / 2.0 + _font.get_ascent(font_size)
	draw_string(_font, Vector2(PADDING.x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, UIPalette.INK)


## Adds the torn end at `x`, going down (`direction` 1) on the right or up (-1) on the left.
func _tear(points: PackedVector2Array, x: float, direction: float) -> void:
	var teeth := int(size.y / TOOTH.y)
	for i in range(1, teeth):
		var t := float(i) / teeth
		var depth := TOOTH.x * (1.0 if i % 2 else 0.25)
		var y := size.y * (t if direction > 0.0 else 1.0 - t)
		var _discard := points.append(Vector2(x + direction * depth, y))
	if direction > 0.0:
		var _corner := points.append(size)
		_corner = points.append(Vector2(0.0, size.y))
