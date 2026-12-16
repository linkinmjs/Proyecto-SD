class_name ContactCursor
extends Control
## The row of contacts that comes in from the left edge of the screen and points at the row in
## use: the focused control, or the one under the mouse. Every menu screen has one, so the eye
## always finds where it is in the same place, without boxes around the options.


const COUNT := 6
const PAD := Vector2(10, 26)
const PITCH := 17.0
## Empty space between the contacts and the content
const GAP := 30.0
## How fast the contact next to the content catches up with the row, and the last one behind
## it (per second). The first settles in about 0.15 s.
const SPEED := 24.0
const SPEED_LAST := 14.0
## Taller controls (a page of text, a list) are not a row: the cursor stays at the title
const MAX_ROW_HEIGHT := 120.0

var owner_screen: MenuScreen = null

## Height of each contact. The first one is the closest to the content.
var _y := PackedFloat32Array()
var _target := -1.0
var _rest: Control = null


func _ready() -> void:
	top_level = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	if owner_screen == null or not owner_screen.is_visible_in_tree():
		return
	var context := UI.get_active_context()
	# A screen that opens over this one brings its own cursor. A dialog does not.
	var covered := context != owner_screen and context is MenuScreen
	modulate.a = 0.0 if covered else owner_screen.modulate.a
	if context == owner_screen:
		_update_target()
	if _target >= 0.0:
		_follow(delta)


func _follow(delta: float) -> void:
	if _y.is_empty():
		var _discard := _y.resize(COUNT)
		_y.fill(_target)
		queue_redraw()
		return
	for i in COUNT:
		if _y[i] == _target:
			continue
		var speed := lerpf(SPEED, SPEED_LAST, float(i) / (COUNT - 1))
		_y[i] = lerpf(_y[i], _target, 1.0 - exp(-speed * delta))
		if absf(_y[i] - _target) < 0.25:
			_y[i] = _target
		queue_redraw()


func _draw() -> void:
	for i in _y.size():
		var x := UIPalette.SCREEN_MARGIN_H - GAP - PAD.x - i * PITCH
		var color := UIPalette.ACCENT
		if i > 0:
			color = Color(UIPalette.CONTACT, lerpf(0.95, 0.25, float(i - 1) / (COUNT - 2)))
		Contacts.draw(self, Rect2(Vector2(x, _y[i] - PAD.y / 2.0), PAD), color)


func _update_target() -> void:
	var row := _current_row()
	if row:
		_target = _center_of(row)
	elif _target < 0.0:
		var rest := _get_rest()
		if rest and rest.size.y > 0.0:
			_target = _center_of(rest)


## The row in use, or null to stay where it is.
func _current_row() -> Control:
	var control := get_viewport().gui_get_focus_owner()
	if control == null and UI.is_using_mouse():
		control = get_viewport().gui_get_hovered_control()
		if control and control.focus_mode == Control.FOCUS_NONE:
			control = null
	if control == null or not owner_screen.is_ancestor_of(control) or control is ScrollBar:
		return null
	if control.size.y > MAX_ROW_HEIGHT:
		return _get_rest()
	return control


func _get_rest() -> Control:
	if _rest == null:
		_rest = owner_screen.get_cursor_rest()
	return _rest


func _center_of(control: Control) -> float:
	return control.get_global_rect().get_center().y
