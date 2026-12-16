class_name ContactProgress
extends Control
## Loading bar as wide as the screen: the contacts of the card, read one by one. The one being
## read never stops beating, so a long step does not look like a freeze.


## Height of the line across the screen, from the top (0) to the bottom (1)
const FLOOR_Y := 0.80
const PAD := Vector2(22, 72)
const PITCH := 35.0
const SPEED := 5.0
const BEAT_SPEED := 4.5

## 0 to 100
var value := 0.0

var _shown := 0.0
var _time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, PAD.y)


func reset() -> void:
	value = 0.0
	_shown = 0.0
	_time = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_shown = lerpf(_shown, value, 1.0 - exp(-SPEED * delta))
	queue_redraw()


func _draw() -> void:
	var count := ceili(size.x / PITCH)
	var reading := mini(int(count * _shown / 100.0), count - 1)
	var beat := 0.5 + 0.5 * cos(_time * BEAT_SPEED)
	for i in count:
		var color := UIPalette.CONTACT_OFF
		if i < reading:
			color = UIPalette.CONTACT
		elif i == reading:
			color = UIPalette.CONTACT.lerp(UIPalette.ACCENT_HOVER, beat)
		Contacts.draw(self, Rect2(Vector2(i * PITCH, (size.y - PAD.y) / 2.0), PAD), color)
