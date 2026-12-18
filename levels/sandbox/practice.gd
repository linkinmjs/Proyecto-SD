class_name Practice
extends Node3D
## Sólo en el sandbox. Cronometra cada pasada desde la salida efectiva y permite
## repetir un tramo sin convertir ese intento en un récord.

const HUD := preload("res://levels/sandbox/practice_hud.gd")
const TICK := preload("res://assets/audio/ui/tick.wav")
const FINISH := preload("res://assets/audio/game/scan_done.wav")

var review: PracticeReview
var patrol: SchoolPatrol
var tracks: Array[PracticeTrack] = []
var current: PracticeTrack
var rig: PilotRig
var index := 0
var running := false
var complete := false
var clean := true
var elapsed := 0.0
var best: Dictionary[int, float] = {}
var menu_open := true
var air_distance := 0.0
var _origin: Transform3D
var _drone_origin: Transform3D
var _previous := Vector3.ZERO
var _spawn := Vector3.ZERO
var _last_ground := Vector3.ZERO
var _airborne := false
var _select := -1
var _respawning := false
var _menu_time := 10.0


func _ready() -> void:
	var level := get_parent() as Level
	for node in get_children():
		if node is PracticeTrack:
			tracks.append(node)
	await level.ready
	rig = level.local_rig
	if not rig:
		set_physics_process(false)
		return
	_origin = rig.player.respawn_transform
	_drone_origin = rig.drone.global_transform
	rig.player.respawned.connect(_on_reset)
	review = PracticeReview.new(self)
	add_child(review)
	var hud := HUD.new()
	hud.practice = self
	add_child(hud)


func _input(event: InputEvent) -> void:
	if not rig or SceneTransition.is_busy() or DebugTools.is_panel_open() or event.is_echo() or not event.is_pressed():
		return
	if current and event.is_action_pressed(&"debug_reset"):
		_select = current.layout + 1
	elif event is InputEventKey and not event.is_command_or_control_pressed() and not event.alt_pressed:
		var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
		if code == KEY_F3:
			menu_open = not menu_open
			_menu_time = INF
		elif code == KEY_F4:
			_select = PracticeTrack.Layout.STEALTH + 1
		elif code >= KEY_0 and code <= KEY_9:
			_select = code - KEY_0
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _on_reset() -> void:
	# Un teleport desde Tab vuelve al modo libre.
	if not _respawning and current:
		current.highlight(-1)
		current = null
		_end_route()
		rig.player.auto_step_off = true
		running = false


func _end_route() -> void:
	review.reset()
	if is_instance_valid(patrol):
		patrol.queue_free()
	patrol = null


func in_flight() -> bool:
	return current != null and (current.flight or (current.handoff >= 0 and index >= current.handoff))


func start_route(number: int) -> void:
	if number < 0 or number > tracks.size():
		return
	if current:
		current.highlight(-1)
	_end_route()
	current = tracks[number - 1] if number else null
	menu_open = false
	running = false
	complete = false
	clean = true
	index = 0
	elapsed = 0.0
	air_distance = 0.0
	var pl := rig.player
	var drone := rig.drone
	var flight := current != null and current.flight
	rig.set_view(PilotRig.View.PLAYER)
	if drone.is_flying():
		drone.flight_controller._on_disarm_input()
	pl.auto_step_off = not current or not current.skate
	_reset_player(current.start if current else Vector3.ZERO)
	pl.trick_feed.clear()
	drone.trick_feed.clear()
	var pose := _drone_origin
	if current:
		current.highlight(0)
		for gate in current.gates:
			gate.reset()
		var spot := Vector3(0, 0.10, -2.7) if flight else Vector3(3.6, 0.12, 1)
		if current.layout == PracticeTrack.Layout.RELAY:
			spot = PracticeTrack.RELAY_PAD
		if current.layout == PracticeTrack.Layout.STEALTH:
			patrol = SchoolPatrol.new()
			patrol.position = to_local(current.to_global(Vector3(8, 4.2, -22)))
			patrol.training = true
			add_child(patrol)
		pose = current.global_transform * Transform3D(Basis.IDENTITY, spot)
	drone.recharge.stop()
	drone.health = 1.0
	if drone.stowed:
		drone.deploy(pose)
	else:
		drone._place(pose)
	if flight:
		var mode := FlightMode.Type.TRACK if current.layout == PracticeTrack.Layout.ORBIT else FlightMode.Type.ACRO
		drone.flight_controller.select_mode(mode)
		rig.set_view(PilotRig.View.DRONE)
	if current:
		_previous = _position()
		_spawn = _previous
		_last_ground = _spawn
		review.prepare()


