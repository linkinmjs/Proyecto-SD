extends CanvasLayer
## DebugTools (autoload): herramientas para testear el movimiento del jugador.
##
## Solo actúa en una escena que tenga un Player (el sandbox); en los menús no hace nada.
##
## [Tab] abre/cierra el panel · [R] vuelve al último punto de spawn · [F2] reinicia la escena
## [Esc] cierra el panel si está abierto (si no, el nivel abre la pausa).
##
## Los puntos de teleport son los Marker3D del nivel que estén en el grupo "debug_spawn".
## Los valores tocados en el panel se mantienen al reiniciar la escena.
##
## El panel y la línea de ayuda usan el tema por defecto del motor (oscuro), no el del juego:
## son herramientas de desarrollo, no parte de la interfaz.

const SPAWN_GROUP := &"debug_spawn"
const PANEL_WIDTH := 440.0

## Propiedades del Player editables en vivo, por sección: [propiedad, mínimo, máximo, paso]
const TUNABLES := {
	"A pie": [
		["WALK_SPEED", 0.5, 10.0, 0.1],
		["SPRINT_SPEED", 1.0, 20.0, 0.1],
		["FOOT_ACCEL", 5.0, 80.0, 1.0],
		["FOOT_BRAKE", 5.0, 100.0, 1.0],
		["FOOT_TURN_ACCEL", 5.0, 100.0, 1.0],
		["FOOT_JUMP_BUFFER", 0.0, 0.25, 0.01],
		["FOOT_JUMP_FORCE", 1.0, 12.0, 0.1],
		["FOOT_FLOOR_MAX_ANGLE_DEG", 30.0, 80.0, 1.0],
		["FOOT_SLOPE_EASY_DEG", 0.0, 60.0, 1.0],
		["FOOT_STEEP_SPEED_FACTOR", 0.0, 1.0, 0.05],
		["AIR_ACCEL_FOOT", 0.0, 40.0, 0.5],
		["AIR_CTRL_FACTOR_FOOT", 0.0, 1.5, 0.05],
	],
	"Terrenos": [
		["WATER_FOOT_SPEED", 0.1, 1.0, 0.05],
		["WATER_BRAKE", 0.0, 60.0, 1.0],
		["GRASS_FOOT_SPEED", 0.1, 1.0, 0.05],
		["GRASS_BRAKE", 0.0, 60.0, 1.0],
		["RUBBLE_FOOT_SPEED", 0.1, 1.0, 0.05],
		["RUBBLE_BRAKE", 0.0, 60.0, 1.0],
	],
	"Piedras": [
		["STONE_SPEED", 5.0, 50.0, 0.5],
		["STONE_AIM_RANGE", 0.0, 50.0, 1.0],
		["STONE_COOLDOWN", 0.0, 30.0, 0.5],
	],
	"Skate": [
		["SKATE_MAX_FLAT_SPEED", 2.0, 30.0, 0.5],
		["SKATE_MAX_SPRINT_SPEED", 2.0, 40.0, 0.5],
		["SKATE_PUSH_ACCEL", 1.0, 60.0, 0.5],
		["SKATE_ROLL_FRICTION", 0.0, 20.0, 0.1],
		["SKATE_PUSH_PULSE", 0.0, 0.5, 0.01],
		["SKATE_TURN_DEG", 40.0, 280.0, 5.0],
		["SKATE_FAST_TURN_DEG", 20.0, 180.0, 5.0],
		["SKATE_CARVE_ANGLE", 10.0, 85.0, 1.0],
		["SKATE_SLIDE_SPEED", 2.0, 14.0, 0.5],
		["SKATE_SLIDE_BRAKE", 4.0, 40.0, 0.5],
		["DOWNHILL_TURN_FACTOR", 0.1, 1.0, 0.05],
		["SKATE_CAP_CHANGE_RATE", 0.5, 30.0, 0.5],
		["SKATE_DOWNHILL_MAX_SPEED", 2.0, 40.0, 0.5],
		["COLLISION_FALL_SPEED", 1.0, 40.0, 0.5],
	],
	"Pendientes (skate)": [
		["SKATE_STAND_SLOPE_GRAVITY", 0.0, 1.5, 0.05],
		["SKATE_CROUCH_SLOPE_GRAVITY", 0.0, 2.0, 0.05],
		["SKATE_CROUCH_SLOPE_FRICTION", 0.0, 6.0, 0.1],
		["SKATE_UPHILL_DIFFICULTY", 0.0, 4.0, 0.1],
		["SKATE_DOWNHILL_SPEED_GAIN", 0.0, 2.0, 0.05],
		["SKATE_KINK_KEEP", 0.0, 1.0, 0.05],
	],
	"Salto y aire": [
		["MIN_JUMP_VELOCITY", 0.5, 8.0, 0.1],
		["MAX_JUMP_VELOCITY", 1.0, 15.0, 0.1],
		["jump_charge_velocity", 1.0, 40.0, 0.5],
		["GRAVITY", 1.0, 40.0, 0.5],
		["AIR_ACCEL_SKATE", 0.0, 40.0, 0.5],
		["AIR_CTRL_FACTOR_SKATE", 0.0, 1.5, 0.05],
		["COYOTE_TIME", 0.0, 0.5, 0.01],
		["TRICK_SPEED_BOOST", 0.0, 10.0, 0.1],
	],
	"Vert": [
		["VERT_ANGLE_DEG", 10.0, 80.0, 1.0],
		["VERT_BLEND_DEG", 0.0, 30.0, 1.0],
		["VERT_FLAG_MIN_ANGLE_DEG", 0.0, 20.0, 1.0],
		["VERT_GRAVITY_SCALE", 0.0, 2.0, 0.05],
		["VERT_MAX_SPEED", 5.0, 40.0, 0.5],
		["VERT_FRICTION_FACTOR", 0.0, 2.0, 0.05],
		["VERT_STEER_FACTOR", 0.0, 1.0, 0.05],
		["VERT_FLOOR_MAX_ANGLE_DEG", 45.0, 89.0, 1.0],
		["SKATE_FLOOR_MAX_ANGLE_DEG", 45.0, 89.0, 1.0],
		["SURFACE_NORMAL_SMOOTH", 1.0, 60.0, 1.0],
		["AIR_UP_DECAY", 0.5, 20.0, 0.5],
		["VERT_LIP_RELEASE_VY", 0.0, 10.0, 0.5],
		["VERT_AIR_HEIGHT", 0.25, 4.0, 0.05],
		["VERT_ENERGY_KEEP", 0.0, 1.0, 0.1],
		["VERT_JUMP_ALONG_NORMAL", 0.0, 1.0, 0.1],
		["COLLISION_FALL_RATIO", 0.1, 0.9, 0.05],
	],
	"Wallride": [
		["WALLRIDE_GRAVITY_SCALE", 0.0, 1.0, 0.05],
		["WALLRIDE_MIN_ANGLE_DEG", 30.0, 89.0, 1.0],
		["WALLRIDE_FULL_ANGLE_DEG", 30.0, 90.0, 1.0],
		["WALLRIDE_MIN_LATERAL_SPEED", 0.5, 10.0, 0.5],
		["WALLRIDE_FRICTION_FACTOR", 0.0, 2.0, 0.05],
		["WALLRIDE_JUMP_UP_MIX", 0.0, 1.0, 0.05],
		["WALLRIDE_CAMERA_FOLLOW", 0.0, 1.0, 0.05],
		["WALLRIDE_REENTER_COOLDOWN", 0.0, 1.0, 0.05],
	],
	"Aterrizaje": [
		["LANDING_WINDOW", 0.0, 0.4, 0.01],
		["LANDING_HEAVY", 4.0, 16.0, 0.5],
		["LANDING_SHAKE_PER_MS", 0.0, 1.0, 0.01],
		["LANDING_DIP_PER_MS", 0.0, 0.1, 0.005],
		["LANDING_DIP_MAX", 0.0, 0.6, 0.01],
		["LANDING_DIP_RECOVER", 0.1, 3.0, 0.05],
		["LANDING_MIN_IMPACT", 0.0, 6.0, 0.1],
	],
	"Grind": [
		["GRIND_SNAP_HEIGHT", 0.0, 1.5, 0.05],
		["GRIND_SNAP_HEIGHT_BELOW", 0.0, 0.5, 0.05],
		["GRIND_SNAP_RADIUS", 0.1, 1.5, 0.05],
		["GRIND_SNAP_MAX_VY", -2.0, 3.0, 0.1],
		["GRIND_MIN_SPEED", 0.0, 10.0, 0.5],
		["GRIND_FRICTION", 0.0, 10.0, 0.1],
		["GRIND_GRAVITY_SCALE", 0.0, 2.0, 0.05],
		["GRIND_JUMP_UP", 1.0, 12.0, 0.1],
		["GRIND_JUMP_FORWARD", 0.0, 6.0, 0.1],
		["GRIND_EXIT_MIN_SPEED", 0.0, 5.0, 0.1],
		["GRIND_REENTER_COOLDOWN", 0.0, 1.0, 0.05],
		["GRIND_FEET_OFFSET", 0.0, 0.2, 0.01],
		["GRIND_BOARDSLIDE_ANGLE_DEG", 5.0, 80.0, 1.0],
	],
	"Equilibrio (grind)": [
		["GRIND_BALANCE_INSTABILITY", 0.0, 10.0, 0.1],
		["GRIND_BALANCE_GROWTH", 0.0, 5.0, 0.05],
		["GRIND_BALANCE_CONTROL", 1.0, 20.0, 0.5],
		["GRIND_BALANCE_DAMPING", 0.0, 5.0, 0.1],
		["GRIND_BALANCE_WOBBLE", 0.0, 3.0, 0.05],
		["GRIND_BALANCE_START_OFFSET", 0.0, 0.9, 0.05],
		["GRIND_BALANCE_TILT_DEG", 0.0, 45.0, 1.0],
	],
	# La sensibilidad del mouse y la intensidad global están en Opciones > Juego
	"Cámara": [
		["CAMERA_SPEED_FOV", 0.0, 24.0, 0.5],
		["CAMERA_CARVE_DEG", 0.0, 8.0, 0.25],
		["CAMERA_STEP_HEIGHT", 0.0, 0.04, 0.001],
		["CAMERA_SURFACE_FOLLOW", 0.0, 1.0, 0.05],
		["CAMERA_TILT_SMOOTH", 1.0, 30.0, 0.5],
	],
}

