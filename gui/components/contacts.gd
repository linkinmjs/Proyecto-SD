class_name Contacts
## Draws the gold contacts of a memory card: brass while they wait, amber for the one in use.
## They are the mark of the interface (see `ContactCursor` and `ContactProgress`).


const RADIUS := 2

static var _box: StyleBoxFlat = null


static func draw(ci: CanvasItem, rect: Rect2, color: Color) -> void:
	if _box == null:
		_box = StyleBoxFlat.new()
		_box.set_corner_radius_all(RADIUS)
	_box.bg_color = color
	ci.draw_style_box(_box, rect)
