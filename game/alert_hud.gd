class_name AlertHud
extends CanvasLayer
## Los avisos del momento, en las dos vistas: quién tiene en la mira al jugador, cuánto va la órbita
## de lo que está revisando su dron, y mensajes cortos («Dron perdido», «Esquivado»).

const HUD_THEME := preload("res://gui/theme/hud_theme.tres")
const DANGER := Color("#FF5A4E")
## Debajo de la brújula de la vista del dron
const THREAT_TOP := 186.0
const SCAN_TOP := 130.0
const NOTICE_TOP := 176.0
const NOTICE_SECONDS := 1.8
const BAR_SIZE := Vector2(180, 5)
## El aro que se cierra sobre el centro de la vista mientras lo apuntan (px)
const RING_FROM := 130.0
const RING_TO := 14.0

var show_scan_text := true

var _player: Player
var _drone: Drone
var _threat: Label
var _ring: Control
var _ring_level := 0.0
var _scan_box: VBoxContainer
var _scan: Label
var _scan_bar: ColorRect
var _notice: Label
var _notice_tween: Tween


func _init(player: Player, drone: Drone) -> void:
	_player = player
	_drone = drone
	name = "AlertHud"
	layer = 3


func _ready() -> void:
	_build()
	var _discard := _drone.notice.connect(show_notice)


func _process(_delta: float) -> void:
	var worst := _player.threats.worst()
	_threat.visible = worst != null
	_ring_level = worst.level if worst else 0.0
	_ring.queue_redraw()
	if worst:
		_threat.text = String(worst.key)

	var spot := _drone.scan
	_scan_box.visible = spot != null and is_instance_valid(spot)
	if _scan_box.visible:
		var scan: OrbitScan = spot.get(&"scan")
		_scan.visible = show_scan_text
		if show_scan_text:
			_scan.text = tr("SCAN_PROGRESS") % [minf(scan.turns_done(), scan.turns), scan.turns]
		_scan_bar.size = Vector2(BAR_SIZE.x * scan.progress(), BAR_SIZE.y)


## Un mensaje corto (clave de traducción).
func show_notice(key: StringName) -> void:
	if not show_scan_text and (key == &"SCAN_FOUND" or key == &"SCAN_EMPTY"):
		return
	_notice.text = String(key)
	_notice.modulate.a = 1.0
	if _notice_tween:
		_notice_tween.kill()
	_notice_tween = create_tween()
	_notice_tween.tween_property(_notice, ^"modulate:a", 0.0, 0.4).set_delay(NOTICE_SECONDS)


func _draw_ring() -> void:
	if _ring_level <= 0.0:
		return
	var radius := lerpf(RING_FROM, RING_TO, _ring_level)
	_ring.draw_arc(_ring.size * 0.5, radius, 0.0, TAU, 64, Color(DANGER, lerpf(0.25, 0.95, _ring_level)), 3.0, true)


func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	root.theme = HUD_THEME
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_ring = Control.new()
	_ring.name = "Ring"
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_ring)
	_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var _discard := _ring.draw.connect(_draw_ring)

	_threat = _add_label(root, "Threat", 28, DANGER)
	_threat.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_threat.offset_top = THREAT_TOP
	_threat.visible = false

	_scan_box = VBoxContainer.new()
	_scan_box.name = "Scan"
	_scan_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_scan_box)
	_scan_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_scan_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_scan_box.grow_vertical = Control.GROW_DIRECTION_END
	_scan_box.offset_top = SCAN_TOP
	_scan = _add_label(_scan_box, "Text", 24, UIPalette.ACCENT)
	_scan.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.45)
	back.custom_minimum_size = BAR_SIZE
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scan_box.add_child(back)
	_scan_bar = ColorRect.new()
	_scan_bar.color = UIPalette.ACCENT
	_scan_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(_scan_bar)
	_scan_box.visible = false

	_notice = _add_label(root, "Notice", 26, Color.WHITE)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_notice.offset_top = NOTICE_TOP
	_notice.grow_vertical = Control.GROW_DIRECTION_END
	_notice.modulate.a = 0.0


func _add_label(parent: Control, label_name: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.add_theme_font_override(&"font", load(UIPalette.HUD_FONT_BOLD) as Font)
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"outline_size", 6)
	parent.add_child(label)
	return label
