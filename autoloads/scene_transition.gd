extends CanvasLayer
## Fades to the menu background color while changing scenes. When loading a level it also
## shows a loading screen that stays up until the first frames are smooth: the level is
## loaded, the camera looks around once so the shaders get compiled (otherwise the first
## seconds of the flight stutter) and only then the flight is revealed.


const DURATION := 0.25
const MIN_LOADING_SECONDS := 1.0
const MAX_WARMUP_SECONDS := 6.0
## Frames longer than this count as a hitch (shader compilation, first uploads...)
const HITCH_MS := 70.0
const STABLE_FRAMES := 8

var _root: Control = null
var _loading_panel: Control = null
var _progress: ContactProgress = null
var _busy := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS

	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.modulate.a = 0.0
	_root.visible = false
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var background := ColorRect.new()
	background.color = UIPalette.BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_loading_panel = Control.new()
	_loading_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_loading_panel)
	_loading_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_progress = ContactProgress.new()
	_loading_panel.add_child(_progress)
	var half := _progress.custom_minimum_size.y / 2.0
	_place_at_floor(_progress, -half, half)

	var title := Label.new()
	title.text = "UI_LOADING"
	title.theme_type_variation = &"TitleLabel"
	title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_loading_panel.add_child(title)
	_place_at_floor(title, -190.0, -70.0)
	title.offset_left = UIPalette.SCREEN_MARGIN_H


## Places a control across the screen, between two distances to the line of contacts.
func _place_at_floor(control: Control, top: float, bottom: float) -> void:
	control.anchor_left = 0.0
	control.anchor_right = 1.0
	control.anchor_top = ContactProgress.FLOOR_Y
	control.anchor_bottom = ContactProgress.FLOOR_Y
	control.offset_left = 0.0
	control.offset_right = 0.0
	control.offset_top = top
	control.offset_bottom = bottom


func is_busy() -> bool:
	return _busy


## Changes the scene with a fade. `show_loading` adds the loading screen and the warm-up.
func change_scene(path: String, show_loading := false) -> void:
	if _busy:
		return
	_busy = true
	var started := Time.get_ticks_msec()
	_root.visible = true
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_panel.visible = show_loading
	_progress.reset()
	var tween := create_tween()
	var _step1 := tween.tween_property(_root, "modulate:a", 1.0, DURATION)
	await tween.finished
	# Make sure the loading screen is on screen before the (possibly blocking) load starts
	await RenderingServer.frame_post_draw

	var packed: PackedScene = null
	if show_loading:
		packed = await _load(path)
	var err := get_tree().change_scene_to_packed(packed) if packed \
			else get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("Could not change scene to %s (error %d)" % [path, err])
	await get_tree().process_frame
	await get_tree().process_frame

	if show_loading:
		await _warm_up(started)

	tween = create_tween()
	var _step2 := tween.tween_property(_root, "modulate:a", 0.0, DURATION)
	await tween.finished
	_root.visible = false
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false


func _load(path: String) -> PackedScene:
	if ResourceLoader.load_threaded_request(path) != OK:
		return null
	while true:
		var progress: Array = []
		var status := ResourceLoader.load_threaded_get_status(path, progress)
		if not progress.is_empty():
			_progress.value = float(progress[0]) * 70.0
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
			continue
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_progress.value = 70.0
			return ResourceLoader.load_threaded_get(path) as PackedScene
		return null
	return null


func _warm_up(started_msec: int) -> void:
	var scene := get_tree().current_scene
	if scene and scene.has_signal(&"view_warmed_up") and scene.has_method(&"warm_up_view"):
		scene.call(&"warm_up_view")
		await Signal(scene, &"view_warmed_up")
	_progress.value = 85.0
	var warm_start := Time.get_ticks_msec()
	var stable := 0
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() - warm_start < MAX_WARMUP_SECONDS * 1000.0:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var frame_ms := (now - last) / 1000.0
		last = now
		stable = stable + 1 if frame_ms < HITCH_MS else 0
		_progress.value = 85.0 + 15.0 * float(stable) / STABLE_FRAMES
		if stable >= STABLE_FRAMES and Time.get_ticks_msec() - started_msec >= MIN_LOADING_SECONDS * 1000.0:
			break
	_progress.value = 100.0
