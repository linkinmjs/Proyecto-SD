class_name BlockPilot
extends Node3D
## La física, el visor y el inventario siguen en el PilotRig del dueño.
## El resto sólo reproduce las poses recibidas.

const RIG := preload("res://game/pilot_rig.tscn")
const ON_BOARD := 1
const FLYING := 2
const STOWED := 4

var slot: int
var look: Vector3i
var rig: PilotRig
var local: bool
var creature: Creature
var last_hoop := -1
var _pose: Array = []


func _init(id: int, index: int, profile: Vector3i) -> void:
	name = "Pilot%d" % id
	slot = index
	look = profile
	rig = RIG.instantiate()
	rig.show_first_person_body = false
	rig.initial_mode = FlightMode.Type.TRACK
	rig.get_node("Player").position = start()
	rig.get_node("Drone").transform = launch()
	add_child(rig)
	set_multiplayer_authority(id)


func start() -> Vector3:
	return Vector3(-1.8 + slot * 1.2, 0.05, -3.0)


func launch() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(3.5 + slot * 0.65, 0.09, -4.6))


func _ready() -> void:
	local = is_multiplayer_authority()
	var player := rig.player
	player.mesh_instance.hide()
	creature = Creature.new(player, look, local)
	player.add_child(creature)
	if local:
		return
	player.process_mode = Node.PROCESS_MODE_DISABLED
	creature.process_mode = Node.PROCESS_MODE_PAUSABLE
	rig.drone.freeze = true
	rig.drone.process_mode = Node.PROCESS_MODE_DISABLED
	# Hasta que llegue la primera muestra no hay nadie en el punto de partida.
	hide()
	var tag := Label3D.new()
	tag.text = "P%d" % (slot + 1)
	tag.position.y = 2.32
	tag.pixel_size = 0.009
	tag.font_size = 40
	tag.modulate = Creature.COLORS[look.y]
	tag.outline_size = 10
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	player.add_child(tag)


func pose() -> Array:
	var p := rig.player
	var d := rig.drone
	var flags := (ON_BOARD if p.on_board else 0) | (FLYING if d.is_flying() else 0) | (STOWED if d.stowed else 0)
	return [p.global_position, p.head.rotation.y, p.mesh_instance.position.y, flags,
			p.skate_pivot.transform, d.global_transform]


static func valid_pose(data: Array) -> bool:
	return data.size() == 6 and data[0] is Vector3 and data[0].is_finite() \
			and data[1] is float and is_finite(data[1]) and data[2] is float and is_finite(data[2]) \
			and data[3] is int and data[4] is Transform3D and data[4].is_finite() \
			and data[5] is Transform3D and data[5].is_finite()


func receive(data: Array) -> void:
	if local:
		return
	var snap := _pose.is_empty() or rig.player.global_position.distance_to(data[0]) > 5.0
	_pose = data
	show()
	rig.player.on_board = bool(data[3] & ON_BOARD)
	rig.player.skate_pivot.visible = rig.player.on_board
	rig.drone.visible = not bool(data[3] & STOWED)
	if snap:
		_interpolate(1.0)


func feet() -> Vector3:
	return rig.player.global_position if _pose.is_empty() else _pose[0]


func drone_at(target: Vector3, radius: float) -> bool:
	if local:
		return rig.drone.is_flying() and rig.drone.global_position.distance_to(target) <= radius
	return not _pose.is_empty() and bool(_pose[3] & FLYING) and _pose[5].origin.distance_to(target) <= radius


func _process(delta: float) -> void:
	if not _pose.is_empty():
		_interpolate(1.0 - exp(-22.0 * delta))


func _interpolate(weight: float) -> void:
	var player := rig.player
	player.global_position = player.global_position.lerp(_pose[0], weight)
	player.head.rotation.y = lerp_angle(player.head.rotation.y, _pose[1], weight)
	player.mesh_instance.position.y = _pose[2]
	player.skate_pivot.transform = player.skate_pivot.transform.interpolate_with(_pose[4], weight)
	rig.drone.global_transform = rig.drone.global_transform.interpolate_with(_pose[5], weight)


func enter_next(offset: float) -> void:
	last_hoop = -1
	# Los dos pasillos son idénticos. Trasladar también la pose que se interpola
	# evita que el compañero desaparezca hasta el próximo paquete.
	var shift := Vector3.BACK * offset
	var p := rig.player
	var d := rig.drone
	if not local and _pose.is_empty():
		return
	p.global_position += shift
	p.reset_physics_interpolation()
	var in_passage := d.global_position.z < -BlockKit.LENGTH and d.global_position.z > -offset
	if not local:
		_pose[0] += shift
		if in_passage:
			_pose[5] = (_pose[5] as Transform3D).translated(shift)
		else:
			_pose[5] = launch()
			_pose[3] &= ~FLYING
		d.global_transform = _pose[5]
		d.reset_physics_interpolation()
		return
	p.respawn_transform = Transform3D(Basis.IDENTITY, start())
	if p.get_lost_board():
		p.obtain_world_board()
	if in_passage and not d.stowed:
		d.shift_with_room(shift)
	elif not d.stowed:
		if d.is_flying():
			d.flight_controller._on_disarm_input()
		d.stow()
		d.deploy(launch())
	for node in rig.get_children():
		if node is Stone:
			node.queue_free()