var _player: Player = null
var _diagnostics: CanvasItem
var _defaults: Dictionary = {}   # propiedad -> valor original del Player
var _overrides: Dictionary = {}  # propiedad -> valor tocado en el panel
var _ranges: Dictionary = {}     # propiedad -> HSlider
var _mount_on_respawn: bool = true
var _no_falls: bool = false
var _invulnerable: bool = false
var _syncing: bool = false

var _hint: Label
var _panel: PanelContainer
var _spawn_grid: GridContainer
var _time_scale_slider: HSlider
var _copy_button: Button


func _ready() -> void:
	layer = 50
	_build_ui()
	_panel.visible = false
	get_tree().node_added.connect(_on_node_added)


func _process(_delta: float) -> void:
	var in_level := _has_player()
	_hint.visible = in_level and (_panel.visible or not is_instance_valid(_diagnostics) or _diagnostics.visible)
	if not in_level:
		# Se salió del nivel con el panel abierto: se cierra sin tocar el mouse del menú
		_panel.visible = false
		return
	if not _hint.visible:
		return
	var mouse_hint := ""
	if not _panel.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		mouse_hint = "   ·   click para capturar el mouse"
	_hint.text = "[Tab] debug   [R] reset   [F2] reiniciar   ·   %d FPS%s" % [Engine.get_frames_per_second(), mouse_hint]


