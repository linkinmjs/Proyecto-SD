# Nivel 1 por tramos. Se ubica al jugador para cada interacción y se simulan las pedradas.
# El dron sale desde su punto inicial. El vuelo, las rampas y la extracción corren en el juego.
extends Node

const LEVEL := "res://levels/level_1/level_1.tscn"
var fails := 0
var level: Level
var player: Player
var drone: Drone
var blocks: Node
var complete := false


func check(ok: bool, message: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + message)
	if not ok:
		fails += 1


func seconds(time: float) -> void:
	for i in ceili(time * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func put(pos: Vector3, board := false) -> void:
	player.respawn_transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * 0.04)
	player.respawn(board)
	await seconds(0.1)


func take(card: SdCard) -> void:
	var previous := level.mission.count()
	await put(card.global_position + Vector3.BACK * 0.55)
	var picked := player.interactor.interact()
	await seconds(0.08)
	check(picked and level.mission.count() == previous + 1, "recogida %d" % (previous + 1))


func _ready() -> void:
	await seconds(0.1)
	get_tree().change_scene_to_file(LEVEL)
	await get_tree().scene_changed
	await seconds(0.4)
	level = get_tree().current_scene as Level
	blocks = level.get_node("Blocks")
	player = level.local_rig.player
	drone = level.local_rig.drone
	check(level.mission.running and level.mission.total == 3 and not level.mission.show_objective_text, "tres SD sin indicación de vuelta")
	check(not level.local_rig.alert_hud.show_scan_text and not level._hint.visible, "sin instrucciones de búsqueda")
	check(drone.flight_controller.flight_mode is FlightModeTrack and drone.global_basis.z.z > 0.99, "Posición, apuntando al pasaje")
	check(PlayZone.at(get_tree(), player.global_position) != null, "inicio protegido")
	var bomb := blocks.get_node("Perseguidor") as BombDrone
	var start := bomb.global_position
	await seconds(2.0)
	check(bomb.state == BombDrone.State.WATCH and start.distance_to(bomb.global_position) > 1.0, "patrulla sin perseguir desde el inicio")
	var world := player.get_world_3d()
	check(Sight.clear(world, Vector3(0, 1, 0), Vector3(0, 1, -39)), "línea central para la tabla")
	check(Sight.clear(world, Vector3(-14, 1, -26), Vector3(27, 1, -26)), "calle transversal")
	check(_lane([Vector2(-14, -26), Vector2(-27, -26.5), Vector2(-40, -22), Vector2(-48.5, -18.1)]),
			"el portón del mercado comunica la plaza con la memoria")
	check(_lane([Vector2(-48.5, -18.1), Vector2(-49, -22), Vector2(-52, -28), Vector2(-52, -34),
			Vector2(-46, -43), Vector2(-34, -44), Vector2(-20, -44)]), "vuelta por el bazar al cruce")
	check(_lane([Vector2(-46, -43), Vector2(-49, -48), Vector2(-49, -58), Vector2(-44, -63),
			Vector2(-21, -65), Vector2(-15, -65), Vector2(-15.8, -69.2)]), "rodeo del norte hasta la segunda rampa")
	for block in blocks.get_children():
		if block is UrbanAsset and block.kind == UrbanAsset.Kind.BANK:
			check(_ramp_clear(block), "subida sin obstáculos sobre la tabla en " + str(block.name))
	var civilians := 0
	for node in blocks.get_children():
		if node.scene_file_path == "res://levels/props/civilian/civilian.tscn":
			var mask := node.get_node_or_null("Mosaico") as MeshInstance3D
			if mask and mask.material_override is ShaderMaterial and not node is CollisionObject3D:
				civilians += 1
	check(civilians == 7, "civiles ambientales sin colisión y con el mosaico en la malla")
	var nest := (blocks.get_node("ZonaFrancotirador") as SniperZone).nest
	check(Sight.clear(world, nest.global_position, Vector3(0, 1, -48)), "el nido ve el cruce")
	check(not Sight.clear(world, nest.global_position, Vector3(0, 1, -44.5)), "cobertura real en el cruce")
	var camera := blocks.get_node("Camara") as SecurityCamera
	check(camera.reinforcement != null and camera.drone_spawn.global_position.y > 4.0, "cámara con refuerzo propio")
	camera.reinforcement = null
	camera._raise_alarm(player)
	check(camera.bomb_drone == null and camera.state == SecurityCamera.State.ALARMED, "también admite sólo señal")
	camera.hit_by_stone()
	var lure := blocks.get_node("DronBebe") as LureDrone
	lure.hit_by_stone()
	bomb.hit_by_stone()
	await seconds(0.6)
	await _bowl()
	await take(blocks.get_node("Memoria1"))
	var target := blocks.get_node("Pulsador") as StoneSwitch
	target.hit_by_stone()
	await seconds(1.2)
	check(Sight.clear(world, Vector3(-20, 1, -26), Vector3(-20, 1, -40)), "atajo bajo el viaducto")
	await _survey()
	await _cross()
	await take(blocks.get_node("Memoria3"))
	if level.mission.count() == 3:
		level.mission.extracted.connect(func(all: bool) -> void: complete = all)
		await put(Vector3(0, 0, 2))
		await seconds(2.8)
	check(complete and get_tree().paused, "tres memorias y extracción completa en la terminal")
	get_tree().paused = false
	print("RESULTADO courtyard: %d fallas" % fails)
	get_tree().unload_current_scene()
	await seconds(0.5)
	get_tree().quit(fails)


