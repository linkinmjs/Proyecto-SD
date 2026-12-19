extends Node
## El enlace ENet vive entre el menú y el nivel. Un cliente se presenta recién
## cuando tiene el nivel listo. No se envía tráfico de juego a quien sigue cargando.

signal joined
signal failed(reason: String)
signal arrived(id: int, slot: int, look: Vector3i)
signal departed(id: int)
signal pose_received(id: int, number: int, pose: Array)
signal state_received(data: PackedInt32Array, seconds: float)
signal action_received(id: int, number: int, action: StringName, index: int)

const PORT := 27147
const CAPACITY := 4
const LOBBY := "res://gui/blocks/lobby.tscn"
const RUN := "res://levels/loop/run.tscn"
const HOST := 1

var online := false
## F6 sobre un cubo. Se consume una sola vez al entrar en BlockRun.
var preview_cube := ""
var connecting := false
var message := ""
var _active := false
var _slots: Dictionary[int, int] = {}
var _looks: Dictionary[int, Vector3i] = {}
var _waiting: Dictionary[int, Vector3i] = {}
var _timeout: Timer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_failed)
	multiplayer.server_disconnected.connect(_lost_server)
	multiplayer.peer_disconnected.connect(_remove)
	_timeout = Timer.new()
	_timeout.one_shot = true
	_timeout.timeout.connect(_failed)
	add_child(_timeout)


func host() -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, CAPACITY - 1)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		online = true
	return err


## Sólo se muestran localmente al anfitrión. Puede haber varias interfaces
## privadas (Ethernet, Wi-Fi, VPN) y sólo él sabe en cuál están sus amigos.
func local_addresses() -> String:
	var addresses := PackedStringArray()
	for address in IP.get_local_addresses():
		var parts := address.split(".")
		if parts.size() != 4 or ":" in address:
			continue
		if address.begins_with("192.168.") or address.begins_with("10.") \
				or (parts[0] == "172" and parts[1].to_int() >= 16 and parts[1].to_int() <= 31):
			addresses.append(address)
	return "  /  ".join(addresses) if not addresses.is_empty() else tr("BLOCK_NO_LOCAL")


func join(address: String) -> Error:
	close()
	if not address.is_valid_ip_address():
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, PORT)
	if err == OK:
		connecting = true
		multiplayer.multiplayer_peer = peer
		_timeout.start(10.0)
	return err


func _connected() -> void:
	_timeout.stop()
	connecting = false
	online = true
	joined.emit()


func _failed() -> void:
	if connecting:
		close()
		failed.emit("BLOCK_CONNECT_FAILED")


func _lost_server() -> void:
	close()
	message = "BLOCK_LOST"
	# El anfitrión también puede salir durante el fundido de entrada.
	while SceneTransition.is_busy():
		await get_tree().process_frame
	SceneTransition.change_scene(LOBBY)


func close() -> void:
	_timeout.stop()
	_active = false
	_waiting.clear()
	_slots.clear()
	_looks.clear()
	online = false
	connecting = false
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func enter(look: Vector3i) -> void:
	_active = true
	if multiplayer.is_server():
		_add(HOST, 0, look)
		for id: int in _waiting:
			_admit(id, _waiting[id])
		_waiting.clear()
	else:
		_introduce.rpc_id(HOST, look)


@rpc("any_peer", "reliable")
func _introduce(look: Vector3i) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or _slots.has(id):
		return
	if _active:
		_admit(id, look)
	else:
		_waiting[id] = look


func _admit(id: int, look: Vector3i) -> void:
	var slot := 1
	while slot in _slots.values():
		slot += 1
	if slot >= CAPACITY:
		return
	look = Creature.validated(look)
	for other: int in _slots:
		_add.rpc_id(id, other, _slots[other], _looks[other])
		if other != HOST:
			_add.rpc_id(other, id, slot, look)
	_add.rpc_id(id, id, slot, look)
	_add(id, slot, look)


@rpc("authority", "reliable")
func _add(id: int, slot: int, look: Vector3i) -> void:
	_slots[id] = slot
	_looks[id] = look
	arrived.emit(id, slot, look)


func _remove(id: int) -> void:
	_waiting.erase(id)
	if _slots.erase(id):
		_looks.erase(id)
		departed.emit(id)


## Las poses pueden perderse. El anfitrión identifica al emisor y reenvía
## la última muestra a los demás, sin dejar que un cliente suplante a otro.
func send_pose(number: int, pose: Array) -> void:
	if not online or not _active:
		return
	if multiplayer.is_server():
		_relay(HOST, number, pose)
	else:
		_submit_pose.rpc_id(HOST, number, pose)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _submit_pose(number: int, pose: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not _slots.has(id) or not BlockPilot.valid_pose(pose):
		return
	pose_received.emit(id, number, pose)
	_relay(id, number, pose)


func _relay(id: int, number: int, pose: Array) -> void:
	for recipient: int in _slots:
		if recipient != HOST and recipient != id:
			_show.rpc_id(recipient, id, number, pose)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _show(id: int, number: int, pose: Array) -> void:
	if _slots.has(id):
		pose_received.emit(id, number, pose)


func publish(progress: BlockProgress) -> void:
	if online and multiplayer.is_server():
		for id: int in _slots:
			if id != HOST:
				_sync.rpc_id(id, progress.snapshot(), progress.remaining)


@rpc("authority", "reliable")
func _sync(data: PackedInt32Array, seconds: float) -> void:
	state_received.emit(data, seconds)


func act(number: int, action: StringName, index: int) -> void:
	if not _active:
		return
	if multiplayer.is_server():
		action_received.emit(HOST, number, action, index)
	else:
		_submit_action.rpc_id(HOST, number, action, index)


@rpc("any_peer", "reliable")
func _submit_action(number: int, action: StringName, index: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and _slots.has(id):
		action_received.emit(id, number, action, index)