func _input(event: InputEvent) -> void:
	# En _input (y no _unhandled_input) para que funcione aunque un control del panel tenga el foco
	if BlockNet.online or not _has_player():
		return
	if event.is_action_pressed("debug_menu"):
		_set_panel_open(not _panel.visible)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause_menu") and _panel.visible:
		# Con el panel abierto, Esc lo cierra; la pausa queda para la siguiente pulsación
		_set_panel_open(false)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if BlockNet.online or not _has_player():
		return
	if event.is_action_pressed("debug_reset"):
		respawn_player()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart"):
		restart_scene()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not _panel.visible \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


# =========================
# API
# =========================
## El nivel lo consulta para saber de quién es el mouse al volver de la pausa.
func is_panel_open() -> bool:
	return _panel.visible


func respawn_player() -> void:
	if _has_player():
		_player.respawn(_mount_on_respawn)


func teleport_player(marker: Node3D) -> void:
	if not is_instance_valid(marker) or not _has_player():
		return
	_player.respawn_transform = marker.global_transform
	_player.respawn(_mount_on_respawn)


func restart_scene() -> void:
	get_tree().reload_current_scene()


# =========================
# Player
# =========================
func _on_node_added(node: Node) -> void:
	# Solo el jugador de esta máquina (en red hay uno por participante)
	if node is Player and node.is_multiplayer_authority():
		node.ready.connect(_on_player_ready.bind(node), CONNECT_ONE_SHOT)


