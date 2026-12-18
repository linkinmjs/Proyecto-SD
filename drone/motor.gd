@tool
class_name Motor
extends Node3D


@onready var propeller := get_children().back() as Propeller

@export var clockwise := true :
	set(cw):
		clockwise = cw
		if propeller:
			propeller.clockwise = clockwise
@export_range (0.0, 10000.0) var MAX_TORQUE := 1000.0
@export_range (0.0, 60000.0) var MAX_RPM := 10000.0
@export_range (0, 200000) var RPM_ACCELERATION := 16000.0
@export_range (0, 100) var MIN_POWER := 1
@export_range (100, 20000) var kv := 2000
@export_range (101, 9999) var motor_size := 2207

var rpm := 0.0 :
	set(x):
		rpm = clampf(x, -MAX_RPM, MAX_RPM)
		propeller.rpm = rpm
var _load := 0.0
var rpm_target := 0.0
var max_rpm_change := 0.0
var powered := false

@onready var rotor := $Motor_Rotor

## One sample at each speed, crossfaded only with its neighbor. A sample always
## occupies the same channel (even or odd) so crossing a boundary keeps its phase.
const LOOPS: Array[AudioStream] = [
	preload("res://assets/audio/drone/propellers/idle.wav"),
	preload("res://assets/audio/drone/propellers/motor1.wav"),
	preload("res://assets/audio/drone/propellers/motor2.wav"),
	preload("res://assets/audio/drone/propellers/motor3.wav"),
	preload("res://assets/audio/drone/propellers/motor4.wav"),
	preload("res://assets/audio/drone/propellers/motor5.wav"),
	preload("res://assets/audio/drone/propellers/motor6.wav"),
	preload("res://assets/audio/drone/propellers/motor7.wav"),
]
const RATIOS := [0.02, 0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0]
const PITCH_LOW := [0.85, 0.73, 0.8, 0.81, 0.8, 0.82, 0.91]
const PITCH_HIGH := [1.0, 1.15, 1.25, 1.22, 1.23, 1.22, 1.1]
var _voices: Array[AudioStreamPlayer3D] = []


func _ready() -> void:
	clockwise = clockwise

	if Engine.is_editor_hint():
		return

	max_rpm_change = MAX_TORQUE * 0.001 * RPM_ACCELERATION
	for i in 2:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"Motors"
		voice.unit_size = 2.0
		voice.panning_strength = 0.45
		voice.max_db = -6.0
		add_child(voice)
		_voices.append(voice)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	var rot := rpm * PI / 30.0
	if clockwise:
		rot = -rot
	rotor.rotate_object_local(Vector3.UP, rot * delta)
	propeller.rotate_object_local(Vector3.UP, rot * delta)

	rotor.transform = rotor.transform.orthonormalized()
	propeller.transform = propeller.transform.orthonormalized()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	var abs_rpm := absf(rpm)
	# El cambio de carga se oye al dar gas y se relaja al alcanzar las RPM pedidas.
	var demand := clampf((absf(rpm_target) - abs_rpm) / maxf(MAX_RPM * 0.32, 1.0), -1.0, 1.0)
	_load = lerpf(_load, demand if powered else 0.0, 1.0 - exp(-delta * (33.0 if demand > _load else 11.0)))
	update_sound(abs_rpm)


func update_thrust(delta: float) -> void:
	var rpm_clamp := max_rpm_change * delta
	if powered:
		rpm = clampf(rpm_target, rpm - rpm_clamp, rpm + rpm_clamp)
	else:
		rpm_clamp = absf(sign(rpm) * max_rpm_change * absf(rpm) / 10000 * delta)
		rpm = clampf(0, rpm - rpm_clamp, rpm + rpm_clamp)


func set_pwm(p: float) -> void:
	rpm_target = clampf(p, -1.0, 1.0) * MAX_RPM


func update_sound(abs_rpm: float) -> void:
	if abs_rpm < 10.0 or MAX_RPM <= 0.0:
		stop_sound()
		return
	var ratio := abs_rpm / MAX_RPM
	var low := 0
	while low < LOOPS.size() - 2 and ratio >= RATIOS[low + 1]:
		low += 1
	var t := clampf(inverse_lerp(RATIOS[low], RATIOS[low + 1], ratio), 0.0, 1.0)
	var level := minf(1.0, ratio / maxf(MIN_POWER * 0.01, 0.001))
	_play(low, lerpf(1.0, PITCH_HIGH[low], t), level * cos(t * PI * 0.5))
	_play(low + 1, lerpf(PITCH_LOW[low], 1.0, t), level * sin(t * PI * 0.5))


func _play(index: int, pitch: float, gain: float) -> void:
	var voice := _voices[index % 2]
	voice.pitch_scale = pitch * (1.0 + _load * 0.045)
	# The cap moves with the gain. Through the FPV camera the listener sits a few centimetres
	# from the motors, and a fixed cap would hold both voices at the same level: no crossfade
	# and no fade at low RPM.
	var level := linear_to_db(maxf(gain, 0.0001)) + 1.8 * _load
	voice.volume_db = -8.0 + level
	voice.max_db = -6.0 + level
	if voice.stream != LOOPS[index]:
		voice.stream = LOOPS[index]
		voice.play()
	elif not voice.playing:
		voice.play()


func stop_sound() -> void:
	for voice in _voices:
		if voice.playing:
			voice.stop()
