class_name MemoryCard
extends Control
## The memory card of the main menu. Its label shows a neighborhood with a building missing,
## and the only light is in the window of that building: it turns on once, the first time the
## menu opens, and stays on.


const CARD_SIZE := Vector2(468, 624)
const CORNER_CUT := 92
const TILT := 5.0
## Center of the card, as a fraction of the screen
const PLACE := Vector2(0.735, 0.485)
## The printed label, inside the card
const PRINT := Rect2(40, 148, 388, 420)
const LIGHT_DELAY := 0.7
const LIGHT_TIME := 1.1
## What is written on the tape: a number, like a date, and nothing else
const CARD_ID := "ID 20271315"

static var _already_lit := false
static var _glow: GradientTexture2D = null

var _light := 0.0:
	set(value):
		_light = value
		queue_redraw()


func _ready() -> void:
	top_level = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = PLACE.x
	anchor_right = PLACE.x
	anchor_top = PLACE.y
	anchor_bottom = PLACE.y
	offset_left = -CARD_SIZE.x / 2.0
	offset_right = CARD_SIZE.x / 2.0
	offset_top = -CARD_SIZE.y / 2.0
	offset_bottom = CARD_SIZE.y / 2.0
	pivot_offset = CARD_SIZE / 2.0
	rotation_degrees = TILT

	var tape := TapeLabel.new()
	tape.text = CARD_ID
	tape.rotation_degrees = -TILT - 2.5
	add_child(tape)
	tape.position = Vector2((CARD_SIZE.x - tape.size.x) / 2.0, PRINT.end.y - 96.0)

	if _already_lit:
		_light = 1.0
		return
	_already_lit = true
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	var _step := tween.tween_property(self, "_light", 1.0, LIGHT_TIME).set_delay(LIGHT_DELAY)


func _draw() -> void:
	_draw_body()
	draw_set_transform(PRINT.position)
	_draw_sky()
	_draw_far_city()
	_draw_missing_building()
	_draw_near_city()
	draw_rect(Rect2(Vector2.ZERO, PRINT.size), UIPalette.BORDER, false, 2.0, true)
	draw_set_transform(Vector2.ZERO)


func _draw_body() -> void:
	var body := ThemeBuilder.flat(UIPalette.SURFACE_ALT, 10, Vector4.ZERO, UIPalette.BORDER, 2)
	body = ThemeBuilder.notched(body, CORNER_CUT)
	body.shadow_color = UIPalette.SHADOW
	body.shadow_size = 36
	body.shadow_offset = Vector2(0, 14)
	draw_style_box(body, Rect2(Vector2.ZERO, CARD_SIZE))
	# The lock on the side, open: this card can still be written
	draw_rect(Rect2(-2, 168, 11, 78), UIPalette.BG)
	draw_style_box(ThemeBuilder.flat(UIPalette.BORDER_STRONG, 2), Rect2(-3, 172, 10, 30))
	var font: Font = load(UIPalette.FONT_TITLE)
	draw_string(font, Vector2(PRINT.position.x - 2.0, 116.0), "SD", HORIZONTAL_ALIGNMENT_LEFT, -1,
			96, UIPalette.BORDER_STRONG)


func _draw_sky() -> void:
	var area := PRINT.size
	draw_polygon([Vector2.ZERO, Vector2(area.x, 0), area, Vector2(0, area.y)],
			[UIPalette.CARD_SKY_TOP, UIPalette.CARD_SKY_TOP,
			UIPalette.CARD_SKY_BOTTOM, UIPalette.CARD_SKY_BOTTOM])


func _draw_far_city() -> void:
	# Left edge and roof of each building, up to the next one
	var roofs: Array[Vector2] = [Vector2(0, 262), Vector2(38, 238), Vector2(80, 284),
			Vector2(132, 268), Vector2(170, 300), Vector2(206, 276), Vector2(238, 252),
			Vector2(286, 290), Vector2(330, 258), Vector2(362, 280)]
	for i in roofs.size():
		var end := roofs[i + 1].x if i + 1 < roofs.size() else PRINT.size.x
		_block(roofs[i].x, end, roofs[i].y, UIPalette.CARD_CITY_FAR)


