class_name BlockRun
extends Level
## El anfitrión resuelve los objetivos y el paso entre salas. Cada participante
## conserva su cámara, inventario y simulación a lo largo del circuito.

const POSE_INTERVAL := 1.0 / 20
const HALL_OFFSET := BlockKit.LENGTH + BlockKit.HALL
const PILOT_DEPTH := -2.5

var progress := BlockProgress.new()
var pilots: Dictionary[int, BlockPilot] = {}
var room: BlockMap
var hud: BlockHud
var _passage := BlockKit.new()
var _entry: StaticBody3D
var _last_state := PackedInt32Array()
var _pose_in := 0.0
var _clock_in := 0.0
var _hud_in := 0.0
var _ready_to_play := false
var _leaving := false


func _ready() -> void:
	super()
	if not BlockNet.preview_cube.is_empty():
		progress.preview = true
		progress.cubes.append(load(BlockNet.preview_cube))
		BlockNet.preview_cube = ""
	else:
		progress.cubes = CubeLayout.published()
	_passage.name = "Passage"
	add_child(_passage)
	_passage.hallway(0)
	_passage.hallway(-HALL_OFFSET)
	_passage.shutter(BlockKit.HALL, BlockKit.DOOR)
	_passage.shutter(-HALL_OFFSET, BlockKit.DOOR)
	_entry = _passage.shutter(0, BlockKit.DOOR)
	hud = BlockHud.new()
	add_child(hud)
	_ready_to_play = multiplayer.is_server()
	if _ready_to_play:
		_replace_room(false)
	BlockNet.arrived.connect(_spawn)
	BlockNet.departed.connect(_depart)
	BlockNet.pose_received.connect(_receive_pose)
	BlockNet.state_received.connect(_receive_state)
	BlockNet.action_received.connect(_act)
	BlockNet.enter(Creature.read_profile())


func _exit_tree() -> void:
	BlockNet.close()


func _apply_sky() -> void:
	# Los interiores usan luz propia, independiente del cielo elegido en Opciones.
	_sky_choice = GameSettings.get_sky_choice()


func _spawn(id: int, slot: int, look: Vector3i) -> void:
	var pilot := BlockPilot.new(id, slot, look)
	pilots[id] = pilot
	add_child(pilot)
	if pilot.local:
		_attach_local(pilot.rig)
		local_rig.player.trick_feed.trick_added.connect(_trick)
		local_rig.drone.trick_feed.trick_added.connect(_trick)
		local_rig.player.get_node("CanvasLayer/Debug").hide()
		hud.slot = slot
	else:
		# El primer estado incluye los objetivos ya cumplidos, aun al entrar tarde.
		BlockNet.publish(progress)


func _depart(id: int) -> void:
	if pilots.has(id):
		pilots[id].queue_free()
		pilots.erase(id)


func _trick(entry: TrickFeed.Entry) -> void:
	if progress.kind() == BlockProgress.Kind.TRICKS:
		BlockNet.act(progress.number, entry.trick.id, progress.attempt)


func _receive_pose(id: int, number: int, data: Array) -> void:
	if number == progress.number and pilots.has(id):
		pilots[id].receive(data)


func _act(id: int, number: int, action: StringName, index: int) -> void:
	if not multiplayer.is_server() or number != progress.number or not pilots.has(id) or progress.sealing:
		return
	var pilot := pilots[id]
	var feet := pilot.feet()
	match progress.kind():
		BlockProgress.Kind.POOL, BlockProgress.Kind.CUSTOM:
			if action != &"sd" or index < 0 or index >= room.cards.size():
				return
			var card := room.cards[index].global_position + Vector3.UP * 0.6
			# El sensor local tiene 2.5 m más el radio de la SD. Dejar margen para una muestra de red.
			if feet.distance_to(card) <= 3.6 and _clear(feet + Vector3.UP * 1.5, card):
				progress.collected |= 1 << index
		BlockProgress.Kind.TRICKS:
			progress.award(action, index)
		BlockProgress.Kind.SENTRIES:
			if action != &"hit" or index < 0 or index >= room.sentries.size():
				return
			var target := room.sentries[index].global_position
			if feet.distance_to(target) < 40.0 and _clear(feet + Vector3.UP * 1.5, target):
				progress.collected |= 1 << index


func _clear(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, Layers.TERRAIN)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _physics_process(delta: float) -> void:
	if _leaving or not _ready_to_play or not local_rig:
		return
	var player := local_rig.player
	# Durante el cierre sólo se impide volver a cruzar la puerta de atrás.
	if progress.sealing and player.global_position.z > -BlockKit.LENGTH - 0.65:
		player.global_position.z = -BlockKit.LENGTH - 0.65
		player.velocity.z = minf(player.velocity.z, 0.0)
	if player.global_position.y < PILOT_DEPTH or _caught(player.global_position):
		player.respawn(player.on_board)
	if not local_rig.drone.stowed and local_rig.drone.global_position.y < -3.6:
		local_rig.drone.break_down()
	if BlockNet.online:
		_pose_in -= delta
		if _pose_in <= 0.0:
			_pose_in += POSE_INTERVAL
			BlockNet.send_pose(progress.number, pilots[multiplayer.get_unique_id()].pose())
	var inside := 0
	for pilot: BlockPilot in pilots.values():
		if not pilot.visible:
			continue
		if multiplayer.is_server():
			_sense(pilot)
		if _in_hall(pilot.feet()):
			inside += 1
	if multiplayer.is_server():
		if progress.tick(delta, inside == pilots.size()):
			progress = progress.next_room()
			_replace_room(true)
		_publish_if_changed(delta)
	elif progress.remaining > 0 and not progress.complete():
		progress.remaining = maxf(0, progress.remaining - delta)
	_hud_in -= delta
	if _hud_in <= 0:
		hud.refresh(progress, pilots.size(), inside, local_rig)
		_hud_in = 0.08


