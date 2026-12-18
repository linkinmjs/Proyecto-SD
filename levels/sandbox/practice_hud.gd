extends CanvasLayer
## La misma referencia de pista se lee a pie y desde el visor.
const TITLE := preload(UIPalette.FONT_TITLE)
const MONO := preload(UIPalette.HUD_FONT_MONO)
const REGULAR := preload(UIPalette.FONT_REGULAR)
const INK := Color(0.055, 0.072, 0.08, 0.89)

var practice: Practice
var _face: Control


func _ready() -> void:
	layer = 4
	_face = Control.new()
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_face)
	_face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw)


func _process(_delta: float) -> void:
	visible = not DebugTools.is_panel_open() and not SceneTransition.is_busy()
	if visible:
		_face.queue_redraw()


func _text(font: Font, x: float, y: float, message: String, px: int, color: Color, width := 400.0) -> void:
	_face.draw_string(font, Vector2(x, y), message, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)


func _draw() -> void:
	var p := practice
	var track := p.current
	var c := track.tint if track else UIPalette.ACCENT
	var wide := 431.0
	var box_height := 439.0 if p.menu_open else (202.0 if track else 44.0)
	if track and not p.menu_open and p.review.telemetry:
		box_height += 66.0
	_face.draw_rect(Rect2(54, 144, wide, box_height), INK)
	_face.draw_rect(Rect2(54, 144, 4, box_height), c)
	if p.menu_open:
		_text(TITLE, 77, 181, tr("PRACTICE_TITLE"), 32, UIPalette.TEXT)
		_text(MONO, 423, 178, "F3", 18, c)
		for i in p.tracks.size():
			var item := p.tracks[i]
			var y := 220 + i * 35
			if item == track:
				_face.draw_rect(Rect2(61, y - 25, wide - 15, 33), Color(c, 0.16))
			var code := "F4" if item.layout == PracticeTrack.Layout.STEALTH else str(i + 1)
			_text(MONO, 79, y, code, 19, item.tint)
			_text(REGULAR, 119, y, tr(item.key()), 21, UIPalette.TEXT, 246)
			_text(MONO, 369, y, _best(i), 16, UIPalette.TEXT_2)
		_text(MONO, 79, 568, "0   " + tr("PRACTICE_FREE"), 17, UIPalette.TEXT_2)
	elif not track:
		_text(MONO, 76, 173, "F3   /   " + tr("PRACTICE_TITLE"), 17, c)
	else:
		_text(TITLE, 76, 179, tr(track.key()), 28, c)
		_text(MONO, 368, 177, "%02d / %02d" % [p.index, track.gates.size()], 17, UIPalette.TEXT)
		var width := wide - 44.0
		_face.draw_rect(Rect2(76, 193, width, 3), UIPalette.BORDER)
		_face.draw_rect(Rect2(76, 193, width * p.index / track.gates.size(), 3), c)
		_text(REGULAR, 76, 224, _instruction(), 19, UIPalette.TEXT)
		var record := tr("PRACTICE_BEST") + "  " + _best(track.layout)
		if not p.clean:
			record = tr("PRACTICE_RETRY")
		elif not p.review.ghost_enabled and not p.complete and p.best.has(track.layout):
			record = tr("REVIEW_OFF")
		elif track.layout <= PracticeTrack.Layout.PRECISION and not p.complete:
			record = tr("PRACTICE_JUMP") % p.air_distance
		_text(MONO, 76, 256, "%06.2f s    %s" % [p.elapsed, record], 18, UIPalette.TEXT)
		_text(MONO, 76, 294, tr("PRACTICE_KEYS"), 16, UIPalette.TEXT_2)
		var rev := p.review
		var keys := "REVIEW_SHORT" if p.complete and rev._full else "REVIEW_KEYS"
		_text(MONO, 76, 326, tr(keys), 16, c)
		if rev.telemetry:
			var live := "%4.1f m/s   h %4.1f m   %5.1f m" % [rev.speed, rev.height, rev.distance]
			_text(MONO, 76, 358, live, 18, UIPalette.TEXT)
			_text(MONO, 76, 389, tr("REVIEW_PEAK") % [rev.peak_speed, rev.peak], 17, UIPalette.TEXT_2)
		if not p.complete:
			_pointer(track.to_global(track.gates[p.index].frame.origin))


func _best(i: int) -> String:
	return "%.2f s" % practice.best[i] if practice.best.has(i) else "—"


func _instruction() -> String:
	var p := practice
	if p.complete:
		return tr("PRACTICE_DONE")
	var gate := p.current.gates[p.index]
	if p.in_flight():
		if p.rig.drone.stowed:
			return tr("PRACTICE_LOST")
		if p.rig.view == PilotRig.View.PLAYER:
			return tr("PRACTICE_FPV")
		if not p.rig.drone.is_flying():
			return tr("PRACTICE_ARM")
		if p.current.layout == PracticeTrack.Layout.RELAY and gate.kind == CourseGate.Kind.RING:
			return tr("PRACTICE_RELAY_AIR")
	if p.current.skate and not p.in_flight() and not p.rig.player.on_board:
		return tr("PRACTICE_MOUNT")
	if gate.kind == CourseGate.Kind.LAND:
		return tr("PRACTICE_DISTANCE") % gate.caption
	if gate.kind != CourseGate.Kind.PASS and gate.kind != CourseGate.Kind.RING:
		return tr("PRACTICE_RULE_" + CourseGate.Kind.keys()[gate.kind])
	if p.current.layout == PracticeTrack.Layout.LOOP:
		return tr("PRACTICE_LOOP_%d" % p.index)
	return tr(p.current.key() + "_HELP")


func _pointer(target: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var center := _face.size * 0.5
	var diff := _face.size * 0.42
	var local := camera.to_local(target)
	var dir := Vector2(local.x, -local.y)
	if dir.length_squared() < 0.0001:
		dir = Vector2.RIGHT
	if not camera.is_position_behind(target):
		var offset := camera.unproject_position(target) - center
		if absf(offset.x) < diff.x and absf(offset.y) < diff.y:
			return
		dir = offset
	var axis := dir.normalized()
	var edge := center + dir / maxf(absf(dir.x / diff.x), absf(dir.y / diff.y))
	var base := edge - axis * 19.0
	var wing := axis.orthogonal() * 11.0
	_face.draw_colored_polygon(PackedVector2Array([edge, base + wing, base - wing]), PracticeTrack.NEXT)