func _reset_player(at: Vector3) -> void:
	_respawning = true
	_airborne = false
	var pose := _origin
	if current:
		pose = current.global_transform * Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.06)
	rig.player.respawn_transform = pose
	rig.player.respawn(current != null and current.skate)
	_respawning = false


func _position() -> Vector3:
	var body: Node3D = rig.drone if in_flight() else rig.player
	return current.to_local(body.global_position)


func _physics_process(delta: float) -> void:
	if SceneTransition.is_busy() or not rig:
		return
	if _select >= 0:
		start_route(_select)
		_select = -1
		return
	_menu_time -= delta
	if _menu_time <= 0.0:
		menu_open = false
	if not current or complete:
		return
	var pl := rig.player
	var point := _position()
	if not running and (point - _spawn).length() > 0.45 and (not current.flight or rig.drone.is_flying()):
		running = true
	if not running:
		_previous = point
		return
	elapsed += delta
	var gate := current.gates[index]
	review.record()
	if in_flight():
		var flying := rig.drone.is_flying() and rig.view == PilotRig.View.DRONE
		if gate.kind == CourseGate.Kind.TOUCHDOWN:
			if gate.held(flying and gate.contains(point) and rig.drone.linear_velocity.length() < 0.6, delta):
				_pass()
		elif flying and point.distance_to(_previous) < 3.0 and gate.crossed(_previous, point):
			_pass()
	elif current.layout == PracticeTrack.Layout.STEALTH:
		if not is_instance_valid(patrol) or patrol.catches > 0 or pl.on_board:
			clean = false
		if not pl.on_board and gate.crossed(_previous, point):
			_pass()
	elif current.skate:
		if current.layout == PracticeTrack.Layout.RELAY and rig.drone.is_flying():
			clean = false
		if pl.on_board:
			match gate.kind:
				CourseGate.Kind.STOP:
					if gate.held(pl.is_on_floor() and gate.contains(point) and pl.get_ground_speed() < 0.45, delta):
						_pass()
				CourseGate.Kind.GRIND:
					if pl.grinding and gate.contains(point):
						_pass()
				CourseGate.Kind.CROUCH:
					if pl.is_crouching and gate.crossed(_previous, point):
						_pass()
				_:
					if gate.crossed(_previous, point):
						_pass()
	else:
		if point.y < 1.15 or pl.on_board:
			clean = false
			var restart := current.start
			if index > 0:
				var last := current.gates[index - 1]
				restart = last.frame.origin + Vector3(0, -last.half_size.y, last.half_size.z - 0.7)
			_reset_player(restart)
			point = _position()
			_last_ground = point
		elif not pl.is_on_floor():
			_airborne = true
		else:
			if _airborne:
				air_distance = (point - _last_ground).slide(Vector3.UP).length()
				_airborne = false
			if not pl.on_board and gate.contains(point):
				_pass()
			_last_ground = point
	_previous = _position()


func _pass() -> void:
	index += 1
	current.highlight(index)
	if index == current.handoff:
		if rig.drone.is_flying():
			rig.drone.flight_controller._on_disarm_input()
		rig.drone._place(current.global_transform * Transform3D(Basis.IDENTITY, PracticeTrack.RELAY_PAD))
		rig.drone.flight_controller.select_mode(FlightMode.Type.TRACK)
		rig.set_view(PilotRig.View.DRONE)
		review.record(true)
	complete = index == current.gates.size()
	if complete:
		running = false
		review.finish(clean and elapsed < best.get(current.layout, INF))
		if clean:
			best[current.layout] = minf(elapsed, best.get(current.layout, INF))
	Sfx.play(self, FINISH if complete else TICK, -8.0)