func _in_hall(feet: Vector3) -> bool:
	return feet.z < -BlockKit.LENGTH - 1.1 and feet.z > -HALL_OFFSET \
			and absf(feet.x) < 3.5 and feet.y >= -0.1 and feet.y < 5.0


func _caught(feet: Vector3) -> bool:
	for target in room.sentries:
		if target.visible and (target.position - feet).slide(Vector3.UP).length() < BlockSentry.REACH:
			return true
	return false


func _sense(pilot: BlockPilot) -> void:
	var feet := pilot.feet()
	match progress.kind():
		BlockProgress.Kind.POOL:
			var pad := feet - BlockMap.PAD
			if pilot.rig.player.on_board and absf(pad.x) <= 2.25 and absf(pad.z) <= 2.25 and absf(pad.y) < 0.32:
				progress.switches |= BlockProgress.SKATE
			if pilot.drone_at(BlockMap.HOOP, 2.0):
				progress.switches |= BlockProgress.DRONE
		BlockProgress.Kind.TRICKS:
			var inside := -1
			for i in BlockMap.BONUS.size():
				if pilot.drone_at(BlockMap.BONUS[i], 2.4):
					inside = i
					if pilot.last_hoop != i:
						progress.fly_through(i)
					break
			pilot.last_hoop = inside
		BlockProgress.Kind.CROSSING:
			if feet.distance_to(BlockMap.FINISH) <= 2.0:
				progress.collected = 1
		BlockProgress.Kind.CUSTOM:
			if progress.count() == progress.card_total and feet.distance_to(room.finish) <= 2.0:
				progress.switches = 1


func _publish_if_changed(delta: float) -> void:
	_clock_in -= delta
	var data := progress.snapshot()
	if data != _last_state:
		_last_state = data
		_apply()
	elif progress.remaining <= 0 or progress.complete() or _clock_in > 0:
		return
	BlockNet.publish(progress)
	_clock_in = 1.0


func _receive_state(data: PackedInt32Array, seconds: float) -> void:
	var changed := not _ready_to_play or data[0] != progress.number
	progress.sync(data, seconds)
	if changed:
		_replace_room(_ready_to_play)
		_ready_to_play = true
	_apply()


func _apply() -> void:
	room.apply(progress)
	if progress.sealing and local_rig and not hud.changing_room:
		hud.begin_passage()
		# Si el último piloto retrocedió durante la latencia, que no quede
		# atrapado detrás de la puerta que se está cerrando.
		var player := local_rig.player
		if not _in_hall(player.global_position):
			player.global_position = Vector3(0, 0.05, -BlockKit.LENGTH - 2.5)
			player.reset_physics_interpolation()


func _replace_room(advance: bool) -> void:
	_passage.set_open(_entry, false, true)
	if is_instance_valid(room):
		remove_child(room)
		room.queue_free()
	room = BlockMap.new()
	add_child(room)
	room.build(progress)
	room.picked.connect(func(index: int) -> void: BlockNet.act(progress.number, &"sd", index))
	room.struck.connect(func(index: int) -> void: BlockNet.act(progress.number, &"hit", index))
	if advance:
		for pilot: BlockPilot in pilots.values():
			pilot.enter_next(HALL_OFFSET)
		hud.end_passage()
		if is_paused_by_menu():
			_block_controls()
	_passage.set_open(_entry, true, not advance)


func pause() -> void:
	if not local_rig or is_paused_by_menu():
		return
	super()
	if BlockNet.online:
		get_tree().paused = false
		_block_controls()


func _block_controls() -> void:
	local_rig.player.set_view_active(false)
	local_rig.set_process_unhandled_input(false)
	local_rig.radio.process_mode = Node.PROCESS_MODE_DISABLED
	var neutral := FlightCommand.new()
	var controller := local_rig.drone.flight_controller
	# Con el menú en red la física sigue corriendo. En Posición, Cine y
	# Speed, el acelerador centrado mantiene altura y en cero pide bajar.
	if controller.flight_mode_idx in [FlightMode.Type.TRACK, FlightMode.Type.CINE, FlightMode.Type.SPEED]:
		neutral.power = 0.5
	controller.input = neutral


func _on_resume() -> void:
	await super()
	if is_inside_tree() and BlockNet.online:
		local_rig.set_process_unhandled_input(true)
		local_rig.radio.process_mode = Node.PROCESS_MODE_INHERIT
		local_rig.set_view(local_rig.view)


func _on_return_to_menu() -> void:
	_leaving = true
	Engine.time_scale = 1.0
	SceneTransition.change_scene(BlockNet.LOBBY)
