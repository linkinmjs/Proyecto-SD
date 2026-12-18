# Los enemigos, la piedra y el dron que se pierde, sobre el nivel base: el francotirador apunta, se
# tapa y mata; el dron bomba persigue, rodea paredes, se rinde y explota; la cámara da la alarma; el
# dron bebé explota si se le acercan; las piedras detonan, ciegan y accionan; el dron propio se
# rompe, esquiva en un flip y vuelve al inventario.
# Correr con: tests/run_headless.sh tests/enemies.gd (ver tests/README.md)
extends "res://tests/support/simulation.gd"

const TEMPLATE := "res://levels/template/level_template.tscn"
const HOME := Vector3(0, 0.05, 0)

var fails := 0
var deaths: Array[StringName] = []


func check(c: bool, m: String) -> void:
	print(("  OK   " if c else "  FAIL ") + m)
	if not c:
		fails += 1


func ticks(n: int) -> int:
	return ceili(n * Engine.physics_ticks_per_second / 60.0)


func frames(n: int) -> void:
	for i in ticks(n):
		await get_tree().physics_frame


func act(a: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = pressed
	Input.parse_input_event(ev)


func level() -> Level:
	return get_tree().current_scene as Level


func rig() -> PilotRig:
	return level().local_rig


func player() -> Player:
	return rig().player


func drone() -> Drone:
	return rig().drone


## El jugador a pie en `at`, vivo, mirando a -Z o hacia `look_at`.
func put(at: Vector3, look := Vector3.INF) -> void:
	var pl := player()
	# Si acaba de morir, el nivel lo va a devolver solo: hay que dejarlo terminar
	await until(func() -> bool: return not pl.dead, 4.0)
	pl.respawn_transform = Transform3D(Basis.IDENTITY, at)
	pl.respawn(false)
	await frames(10)
	if look.is_finite():
		aim_at(look)
	deaths.clear()


func aim_at(point: Vector3) -> void:
	var pl := player()
	var to := point - pl.camera.global_position
	pl.head.rotation.y = atan2(-to.x, -to.z)
	pl.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())


## Espera a que muera. Devuelve los segundos que tardó, o INF.
func until_dead(limit: float) -> float:
	return await until(func() -> bool: return not deaths.is_empty(), limit)


func until(done: Callable, limit: float) -> float:
	var waited := 0.0
	while not done.call() and waited < limit:
		await get_tree().physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	return waited if done.call() else INF


func add(path: String, at: Vector3) -> Node3D:
	var piece := (load(path) as PackedScene).instantiate() as Node3D
	piece.position = at
	level().get_node("Blocks").add_child(piece)
	await frames(4)
	return piece


func wall(size: Vector3, at: Vector3) -> Block:
	var block := Block.new()
	block.size = size
	block.position = at + Vector3.UP * size.y * 0.5
	level().get_node("Blocks").add_child(block)
	await frames(6)
	return block


func clear() -> void:
	for node in level().get_node("Blocks").get_children():
		node.queue_free()
	await frames(6)


## El dron propio quieto en el aire, armado.
func fly(at: Vector3) -> void:
	var d := drone()
	d.recharge.stop()
	if d.stowed:
		d.deploy(Transform3D(Basis.IDENTITY, at))
	else:
		d._place(Transform3D(Basis.IDENTITY, at))
	d.freeze = true
	d.flight_controller.state_armed = true
	await frames(4)


func land() -> void:
	var d := drone()
	d.freeze = false
	d.recharge.stop()
	if d.flight_controller.state_armed:
		d.flight_controller._on_disarm_input()
	if d.stowed:
		d.deploy(Transform3D(Basis.IDENTITY, Vector3(80, 0.1, 80)))
	else:
		d._place(Transform3D(Basis.IDENTITY, Vector3(80, 0.1, 80)))
	await frames(4)


func _ready() -> void:
	await frames(5)
	get_tree().change_scene_to_file(TEMPLATE)
	await frames(30)
	var _discard := player().killed.connect(func(cause: StringName) -> void: deaths.append(cause))
	await land()
	await _sniper()
	await _blast()
	await _bomb_drone()
	await _camera()
	await _lure()
	await _stones()
	await _own_drone()
	print("\nRESULTADO enemies: %d fallas" % fails)
	await finish_simulation(fails)


