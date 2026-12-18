class_name PID
extends RefCounted


var target := 0.0
var err := 0.0
var err_prev := 0.0
var mv_prev := 0.0
var proportional := 0.0
var integral := 0.0
var windup := false
var derivative := 0.0
var tau := 0.01
var output := 0.0

var clamp_low: float = -INF
var clamp_high: float = INF
var clamped_output := 0.0
var saturated := false

var disabled := false
var _sampled := false

var kp := 0.0
var ki := 0.0
var kd := 0.0


func set_coefficients(p: float, i: float, d: float) -> void:
	if p > 0:
		kp = p
	if i > 0:
		ki = i
	if d > 0:
		kd = d


func set_clamp_limits(low: float, high: float) -> void:
	clamp_low = low
	clamp_high = high


func reset() -> void:
	_sampled = false
	windup = false
	target = 0.0
	err = 0.0
	err_prev = 0.0
	mv_prev = 0.0
	reset_integral()
	saturated = false
	derivative = 0.0
	output = 0.0
	clamped_output = 0.0


func reset_integral(i := 0.0) -> void:
	integral = i


func get_output(mv: float, dt: float) -> float:
	if disabled or dt <= 0.0:
		return 0.0

	err = target - mv
	if not _sampled:
		mv_prev = mv
		err_prev = err
		_sampled = true

	proportional = kp * err

	integral += 0.5 * ki * dt * (err + err_prev)
	var integral_max := maxf(clamp_high - proportional, 0)
	var integral_min := minf(clamp_low - proportional, 0)
	if integral <= integral_min or integral >= integral_max:
		windup = true
	else:
		windup = false
	integral = clampf(integral, integral_min, integral_max)

	# Derivative checked measurement: opposite sign from derivative checked error
	# Low-pass filter checked derivative
	derivative = (2 * kd * (mv_prev - mv) + (2 * tau - dt) * derivative) / (2 * tau + dt)

	err_prev = err
	mv_prev = mv

	output = proportional + integral + derivative
	clamped_output = clampf(output, clamp_low, clamp_high)
	saturated = output != clamped_output

	return clamped_output
