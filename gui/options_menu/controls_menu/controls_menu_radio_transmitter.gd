extends WorldEnvironment
## The transmitter of the controls menu. It copies the sticks through the flight actions, so
## it shows the calibration in use; during a calibration step it shows instead the movement
## that step asks for.


enum Stick {RIGHT_VERTICAL = 1, RIGHT_HORIZONTAL, LEFT_VERTICAL, LEFT_HORIZONTAL}
## Same order as Controls.FLIGHT_CHANNELS and the calibration steps.
enum Axis {THROTTLE, YAW, PITCH, ROLL}
enum Mode {MODE_1, MODE_2, MODE_3, MODE_4}


const MAX_ANGLE := 27.0


var mode: int = Mode.MODE_2

@onready var skeleton := $RadioTransmitter/Armature/Skeleton3D as Skeleton3D
var accept_input := true
var _hint: Tween = null


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventJoypadMotion or not accept_input:
		return
	# Vertical sticks: positive is down. Horizontal sticks: positive is right.
	if event.is_action("throttle_up") or event.is_action("throttle_down"):
		set_channel(Axis.THROTTLE,
				event.get_action_strength("throttle_down") - event.get_action_strength("throttle_up"))
	elif event.is_action("yaw_left") or event.is_action("yaw_right"):
		set_channel(Axis.YAW,
				event.get_action_strength("yaw_right") - event.get_action_strength("yaw_left"))
	elif event.is_action("pitch_up") or event.is_action("pitch_down"):
		set_channel(Axis.PITCH,
				event.get_action_strength("pitch_up") - event.get_action_strength("pitch_down"))
	elif event.is_action("roll_left") or event.is_action("roll_right"):
		set_channel(Axis.ROLL,
				event.get_action_strength("roll_right") - event.get_action_strength("roll_left"))


## Tilts the stick of `channel`: -1 to 1, positive down or right.
func set_channel(channel: int, value: float) -> void:
	var stick := get_stick(channel)
	if stick < 0:
		return
	var vertical := stick == Stick.LEFT_VERTICAL or stick == Stick.RIGHT_VERTICAL
	var axis := Vector3.RIGHT if vertical else Vector3.FORWARD
	skeleton.set_bone_pose_rotation(stick, Quaternion(axis, deg_to_rad(MAX_ANGLE * value)))


## Plays in a loop the movement of a calibration step (see CalibrationMenu.Step). Any other
## step, the review or -1 (closed), goes back to copying the sticks.
func show_calibration_step(step: int) -> void:
	if _hint:
		_hint.kill()
		_hint = null
	for channel in Axis.size():
		set_channel(channel, 0.0)
	accept_input = step < 0 or step >= Axis.size()
	if accept_input:
		return
	# Throttle and pitch are asked up (negative), yaw and roll right (positive)
	var target := -1.0 if step == Axis.THROTTLE or step == Axis.PITCH else 1.0
	var move := func(value: float) -> void: set_channel(step, value)
	_hint = create_tween().set_loops()
	var _step1 := _hint.tween_interval(0.3)
	var _step2 := _hint.tween_method(move, 0.0, target, 0.45) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var _step3 := _hint.tween_interval(0.6)
	var _step4 := _hint.tween_method(move, target, 0.0, 0.35) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func get_stick(axis: int) -> int:
	match mode:
		Mode.MODE_1:
			match axis:
				Axis.THROTTLE:
					return Stick.RIGHT_VERTICAL
				Axis.YAW:
					return Stick.LEFT_HORIZONTAL
				Axis.PITCH:
					return Stick.LEFT_VERTICAL
				Axis.ROLL:
					return Stick.RIGHT_HORIZONTAL
		Mode.MODE_2:
			match axis:
				Axis.THROTTLE:
					return Stick.LEFT_VERTICAL
				Axis.YAW:
					return Stick.LEFT_HORIZONTAL
				Axis.PITCH:
					return Stick.RIGHT_VERTICAL
				Axis.ROLL:
					return Stick.RIGHT_HORIZONTAL
		Mode.MODE_3:
			match axis:
				Axis.THROTTLE:
					return Stick.RIGHT_VERTICAL
				Axis.YAW:
					return Stick.RIGHT_HORIZONTAL
				Axis.PITCH:
					return Stick.LEFT_VERTICAL
				Axis.ROLL:
					return Stick.LEFT_HORIZONTAL
		Mode.MODE_4:
			match axis:
				Axis.THROTTLE:
					return Stick.LEFT_VERTICAL
				Axis.YAW:
					return Stick.RIGHT_HORIZONTAL
				Axis.PITCH:
					return Stick.RIGHT_VERTICAL
				Axis.ROLL:
					return Stick.LEFT_HORIZONTAL
	return -1
