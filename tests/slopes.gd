# Pendientes: a pie, en skate parado y agachado sobre rampas rectas sin marcar, contra la tabla de docs/pendientes.md.
# Correr con: tests/run_headless.sh tests/slopes.gd (ver tests/README.md)
#
# Usa las cuatro rampas del sandbox (9°, 24°, 39° y 65°) y arma dos más fuera de la plataforma (55° y 80°)
# para cubrir también los ángulos del boceto de diseño. Mide velocidades reales (desplazamiento por tick):
#   - a pie se sube sin dificultad hasta ~30°, con dificultad hasta el límite caminable y de ahí no se sube;
#   - en skate parado subir cuesta cada vez más y bajar suma velocidad por encima del máximo en plano;
#     sin tocar nada la tabla se queda (salvo en la rampa que ya es casi una pared);
#   - agachado siempre se baja, cada vez más rápido y más rápido que parado.
extends "res://tests/support/simulation.gd"

const FACE_WEST := Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0))   # cuesta arriba (-X)
const FACE_EAST := Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0))   # cuesta abajo (+X)
const RAMP_HALF_THICKNESS := 0.05
const TERRAIN_LAYER := 1 << 7
## Rampas del sandbox, de la más suave a la más empinada (el piso de la plataforma está en y=0.5)
const SANDBOX_RAMPS := ["Map/InclinedFloor3", "Map/InclinedFloor", "Map/InclinedFloor2", "Map/InclinedFloor4"]
const SANDBOX_FLOOR_Y := 0.5
## Rampas que arma el probe sobre el suelo exterior (y=0.48): [ángulo, z]
const EXTRA_RAMPS := [[55.0, 0.0], [80.0, 30.0]]
const EXTRA_BASE_X := 160.0
const EXTRA_FLOOR_Y := 0.48

var fails := 0
var p: Player
## Cada pendiente: {"node": Node3D, "angle": float, "floor_y": float, "label": String}
var slopes: Array[Dictionary] = []


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  OK   ", msg)
	else:
		fails += 1
		print("  FAIL ", msg)


func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)


func frames(n: int) -> void:
	for i in ticks(n):
		await get_tree().physics_frame


func act(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)


func state_name() -> String:
	return String(p.player_state_machine.state.name)


## Rampa recta de 40 x 10 m que sube hacia -X, con el pie en (EXTRA_BASE_X, z).
func build_ramp(angle_deg: float, z: float) -> Node3D:
	var a := deg_to_rad(angle_deg)
	var body := StaticBody3D.new()
	body.name = "ProbeRamp%d" % int(angle_deg)
	body.collision_layer = TERRAIN_LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, RAMP_HALF_THICKNESS * 2.0, 10.0)
	shape.shape = box
	body.add_child(shape)
	var basis := Basis(Vector3(cos(a), -sin(a), 0.0), Vector3(sin(a), cos(a), 0.0), Vector3(0, 0, 1))
	var origin := Vector3(EXTRA_BASE_X, EXTRA_FLOOR_Y, z) - basis * Vector3(18.0, RAMP_HALF_THICKNESS, 0.0)
	body.transform = Transform3D(basis, origin)
	get_tree().current_scene.add_child(body)
	return body


## Punto sobre la cara de arriba de la rampa, a `along` metros del centro (positivo = hacia abajo),
## separado `lift` metros de la superficie.
func ramp_point(r: Node3D, along: float, lift: float = 0.0) -> Vector3:
	return r.global_transform * Vector3(along, RAMP_HALF_THICKNESS + lift, 0.0)


## Distancia desde el centro (hacia abajo) a la que la cara de arriba corta el piso.
func ramp_base_along(s: Dictionary) -> float:
	var r: Node3D = s["node"]
	return (ramp_point(r, 0.0).y - float(s["floor_y"])) / -r.global_basis.x.y


## Sube la rampa desde el plano con las acciones dadas. Devuelve la velocidad con la que llega al pie,
## la del último medio segundo y la altura ganada.
func climb(s: Dictionary, mount: bool, actions: Array, secs: float) -> Dictionary:
	var r: Node3D = s["node"]
	var floor_y: float = s["floor_y"]
	var base := ramp_point(r, ramp_base_along(s))
	# En skate hace falta carrera para llegar al pie a velocidad de crucero; a pie alcanza con 3 m
	var run_up := 8.0 if mount else 3.0
	p.respawn_transform = Transform3D(FACE_WEST, Vector3(base.x + run_up, floor_y + 0.1, base.z))
	p.respawn(mount)
	await frames(20)
	for a in actions:
		act(a, true)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var prev := p.global_position
	var entry_speed := 0.0
	var max_y := prev.y
	var states := {}
	var on_ramp := false
	var window := PackedFloat32Array()
	var heights := PackedFloat32Array()
	for n in int(secs / dt):
		await get_tree().physics_frame
		var pos := p.global_position
		var speed := (pos - prev).length() / dt
		prev = pos
		max_y = maxf(max_y, pos.y)
		heights.append(pos.y)
		states[state_name()] = true
		if not on_ramp:
			if pos.x < base.x:
				on_ramp = true
			else:
				entry_speed = speed
		window.append(speed)
	for a in actions:
		act(a, false)
	# Promedio del último medio segundo (a pie el snap hace oscilar la velocidad tick a tick)
	var tail := mini(window.size(), int(0.5 / dt))
	var end_speed := 0.0
	for k in tail:
		end_speed += window[window.size() - 1 - k]
	end_speed /= maxf(tail, 1)
	# ¿Sigue subiendo al final? (con inercia se puede trepar un tramo de una rampa que no se puede subir)
	var rising := heights[heights.size() - 1] > heights[heights.size() - 1 - tail] + 0.05
	return {"entry": entry_speed, "end": end_speed, "gain": max_y - floor_y, "rising": rising,
			"states": states.keys(), "fell": states.has("Fallen")}