## Only its outline, in chalk, and one lit window.
func _draw_missing_building() -> void:
	var left := 158.0
	var right := 246.0
	var roof := 112.0
	var chalk := Color(UIPalette.TEXT, 0.5)
	draw_dashed_line(Vector2(left, 330), Vector2(left, roof), chalk, 2.0, 9.0, true, true)
	draw_dashed_line(Vector2(left, roof), Vector2(right, roof), chalk, 2.0, 9.0, true, true)
	draw_dashed_line(Vector2(right, roof), Vector2(right, 330), chalk, 2.0, 9.0, true, true)

	var window := Rect2(206, 176, 20, 28)
	draw_texture_rect(_get_glow(), window.grow(62.0), false, Color(1, 1, 1, _light))
	draw_rect(window, Color(UIPalette.ACCENT, _light))
	draw_rect(window, chalk.lerp(UIPalette.ACCENT, _light), false, 2.0, true)


static func _get_glow() -> GradientTexture2D:
	if _glow == null:
		var gradient := Gradient.new()
		gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		gradient.set_color(0, Color(UIPalette.ACCENT, 0.42))
		gradient.set_color(1, Color(UIPalette.ACCENT, 0.0))
		gradient.add_point(0.4, Color(UIPalette.ACCENT, 0.13))
		_glow = GradientTexture2D.new()
		_glow.gradient = gradient
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128
	return _glow


func _draw_near_city() -> void:
	var dark := UIPalette.CARD_CITY_NEAR
	_block(0, 86, 206, dark)
	_tank(Vector2(34, 206), dark)
	_antenna(Vector2(70, 206), 54.0, dark)
	_windows(Vector2(16, 232), 3, 3)

	_block(86, 158, 268, dark)
	_clothesline(Vector2(92, 268), Vector2(152, 268), dark)

	# The wall of the empty lot
	_block(158, 246, 366, dark)

	_block(246, 322, 178, dark)
	_antenna(Vector2(264, 178), 40.0, dark)
	_windows(Vector2(262, 204), 3, 4)

	_block(322, PRINT.size.x, 236, dark)
	_tank(Vector2(356, 236), dark)
	_windows(Vector2(338, 262), 2, 2)


func _block(left: float, right: float, roof: float, color: Color) -> void:
	draw_rect(Rect2(left, roof, right - left, PRINT.size.y - roof), color)


func _windows(origin: Vector2, columns: int, rows: int) -> void:
	for x in columns:
		for y in rows:
			draw_rect(Rect2(origin + Vector2(x * 21, y * 30), Vector2(11, 16)), UIPalette.CARD_WINDOW)


func _tank(base: Vector2, color: Color) -> void:
	for x: float in [-13.0, 11.0]:
		draw_rect(Rect2(base.x + x, base.y - 16, 3, 16), color)
	draw_rect(Rect2(base.x - 17, base.y - 46, 34, 32), color)
	draw_colored_polygon([base + Vector2(-19, -46), base + Vector2(0, -56), base + Vector2(19, -46)],
			color)


func _antenna(base: Vector2, height: float, color: Color) -> void:
	draw_line(base, base + Vector2(0, -height), color, 2.0, true)
	for i in 3:
		var y := -height + 4.0 + i * 8.0
		var half := 12.0 - i * 2.5
		draw_line(base + Vector2(-half, y), base + Vector2(half, y), color, 2.0, true)


func _clothesline(from: Vector2, to: Vector2, color: Color) -> void:
	var up := Vector2(0, -34)
	draw_line(from, from + up, color, 2.5, true)
	draw_line(to, to + up, color, 2.5, true)
	var sag := (from + to) / 2.0 + up + Vector2(0, 5)
	draw_polyline([from + up, sag, to + up], color, 1.5, true)
	var cloth := Color(UIPalette.TAPE, 0.6)
	draw_rect(Rect2(from.x + 9, sag.y - 2, 12, 17), cloth)
	draw_rect(Rect2(from.x + 25, sag.y, 9, 12), Color(UIPalette.TAPE, 0.4))
	draw_rect(Rect2(from.x + 38, sag.y - 2, 13, 20), cloth)
