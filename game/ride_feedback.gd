class_name RideFeedback
extends Node
## Sólo responde el mando del piloto local. Nunca se elige una emisora de
## vuelo por posición en la lista de dispositivos.
const JOINT := preload("res://assets/audio/game/deck_joint.wav")
var _rig: PilotRig
var _pad := -1
var _wheel := 0.0
var _rattle := 0.0
var _flying := false
var _was_sliding := false


func _init(rig: PilotRig) -> void:
	_rig = rig


func _ready() -> void:
	_rig.player.landed.connect(_land)
	_rig.player.jumped.connect(func() -> void: _pulse(0.18, 0.12, 0.045))
	_rig.drone.impacted.connect(_hit)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.25):
		if Input.is_joy_known(event.device):
			_pad = event.device
	elif event is InputEventKey and event.pressed:
		_pad = -1


func _land(impact: float, perfect: bool) -> void:
	if _rig.view == PilotRig.View.PLAYER:
		var gain := clampf(impact / 10.0, 0.15, 1.0)
		_pulse(0.38, gain * (0.43 if perfect else 0.86), 0.045 + gain * 0.08)


func _hit(amount: float) -> void:
	if _rig.view == PilotRig.View.DRONE:
		_pulse(0.6, 0.28 + 0.7 * amount, 0.07 + 0.11 * amount)


func _pulse(weak: float, strong: float, duration: float) -> void:
	if _pad < 0 or not Input.is_joy_known(_pad):
		return
	var gain := GameSettings.get_rumble()
	if gain > 0.0:
		Input.start_joy_vibration(_pad, weak * gain, strong * gain, duration)


func _physics_process(delta: float) -> void:
	var pl := _rig.player
	var flying := _rig.drone.is_flying()
	if flying and not _flying and _rig.view == PilotRig.View.DRONE:
		_pulse(0.24, 0.21, 0.085)
	_flying = flying
	if not pl.on_board or not pl.is_on_floor() or pl.grinding or pl.dead:
		_wheel = 0.0
		_was_sliding = false
		return
	var speed := pl.get_ground_speed()
	var slide := pl.skate_physics.sliding
	_rattle -= delta
	if slide and (not _was_sliding or _rattle < 0.0):
		_pulse(0.34, 0.08, 0.054)
		_rattle = 0.14
	_was_sliding = slide
	if speed < 2.0:
		return
	_wheel += speed * delta
	if _wheel >= 4.7:
		_wheel = fmod(_wheel, 4.7)
		var gain := smoothstep(2, 14, speed)
		Sfx.play_at(pl, JOINT, pl.global_position, 2.0, -21.0 + gain * 10.0)
		if not slide:
			_pulse(0.08 + 0.13 * gain, 0.045, 0.025)
