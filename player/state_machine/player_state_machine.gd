class_name PlayerStateMachine
extends Node

signal transitioned(state_name)

@export var initial_state := NodePath()
@onready var state: PlayerState = get_node(initial_state)
@export var player: Player
@export var label_state: Label

# Capturar ambos flancos permite pulsar y soltar entre dos pasos de física.
var _events: Array[InputEvent] = []
var _jump_buffer := 0.0


func _ready() -> void:
	#Espera al que se inicie el padre
	await owner.ready
	for child in get_children():
		child.state_machine = self
		child.sm_ready()
	state.sm_enter({})


func _unhandled_input(event: InputEvent) -> void:
	if not player._is_listening() or event.is_echo():
		return
	if event.is_action("jump") or event.is_action_pressed("mount") \
			or event.is_action_pressed("debug_force_fall") or event.is_action_pressed("crouch"):
		_events.append(event)


func reset_input() -> void:
	_events.clear()
	_jump_buffer = 0.0


func _process(_delta: float) -> void:
	label_state.text = state.name + player.get_debug_suffix()


func _physics_process(delta: float) -> void:
	# El padre ya tomó la dirección y actualizó el piso. Resolver primero el contacto
	# permite recibir una orden nueva justo al aterrizar.
	state.sm_process(delta)
	if player._is_listening():
		for event in _events:
			if event.is_action_pressed("jump") and not player.on_board and state.name == &"InAir" \
					and not player.can_coyote_jump():
				_jump_buffer = player.FOOT_JUMP_BUFFER
			else:
				state.sm_input(event)
		if _jump_buffer > 0.0 and player.is_on_floor():
			if state is FootState:
				(state as FootState).jump()
			_jump_buffer = 0.0
		_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_events.clear()
	state.sm_physics_process(delta)


func transition_to(new_state : String, msg: Dictionary = {}):
	assert(has_node(new_state), "El estado no funciona, [func transition_to]")
	state.sm_exit()
	state = get_node(new_state)
	state.sm_enter(msg)
	transitioned.emit(new_state)
