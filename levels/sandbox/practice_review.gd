class_name PracticeReview
extends Node3D
## Se graban poses y tiempos, nunca entradas para volver a simular físicas.
## El fantasma es sólo dibujo. La repetición se filma en otra cámara con la partida quieta.
const HZ := 30.0
const MAX_SAMPLES := 18000
const MONO := preload(UIPalette.HUD_FONT_MONO)

class Sample:
	var time: float
	var pose: Transform3D
	var mode: int
	var speed: float
	var distance: float
	var height: float
	var step: float
	var bend: float


enum Mode {FOOT, BOARD, DRONE}
var telemetry := false
var ghost_enabled := true
var playing := false
var slow := true
var distance := 0.0
var peak := 0.0
var peak_speed := 0.0
var speed := 0.0
var height := 0.0
var samples: Array[Sample] = []
var best: Dictionary[int, Array] = {}
var _practice: Practice
var _models: Array[Node3D] = []
var _ghost := Node3D.new()
var _last := Vector3.ZERO
var _mode := Mode.FOOT
var _next := 0.0
var _cursor := 0
var _time := 0.0
var _overlay: CanvasLayer
var _camera: Camera3D
var _face: Control
var _paint := StandardMaterial3D.new()
var _full := false


func _init(practice: Practice) -> void:
	_practice = practice
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	add_child(_ghost)
	_ghost.hide()
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.albedo_color = Color(0.18, 0.48, 0.49, 0.36)
	for i in 3:
		var model := Node3D.new()
		_ghost.add_child(model)
		_models.append(model)
		_build(model, i)


