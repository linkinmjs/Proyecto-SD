class_name MissionHud
extends CanvasLayer
## El reloj, las memorias que ya tiene y cuánto falta para extraer. En las dos vistas, arriba al
## centro (en la del dron queda sobre la brújula).

const HUD_THEME := preload("res://gui/theme/hud_theme.tres")
const TOP := 18.0
const HURRY_SECONDS := 30.0
const HURRY_COLOR := Color("#FF5A4E")
const CARD_SIZE := Vector2(16, 20)

var _mission: Mission
var _time: Label
var _cards: Control
var _message: Label


func _init(mission: Mission) -> void:
	_mission = mission
	name = "MissionHud"
	layer = 3


func _ready() -> void:
	var root := VBoxContainer.new()
	root.name = "Root"
	root.theme = HUD_THEME
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override(&"separation", 2)
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.offset_top = TOP

	var row := HBoxContainer.new()
	row.name = "Row"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 16)
	root.add_child(row)
	_time = _add_label(row, "Time", 30)
	_cards = Control.new()
	_cards.name = "Cards"
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_cards)
	var _discard := _cards.draw.connect(_draw_cards)
	_message = _add_label(root, "Message", 20)
	_message.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED


func _process(_delta: float) -> void:
	var seconds := ceili(_mission.time_left)
	_time.text = "%d:%02d" % [seconds / 60, seconds % 60]
	_time.modulate = HURRY_COLOR if _mission.time_left <= HURRY_SECONDS else Color.WHITE
	_cards.custom_minimum_size = Vector2(_mission.total * (CARD_SIZE.x + 6.0) - 6.0, CARD_SIZE.y)
	_cards.queue_redraw()
	if not _mission.show_objective_text:
		_message.text = ""
	elif _mission.extracting > 0.0:
		_message.text = tr("MISSION_EXTRACTING") % roundi(_mission.extracting * 100.0)
	elif _mission.count() >= _mission.total and _mission.total > 0:
		var missing := _mission.needs_photo and not _mission.roll.has_evidence()
		_message.text = tr("PHOTO_MISSING" if missing else "MISSION_GO_EXTRACT")
	else:
		_message.text = ""


## Una tarjetita por memoria, llena si ya la consiguió.
func _draw_cards() -> void:
	if not _mission.show_objective_text and _mission.extracting > 0.0:
		var bar := Rect2(0, CARD_SIZE.y + 6, _cards.size.x, 4)
		_cards.draw_rect(bar, Color(0, 0, 0, 0.5))
		bar.size.x *= _mission.extracting
		_cards.draw_rect(bar, UIPalette.ACCENT)
	for i in _mission.total:
		var at := Vector2(i * (CARD_SIZE.x + 6.0), 0.0)
		var shape := PackedVector2Array([at + Vector2(5, 0), at + Vector2(CARD_SIZE.x, 0), at + CARD_SIZE,
				at + Vector2(0, CARD_SIZE.y), at + Vector2(0, 5)])
		if i < _mission.count():
			_cards.draw_colored_polygon(shape, UIPalette.ACCENT)
		else:
			_cards.draw_colored_polygon(shape, Color(0, 0, 0, 0.35))
			shape.append(shape[0])
			_cards.draw_polyline(shape, Color(1, 1, 1, 0.7), 1.5, true)


func _add_label(parent: Control, label_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override(&"font", load(UIPalette.HUD_FONT_BOLD) as Font)
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_constant_override(&"outline_size", 6)
	parent.add_child(label)
	return label
