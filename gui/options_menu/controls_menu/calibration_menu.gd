class_name CalibrationMenu
extends MenuScreen
## Quick calibration of the four flight axes: one movement per axis, recognized on its own.
##
## Each step watches every axis of every controller and takes the one that makes the movement
## it asks for: that axis is the channel, and the side it went to is its sign. How the
## controller numbers its axes does not matter, so a gamepad and a radio with its channels in
## AETR order (roll, pitch, throttle, yaw) are calibrated the same way.
##
## After the movements, the sticks are let go and it measures where yaw, pitch and roll rest:
## not every controller rests at 0 (a DJI radio rests at -0.05), and Controls.get_channel()
## measures them from there. That step comes last because Godot only knows where an axis is
## once the controller sends it, and a radio whose sticks rest still sends nothing until they
## move.
##
## Then the sticks can be tried with the new calibration already applied (the transmitter of
## the controls menu copies them), any axis can be inverted, and it is saved. Leaving without
## saving puts the previous calibration back.


## The step being shown, or -1 when the calibration closes.
signal calibration_step_changed(step: int)

enum Step {THROTTLE, YAW, PITCH, ROLL, CENTER, REVIEW}

## How long the movement must be held before the step takes it.
const HOLD_TIME := 0.4
## How far the axis must be deflected, and how much it must have moved during the step. An
## axis resting at an end (a switch, a trigger) never moves, so it is never taken.
const TRAVEL := 0.6
## A stick let go: no farther than this from the middle, and moving less than STILL while the
## bar fills.
const REST_RANGE := 0.3
const STILL := 0.02
const STEP_TEXTS: Array[String] = ["CAL_STEP_THROTTLE", "CAL_STEP_YAW", "CAL_STEP_PITCH",
		"CAL_STEP_ROLL", "CAL_STEP_CENTER"]
const CHANNEL_NAMES: Array[String] = ["CAL_CHANNEL_THROTTLE", "CAL_CHANNEL_YAW",
		"CAL_CHANNEL_PITCH", "CAL_CHANNEL_ROLL"]

@onready var header := %Header as Control
@onready var title := %Title as Label
@onready var step_count := %StepCount as Label
@onready var instruction := %Instruction as Label
@onready var hold_bar := %HoldBar as ProgressBar
@onready var hint := %Hint as Label
@onready var review := %Review as GridContainer
@onready var button_retry := %ButtonRetry as Button
@onready var button_cancel := %ButtonCancel as Button
@onready var button_save := %ButtonSave as Button

var step: int = Step.THROTTLE
## The controller being calibrated: the first one that makes a step's movement.
var device := -1
## What the steps found: channel -> {"axis", "sign"}, as in Controls.apply_flight_channels().
var channels := {}

## Controllers seen: the connected ones and any other that sends axis events.
var _devices: Array[int] = []
## Lowest and highest value of each axis during the current step, per device.
var _low := {}
var _high := {}
## The movement being held: device, axis and sign.
var _candidate := Vector3i(-1, -1, 0)
var _held := 0.0
## Where the centered channels were when the sticks were let go (channel -> axis value).
var _rest_start := {}
## The calibration before calibrating, to put back when leaving without saving.
var _previous_channels := {}
var _previous_device := -1
var _saved := false
var _axis_labels: Array[Label] = []
var _bars: Array[GUIControllerAxis] = []
var _inverts: Array[CheckButton] = []


func _ready() -> void:
	backdrop = Backdrop.NONE
	show_hints = false
	show_cursor = false
	initial_focus = button_cancel
	super()
	# The sticks are what is being calibrated: they must not drive the menu meanwhile
	StickNavigation.suspended = true
	_previous_channels = Controls.flight_channels.duplicate(true)
	_previous_device = Controls.flight_device
	bind_back_button(button_cancel)
	var _discard := button_retry.pressed.connect(_on_retry_pressed)
	_discard = button_save.pressed.connect(_on_save_pressed)
	hold_bar.set_meta(&"ui_silent", true)
	_build_review()
	_start()


func _exit_tree() -> void:
	StickNavigation.suspended = false
	super()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and not _devices.has(event.device):
		_add_device(event.device)
	super(event)


func _process(delta: float) -> void:
	if _closing:
		return
	if step == Step.REVIEW:
		_update_review()
		return
	if step == Step.CENTER:
		_process_rest(delta)
		return
	for joypad in Input.get_connected_joypads():
		if not _devices.has(joypad):
			_add_device(joypad)
	hint.text = "CAL_HINT" if not _devices.is_empty() else "CAL_NO_CONTROLLER"
	var found := _detect()
	if found.x >= 0 and found == _candidate:
		_held += delta
	else:
		_candidate = found
		_held = 0.0
	hold_bar.value = minf(_held / HOLD_TIME, 1.0)
	if found.x >= 0 and _held >= HOLD_TIME:
		_take(found)


# --- Steps ---------------------------------------------------------------------------------

func _start() -> void:
	channels.clear()
	device = -1
	title.text = "CAL_TITLE"
	_go_to(Step.THROTTLE)