func _sniper() -> void:
	print("== 1. Francotirador")
	var zone := await add("res://enemies/sniper_zone.tscn", Vector3(0, 0, -20)) as SniperZone
	await put(HOME)
	await frames(60)
	check(is_zero_approx(zone.aim) and deaths.is_empty(), "afuera de la zona no apunta")

	await put(Vector3(0, 0.05, -20))
	await frames(60)
	var threat := player().threats.worst()
	check(threat != null and threat.key == &"THREAT_SNIPER", "adentro lo apunta y el jugador se entera")
	check((zone._laser as MeshInstance3D).visible, "se ve el láser")
	var seconds := await until_dead(6.0)
	check(deaths == [&"sniper"], "lo mata de un tiro (%s)" % [deaths])
	check(absf(seconds + 1.0 + 10.0 / 60.0 - zone.aim_seconds) < 0.25, "a los %.1f s de tenerlo en la mira (%.2f)" % [zone.aim_seconds, seconds + 1.0 + 10.0 / 60.0])
	check(not player().action_pressed(&"up") and player().dead, "muerto no responde a las teclas")
	var back := await until(func() -> bool: return not player().dead, 4.0)
	check(is_finite(back), "sin partida, reaparece solo (%.1f s)" % back)

	await put(Vector3(0, 0.05, -20))
	await frames(100)
	var aimed := zone.aim
	await put(HOME)
	await frames(30)
	check(aimed > 0.5 and zone.aim < aimed and deaths.is_empty(), "salir a tiempo lo salva y la puntería se va (%.2f a %.2f)" % [aimed, zone.aim])

	# El nido está a 20 m hacia -Z y 8 m de alto
	var cover := await wall(Vector3(4, 3, 0.5), Vector3(0, 0, -21.5))
	await put(Vector3(0, 0.05, -20))
	await frames(60 * 4)
	check(deaths.is_empty() and zone.aim < 0.05, "detrás de una pared no lo ve")
	cover.queue_free()
	await frames(4)

	await put(HOME)
	await frames(120)
	await fly(Vector3(0, 3, -20))
	var d := drone()
	var lost := await until(func() -> bool: return d.recharge.is_running(), 5.0)
	check(is_finite(lost) and d.stowed and deaths.is_empty(), "sin jugador a la vista le tira al dron y lo rompe (%.1f s)" % lost)
	await land()
	zone.aims_at_drones = false
	await frames(150)
	await fly(Vector3(0, 3, -20))
	await frames(60 * 4)
	check(not d.recharge.is_running(), "con aims_at_drones apagado lo ignora")
	await land()
	await clear()


func _blast() -> void:
	print("== 2. Explosión")
	await put(HOME)
	Blast.explode(level(), HOME + Vector3(0, 1, -4), 3.0)
	await frames(4)
	check(deaths.is_empty(), "fuera del radio no pasa nada")
	var cover := await wall(Vector3(4, 3, 0.4), Vector3(0, 0, -1.2))
	Blast.explode(level(), HOME + Vector3(0, 1, -2.2), 3.0)
	await frames(4)
	check(deaths.is_empty(), "una pared la tapa")
	cover.queue_free()
	await frames(4)
	Blast.explode(level(), HOME + Vector3(0, 1, -2.2), 3.0)
	await frames(4)
	check(deaths == [&"blast"], "cerca y a la vista, mata (%s)" % [deaths])
	await clear()


