extends Node3D


const RPM := 4.0
const ANGLE := 0.5

var throttle := 0.0
var yaw := 0.0
var pitch := 0.0
var roll := 0.0


func _ready() -> void:
	$Motor1/Propeller1/PropBlurDisk.hide()
	$Motor2/Propeller2/PropBlurDisk.hide()
	$Motor3/Propeller3/PropBlurDisk.hide()
	$Motor4/Propeller4/PropBlurDisk.hide()
	$Motor1/Propeller1/CCW.hide()
	$Motor2/Propeller2/CW.hide()
	$Motor3/Propeller3/CCW.hide()
	$Motor4/Propeller4/CW.hide()

	var color := Color(0.7, 0.05, 0.05)
	var prop := "CW"
	for i in 4:
		if i == 1 or i == 3:
			prop = "CCW"
		get_node("Motor%d/Propeller%d/%s" % [i + 1, i + 1, prop]) \
				.mesh.surface_get_material(0).set_shader_parameter("propeller_color", color)


func _process(delta: float) -> void:
	throttle = (Controls.get_channel(&"throttle") + 1.0) / 2.0
	yaw = Controls.get_channel(&"yaw")
	pitch = -Controls.get_channel(&"pitch")
	roll = Controls.get_channel(&"roll")
	transform =Transform3D.IDENTITY.rotated(Vector3.UP, -yaw * ANGLE) \
			.rotated(Vector3.RIGHT, pitch * ANGLE).rotated(Vector3.FORWARD, roll * ANGLE)
	$Motor1/Motor_Rotor.rotate_object_local(Vector3.UP, min(-(throttle * RPM - yaw + pitch + roll) * RPM * delta, 0))
	$Motor1/Propeller1.rotate_object_local(Vector3.UP, min(-(throttle * RPM - yaw + pitch + roll) * RPM * delta, 0))
	$Motor2/Motor_Rotor.rotate_object_local(Vector3.UP, max((throttle * RPM + yaw + pitch - roll) * RPM * delta, 0))
	$Motor2/Propeller2.rotate_object_local(Vector3.UP, max((throttle * RPM + yaw + pitch - roll) * RPM * delta, 0))
	$Motor3/Motor_Rotor.rotate_object_local(Vector3.UP, min(-(throttle * RPM - yaw - pitch - roll) * RPM * delta, 0))
	$Motor3/Propeller3.rotate_object_local(Vector3.UP, min(-(throttle * RPM - yaw - pitch - roll) * RPM * delta, 0))
	$Motor4/Motor_Rotor.rotate_object_local(Vector3.UP, max((throttle * RPM + yaw - pitch + roll) * RPM * delta, 0))
	$Motor4/Propeller4.rotate_object_local(Vector3.UP, max((throttle * RPM + yaw - pitch + roll) * RPM * delta, 0))
