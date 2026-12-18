extends Node3D

@export var camera: Camera3D
@export var noise: FastNoiseLite
@export var intensity: float = 100.0
@export var max_intensity: float = 200.0
var current_intensity: float = 0.0
var shake_time_duration: float = 0.8
var shake_time_left: float = 0.0
var time_since_ready: float = 0.0
@export var frequency: float = 10.0

func reset() -> void:
	shake_time_left = 0.0
	current_intensity = 0.0
	camera.h_offset = 0.0
	camera.v_offset = 0.0


func _process(delta: float) -> void:
	time_since_ready += delta
	if shake_time_left <= 0.0:
		return
	shake_time_left = maxf(0.0, shake_time_left - delta)
	var strength := _envelope()
	var t := time_since_ready * frequency * 4.0
	camera.h_offset = strength * noise.get_noise_1d(t) * 0.55
	camera.v_offset = strength * noise.get_noise_1d(t + 91.0)


func _envelope() -> float:
	return current_intensity * pow(shake_time_left / shake_time_duration, 2.0)


func shake(duration: float, shake_intensity: float = intensity) -> void:
	# Al cargar un ollie se solicita en cada tick. No acumular amplitud ni crear
	# decenas de tweens que se cancelan entre sí.
	var peak := minf(shake_intensity * 0.04, max_intensity)
	if duration <= 0.0 or peak <= _envelope():
		return
	shake_time_duration = duration
	shake_time_left = duration
	current_intensity = peak
