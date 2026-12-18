extends Level
## Los tres primeros capítulos enseñan por tramos. La misma salida y los mismos
## objetos se usan también en El barrio, donde ya no hay indicaciones.

@export_enum("Las llaves:1", "Último servicio:2", "La señal:3") var chapter := 1
const SOUNDS := [
	preload("res://assets/audio/game/door_knocks.wav"),
	preload("res://assets/audio/game/last_bus.wav"),
	preload("res://assets/audio/game/school_bell.wav"),
]
var _event_played := false
var _silence := 0.0
var _guide: Label
var _wind: AudioStreamPlayer
var _wind_gain: float


func _ready() -> void:
	var world := $WorldEnvironment as WorldEnvironment
	world.environment = world.environment.duplicate()
	world.camera_attributes = CameraAttributesPractical.new()
	super()
	world.environment.fog_enabled = true
	world.environment.fog_light_color = [Color("#938478"), Color("#ad896e"), Color("#8c989c")][chapter - 1]
	world.environment.fog_density = 0.009 + 0.0015 * chapter
	world.environment.fog_light_energy = 0.36
	world.environment.fog_sky_affect = 0.5
	world.environment.adjustment_enabled = true
	world.environment.adjustment_saturation = 0.83
	local_rig.player.get_node("CanvasLayer/Debug").hide()
	_wind = $Viento
	_wind_gain = _wind.volume_db
	_guide = Label.new()
	_guide.name = "Guide"
	_guide.theme = HUD_THEME
	_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide.add_theme_font_size_override("font_size", 22)
	_guide.add_theme_constant_override("outline_size", 7)
	_guide.add_theme_color_override("font_outline_color", Color(0.025, 0.032, 0.04, 0.86))
	$HintLayer.add_child(_guide)
	_guide.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_guide.position = Vector2(20, _guide.position.y - 92)
	mission.card_collected.connect(_on_card)
	if chapter == 3:
		($Blocks/Escombros as SearchSpot).searched.connect(_on_searched)
		add_child(SchoolAtmosphere.new())


func _process(delta: float) -> void:
	if not mission.running or SceneTransition.is_busy():
		_guide.hide()
		return
	var distance := -local_rig.player.global_position.z
	if chapter == 2 and distance > 16.0:
		_play_event()
	if _silence > 0:
		_silence = maxf(0.0, _silence - delta)
		_wind.volume_db = move_toward(_wind.volume_db, _wind_gain - 25.0, delta * 48.0)
	else:
		_wind.volume_db = move_toward(_wind.volume_db, _wind_gain, delta * 7.0)
	_guide.visible = mission.extracting <= 0.0
	_guide.text = _objective(distance)


func _objective(distance: float) -> String:
	if chapter == 3 and not mission.roll.has_evidence():
		return _photo_hint()
	if chapter == 3 and mission.count() > 0 and local_rig.player.threats.worst() != null:
		return "SCHOOL_HIDE"
	if mission.count() > 0:
		return "CHAPTER_RETURN"
	match chapter:
		1:
			return "KEYS_ENTER" if distance < 12.0 else "KEYS_JUMP"
		2:
			if distance > 23.0 and local_rig.player.global_position.y < 1.0:
				return "BUS_DETOUR"
			if distance > 36.0:
				return "BUS_CARD"
			return "BUS_JUMP" if local_rig.player.on_board else "BUS_ENTER"
	if ($Blocks/Escombros as SearchSpot).done:
		return "SCHOOL_FOUND" if local_rig.view == PilotRig.View.DRONE else "SCHOOL_COLLECT"
	if local_rig.drone.stowed:
		return "CHAPTER_STOWED"
	if local_rig.view == PilotRig.View.PLAYER:
		return "SCHOOL_ENTER"
	if not local_rig.drone.is_flying():
		return "SCHOOL_ARM"
	if local_rig.drone.global_position.y < 1.4:
		return "SCHOOL_CLIMB"
	return "SCHOOL_ORBIT"


func _photo_hint() -> String:
	if local_rig.drone.stowed:
		return "CHAPTER_STOWED"
	if local_rig.view == PilotRig.View.PLAYER:
		return "SCHOOL_ENTER"
	if not local_rig.drone.is_flying():
		return "SCHOOL_ARM"
	if local_rig.drone.global_position.y < 1.4:
		return "SCHOOL_CLIMB"
	return "SCHOOL_SHUTTER" if not field_camera.subject.is_empty() else "SCHOOL_FRAME"


func _on_card(_id: String) -> void:
	if chapter == 1:
		_play_event()


func _on_searched(_found: bool) -> void:
	_play_event()


func _play_event() -> void:
	if _event_played:
		return
	_event_played = true
	var sound: AudioStream = SOUNDS[chapter - 1]
	_silence = sound.get_length() + 2.5
	Sfx.play_at(self, sound, ($Origen as Marker3D).global_position, 14.0, -6.0)
	# Cuando se corta el sonido, también se apaga la luz de la entrada.
	var lamp := $Umbral as OmniLight3D
	var fade := create_tween()
	fade.tween_interval(maxf(0.0, sound.get_length() - 0.7))
	fade.tween_property(lamp, "light_energy", 0.0, 0.26)