func _bomb_drone() -> void:
	print("== 3. Dron bomba")
	await put(HOME)
	var bomb := await add("res://enemies/bomb_drone.tscn", Vector3(0, 2, -20)) as BombDrone
	await frames(60)
	check(bomb.state == BombDrone.State.WATCH and bomb.global_position.distance_to(Vector3(0, 2, -20)) < 0.4, "lejos vigila quieto")
	await put(Vector3(0, 0.05, -10))
	var noticed := await until(func() -> bool: return bomb.state == BombDrone.State.CHASE, 3.0)
	check(is_finite(noticed), "al verlo sale a perseguirlo (%.1f s)" % noticed)
	var caught := await until_dead(6.0)
	check(deaths == [&"blast"] and not is_instance_valid(bomb), "quieto lo alcanza y le explota encima (%.1f s)" % caught)
	await clear()

	# En patineta a velocidad de crucero se le escapa
	await put(HOME)
	player().respawn(true)
	act("up", true)
	await frames(90)
	var behind := -player().velocity.normalized() * 6.0
	bomb = await add("res://enemies/bomb_drone.tscn", player().global_position + behind + Vector3.UP) as BombDrone
	bomb.chase(player())
	await frames(60 * 4)
	check(deaths.is_empty(), "en patineta se le escapa (queda a %.0f m)" % (bomb.global_position.distance_to(player().global_position) if is_instance_valid(bomb) else -1.0))
	act("up", false)
	await clear()

	# Con una pared larga en el medio, sin verlo, llega igual
	await put(HOME)
	await wall(Vector3(16, 3, 0.4), Vector3(0, 0, -5))
	bomb = await add("res://enemies/bomb_drone.tscn", Vector3(0, 1, -9)) as BombDrone
	bomb.chase(player())
	caught = await until_dead(8.0)
	check(deaths == [&"blast"], "una pared no lo frena (%.1f s)" % caught)
	await clear()

	# Encerrado no tiene por dónde entrar: se rinde
	await put(HOME)
	for side: Array in [[Vector3(6, 4, 0.4), Vector3(0, 0, -3)], [Vector3(6, 4, 0.4), Vector3(0, 0, 3)],
			[Vector3(0.4, 4, 6), Vector3(-3, 0, 0)], [Vector3(0.4, 4, 6), Vector3(3, 0, 0)], [Vector3(7, 0.4, 7), Vector3(0, 4, 0)]]:
		await wall(side[0], side[1])
	bomb = await add("res://enemies/bomb_drone.tscn", Vector3(0, 1, -9)) as BombDrone
	bomb.chase(player())
	await frames(60 * 7)
	check(is_instance_valid(bomb) and bomb.state == BombDrone.State.WATCH and deaths.is_empty(), "si no llega a verlo, se rinde")
	await clear()

	await put(HOME)
	var first := await add("res://enemies/bomb_drone.tscn", Vector3(0, 2, -16)) as BombDrone
	var second := await add("res://enemies/bomb_drone.tscn", Vector3(2, 2, -16)) as BombDrone
	first.explode()
	await frames(20)
	check(not is_instance_valid(second), "uno que explota detona al que tiene al lado")
	var third := await add("res://enemies/bomb_drone.tscn", Vector3(0, 2, -16)) as BombDrone
	await fly(Vector3(0, 2, -15.5))
	await frames(6)
	check(not is_instance_valid(third) and drone().recharge.is_running(), "si lo toca el dron del jugador explotan los dos")
	await land()
	await clear()


func _camera() -> void:
	print("== 4. Cámara")
	var camera := await add("res://enemies/security_camera.tscn", Vector3(0, 3, -10)) as SecurityCamera
	camera.sweep = 0.0
	await put(Vector3(0, 0.05, -14))
	await frames(120)
	check(camera.state == SecurityCamera.State.WATCHING and camera.notice <= 0.0, "de espaldas no ve")
	await put(Vector3(0, 0.05, 10))
	await frames(120)
	check(camera.notice <= 0.0, "más lejos de su alcance, tampoco")
	var cover := await wall(Vector3(4, 3, 0.4), Vector3(0, 0, -5))
	await put(Vector3(0, 0.05, -4))
	await frames(120)
	check(camera.notice <= 0.0, "ni con una pared en el medio")
	cover.queue_free()
	await frames(4)
	await put(Vector3(0, 0.05, -4))
	await frames(15)
	var threat := player().threats.worst()
	check(camera.notice > 0.0 and threat != null and threat.key == &"THREAT_CAMERA", "en el cono duda y el jugador se entera")
	var alarm := await until(func() -> bool: return camera.state == SecurityCamera.State.ALARMED, 2.0)
	check(is_finite(alarm) and is_instance_valid(camera.bomb_drone), "da la alarma y manda un dron bomba")
	var caught := await until_dead(6.0)
	check(deaths == [&"blast"], "que lo persigue hasta matarlo (%.1f s)" % caught)
	await until(func() -> bool: return not player().dead, 4.0)

	camera._set_state(SecurityCamera.State.WATCHING)
	camera.hit_by_stone()
	await put(Vector3(0, 0.05, -4))
	await frames(120)
	check(camera.state == SecurityCamera.State.BLIND and deaths.is_empty(), "ciega no ve nada")
	camera.sweep = 80.0
	camera._set_state(SecurityCamera.State.WATCHING)
	await put(Vector3(0, 0.05, 20))
	var low := INF
	var high := -INF
	for i in ticks(60 * 12):
		await get_tree().physics_frame
		low = minf(low, rad_to_deg(camera._head.rotation.y))
		high = maxf(high, rad_to_deg(camera._head.rotation.y))
	check(absf(low + 40.0) < 2.0 and absf(high - 40.0) < 2.0, "barre de %.0f° a %.0f°" % [low, high])
	await clear()


