extends Control
## Pequeño escenario de píxeles. El botón de giro recorre las vistas del juego.

var look := Vector3i.ZERO
var angle := 0
var _frame: Texture2D


func update_preview(profile: Vector3i, turn := false) -> void:
	look = profile
	angle = (angle + 1) % 4 if turn else 0
	_frame = Creature.frame(look, angle in [1, 2])
	queue_redraw()


func _draw() -> void:
	if not _frame:
		return
	var ink := Color("#101725")
	var accent: Color = Creature.COLORS[look.y]
	var center := size.x / 2.0
	draw_rect(Rect2(Vector2.ZERO, size), Color("#142439"))
	for x in range(0, int(size.x), 40):
		draw_line(Vector2(x, 0), Vector2(x, 350), Color("#20354a"), 2)
	for y in range(0, 351, 40):
		draw_line(Vector2(0, y), Vector2(size.x, y), Color("#20354a"), 2)
	draw_circle(Vector2(center, 205), 161, Color(accent, 0.14))
	draw_arc(Vector2(center, 205), 170, PI * 0.89, PI * 2.11, 80, Color(accent, 0.55), 3)
	for side in [-1, 1]:
		for i in 3:
			var pos := Vector2(center + side * (224 + i * 36) - 18, 302 - i * 56)
			draw_texture_rect(BlockKit.TILE, Rect2(pos, Vector2(36, 54 + i * 56)), false, Color("#56728a"))
			draw_rect(Rect2(pos, Vector2(36, 4)), accent)
	draw_texture_rect(BlockKit.POOL, Rect2(0, 356, size.x, 84), true, Color("#3c5671"))
	draw_rect(Rect2(0, 354, size.x, 5), accent)
	# Tabla y ruedas a escala entera, en el mismo plano que los pies.
	for side in [-1, 1]:
		draw_rect(Rect2(center + side * 92 - 14, 357, 28, 24), ink)
		draw_rect(Rect2(center + side * 92 - 8, 362, 16, 13), BlockKit.GOLD)
		draw_rect(Rect2(center + side * 144 - 12, 332, 24, 16), ink)
	draw_rect(Rect2(center - 140, 340, 280, 20), ink)
	draw_rect(Rect2(center - 136, 346, 272, 7), BlockKit.GOLD)
	draw_set_transform(Vector2(center, 340), 0, Vector2(-1 if angle >= 2 else 1, 1))
	draw_texture_rect(_frame, Rect2(-168, -336, 336, 336), false)
	draw_set_transform(Vector2.ZERO)
	for i in 4:
		draw_rect(Rect2(center - 47 + i * 25, 406, 19, 6), accent if i == angle else ink)
