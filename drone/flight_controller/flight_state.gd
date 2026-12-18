class_name FlightState
extends RefCounted


var position := Vector3.ZERO
var orientation := Vector3.ZERO
var velocity := Vector3.ZERO
var angular_velocity := Vector3.ZERO

var basis := Basis.IDENTITY

## Last lateral contact, in world space. Stabilized modes can back away from it.
var wall := Vector3.ZERO
var wall_left := 0.0