func _lure() -> void:
	print("== 5. Dron bebé")
	var lure := await add("res://enemies/lure_drone.tscn", Vector3(0, 0.25, -10)) as LureDrone
	await put(Vector3(0, 0.05, -5))
	await frames(120)
	check(is_instance_valid(lure) and not lure.is_fuse_lit(), "a 5 m no explota")
	await put(Vector3(0, 0.05, -7.6))
	var seconds := await until_dead(2.0)
	check(deaths == [&"blast"] and not is_instance_valid(lure), "a 2,4 m explota y lo mata (%.1f s)" % seconds)
	await clear()
	lure = await add("res://enemies/lure_drone.tscn", Vector3(0, 0.25, -10)) as LureDrone
	await wall(Vector3(4, 3, 0.4), Vector3(0, 0, -8.6))
	await put(Vector3(0, 0.05, -7.9))
	await frames(60)
	check(is_instance_valid(lure) and deaths.is_empty(), "a través de una pared no lo siente")
	await clear()


func _stones() -> void:
	print("== 6. Piedras")
	var pl := player()
	var lure := await add("res://enemies/lure_drone.tscn", Vector3(0, 0.25, -10)) as LureDrone
	await put(HOME, Vector3(0, 0.6, -10))
	act("throw", true)
	await frames(2)
	act("throw", false)
	check(pl.stones.cooldown.is_running(), "tirar una pone a correr la recarga")
	check(pl.stones.throw() == null, "y hasta que termine no hay otra")
	var id := lure.get_instance_id()
	var hit := await until(func() -> bool: return not is_instance_id_valid(id), 3.0)
	check(is_finite(hit) and deaths.is_empty(), "a 10 m detona al dron bebé sin peligro (%.1f s)" % hit)
	var ready_again := await until(func() -> bool: return not pl.stones.cooldown.is_running(), pl.STONE_COOLDOWN + 1.0)
	check(is_finite(ready_again), "a los %.0f s hay otra" % pl.STONE_COOLDOWN)
	await clear()

	var camera := await add("res://enemies/security_camera.tscn", Vector3(0, 3, -9)) as SecurityCamera
	camera.set_physics_process(false)
	await put(HOME, Vector3(0, 3, -9))
	pl.stones.cooldown.stop()
	var _thrown := pl.stones.throw()
	await frames(90)
	check(camera.state == SecurityCamera.State.BLIND, "una pedrada deja ciega a la cámara")
	await clear()

	var gate := await add("res://levels/blocks/gate.tscn", Vector3(0, 1.5, -6)) as Gate
	var target := await add("res://levels/props/stone_switch/stone_switch.tscn", Vector3(4, 1.6, -6)) as StoneSwitch
	target.opens = [gate]
	await put(HOME, target.global_position)
	var space := pl.get_world_3d()
	check(not Sight.clear(space, Vector3(0, 1, -3), Vector3(0, 1, -9)), "la compuerta tapa el paso")
	pl.stones.cooldown.stop()
	_thrown = pl.stones.throw()
	await frames(150)
	check(target.done and gate.is_open and Sight.clear(space, Vector3(0, 0.2, -3), Vector3(0, 0.2, -9)), "una pedrada al blanco la abre")
	await clear()