# Comprobamos el ancho útil de la vía con los sólidos reales, incluso en los giros.
func _lane(path: Array[Vector2]) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = Layers.TERRAIN
	var box := BoxShape3D.new()
	query.shape = box
	var space := player.get_world_3d().direct_space_state
	for i in range(1, path.size()):
		var a := Vector3(path[i - 1].x, 0.94, path[i - 1].y)
		var b := Vector3(path[i].x, 0.94, path[i].y)
		box.size = Vector3(1.0, 1.72, a.distance_to(b) + 0.7)
		query.transform = Transform3D(Basis.looking_at(b - a), (a + b) * 0.5)
		var hits := space.intersect_shape(query, 1)
		if not hits.is_empty():
			print("  Paso obstruido entre ", a, " y ", b, " por ", hits[0].collider.name)
			return false
	return true


func _ramp_clear(ramp: UrbanAsset) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = Layers.TERRAIN
	query.exclude = [ramp.get_rid()]
	var box := BoxShape3D.new()
	box.size = Vector3(minf(1.8, ramp.size.x * 0.7), 1.62, ramp.size.z)
	query.shape = box
	var slope := atan2(ramp.size.y, ramp.size.z)
	var center := Vector3.UP * (ramp.size.y * 0.5 + 0.94 / cos(slope))
	query.transform = ramp.global_transform * Transform3D(Basis(Vector3.RIGHT, slope), center)
	var hits := ramp.get_world_3d().direct_space_state.intersect_shape(query, 1)
	if not hits.is_empty():
		print("  Obstáculo en ", ramp.name, " por ", hits[0].collider.name)
	return hits.is_empty()


# La pileta del barrio tiene otro radio y otro giro que la del sandbox.
func _bowl() -> void:
	var bowl := blocks.get_node("Pileta") as HalfPipe
	var lip := bowl.global_position.y + bowl.FLAT_LIFT + bowl.radius * (1.0 - cos(deg_to_rad(bowl.transition_deg)))
	for side: float in [-1.0, 1.0]:
		var dir := bowl.global_basis.x * side
		await put(bowl.to_global(Vector3(0, 0, -bowl.width * 0.5)), true)
		player.head.rotation.y = atan2(-dir.x, -dir.z)
		player.velocity = dir * 16.0
		Input.action_press("up")
		Input.action_press("sprint")
		var top := 0.0
		for i in 2 * Engine.physics_ticks_per_second:
			await get_tree().physics_frame
			top = maxf(top, player.global_position.y)
			if player.global_position.y < top - 0.22:
				break
		Input.action_release("up")
		Input.action_release("sprint")
		check(top - lip > 0.3 and top - lip < player.VERT_AIR_HEIGHT + 0.12,
				"half-pipe del barrio, lado %.0f, %.2f m sobre el labio" % [side, top - lip])


