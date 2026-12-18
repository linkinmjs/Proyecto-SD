class_name SchoolPatrol
extends EnemyDrone
## La patrulla sólo conoce el último punto que vio o escuchó. Los recorridos
## se expresan en coordenadas de mundo, también en el patio de práctica.
enum State { WATCH, SUSPECT, INVESTIGATE, CHASE, SEARCH }
const RANGE := 16.0
var state := State.WATCH
var suspicion := 0.0
var last_contact := Vector3.ZERO
var training := false
var catches := 0
var _origin: Vector3
var _waypoint: Vector3
var _direction := Vector3(-1, 0, 0.5).normalized()
var _lamp := SpotLight3D.new()
var _motor: AudioStreamPlayer3D
var _time := 0.0
var _timeout := 0.0
var _signal := 0.0
var _decoy := 0.0
var _safe := 0.0
var _chase_time := 0.0


func _ready() -> void:
	collision_layer = Layers.ENEMY
	collision_mask = Layers.TERRAIN
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	reacts_to_drone = not training
	super()
	add_to_group(&"sound_watch")
	_origin = global_position
	_waypoint = _origin + Vector3(-8, -0.9, 4)
	_motor = _add_loop(HUM, 5.0, -4.0)
	_lamp.light_color = Color("#fce4b1")
	_lamp.spot_range = 16.0
	_lamp.spot_angle = 26.0
	_lamp.shadow_enabled = true
	_lamp.light_intensity_lumens = 140000.0
	_lamp.light_energy = 6.0
	add_child(_lamp)


func hit_by_stone() -> void:
	if training:
		hear_stone(global_position)
	else:
		super()


func hear_stone(where: Vector3) -> void:
	if _gone or _signal > 0.0 or _origin.distance_to(where) > 26.0 or global_position.distance_to(where) > 19.0:
		return
	last_contact = where
	_decoy = 2.6
	_investigate()


func _investigate() -> void:
	state = State.INVESTIGATE
	_timeout = 5.0
	suspicion = minf(0.62, suspicion)


func _protected(pl: Player) -> bool:
	for node in get_tree().get_nodes_in_group(ExtractionZone.GROUP):
		if node is ExtractionZone and node.contains(pl.global_position):
			return true
	return false


func _sense(delta: float) -> void:
	_signal = maxf(0.0, _signal - delta)
	_decoy = maxf(0.0, _decoy - delta)
	_safe = maxf(0.0, _safe - delta)
	# Un encuentro cercano también debe dejar tiempo para reaccionar al aviso.
	_chase_time = _chase_time + delta if state == State.CHASE else 0.0
	if _safe > 0.0:
		return
	for pl in Sight.players(get_tree()):
		var gap := pl.global_position - global_position
		if gap.length() > RANGE or pl.global_position.distance_to(_origin) > 25.0 or _protected(pl):
			continue
		var flat := Vector3(gap.x, 0.0, gap.z)
		var close := flat.length() < 3.0
		var facing := close or _direction.dot(flat.normalized()) > 0.46
		var seen := facing and (_decoy <= 0.0 or close) and Sight.visible_point(
				get_world_3d(), global_position, pl).is_finite()
		if seen:
			_decoy = 0.0
			_signal = 0.18
			last_contact = pl.global_position
			suspicion = minf(1.0, suspicion + delta * (1.15 if close else 0.65))
			state = State.CHASE if suspicion >= 1.0 else State.SUSPECT
			pl.threats.report(self, &"THREAT_DRONE" if state == State.CHASE else &"THREAT_PATROL", suspicion)
			if _chase_time >= 0.55 and global_position.distance_to(pl.camera.global_position) < trigger_distance:
				if training:
					catches += 1
					_safe = 3.0
					state = State.WATCH
					suspicion = 0.0
					_waypoint = _origin
					global_position = _origin
					velocity = Vector3.ZERO
				else:
					light_fuse()
			return
		# Un ruido sin contacto visual localiza sólo el golpe, no al jugador.
		if state == State.WATCH and pl.is_on_floor() and flat.length() < 10.0 and pl.velocity.length() > (3.0 if pl.on_board else 5.0):
			last_contact = pl.global_position
			_investigate()
	if _signal <= 0.0 and state in [State.SUSPECT, State.CHASE]:
		_investigate()
	suspicion = maxf(0.0, suspicion - delta * 0.45)


func _target(delta: float) -> Vector3:
	_timeout -= delta
	if state == State.WATCH:
		if global_position.distance_to(_waypoint) < 1.0 or _timeout < -8.0:
			_waypoint = _origin + Vector3(randf_range(-18, -2), -1.0, randf_range(0, 11))
			_timeout = 0.0
		return _waypoint
	if state == State.CHASE:
		return last_contact + Vector3.UP * 1.55
	var above := last_contact + Vector3.UP * 2.9
	if state == State.INVESTIGATE and (_timeout <= 0.0 or global_position.distance_to(above) < 1.2):
		state = State.SEARCH
		_timeout = 3.4
	if state == State.SEARCH:
		if _timeout <= 0.0:
			state = State.WATCH
			_waypoint = _origin
		return above + Vector3(cos(_time * 2.0), 0, sin(_time * 2.0)) * 1.9
	return above


func _physics_process(delta: float) -> void:
	super(delta)
	if _gone or is_fuse_lit():
		return
	_time += delta
	_sense(delta)
	var toward := _target(delta) - global_position
	var speed := 4.9 if state == State.CHASE else (2.3 if state == State.WATCH else 3.3)
	var flat := Vector3(toward.x, 0.0, toward.z)
	if flat.length() > 0.1:
		_direction = _direction.move_toward(flat.normalized(), delta * 2.8).normalized()
	var look := _direction + Vector3.DOWN * (0.43 if state == State.CHASE else 0.8)
	_lamp.look_at(global_position + look)
	var alert := state in [State.SUSPECT, State.CHASE]
	set_light(alert or (state == State.SEARCH and sin(10.0 * _time) > 0.0))
	_lamp.light_color = Color("#ff8c63") if alert else Color("#fce4b1")
	_motor.pitch_scale = move_toward(_motor.pitch_scale, 1.28 if alert else 0.92, delta * 1.6)
	velocity = velocity.move_toward((toward * 2.0).limit_length(speed), 8.0 * delta)
	move_and_slide()