## Arranca quieto y montado sobre la rampa, a `above` metros del pie, con las acciones dadas.
## Devuelve la velocidad al segundo, la máxima sobre la rampa, cuánto se movió y si se cayó.
func descend(s: Dictionary, actions: Array, secs: float, above: float = 18.0) -> Dictionary:
	var r: Node3D = s["node"]
	var base_along := ramp_base_along(s)
	var base := ramp_point(r, base_along)
	# Separado de la superficie lo justo para que la cápsula (radio 0.3) no nazca dentro de la rampa
	var lift := 0.3 * (1.0 - cos(deg_to_rad(float(s["angle"])))) + 0.03
	p.respawn_transform = Transform3D(FACE_EAST, ramp_point(r, base_along - above, lift))
	p.respawn(true)
	for a in actions:
		act(a, true)
	await frames(6)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var prev := p.global_position
	var start := prev
	var speed_1s := -1.0
	var max_ramp := 0.0
	var states := {}
	var t := 0.0
	var flat_time := -1.0
	var flat_speed := -1.0
	for n in int(secs / dt):
		await get_tree().physics_frame
		t += dt
		var pos := p.global_position
		var speed := (pos - prev).length() / dt
		prev = pos
		states[state_name()] = true
		if speed_1s < 0.0 and t >= 1.0:
			speed_1s = speed
		if flat_time < 0.0:
			if pos.x < base.x - 0.5:
				max_ramp = maxf(max_ramp, speed)
			else:
				flat_time = 0.0
		else:
			# Un cuarto de segundo después de llegar al plano
			flat_time += dt
			if flat_speed < 0.0 and flat_time >= 0.25:
				flat_speed = speed
	for a in actions:
		act(a, false)
	return {"s1": speed_1s, "max": max_ramp, "flat": flat_speed, "moved": prev.distance_to(start),
			"states": states.keys(), "fell": states.has("Fallen")}