func _survey() -> void:
	var spot := blocks.get_node("Escombros") as SearchSpot
	await put(Vector3(19, 0, -26))
	await seconds(0.25)
	check(spot._guide_alpha > 0.0 and spot.scan.progress() == 0.0, "la pista se ve a pie sin avanzar la búsqueda")
	await put(Vector3(14, 0, -26))
	Input.action_press("throttle_down")
	await seconds(0.25)
	drone.flight_controller._on_arm_input()
	Input.action_release("throttle_down")
	Input.action_press("throttle_up")
	await seconds(1.1)
	Input.action_release("throttle_up")
	await seconds(1.0)
	Input.action_press("pitch_down")
	for i in 7 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if drone.global_position.z < -24.7:
			break
	Input.action_release("pitch_down")
	await seconds(1.6)
	Input.action_press("roll_right")
	for i in 7 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if drone.global_position.x > 22.4:
			break
	Input.action_release("roll_right")
	await seconds(1.6)
	Input.action_press("yaw_right")
	await seconds(0.78)
	Input.action_release("yaw_right")
	await seconds(0.8)
	var entry := (drone.global_position - spot.global_position).slide(Vector3.UP).length()
	check(drone.is_flying() and entry > 3.0 and entry < 8.0, "del inicio a la cancha por la galería")
	Input.action_press("roll_right")
	var worst := 0.0
	for i in 16 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		var radius := (drone.global_position - spot.global_position).slide(Vector3.UP).length()
		worst = maxf(worst, absf(radius - entry))
		if spot.done:
			break
	Input.action_release("roll_right")
	check(spot.done and drone.is_flying() and worst < 1.6, "órbita con el stick, %.2f vueltas, desvío %.2f m" % [spot.scan.turns_done(), worst])
	if spot.done:
		check(drone.scan == null and spot._guide_alpha == 0.0, "la pista se apaga al encontrar la memoria")
		for source in get_tree().get_nodes_in_group(Mission.CARDS):
			if source is SdCard and source.card_id == spot.card_id:
				await take(source)
				break


func _cross() -> void:
	await put(Vector3(0, 0, -38), true)
	player.velocity = Vector3(0, 0, -12)
	Input.action_press("up")
	var highest := 0.0
	var airborne := 0
	for i in 3 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if not player.is_on_floor():
			airborne += 1
		highest = maxf(highest, player.global_position.y)
		if player.global_position.z < -57:
			break
	Input.action_release("up")
	check(airborne == 0 and highest < 2.06, "rampa y andén continuos, %d ticks sin apoyo, cima %.2f m" % [airborne, highest])
	check(player.on_board and not player.dead and highest >= 1.98 and player.global_position.z < -57,
			"por la rampa en skate antes del tiro, posición %s" % player.global_position)
	await put(Vector3(0, 2, -59.4), true)
	player.head.rotation.y = deg_to_rad(19.0)
	airborne = 0
	Input.action_press("up")
	for i in 5 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if not player.is_on_floor():
			airborne += 1
		if player.global_position.z < -72.7:
			break
	Input.action_release("up")
	var goal := (blocks.get_node("Memoria3") as SdCard).global_position
	check(airborne == 0 and player.global_position.distance_to(goal) < 1.25,
			"pasarela al mirador en skate, %d ticks en el aire, llegada %s" % [airborne, player.global_position])
	# La arista queda en un lugar diferente de la cápsula según el avance por tick.
	for speed: float in [0.0, 4.0, 6.0, 8.0, 10.0, 12.0, 14.0, 16.0]:
		await put(Vector3(-15.8, 0, -69.2), true)
		player.head.rotation.y = deg_to_rad(-71.0)
		player.velocity = player.get_flat_forward() * speed
		airborne = 0
		Input.action_press("up")
		for i in 5 * Engine.physics_ticks_per_second:
			await get_tree().physics_frame
			if not player.is_on_floor():
				airborne += 1
			if player.global_position.x > -5.2:
				break
		Input.action_release("up")
		check(airborne == 0 and player.global_position.distance_to(goal) < 1.25,
				"rampa lateral a %.0f m/s, %d ticks en el aire, llegada %s" % [speed, airborne, player.global_position])
