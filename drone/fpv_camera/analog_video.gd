class_name AnalogVideo
extends CanvasLayer
## The analog video link between the drone and its pilot: what the FPV view looks like once it
## went through the air.
##
## With a good signal the picture is soft, has a light grain and gets an interference burst
## every few seconds. Past `clear_range` the signal drops with the distance, and at
## `lost_range` there is little left but snow. It only changes the picture: the sticks keep
## working at any distance.
##
## It covers the FPV camera and the flight HUD, because the OSD travels in the same signal.
## The layers above (key hints, tricks, menus) belong to the game and stay clean. Whoever
## knows the drone and the pilot writes `distance` (see PilotRig).

const SHADER := preload("res://drone/fpv_camera/analog_video.gdshader")
## Above the flight HUD (0), below the key hints (2) and the tricks (3)
const VIDEO_LAYER := 1
## The noise changes this many times per second, whatever the frame rate
const FIELD_RATE := 30.0
const FIELD_WRAP := 1 << 16

## Up to this distance (m) between the drone and its pilot the signal is good
@export var clear_range := 100.0
## From this distance (m) on the picture is lost
@export var lost_range := 300.0

@export_group("Interference bursts")
## Shortest and longest wait (s) between bursts with a good signal
@export var burst_wait := Vector2(4.0, 10.0)
## The wait is multiplied by this when the signal is almost lost
@export_range(0.01, 1.0) var burst_wait_factor_lost := 0.08
## Shortest and longest duration (s)
@export var burst_duration := Vector2(0.15, 0.5)
## Weakest and strongest burst with a good signal
@export var burst_strength := Vector2(0.4, 0.8)

## From the drone to its pilot, in meters
var distance := 0.0
## What the picture shows right now, 0 to 1: signal lost with the distance, and the burst
var loss := 0.0
var interference := 0.0
var burst := 0.0

var _material: ShaderMaterial = null
var _fading := FastNoiseLite.new()
var _time := 0.0
var _burst_in := 0.0
var _burst_elapsed := 0.0
var _burst_length := 0.0
var _burst_peak := 0.0


func _ready() -> void:
	layer = VIDEO_LAYER
	_fading.seed = randi()
	_fading.frequency = 1.0

	_material = ShaderMaterial.new()
	_material.shader = SHADER
	var picture := ColorRect.new()
	picture.name = "Picture"
	picture.material = _material
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_schedule_burst()
	set_active(false)


func _process(delta: float) -> void:
	_time += delta
	loss = _faded(loss_at(distance))
	_update_burst(delta)

	_material.set_shader_parameter(&"loss", loss)
	_material.set_shader_parameter(&"burst", maxf(burst, interference))
	_material.set_shader_parameter(&"field", int(_time * FIELD_RATE) % FIELD_WRAP)


## Shows the link on screen together with the FPV camera, or stops it.
func set_active(active: bool) -> void:
	visible = active
	set_process(active)


## Part of the signal lost at a distance: 0 up to `clear_range`, 1 from `lost_range` on.
func loss_at(meters: float) -> float:
	return clampf(inverse_lerp(clear_range, lost_range, meters), 0.0, 1.0)


## A weak signal comes and goes. A good one or a lost one does not.
func _faded(base: float) -> float:
	return clampf(base + 0.3 * sin(PI * base) * _fading.get_noise_1d(_time), 0.0, 1.0)


# --- Interference bursts --------------------------------------------------------------------

func _update_burst(delta: float) -> void:
	if _burst_in > 0.0:
		# The worse the signal, the faster the wait goes by
		_burst_in -= delta / lerpf(1.0, burst_wait_factor_lost, loss)
		if _burst_in <= 0.0:
			_start_burst()
		return
	_burst_elapsed += delta
	if _burst_elapsed >= _burst_length:
		burst = 0.0
		_schedule_burst()
	else:
		burst = _burst_peak * sin(PI * _burst_elapsed / _burst_length)


func _schedule_burst() -> void:
	_burst_in = randf_range(burst_wait.x, burst_wait.y)


func _start_burst() -> void:
	_burst_elapsed = 0.0
	_burst_length = randf_range(burst_duration.x, burst_duration.y)
	_burst_peak = lerpf(randf_range(burst_strength.x, burst_strength.y), 1.0, loss)
	_material.set_shader_parameter(&"burst_center", randf())
	_material.set_shader_parameter(&"burst_size", randf_range(0.1, 0.45))