func _on_player_ready(player: Player) -> void:
	_player = player
	_diagnostics = player.get_node_or_null("CanvasLayer/Debug") as CanvasItem
	for section in TUNABLES:
		for entry in TUNABLES[section]:
			var prop: String = entry[0]
			if not prop in player:
				push_warning("[DebugTools] El Player no tiene la propiedad '%s'" % prop)
				continue
			if not _defaults.has(prop):
				_defaults[prop] = player.get(prop)
			if _overrides.has(prop):
				player.set(prop, _overrides[prop])
	player.debug_disable_falls = _no_falls
	player.debug_invulnerable = _invulnerable
	_sync_ui_from_player()
	if _panel.visible:
		_rebuild_spawn_buttons()


func _has_player() -> bool:
	if is_instance_valid(_player) and _player.is_inside_tree():
		return true
	for node in get_tree().get_nodes_in_group("player"):
		var found := node as Player
		if found != null and found.is_node_ready() and found.is_multiplayer_authority():
			_on_player_ready(found)
			return true
	return false


# =========================
# Panel
# =========================
func _set_panel_open(open: bool) -> void:
	_panel.visible = open
	if open:
		_rebuild_spawn_buttons()
		_sync_ui_from_player()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _rebuild_spawn_buttons() -> void:
	for child in _spawn_grid.get_children():
		_spawn_grid.remove_child(child)
		child.queue_free()

	var markers := get_tree().get_nodes_in_group(SPAWN_GROUP)
	markers.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	for marker in markers:
		if marker is Node3D:
			var button := _make_button(String(marker.name).replace("_", " "), _on_spawn_pressed.bind(marker))
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_spawn_grid.add_child(button)

	if _spawn_grid.get_child_count() == 0:
		var empty := Label.new()
		empty.text = "Sin Marker3D en el grupo \"debug_spawn\""
		empty.modulate = Color(1, 1, 1, 0.6)
		_spawn_grid.add_child(empty)


func _sync_ui_from_player() -> void:
	_syncing = true
	_time_scale_slider.value = Engine.time_scale
	if is_instance_valid(_player):
		for prop in _ranges:
			if prop in _player:
				(_ranges[prop] as HSlider).value = _player.get(prop)
	_syncing = false


func _on_spawn_pressed(marker: Node3D) -> void:
	teleport_player(marker)
	_set_panel_open(false)


func _on_reset_pressed() -> void:
	respawn_player()
	_set_panel_open(false)


func _on_mount_toggled(on: bool) -> void:
	_mount_on_respawn = on


func _on_invulnerable_toggled(on: bool) -> void:
	_invulnerable = on
	if _has_player():
		_player.debug_invulnerable = on


func _on_no_falls_toggled(on: bool) -> void:
	_no_falls = on
	if _has_player():
		_player.debug_disable_falls = on


func _on_time_scale_changed(value: float) -> void:
	Engine.time_scale = value


func _on_tunable_changed(value: float, prop: String) -> void:
	if _syncing:
		return
	if _defaults.has(prop) and is_equal_approx(value, float(_defaults[prop])):
		_overrides.erase(prop)
	else:
		_overrides[prop] = value
	if _has_player():
		_player.set(prop, value)


func _restore_defaults() -> void:
	_overrides.clear()
	Engine.time_scale = 1.0
	if _has_player():
		for prop in _defaults:
			_player.set(prop, _defaults[prop])
	_sync_ui_from_player()


