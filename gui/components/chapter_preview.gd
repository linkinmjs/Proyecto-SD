class_name ChapterPreview
extends Control
## Una foto tomada dentro del nivel. Se cambia con el foco o con el mouse.
## El catálogo sigue aceptando escenas nuevas sin foto ni ficha.

const TITLE := preload(UIPalette.FONT_TITLE)
const BODY := preload(UIPalette.FONT_REGULAR)
const MONO := preload(UIPalette.FONT_MONO)
const PLATES := {
	"chapter_1": preload("res://assets/levels/chapter_1.jpg"),
	"chapter_2": preload("res://assets/levels/chapter_2.jpg"),
	"chapter_3": preload("res://assets/levels/chapter_3.jpg"),
	"level_1": preload("res://assets/levels/level_1.jpg"),
	"sandbox": preload("res://assets/levels/sandbox.jpg"),
}
const ASPECT := 16.0 / 9.0
const TEXT_HEIGHT := 134.0
var selected := ""
var _tape := TapeLabel.new()
var _fade_in: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tape.font_size = 38
	_tape.rotation_degrees = -3.0
	add_child(_tape)


func show_level(id: String) -> void:
	if selected == id:
		return
	selected = id
	visible = PLATES.has(id)
	if not visible:
		return
	var number := LevelCatalog.CHAPTERS.find(id) + 1
	_tape.text = "SD   %02d" % number if number > 0 else "SD   /   TEST"
	if _fade_in:
		_fade_in.kill()
	modulate.a = 0.65
	_fade_in = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade_in.tween_property(self, "modulate:a", 1.0, 0.21)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	if not PLATES.has(selected):
		return
	var width := minf(size.x - 632.0, (size.y - TEXT_HEIGHT - 80.0) * ASPECT)
	if width < 480.0:
		_tape.hide()
		return
	var extent := Vector2(width, width / ASPECT)
	var start := Vector2(size.x - width, (size.y - extent.y - TEXT_HEIGHT) * 0.5 + 12.0).round()
	var photo := Rect2(start, extent)
	draw_rect(Rect2(start + Vector2(4, 9), extent).grow(10), UIPalette.SHADOW)
	draw_rect(photo.grow(8), UIPalette.SURFACE_ALT)
	draw_texture_rect(PLATES[selected], photo, false)
	draw_rect(photo, UIPalette.BORDER, false, 2.0)
	_tape.show()
	_tape.position = start + Vector2(28, -_tape.size.y * 0.55)

	var at := Vector2(start.x, photo.end.y + 77.0)
	var key := selected.to_upper()
	draw_string(TITLE, at, tr("ROUTE_" + key).to_upper(), HORIZONTAL_ALIGNMENT_LEFT,
			width - 275.0, 44, UIPalette.TEXT)
	var info := "01 SD  /  03:00"
	if selected == "sandbox":
		info = tr("ROUTE_FREE")
	elif selected == "level_1":
		info = "03 SD  /  05:00"
	draw_string(MONO, at - Vector2(0, 6), info, HORIZONTAL_ALIGNMENT_RIGHT, width, 21, UIPalette.ACCENT)
	draw_rect(Rect2(at + Vector2(0, 17), Vector2(width, 2)), UIPalette.BORDER)
	draw_string(BODY, at + Vector2(0, 56), tr("BRIEF_" + key), HORIZONTAL_ALIGNMENT_LEFT,
			width, 27, UIPalette.TEXT_2)