func _own_drone() -> void:
	print("== 7. El dron propio")
	var d := drone()
	var pl := player()
	await put(HOME)
	d.recharge_seconds = 2.0
	await fly(Vector3(5, 3, -5))
	rig().set_view(PilotRig.View.DRONE)
	d.maneuvers._evade_left = 1.0
	Blast.explode(level(), Vector3(5, 3, -6), 3.0)
	await frames(2)
	check(not d.stowed, "en medio de un flip esquiva la explosión")
	d.maneuvers._evade_left = 0.0
	Blast.explode(level(), Vector3(5, 3, -6), 3.0)
	await frames(2)
	check(d.stowed and d.recharge.is_running() and not d.flight_controller.state_armed, "si no, se rompe")
	check(rig().view == PilotRig.View.PLAYER, "y la pantalla vuelve al jugador")
	check(pl.carried_drone == null and not pl.deploy_drone(), "mientras se recarga no lo tiene")
	var back := await until(func() -> bool: return pl.carried_drone == d, 4.0)
	check(absf(back - 2.0) < 0.1, "vuelve solo al inventario (%.1f s)" % back)
	d.freeze = false
	check(pl.deploy_drone() and not d.stowed, "y se lo puede volver a sacar")
	await frames(10)

	await wall(Vector3(10, 10, 1), Vector3(0, 0, -40))
	d._place(Transform3D(Basis.IDENTITY, Vector3(0, 6, -37)))
	d.linear_velocity = Vector3(0, 0, -27)
	await frames(25)
	var damaged := d.health
	check(damaged >= 1.0 - d.max_impact_damage - 0.001 and damaged < 0.7 and not d.stowed,
			"un choque a 27 m/s se cobra una sola vez")
	d._place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -35)))
	await frames(110)
	check(is_equal_approx(d.health, damaged), "un aterrizaje suave no daña y hay una espera para reparar")
	await frames(100)
	check(d.health > damaged and d.health < 1.0, "la recuperación es gradual")
	check(d.stow(), "se puede guardar averiado")
	var before_stow := d.health
	await frames(32)
	check(d.health > before_stow and d.health < 1.0, "guardado sigue reparándose, sin curación instantánea")
	await frames(240)
	d.deploy(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -35)))
	check(d.health == 1.0, "recuperación completa sin otro impacto")
	var previous_loss := 0.0
	for speed: float in [6.0, 10.0, 18.0]:
		var before := d.health
		d._place(Transform3D(Basis.IDENTITY, Vector3(0, 6, -37)))
		d.linear_velocity = Vector3(0, 0, -speed)
		await frames(40)
		var loss := before - d.health
		check(not d.stowed and loss > previous_loss and loss <= d.max_impact_damage + 0.001,
				"rebota a %.0f m/s y pierde %.1f %%" % [speed, loss * 100.0])
		previous_loss = loss
	d._place(Transform3D(Basis.IDENTITY, Vector3(0, 6, -37)))
	d.linear_velocity = Vector3(0, 0, -18)
	await frames(40)
	check(d.recharge.is_running() and d.stowed, "los choques seguidos agotan la vida")
	await until(func() -> bool: return pl.carried_drone == d, 4.0)
	check(d.health == 1.0 and pl.deploy_drone(), "vuelve reparado después de la recarga")
	await land()

	# Un roll de verdad, con los sticks: está a salvo mientras gira, y después no
	d._place(Transform3D(Basis.IDENTITY, Vector3(0, 60, 0)))
	d.flight_controller.reset()
	d.flight_controller.change_flight_mode(FlightMode.Type.ACRO)
	Input.action_press("throttle_down", 1.0)
	await frames(2)
	d.flight_controller._on_arm_input()
	Input.action_press("throttle_down", 0.2)
	await frames(10)
	check(d.is_flying(), "armado y en el aire")
	check(not d.maneuvers.is_evading(), "nivelado no esquiva")
	Input.action_press("roll_right", 1.0)
	var dodging := 0
	for i in ticks(76):
		await get_tree().physics_frame
		dodging += 1 if d.maneuvers.is_evading() else 0
	Input.action_release("roll_right")
	var seconds := float(dodging) / Engine.physics_ticks_per_second
	check(seconds > 0.5 and seconds < 1.3, "un roll da %.2f s a salvo" % seconds)
	await frames(40)
	check(not d.maneuvers.is_evading(), "y terminado, nada")
	Input.action_release("throttle_down")
	await land()
