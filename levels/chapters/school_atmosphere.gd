class_name SchoolAtmosphere
extends Node3D
## El silencio del timbre tiene prioridad sobre los sonidos de fondo.
const DISTANT := preload("res://assets/audio/game/far_thud.wav")
const FENCE := preload("res://assets/audio/game/fence.wav")
const RADIO := preload("res://assets/audio/game/receiver.wav")
const BREATH := preload("res://assets/audio/game/breath.wav")
var _level: Level
var _air := AudioStreamPlayer.new()
var _delay := 0.0
var _pulse := 0.0
var _heard := false
var _warned := false
var _spot: SearchSpot
var _wind: AudioStreamPlayer
var _next := 6.0
var _thud := true
var _breathing := 0.0


func _ready() -> void:
	_level = get_parent() as Level
	_spot = _level.get_node("Blocks/Escombros")
	_wind = _level.get_node("Viento")
	_air.stream = BREATH
	add_child(_air)
	_dust()


func _warn() -> void:
	_warned = true
	# La hélice llega desde fuera del patio antes de cruzar el tejado.
	Sfx.play_at(self, RADIO, Vector3(8, 5, -15), 10.0, -6.0)
	_delay = 1.85
	_pulse = 0.9
	var approach := AudioStreamPlayer3D.new()
	approach.stream = EnemyDrone.HUM
	approach.position = Vector3(11, 8, -19)
	approach.volume_db = -35.0
	approach.unit_size = 8.0
	add_child(approach)
	approach.play()
	var rise := create_tween()
	rise.tween_property(approach, "volume_db", -8.0, 1.7)
	rise.tween_property(approach, "volume_db", -40.0, 0.32)
	rise.tween_callback(approach.queue_free)


func _physics_process(delta: float) -> void:
	var rig := _level.local_rig
	if not _level.mission.running:
		rig.analog_video.interference = 0.0
		_air.stop()
		return
	if not _heard and _level.mission.roll.has_evidence():
		_heard = true
		_pulse = 0.55
		Sfx.play(self, RADIO, -16.0)
	_pulse = maxf(0.0, _pulse - delta)
	rig.analog_video.interference = _pulse * 0.56
	if not _warned and _spot.done and rig.view == PilotRig.View.PLAYER and rig.player.global_position.z < -3.2:
		_warn()
	if _delay > 0.0:
		_delay -= delta
		if _delay <= 0.0:
			var patrol := SchoolPatrol.new()
			patrol.position = Vector3(8.4, 4.2, -14.8)
			add_child(patrol)
	var pl := rig.player
	var danger := pl.threats.worst()
	var effort := smoothstep(4.4, 7.2, pl.get_ground_speed()) if not pl.on_board and pl.is_on_floor() else 0.0
	if danger:
		effort = maxf(effort, 0.5 + danger.level * 0.5)
	_breathing = move_toward(_breathing, effort, (1.2 if effort > 0.0 else 0.25) * delta)
	_air.volume_db = lerpf(-40.0, -9.0, _breathing)
	_air.pitch_scale = 0.86 + _breathing * 0.45
	if _breathing > 0.24 and not _air.playing:
		_air.play()
	if _wind.volume_db < -22.0:
		return
	_next -= delta
	if _next <= 0.0:
		_next = randf_range(13.0, 26.0)
		if _thud:
			var at := Vector3(randf_range(-70, 70), 16, randf_range(-160, -80))
			_far_event(at, at.distance_to(pl.global_position) / 343.0)
		else:
			Sfx.play_at(self, FENCE, Vector3(14 if randf() < 0.5 else -14, 2, -12), 10.0, -10.0)
		_thud = not _thud


func _far_event(at: Vector3, delay: float) -> void:
	var glow := OmniLight3D.new()
	glow.light_color = Color("#ffa871")
	glow.omni_range = 42.0
	glow.light_intensity_lumens = 2500000.0
	glow.light_energy = 1.8 * _level.local_rig.player.camera_motion
	glow.position = Vector3(clampf(at.x, -10, 10), 12, -27)
	add_child(glow)
	var event := create_tween()
	event.tween_property(glow, "light_energy", 0.0, 0.25)
	event.tween_callback(glow.queue_free)
	event.tween_interval(maxf(0.0, delay - 0.25))
	event.tween_callback(func() -> void: Sfx.play_at(self, DISTANT, at, 104.0, -7.0))


func _dust() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var dust := GPUParticles3D.new()
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(14, 4, 17)
	motion.direction = Vector3(1, 0.1, 0.2)
	motion.spread = 35
	motion.initial_velocity_min = 0.17
	motion.initial_velocity_max = 0.55
	motion.gravity = Vector3(0, -0.035, 0)
	motion.scale_min = 0.32
	dust.process_material = motion
	dust.amount = 630
	dust.lifetime = 9
	dust.preprocess = 5
	dust.position = Vector3(0, 3.6, -13)
	dust.visibility_aabb = AABB(Vector3(-18, -6, -20), Vector3(40, 14, 40))
	var mote := QuadMesh.new()
	mote.size = Vector2(0.021, 0.015)
	var paper := StandardMaterial3D.new()
	paper.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paper.albedo_color = Color(0.94, 0.84, 0.66, 0.45)
	paper.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote.material = paper
	dust.draw_pass_1 = mote
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)
