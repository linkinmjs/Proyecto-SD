extends MenuScreen
## Sólo se decodifica la toma seleccionada. No se carga todo el archivo en VRAM.
const MONO := preload(UIPalette.FONT_MONO)
const HAND := preload(UIPalette.FONT_HAND)
var folder := PhotoRoll.DIRECTORY
var files: PackedStringArray
var index := 0
var picture: Texture2D
@onready var data := $Row/Data as VBoxContainer
@onready var panel := $Row/Photo as Control


func _ready() -> void:
	files = PhotoRoll.files(folder)
	data.get_node("Nav").visible = files.size() > 1
	initial_focus = $Row/Data/Nav/Next if files.size() > 1 else $Row/Data/Back
	super()
	bind_back_button($Row/Data/Back)
	$Row/Data/Nav/Prev.pressed.connect(_move.bind(-1))
	$Row/Data/Nav/Next.pressed.connect(_move.bind(1))
	$Row/Data/Index.add_theme_font_override("font", MONO)
	$Row/Data/Index.add_theme_color_override("font_color", UIPalette.ACCENT)
	$Row/Data/Subject.add_theme_font_override("font", preload(UIPalette.FONT_TITLE))
	$Row/Data/Subject.add_theme_font_size_override("font_size", 58)
	$Row/Data/Info.add_theme_color_override("font_color", UIPalette.TEXT_2)
	panel.draw.connect(_print_photo)
	_move(0)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or files.size() < 2 or event.is_echo():
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_move(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			get_viewport().set_input_as_handled()


func _move(step: int) -> void:
	var count := files.size()
	index = posmod(index + step, maxi(1, count))
	$Row/Data/Index.text = "SD   /   %03d   —   %03d" % [mini(index + 1, count), count]
	picture = null
	panel.queue_redraw()
	if files.is_empty():
		$Row/Data/Subject.text = "ARCHIVE_EMPTY"
		$Row/Data/Info.text = "ARCHIVE_GUIDE"
		return
	var parts := files[index].get_basename().split("__")
	var stamp := parts[0].split("T")
	var date := stamp[0]
	if stamp.size() == 2:
		date += "   " + stamp[1].replace("-", ":")
	var info := LevelCatalog.get_title(parts[1]) + "\n" + date
	if parts[2] in ["SCHOOL", "SHELTER", "DESKS"] and parts[1] == "chapter_3":
		info += "\n\n" + tr("MEMORY_" + parts[2])
	$Row/Data/Info.text = info
	var subject := "FREE" if parts[2].begins_with("free") else parts[2]
	var image := Image.new()
	if image.load_jpg_from_buffer(FileAccess.get_file_as_bytes(folder.path_join(files[index]))) != OK:
		$Row/Data/Subject.text = "ARCHIVE_ERROR"
		return
	picture = ImageTexture.create_from_image(image)
	$Row/Data/Subject.text = "PHOTO_" + subject


func _print_photo() -> void:
	var width := minf(panel.size.x - 28.0, (panel.size.y - 100.0) * 16.0 / 9.0)
	if width < 1.0:
		return
	var dim := Vector2(width, width * 9.0 / 16.0)
	var rect := Rect2((panel.size - dim) * 0.5 - Vector2(0, 20), dim)
	var mat := rect.grow_individual(12, 12, 12, 56)
	panel.draw_rect(mat.grow(6), Color(0.03, 0.03, 0.04, 0.45))
	panel.draw_rect(mat, UIPalette.TAPE if picture else UIPalette.SURFACE_ALT)
	if picture:
		panel.draw_texture_rect(picture, rect, false)
		panel.draw_string(HAND, rect.end + Vector2(-width, 39), tr($Row/Data/Subject.text),
				HORIZONTAL_ALIGNMENT_LEFT, width, 35, UIPalette.INK)
	else:
		panel.draw_rect(rect, UIPalette.BG)
		for i in 4:
			var d := Vector2.RIGHT.rotated(i * PI / 2.0)
			var p := rect.get_center() + (d + d.orthogonal()) * 65.0
			panel.draw_polyline(PackedVector2Array([p - d * 32, p, p - d.orthogonal() * 32]), UIPalette.CONTACT, 4)
