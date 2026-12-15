# Traza de velocidad por tick en escenarios fijos (plano, sprint, steer, freno, inercia, pendiente, agachado). Comparar antes/después de un cambio de física.
# Correr con: tests/run_headless.sh tests/speed_trace.gd (ver tests/README.md)
# Escribe res://trace_out.txt en la copia temporal (el runner imprime la ruta). Las fases duran lo mismo
# que en tomy (ticks de 60 Hz convertidos al tick rate del proyecto) y se anota un valor por tick real:
# a 120 Hz hay 120 valores por segundo. La primera línea dice el tick rate.
extends Node
func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)
func marker(n: String) -> Node3D:
	for m in get_tree().get_nodes_in_group("debug_spawn"):
		if String(m.name) == n:
			return m
	return null
func act(a: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = pressed
	Input.parse_input_event(ev)
func _ready() -> void:
	for i in ticks(20): await get_tree().physics_frame
	var p := get_tree().get_first_node_in_group("player") as Player
	var out := FileAccess.open("res://trace_out.txt", FileAccess.WRITE)
	out.store_line("# ticks_por_segundo=%d" % Engine.physics_ticks_per_second)
	# [nombre, marker, acciones fase 1, ticks fase 1, acciones fase 2, ticks fase 2] (ticks de 60 Hz)
	for cfg in [
		["flat_push", "4_Rail_y_ledge", ["up"], 240, [], 0],
		["flat_sprint", "4_Rail_y_ledge", ["up", "sprint"], 240, [], 0],
		["flat_steer", "4_Rail_y_ledge", ["up", "right"], 240, [], 0],
		["push_brake", "4_Rail_y_ledge", ["up"], 120, ["down"], 120],
		["push_coast", "4_Rail_y_ledge", ["up"], 120, [], 120],
		["slope_up", "5_Pendientes", ["up"], 240, [], 0],
		["crouch_down", "6_Bajada", ["crouch"], 240, [], 0],
		["crouch_stand", "6_Bajada", ["crouch"], 180, [], 60],
	]:
		DebugTools.teleport_player(marker(cfg[1]))
		for i in ticks(30): await get_tree().physics_frame
		var line := PackedStringArray()
		var states := {}
		for phase in [[cfg[2], cfg[3]], [cfg[4], cfg[5]]]:
			for a in phase[0]: act(a, true)
			for i in ticks(phase[1]):
				await get_tree().physics_frame
				line.append("%.3f" % Vector3(p.velocity.x, 0, p.velocity.z).length())
				states[String(p.player_state_machine.state.name)] = true
			for a in phase[0]: act(a, false)
		out.store_line(cfg[0] + " " + " ".join(line) + " | " + str(states.keys()) + " " + str(p.global_position.snapped(Vector3.ONE * 0.01)))
		for i in ticks(20): await get_tree().physics_frame
	out.close()
	print("== speed_trace: traza en ", ProjectSettings.globalize_path("res://trace_out.txt"))
	get_tree().quit()
