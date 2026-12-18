class_name FlightMode
extends RefCounted


enum Type{ACRO, HORIZON, SPEED, TRACK, CINE, LAUNCH, TURTLE, RECOVER}

var type: Type

## The mixer consumes these four values immediately, once per control step.
var output := FlightCommand.new()
var dt := 0.0
var flight_state: FlightState = null
var control_profile: ControlProfile = null


func _init() -> void:
	type = Type.ACRO


func _to_string() -> String:
	return "NONE"


## The mode starts flying: it was just selected, or the drone was armed with it.
func start() -> void:
	pass


func get_command(input: FlightCommand) -> FlightCommand:
	return _get_command(input)


func update_loop_dt(delta: float) -> void:
	dt = delta


func _get_command(input: FlightCommand) -> FlightCommand:
	return input
