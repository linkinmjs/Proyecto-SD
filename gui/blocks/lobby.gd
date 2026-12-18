extends MenuScreen

const OPTIONS := preload("res://gui/options_menu/options_menu.tscn")
const QUAD := preload("res://gui/quad_settings_menu.tscn")
const HELP := preload("res://gui/help_page.tscn")
const ATTRIBUTES := ["BLOCK_SHAPE", "BLOCK_COLOR", "BLOCK_FACE"]
const CHOICES := [
	["MIX_BUNNY", "MIX_ROUND", "MIX_HORNS", "MIX_SQUARE", "MIX_ANTENNA"],
	["MIX_MINT", "MIX_HONEY", "MIX_CORAL", "MIX_LILAC", "MIX_SKY", "MIX_LIME"],
	["MIX_SMILE", "MIX_CYCLOPS", "MIX_GRUMPY", "MIX_ROBOT"],
]

var look := Creature.read_profile()
var _values: Array[Label] = []
var _background := _fade(Color("#101725"), Color("#233a4b"), Vector2(0.05, 0.2), Vector2(1, 0.9))


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Global.load_startup_settings()
	allow_back = false
	initial_focus = %Host
	super()
	for error in Global.startup_errors:
		Global.show_error_popup(error)
	Global.startup_errors.clear()
	for i in ATTRIBUTES.size():
		_selector(i)
	_refresh()
	%Spin.pressed.connect(func() -> void: %Preview.update_preview(look, true))
	%Host.pressed.connect(_host)
	%Solo.pressed.connect(_play)
	%Join.pressed.connect(_join)
	%Address.text_submitted.connect(func(_value: String) -> void: _join())
	%Options.pressed.connect(open_submenu.bind(OPTIONS, %Content))
	%Quad.pressed.connect(open_submenu.bind(QUAD, %Content))
	%Help.pressed.connect(open_submenu.bind(HELP, %Content))
	%Quit.pressed.connect(_quit)
	BlockNet.joined.connect(_play)
	BlockNet.failed.connect(_status)
	if not BlockNet.message.is_empty():
		_status(BlockNet.message)
		BlockNet.message = ""


func _draw() -> void:
	draw_texture_rect(_background, Rect2(Vector2.ZERO, size), false)
	for i in 10:
		var end := Vector2(size.x - i * 22, size.y)
		draw_line(end, end - Vector2(0, 70 + i * 12), Color("#2a4355"), 8)


func _selector(index: int) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 56
	%Selectors.add_child(row)
	var key := Label.new()
	key.text = ATTRIBUTES[index]
	key.custom_minimum_size.x = 185
	key.theme_type_variation = &"SubtitleLabel"
	row.add_child(key)
	for direction in [-1, 1]:
		var button := Button.new()
		button.text = "<" if direction < 0 else ">"
		button.custom_minimum_size.x = 70
		button.pressed.connect(_cycle.bind(index, direction))
		row.add_child(button)
		if direction < 0:
			var value := Label.new()
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			value.theme_type_variation = &"SubtitleLabel"
			_values.append(value)
			row.add_child(value)


func _cycle(index: int, direction: int) -> void:
	look[index] += direction
	look = Creature.validated(look)
	Creature.save_profile(look)
	_refresh()


func _refresh() -> void:
	for i in _values.size():
		_values[i].text = CHOICES[i][look[i]]
	_values[1].modulate = Creature.COLORS[look.y]
	%Preview.update_preview(look)


func _host() -> void:
	if SceneTransition.is_busy():
		return
	if BlockNet.host() == OK:
		_play()
	else:
		_status("BLOCK_HOST_FAILED")


func _join() -> void:
	if SceneTransition.is_busy():
		return
	if BlockNet.connecting:
		BlockNet.close()
		_status("BLOCK_CONNECT_HINT")
		return
	var address: String = %Address.text.strip_edges()
	if BlockNet.join(address) != OK:
		_status("BLOCK_BAD_IP")
		%Address.grab_focus()
		return
	_status("BLOCK_CONNECTING")


func _status(key: String) -> void:
	%Status.text = key
	%Status.modulate = Color.WHITE if key in ["BLOCK_CONNECTING", "BLOCK_CONNECT_HINT"] else UIPalette.DANGER
	%Address.editable = not BlockNet.connecting
	%Join.text = "UI_CANCEL" if BlockNet.connecting else "BLOCK_JOIN"
	for button: Button in [%Solo, %Host, %Options, %Help, %Quad, %Quit]:
		button.disabled = BlockNet.connecting


func _play() -> void:
	if SceneTransition.is_busy():
		return
	Creature.save_profile(look)
	SceneTransition.change_scene(BlockNet.RUN, true)


func _quit() -> void:
	if await UI.confirm("MENU_QUIT_CONFIRM", "MENU_QUIT", "UI_CANCEL", true):
		get_tree().quit()
