# Cámara parcial (nodo Tilt): input direccional, inclinación en la pared y recuperación, yaw inclinado.
# Correr con: tests/run_headless.sh tests/camera.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"
# T4: cámara parcial (Tilt)
# Los ticks del probe están pensados a 60 Hz; ticks(n) los pasa al tick rate del proyecto (mismo tiempo).
var fails := 0

func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c: fails += 1

func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)

func frames(n: int) -> void:
	for i in ticks(n): await get_tree().physics_frame

func act(a: String, pressed: bool) -> void:
	var ev := InputEventAction.new(); ev.action = a; ev.pressed = pressed; Input.parse_input_event(ev)

func p() -> Player:
	return get_tree().get_first_node_in_group("player") as Player

func tilt_deg() -> float:
	return rad_to_deg(acos(clampf(p().tilt.global_transform.basis.y.dot(Vector3.UP), -1.0, 1.0)))

func _ready() -> void:
	await frames(20)
	var pl := p()

	print("== T4.0 input_direction equivale a la fórmula vieja en plano")
	var ok := true
	for yaw_deg: float in [0.0, 37.0, 90.0, -120.0, 180.0]:
		pl.head.rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
		for xz: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			var old_dir := Vector3(xz.x, 0.0, xz.y).rotated(Vector3.UP, pl.head.global_rotation.y).normalized()
			var f := pl.get_flat_forward()
			var r := f.cross(Vector3.UP)
			var new_dir := (r * xz.x - f * xz.y).normalized()
			if old_dir.distance_to(new_dir) > 0.001:
				ok = false
				print("  diff yaw=%s xz=%s old=%s new=%s" % [yaw_deg, xz, old_dir, new_dir])
	check(ok, "misma dirección en 20 combinaciones")
	pl.head.rotation = Vector3.ZERO

	print("== T4.1 inclinación en la pared y recuperación")
	var one_second := ticks(60)
	pl.respawn_transform = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(0, 0.5, -27))
	pl.respawn(true)
	await frames(10)
	check(tilt_deg() < 0.5, "en plano la vista está a nivel (%.1f°)" % tilt_deg())
	pl.velocity = Vector3(10, 0, 0)
	var max_tilt := 0.0
	var tilt_at_60 := -1.0
	var inverted := false
	var landed_tick := -1
	var tilt_after_landing := -1.0
	for i in ticks(300):
		await get_tree().physics_frame
		var td := tilt_deg()
		max_tilt = maxf(max_tilt, td)
		if pl.tilt.global_transform.basis.y.dot(Vector3.UP) <= 0.0: inverted = true
		if tilt_at_60 < 0.0 and pl.is_on_floor() and pl.surface_angle_deg > 60.0 and pl.vert_weight > 0.5:
			tilt_at_60 = td
		var st := String(pl.player_state_machine.state.name)
		if landed_tick < 0 and i > one_second and st != "InAir" and pl.is_on_floor() and pl.surface_angle_deg < 3.0:
			landed_tick = i
		if landed_tick > 0 and i == landed_tick + one_second:
			tilt_after_landing = td
	print("  max_tilt=%.1f° tilt@>60°=%.1f° invertida=%s landed_tick=%d tilt+1s=%.1f°" % [max_tilt, tilt_at_60, inverted, landed_tick, tilt_after_landing])
	check(max_tilt >= 20.0 and max_tilt <= 45.0, "en la pared la vista se inclina entre 20° y 45° (máx %.1f°)" % max_tilt)
	check(not inverted, "el horizonte nunca se invierte")
	# Recuperación: subida corta (v=4, no sale del tubo), vuelta al fondo plano, 1 s (60 ticks a 60 Hz) después a nivel
	pl.respawn_transform = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(0, 0.5, -27))
	pl.respawn(true)
	await frames(10)
	pl.velocity = Vector3(4, 0, 0)
	var seen_vert := false
	var flat_tick := -1
	var tilt_recovered := -1.0
	for i in ticks(240):
		await get_tree().physics_frame
		if pl.vert_weight > 0.5: seen_vert = true
		if flat_tick < 0 and seen_vert and pl.is_on_floor() and pl.surface_angle_deg < 3.0:
			flat_tick = i
		if flat_tick > 0 and i == flat_tick + one_second:
			tilt_recovered = tilt_deg()
	print("  recuperación: flat_tick=%d tilt+1s=%.1f°" % [flat_tick, tilt_recovered])
	check(tilt_recovered >= 0.0 and tilt_recovered < 3.0, "1 s después de volver al fondo plano: < 3° (%.1f°)" % tilt_recovered)

	print("== T4.2 el yaw del mouse sigue funcionando inclinado")
	pl.respawn_transform = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(0, 0.5, -27))
	pl.respawn(true)
	await frames(10)
	pl.velocity = Vector3(6, 0, 0)
	await frames(40)
	var f0 := pl.get_flat_forward()
	pl.head.rotate_y(deg_to_rad(-90))
	var f1 := pl.get_flat_forward()
	var turned := rad_to_deg(f0.signed_angle_to(f1, Vector3.UP))
	print("  tilt=%.1f° giro plano tras rotate_y(-90)=%.1f°" % [tilt_deg(), turned])
	check(absf(absf(turned) - 90.0) < 15.0, "girar 90° la cabeza gira ~90° el forward aplanado")

	print("\nRESULTADO T4: %d fallas" % fails)
	await finish_simulation(fails)
