class_name FieldCamera
extends CanvasLayer
## El visor y la foto comparten pose. La cámara fotográfica tiene lente recta
## y se renderiza una sola vez, sin HUD, distorsión FPV ni marcas de la misión.
const SHUTTER := preload("res://assets/audio/game/shutter.wav")
const MONO := preload(UIPalette.FONT_MONO)
const FOCUS_DOT := 0.93
const PHOTO_SIZE := Vector2i(1280, 720)
const MARKS := 1 << 11
var subject := ""
var busy := false
var _rig: PilotRig
var _mission: Mission
var _targets: Array[Marker3D] = []
var _focus: Marker3D
var _hud: Control
var _last: Texture2D
var _show_left := 0.0
var _sensor: SubViewport
var _lens: Camera3D


func _init(rig: PilotRig, mission: Mission) -> void:
	_rig = rig
	_mission = mission
	name = "FieldCamera"
	layer = 4


func _ready() -> void:
	_hud = Control.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.draw.connect(_draw)
	for node in get_tree().get_nodes_in_group(&"photo_subject"):
		if node is Marker3D and get_parent().is_ancestor_of(node):
			_targets.append(node)


func _active() -> bool:
	return _mission.running and not _rig.player.dead and _rig.view == PilotRig.View.DRONE \
			and _rig.drone.is_flying() and not SceneTransition.is_busy() and not DebugTools.is_panel_open()


func _physics_process(delta: float) -> void:
	visible = _active()
	if visible:
		_find_focus()
		_show_left = maxf(0.0, _show_left - delta)
		_hud.queue_redraw()


func _find_focus() -> void:
	var eye := _rig.fpv_camera
	_focus = null
	subject = ""
	var best := FOCUS_DOT
	for target in _targets:
		var to := target.global_position - eye.global_position
		var alignment := -eye.global_basis.z.dot(to.normalized())
		if alignment > best and to.length() < 40.0 and to.length() > 1.2 \
				and Sight.clear(eye.get_world_3d(), eye.global_position, target.global_position):
			best = alignment
			_focus = target
			subject = String(target.name)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_action_pressed("take_photo") or not _active():
		return
	get_viewport().set_input_as_handled()
	if not busy and _show_left < 1.4:
		_capture()


func _capture() -> void:
	_find_focus()
	var key := subject
	if _mission.roll.slot(key).is_empty():
		_rig.alert_hud.show_notice(&"PHOTO_FULL")
		return
	if DisplayServer.get_name() == "headless":
		return
	busy = true
	if not _sensor:
		_sensor = SubViewport.new()
		_sensor.size = PHOTO_SIZE
		_sensor.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_sensor.world_3d = _rig.get_world_3d()
		_sensor.positional_shadow_atlas_size = 2048
		add_child(_sensor)
		_lens = Camera3D.new()
		_lens.attributes = CameraAttributesPractical.new()
		_lens.near = 0.08
		_lens.fov = 65.0
		_lens.cull_mask = 1 # escenario sin visor, marcas ni cuerpo en primera persona
		_sensor.add_child(_lens)
	_lens.global_transform = _rig.fpv_camera.global_transform
	_sensor.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	busy = false
	if not is_inside_tree() or not _mission.running or _rig.player.dead:
		return
	var picture := _sensor.get_texture().get_image()
	if not _mission.roll.expose(key, picture):
		_rig.alert_hud.show_notice(&"PHOTO_ERROR")
		return
	_last = ImageTexture.create_from_image(picture)
	_show_left = 2.1
	Sfx.play(self, SHUTTER, -7.0)
	if not key.is_empty():
		_rig.alert_hud.show_notice(&"PHOTO_TAKEN")


func _draw() -> void:
	var x := _hud.size.x - 426.0
	var pos := Vector2(x, _hud.size.y - 302.0)
	var tint := UIPalette.ACCENT if _focus else UIPalette.TEXT
	var action := tr("PHOTO_" + subject) if _focus else tr("PHOTO_FREE")
	var key := "X" if UI.input_kind == UI.InputKind.GAMEPAD else "F"
	var label := "[%s]  %s    %02d" % [key, action, _mission.roll.pending.size()]
	_hud.draw_rect(Rect2(pos, Vector2(386, 43)), Color(0.04, 0.055, 0.06, 0.86))
	_hud.draw_string(MONO, pos + Vector2(14, 29), label, HORIZONTAL_ALIGNMENT_LEFT, 360, 19, tint)
	if _focus:
		var point := _rig.fpv_camera.project_direction(_focus.global_position - _rig.fpv_camera.global_position)
		if point.is_finite():
			for i in 4:
				var dir := Vector2.RIGHT.rotated(i * PI / 2.0)
				var corner := point + dir * 65.0 + dir.orthogonal() * 65.0
				_hud.draw_polyline(PackedVector2Array([corner - dir * 19, corner, corner - dir.orthogonal() * 19]), tint, 3.0)
	if _show_left > 0.0 and _last:
		var frame := Rect2(pos + Vector2(66, -188), Vector2(320, 180))
		var alpha := smoothstep(0.0, 0.4, _show_left)
		_hud.draw_rect(frame.grow(4), Color(UIPalette.TAPE, alpha))
		_hud.draw_texture_rect(_last, frame, false, Color(1, 1, 1, alpha))