func _block(parent: Node3D, at: Vector3, dim: Vector3, turn := 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dim
	var obj := MeshInstance3D.new()
	obj.mesh = mesh
	obj.material_override = _paint
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obj.position = at
	obj.rotation.y = turn
	parent.add_child(obj)


func _build(model: Node3D, mode: int) -> void:
	if mode == Mode.DRONE:
		_block(model, Vector3.ZERO, Vector3(0.19, 0.11, 0.31))
		for sign_x: float in [-1, 1]:
			_block(model, Vector3.ZERO, Vector3(0.55, 0.025, 0.045), sign_x * PI * 0.25)
			for sign_z: float in [-1, 1]:
				_block(model, Vector3(sign_x * 0.18, 0.063, sign_z * 0.18), Vector3(0.22, 0.012, 0.042))
		return
	var skate := mode == Mode.BOARD
	# Los cuatro apoyos, el torso y la cabeza se animan con las muestras.
	for part in 10:
		var obj := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radial_segments = 10
		capsule.rings = 3
		capsule.height = 1.0
		capsule.radius = 0.5
		obj.mesh = capsule
		obj.material_override = _paint
		obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(obj)
	if skate:
		_block(model, Vector3(0, 0.125, 0), Vector3(0.27, 0.042, 0.93))
		for end: float in [-1, 1]:
			_block(model, Vector3(0, 0.058, end * 0.32), Vector3(0.23, 0.09, 0.095))


func _segment(model: Node3D, idx: int, a: Vector3, b: Vector3, width: float) -> void:
	var limb := model.get_child(idx) as MeshInstance3D
	var axis := b - a
	var up := axis.normalized()
	var side := up.cross(Vector3.BACK if absf(up.z) < 0.93 else Vector3.UP).normalized()
	var basis := Basis(side * width, up * (axis.length() + 0.055), side.cross(up) * width)
	limb.transform = Transform3D(basis, a.lerp(b, 0.5))


func _rider(model: Node3D, skate: bool, stride: float, crouch: float) -> void:
	var hip := Vector3(0, 0.94 - crouch, 0.06)
	var neck := hip + Vector3(0, 0.53, -0.14 - crouch * 0.6)
	_segment(model, 0, hip, neck, 0.38)
	_segment(model, 1, neck, neck + Vector3(0, 0.22, -0.05), 0.234)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var j := 2 + i * 4
		var foot := Vector3(0.105 * side, 0.055, 0.32 * side * stride)
		if skate:
			foot = Vector3(0.06 * side, 0.18, 0.25 * side)
			if i == 1:
				foot += Vector3(0.17 * absf(stride), -0.12 * absf(stride), stride * 0.18)
		var knee := hip.lerp(foot, 0.48) + Vector3(0.08 * side, 0, -0.11 - crouch * 0.37)
		_segment(model, j, hip + Vector3.RIGHT * 0.086 * side, knee, 0.175)
		_segment(model, j + 1, knee, foot, 0.136)
		var shoulder := neck + Vector3(side * 0.168, -0.106, side * 0.067)
		var elbow := shoulder + Vector3(side * (0.25 if skate else 0.075), -0.24, 0.08 - side * stride * 0.19)
		_segment(model, j + 2, shoulder, elbow, 0.116)
		_segment(model, j + 3, elbow, elbow + Vector3(side * 0.085, -0.115, -0.223), 0.09)


func reset() -> void:
	if playing:
		stop()
	samples = []
	_cursor = 0
	_next = 0.0
	distance = 0.0
	peak = 0.0
	peak_speed = 0.0
	speed = 0.0
	height = 0.0
	_full = false
	_ghost.hide()


func prepare() -> void:
	_mode = _current_mode()
	_last = _body().global_position
	record(true)


func _body() -> Node3D:
	return _practice.rig.drone if _practice.in_flight() else _practice.rig.player


func _current_mode() -> Mode:
	if _practice.in_flight():
		return Mode.DRONE
	return Mode.BOARD if _practice.rig.player.on_board else Mode.FOOT


func record(force := false) -> void:
	var p := _practice
	var mode := _current_mode()
	var at := _body().global_position
	var change := mode != _mode
	if not change and at.distance_to(_last) < 3.0:
		distance += _last.distance_to(at)
	_last = at
	_mode = mode
	var pl := p.rig.player
	speed = p.rig.drone.linear_velocity.length() if mode == Mode.DRONE else pl.velocity.length()
	height = at.y - p.current.to_global(p.current.start).y
	if absf(height) < 0.05:
		height = 0.0
	peak_speed = maxf(peak_speed, speed)
	peak = maxf(peak, height)
	if samples.size() >= MAX_SAMPLES:
		_full = true
		return
	if not force and not change and p.elapsed < _next:
		return
	_next = p.elapsed + 1.0 / HZ - 0.00001
	var snap := Sample.new()
	snap.time = p.elapsed
	snap.pose = Transform3D(_body().global_basis.orthonormalized(), at)
	if mode != Mode.DRONE:
		snap.step = pl.skate_physics.push_weight if mode == Mode.BOARD else cos(pl.motion.stride_phase) * smoothstep(0.1, 4, speed)
		snap.bend = clampf(-pl.camera.position.y + (0.12 if mode == Mode.BOARD else 0.0), 0, 0.48)
		snap.pose.basis = pl.skate_pivot.global_basis.orthonormalized() if mode == Mode.BOARD else pl.head.global_basis
	snap.mode = mode
	snap.speed = speed
	snap.height = height
	snap.distance = distance
	samples.append(snap)


func finish(record_time: bool) -> void:
	record(true)
	if record_time:
		if _full:
			best.erase(_practice.current.layout)
		else:
			best[_practice.current.layout] = samples
	_ghost.hide()


func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	var key := KEY_NONE
	if event is InputEventKey:
		key = event.physical_keycode if event.physical_keycode else event.keycode
	if playing:
		if key == KEY_V or event.is_action_pressed(&"pause_menu") or event.is_action_pressed(&"ui_cancel"):
			stop()
		elif key == KEY_L:
			slow = not slow
		get_viewport().set_input_as_handled()
		return
	if get_tree().paused or not _practice.current or DebugTools.is_panel_open() or SceneTransition.is_busy():
		return
	match key:
		KEY_T: telemetry = not telemetry
		KEY_G: ghost_enabled = not ghost_enabled
		KEY_V: play()
		_: return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var p := _practice
	if playing:
		_time += delta * (0.35 if slow else 1.0)
		if _time >= samples.back().time + 0.5:
			stop()
			return
		_pose(samples, _time)
		var at := _ghost.global_position
		var drone := samples[_cursor].mode == Mode.DRONE
		var offset := Vector3(1.3, 0.95, 2.0) if drone else Vector3(2.25, 2.0, 3.5)
		var target := at + Vector3.UP * (0.0 if drone else 0.85)
		var future: Sample = samples[mini(_cursor + 6, samples.size() - 1)]
		var course := (future.pose.origin - at).slide(Vector3.UP)
		if course.length() > 0.08 and future.mode == samples[_cursor].mode:
			offset = Basis.looking_at(course.normalized(), Vector3.UP) * offset
		var wanted := at + offset
		var follow := 1.0 - exp(-8.0 * delta)
		if _time < 0.06 or _camera.global_position.distance_to(wanted) > 8.0:
			follow = 1.0
		_camera.global_position = _camera.global_position.lerp(wanted, follow)
		if _camera.global_position.distance_squared_to(target) > 0.001:
			_camera.look_at(target)
		_face.queue_redraw()
	elif not get_tree().paused:
		_ghost.visible = p.running and ghost_enabled and p.current != null and best.has(p.current.layout)
		if _ghost.visible:
			_pose(best[p.current.layout], p.elapsed)


func _pose(source: Array, time: float) -> void:
	while _cursor + 1 < source.size() and source[_cursor + 1].time <= time:
		_cursor += 1
	var a: Sample = source[_cursor]
	var b: Sample = source[mini(_cursor + 1, source.size() - 1)]
	var weight := clampf((time - a.time) / maxf(b.time - a.time, 0.001), 0.0, 1.0)
	if a.mode != b.mode or a.pose.origin.distance_to(b.pose.origin) > 3.0:
		weight = 0.0
	_ghost.global_transform = a.pose.interpolate_with(b.pose, weight)
	for i in _models.size():
		_models[i].visible = i == a.mode
	if a.mode != Mode.DRONE:
		_rider(_models[a.mode], a.mode == Mode.BOARD, lerpf(a.step, b.step, weight), lerpf(a.bend, b.bend, weight))


func play() -> void:
	if playing or not _practice.complete or samples.size() < 2 or get_tree().paused:
		return
	_cursor = 0
	_time = 0.0
	playing = true
	_paint.albedo_color = Color(0.47, 0.32, 0.13, 0.94)
	_ghost.show()
	_overlay = CanvasLayer.new()
	_overlay.layer = 88
	add_child(_overlay)
	var screen := SubViewportContainer.new()
	screen.stretch = true
	_overlay.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var video := SubViewport.new()
	video.world_3d = get_world_3d()
	video.handle_input_locally = false
	screen.add_child(video)
	_camera = Camera3D.new()
	_camera.cull_mask = 1
	_camera.near = 0.06
	_camera.attributes = CameraAttributesPractical.new()
	video.add_child(_camera)
	_face = Control.new()
	_overlay.add_child(_face)
	_face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_replay)
	get_tree().paused = true
	_process(0.0)


func stop() -> void:
	if not playing:
		return
	playing = false
	_ghost.hide()
	_paint.albedo_color = Color(0.18, 0.48, 0.49, 0.36)
	_overlay.queue_free()
	_cursor = 0
	get_tree().paused = false


func _exit_tree() -> void:
	if playing:
		get_tree().paused = false


func _draw_replay() -> void:
	var a := samples[_cursor]
	var msg := tr("REVIEW_PLAY") % ["0.35" if slow else "1", a.time, a.speed, a.height, a.distance]
	var width := MONO.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	_face.draw_rect(Rect2(60, 54, width + 48, 66), Color(UIPalette.BG, 0.95))
	_face.draw_string(MONO, Vector2(83, 96), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIPalette.ACCENT)