func _ready() -> void:
	await frames(20)
	p = get_tree().get_first_node_in_group("player") as Player
	for path: String in SANDBOX_RAMPS:
		slopes.append({"node": get_tree().current_scene.get_node(path), "floor_y": SANDBOX_FLOOR_Y})
	for extra: Array in EXTRA_RAMPS:
		slopes.append({"node": build_ramp(extra[0], extra[1]), "floor_y": EXTRA_FLOOR_Y})
	for s in slopes:
		s["angle"] = rad_to_deg(acos(clampf((s["node"] as Node3D).global_basis.y.dot(Vector3.UP), -1.0, 1.0)))
		s["label"] = "%2.0f°" % s["angle"]
	slopes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["angle"] < b["angle"])
	await frames(5)
	print("== Rampas: ", ", ".join(slopes.map(func(s: Dictionary) -> String: return "%.1f°" % s["angle"])))
	check(slopes.size() == 6 and slopes[0]["angle"] < 12.0 and slopes[5]["angle"] > 75.0, "seis rampas entre ~9° y ~80°")

	var walk_speed := p.WALK_SPEED
	var flat_max := p.SKATE_MAX_FLAT_SPEED
	var foot_limit := p.FOOT_FLOOR_MAX_ANGLE_DEG
	var foot_easy := p.FOOT_SLOPE_EASY_DEG
	var skate_limit := p.SKATE_FLOOR_MAX_ANGLE_DEG

	print("== A pie, cuesta arriba")
	for s in slopes:
		var w: Dictionary = await climb(s, false, ["up"], 4.0)
		var r: Dictionary = await climb(s, false, ["up", "sprint"], 4.0)
		print("  %s  caminar %.2f m/s (+%.1f m) · correr %.2f m/s (+%.1f m)" % [s["label"], w["end"], w["gain"], r["end"], r["gain"]])
		if s["angle"] <= foot_easy:
			check(w["end"] >= walk_speed * 0.85, "%s a pie: se sube sin dificultad (%.0f%% de la velocidad)" % [s["label"], w["end"] / walk_speed * 100.0])
		elif s["angle"] < foot_limit:
			check(w["gain"] > 0.5 and w["rising"] and w["end"] > walk_speed * 0.15 and w["end"] < walk_speed * 0.8,
					"%s a pie: se sube con dificultad (%.0f%% de la velocidad, +%.1f m)" % [s["label"], w["end"] / walk_speed * 100.0, w["gain"]])
			check(r["end"] > w["end"], "%s a pie: corriendo se sube más rápido que caminando" % s["label"])
		else:
			check(w["gain"] < 0.5 and r["gain"] < 0.5, "%s a pie: no se sube (+%.2f m)" % [s["label"], maxf(w["gain"], r["gain"])])

	print("== Skate parado, cuesta arriba con W")
	var prev_ratio := 1.01
	for s in slopes:
		var c: Dictionary = await climb(s, true, ["up"], 4.0)
		var sp: Dictionary = await climb(s, true, ["up", "sprint"], 4.0)
		var ratio: float = c["end"] / flat_max
		print("  %s  crucero: llega %.1f, sube a %.2f m/s (+%.1f m) · sprint: llega %.1f, sube a %.2f m/s (+%.1f m)%s" % [s["label"],
				c["entry"], c["end"], c["gain"], sp["entry"], sp["end"], sp["gain"], "  [caída]" if c["fell"] or sp["fell"] else ""])
		if s["angle"] < 30.0:
			check(ratio > 0.8 and ratio < prev_ratio, "%s en skate: subir cuesta poco (%.0f%% del máximo en plano)" % [s["label"], ratio * 100.0])
		elif s["angle"] < 60.0:
			check(ratio > 0.3 and ratio < 0.8 and ratio < prev_ratio and not c["fell"],
					"%s en skate: subir cuesta bastante pero se sube (%.0f%% del máximo en plano)" % [s["label"], ratio * 100.0])
			check(sp["end"] > c["end"], "%s en skate: con sprint se sube más rápido" % s["label"])
		else:
			check(not c["rising"] and not sp["rising"],
					"%s en skate: no se sube (la inercia alcanza para +%.1f m y vuelve)" % [s["label"], maxf(c["gain"], sp["gain"])])
		prev_ratio = ratio

	print("== Skate parado, cuesta abajo con W (desde quieto)")
	var prev_max := flat_max
	for s in slopes:
		# Más empinado que el límite de piso del skate ya es una pared: se mide más abajo, cayendo sin input
		if s["angle"] > skate_limit:
			continue
		var d: Dictionary = await descend(s, ["up"], 3.5)
		print("  %s  1 s %.1f, máx %.1f m/s, en el plano %.1f m/s%s" % [s["label"], d["s1"], d["max"], d["flat"], "  [caída]" if d["fell"] else ""])
		check(d["max"] > prev_max + 0.3, "%s en skate: bajar suma velocidad (máx %.1f > %.1f)" % [s["label"], d["max"], prev_max])
		check(not d["fell"] and d["flat"] > d["max"] - 2.5, "%s en skate: al pie de la rampa sigue rodando (%.1f m/s en el plano)" % [s["label"], d["flat"]])
		prev_max = d["max"]

	print("== Skate parado, sin tocar nada (desde quieto)")
	for s in slopes:
		var d: Dictionary = await descend(s, [], 2.0)
		print("  %s  recorrió %.2f m, máx %.1f m/s" % [s["label"], d["moved"], d["max"]])
		s["idle_moved"] = d["moved"]
		if s["angle"] < 45.0:
			check(d["moved"] < 0.05, "%s parado sin input: la tabla se queda" % s["label"])
		elif s["angle"] > 60.0:
			check(d["moved"] > 5.0, "%s parado sin input: se va cuesta abajo" % s["label"])

	print("== Skate agachado (desde quieto)")
	var prev_s1 := 0.5
	for s in slopes:
		var d: Dictionary = await descend(s, ["crouch"], 3.5)
		await frames(10)
		print("  %s  1 s %.1f, máx %.1f m/s (recorrió %.1f m)%s" % [s["label"], d["s1"], d["max"], d["moved"], "  [caída]" if d["fell"] else ""])
		check(d["moved"] > 3.0, "%s agachado: baja sí o sí (%.1f m)" % [s["label"], d["moved"]])
		# Por encima del límite de piso del skate ya es caída libre contra la pared: no hay más para sumar
		if s["angle"] <= skate_limit:
			check(d["moved"] > float(s["idle_moved"]) + 0.5, "%s agachado: baja más que parado sin input" % s["label"])
			check(d["s1"] > prev_s1 * 1.05, "%s agachado: acelera más que en la rampa anterior (%.1f m/s al segundo)" % [s["label"], d["s1"]])
			check(not d["fell"], "%s agachado: llega abajo sin caerse (%.1f m/s en el plano)" % [s["label"], d["flat"]])
		else:
			check(d["s1"] > 8.0, "%s agachado: mucha velocidad (%.1f m/s al segundo)" % [s["label"], d["s1"]])
		prev_s1 = d["s1"]

	print("\nRESULTADO pendientes: %d fallas" % fails)
	await finish_simulation(fails)