func _go_to(new_step: int) -> void:
	step = new_step
	_candidate = Vector3i(-1, -1, 0)
	_held = 0.0
	_rest_start = {}
	hold_bar.value = 0.0
	for d in _devices:
		_reset_range(d)
	var reviewing := step == Step.REVIEW
	header.visible = not reviewing
	hold_bar.visible = not reviewing
	review.visible = reviewing
	button_retry.visible = reviewing
	button_save.visible = reviewing
	if reviewing:
		Controls.apply_flight_channels(channels, device)
		for i in Controls.FLIGHT_CHANNELS.size():
			var calibration: Dictionary = channels[Controls.FLIGHT_CHANNELS[i]]
			_axis_labels[i].text = tr("CTRL_AXIS_N") % [calibration["axis"]]
			_inverts[i].set_pressed_no_signal(false)
		instruction.text = "CAL_REVIEW"
		hint.text = "CAL_REVIEW_HINT"
		initial_focus = button_save
	else:
		step_count.text = tr("CAL_STEP_COUNT") % [step + 1, Step.REVIEW]
		instruction.text = STEP_TEXTS[step]
		if step == Step.CENTER:
			hint.text = "CAL_HINT_CENTER"
		initial_focus = button_cancel
	grab_initial_focus.call_deferred()
	calibration_step_changed.emit(step)


## The movement the current step asks for, as device, axis and sign; device -1 if there is
## none. Among the axes deflected on purpose it takes the one deflected the most.
func _detect() -> Vector3i:
	var best := Vector3i(-1, -1, 0)
	var best_value := 0.0
	for d in _devices:
		if device >= 0 and d != device:
			continue
		var low: Array = _low[d]
		var high: Array = _high[d]
		for axis in JOY_AXIS_MAX:
			var value := Input.get_joy_axis(d, axis as JoyAxis)
			low[axis] = minf(low[axis], value)
			high[axis] = maxf(high[axis], value)
			if _is_taken(axis) or float(high[axis]) - float(low[axis]) < TRAVEL \
					or absf(value) < TRAVEL:
				continue
			if absf(value) > best_value:
				best_value = absf(value)
				best = Vector3i(d, axis, 1 if value > 0.0 else -1)
	return best


func _take(found: Vector3i) -> void:
	if device < 0:
		device = found.x
		title.text = tr("CAL_TITLE_DEVICE") % [Input.get_joy_name(device)] \
				if Input.get_connected_joypads().has(device) else tr("CAL_TITLE")
	channels[Controls.FLIGHT_CHANNELS[step]] = {"axis": found.y, "sign": found.z}
	UI.play("click")
	_go_to(step + 1)


## The sticks let go: every centered channel near the middle and still for HOLD_TIME. Then each
## one's axis value is its rest point.
func _process_rest(delta: float) -> void:
	var rest := _rest_values()
	if not rest.is_empty() and _is_still(rest):
		_held += delta
	else:
		_rest_start = rest
		_held = 0.0
	hold_bar.value = minf(_held / HOLD_TIME, 1.0)
	if _held < HOLD_TIME:
		return
	for channel: StringName in rest:
		channels[channel]["center"] = rest[channel]
	UI.play("click")
	_go_to(Step.REVIEW)


## Where the axis of each centered channel is, or nothing if a stick is held away from the middle.
func _rest_values() -> Dictionary:
	var rest := {}
	for channel in Controls.CENTERED_CHANNELS:
		var value := Input.get_joy_axis(device, int(channels[channel]["axis"]) as JoyAxis)
		if absf(value) > REST_RANGE:
			return {}
		rest[channel] = value
	return rest


func _is_still(rest: Dictionary) -> bool:
	if _rest_start.size() != rest.size():
		return false
	for channel: StringName in rest:
		if absf(float(rest[channel]) - float(_rest_start[channel])) > STILL:
			return false
	return true


func _is_taken(axis: int) -> bool:
	for channel: StringName in channels:
		if channels[channel]["axis"] == axis:
			return true
	return false


func _add_device(d: int) -> void:
	_devices.append(d)
	_reset_range(d)


## The step measures how much each axis moves from now on.
func _reset_range(d: int) -> void:
	var values := []
	for axis in JOY_AXIS_MAX:
		values.append(Input.get_joy_axis(d, axis as JoyAxis))
	_low[d] = values
	_high[d] = values.duplicate()


# --- Review --------------------------------------------------------------------------------

## One row per channel: name, axis it got, a bar that follows it and its invert switch.
func _build_review() -> void:
	for i in Controls.FLIGHT_CHANNELS.size():
		var name_label := Label.new()
		name_label.text = CHANNEL_NAMES[i]
		review.add_child(name_label)
		var axis_label := Label.new()
		axis_label.theme_type_variation = &"ValueLabel"
		review.add_child(axis_label)
		_axis_labels.append(axis_label)
		var bar := GUIControllerAxis.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.set_meta(&"ui_silent", true)
		review.add_child(bar)
		_bars.append(bar)
		var invert := CheckButton.new()
		invert.text = "CAL_INVERT"
		var _discard := invert.toggled.connect(_on_invert_toggled.bind(i))
		review.add_child(invert)
		_inverts.append(invert)


## Each bar fills to the right with its stick up (throttle, pitch) or right (yaw, roll).
func _update_review() -> void:
	for i in Controls.FLIGHT_CHANNELS.size():
		_bars[i].value = Controls.get_channel(Controls.FLIGHT_CHANNELS[i])


func _on_invert_toggled(_pressed: bool, i: int) -> void:
	var calibration: Dictionary = channels[Controls.FLIGHT_CHANNELS[i]]
	calibration["sign"] = -int(calibration["sign"])
	Controls.apply_flight_channels(channels, device)


func _on_retry_pressed() -> void:
	_restore_previous()
	_start()


func _on_save_pressed() -> void:
	_saved = true
	if Controls.save_flight_channels(channels, device) != OK:
		# The calibration stays applied until the game closes
		await UI.alert("CAL_SAVE_ERROR")
	request_back()


func _before_back() -> void:
	if not _saved:
		_restore_previous()
	calibration_step_changed.emit(-1)


func _restore_previous() -> void:
	Controls.apply_flight_channels(_previous_channels, _previous_device)