func _copy_values() -> void:
	if not _has_player():
		return
	var lines: PackedStringArray = []
	for section in TUNABLES:
		lines.append("# " + section)
		for entry in TUNABLES[section]:
			var prop: String = entry[0]
			if not prop in _player:
				continue
			var note := ""
			if _overrides.has(prop):
				note = "  # antes: %s" % str(_defaults.get(prop))
			lines.append("%s = %s%s" % [prop, str(_player.get(prop)), note])
	var text := "\n".join(lines)
	DisplayServer.clipboard_set(text)
	print("[DebugTools] Valores actuales:\n", text)
	_copy_button.text = "¡Copiado!"
	get_tree().create_timer(1.5, true, false, true).timeout.connect(func() -> void: _copy_button.text = "Copiar valores")


# =========================
# UI
# =========================
func _build_ui() -> void:
	var engine_theme := ThemeDB.get_default_theme()
	_hint = Label.new()
	_hint.theme = engine_theme
	_hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_hint.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.offset_right = -10.0
	_hint.offset_top = 8.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.modulate = Color(1, 1, 1, 0.75)
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(_hint)

	_panel = PanelContainer.new()
	_panel.theme = engine_theme
	_panel.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -PANEL_WIDTH - 10.0
	_panel.offset_right = -10.0
	_panel.offset_top = 34.0
	_panel.offset_bottom = -10.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.09, 0.92)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10.0)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	# --- Jugador ---
	_add_section(box, "Jugador")
	var row := HBoxContainer.new()
	var reset_button := _make_button("Reset [R]", _on_reset_pressed)
	reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(reset_button)
	var restart_button := _make_button("Reiniciar escena [F2]", restart_scene)
	restart_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(restart_button)
	box.add_child(row)
	box.add_child(_make_check("Reaparecer arriba de la patineta", _mount_on_respawn, _on_mount_toggled))
	box.add_child(_make_check("Sin caídas (choques y trucos incompletos)", _no_falls, _on_no_falls_toggled))
	box.add_child(_make_check("Invulnerable (enemigos y reloj)", _invulnerable, _on_invulnerable_toggled))
	_time_scale_slider = _add_range_row(box, "Velocidad del juego", 0.05, 2.0, 0.05, _on_time_scale_changed)
	_time_scale_slider.value = Engine.time_scale

	# --- Teleport ---
	_add_section(box, "Teleport")
	_spawn_grid = GridContainer.new()
	_spawn_grid.columns = 2
	box.add_child(_spawn_grid)

	# --- Parámetros en vivo ---
	for section in TUNABLES:
		_add_section(box, section)
		for entry in TUNABLES[section]:
			var prop: String = entry[0]
			_ranges[prop] = _add_range_row(box, prop, entry[1], entry[2], entry[3], _on_tunable_changed.bind(prop))

	# --- Acciones ---
	box.add_child(HSeparator.new())
	var actions := HBoxContainer.new()
	var restore_button := _make_button("Restaurar valores", _restore_defaults)
	restore_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(restore_button)
	_copy_button = _make_button("Copiar valores", _copy_values)
	_copy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(_copy_button)
	box.add_child(actions)

	var help := Label.new()
	help.text = "Los cambios se mantienen al reiniciar (F2).\n\"Copiar valores\" deja la lista en el portapapeles\npara pasarla a player.gd."
	help.modulate = Color(1, 1, 1, 0.55)
	help.add_theme_font_size_override("font_size", 11)
	box.add_child(help)


func _add_section(parent: Control, text: String) -> void:
	parent.add_child(HSeparator.new())
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
	parent.add_child(label)


func _add_range_row(parent: Control, text: String, min_value: float, max_value: float, step: float, on_changed: Callable) -> HSlider:
	var row := HBoxContainer.new()

	var label := Label.new()
	label.text = text
	label.tooltip_text = text
	label.custom_minimum_size.x = 200.0
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_font_size_override("font_size", 12)
	row.add_child(label)

	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.allow_greater = true
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)

	# Comparte el Range con el slider: tipear un valor mueve el slider y viceversa
	var spin := SpinBox.new()
	spin.custom_minimum_size.x = 86.0
	row.add_child(spin)
	slider.share(spin)

	slider.value_changed.connect(on_changed)
	parent.add_child(row)
	return slider


func _make_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	return button


func _make_check(text: String, pressed: bool, on_toggled: Callable) -> CheckButton:
	var check := CheckButton.new()
	check.text = text
	check.button_pressed = pressed
	check.focus_mode = Control.FOCUS_NONE
	check.toggled.connect(on_toggled)
	return check
