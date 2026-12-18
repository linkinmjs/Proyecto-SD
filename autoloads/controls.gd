extends Node
## Active controller, bindable actions and the calibration of the four flight axes. Everything
## is saved per controller (by GUID) in `InputMap.cfg`.


## The four flight channels, in the order the calibration asks for them.
const FLIGHT_CHANNELS: Array[StringName] = [&"throttle", &"yaw", &"pitch", &"roll"]
## The two actions of each channel: first the one of the stick pushed up (throttle, pitch) or
## right (yaw, roll), then the opposite one. The pitch stick pushed up is "pitch down": nose
## down, fly forward.
const CHANNEL_ACTIONS: Dictionary[StringName, Array] = {
	&"throttle": [&"throttle_up", &"throttle_down"],
	&"yaw": [&"yaw_right", &"yaw_left"],
	&"pitch": [&"pitch_down", &"pitch_up"],
	&"roll": [&"roll_right", &"roll_left"],
}
## The channels whose stick comes back to the middle on its own. The calibration measures where
## they rest; the throttle has no rest point (on a radio it stays where it is left).
const CENTERED_CHANNELS: Array[StringName] = [&"yaw", &"pitch", &"roll"]
## Dead band around the rest point of a centered channel, as a fraction of the stick's travel.
const CENTER_DEADBAND := 0.02

var input_map_path := "%s/InputMap.cfg" % [Global.config_dir]
var active_controller_guid := ""
var default_controller_guid := ""

var action_list: Array[ControllerAction] = []

## The calibration on the flight actions (channel -> calibration, see apply_flight_channels())
## and the controller it is for. Empty: the actions have the events of the project settings.
var flight_channels := {}
var flight_device := -1


func _ready() -> void:
	create_action_list()


func update_active_device(device: int) -> int:
	active_controller_guid = Input.get_joy_guid(device)
	var config := ConfigFile.new()
	var err := config.load(input_map_path)
	if err == OK or err == ERR_FILE_NOT_FOUND:
		config.set_value("controls", "active_controller_guid", active_controller_guid)
		config.set_value("controls", "active_controller_name", Input.get_joy_name(device))
		err = config.save(input_map_path)
		if err != OK:
			Global.log_error(err, "Error while updating active device in config file.")
	else:
		Global.log_error(err, "Error while updating active device in config file.")
	return err


func update_default_device(device: int) -> int:
	var config := ConfigFile.new()
	var err := config.load(input_map_path)
	if err == OK or err == ERR_FILE_NOT_FOUND:
		if device >= 0:
			default_controller_guid = Input.get_joy_guid(device)
		else:
			default_controller_guid = ""
		config.set_value("controls", "default_controller", default_controller_guid)
		err = config.save(input_map_path)
		if err != OK:
			Global.log_error(err, "Error while updating default device in config file.")
	else:
		Global.log_error(err, "Error while updating default device in config file.")
	return err


## Applies the calibration and the bindings saved for the active controller. With
## `update_controller` it first picks the controller: the default one, else the last one used,
## else the first one connected. Returns an error to show, or "" if all went well.
func load_input_map(update_controller: bool = false) -> String:
	var config := ConfigFile.new()
	var err := config.load(input_map_path)
	if err == ERR_FILE_NOT_FOUND:
		return ""
	if err != OK:
		Global.log_error(err, "Could not open controls configuration file.")
		return "ERR_CONTROLS_OPEN"
	active_controller_guid = config.get_value("controls", "active_controller_guid", "")
	var active_device := find_device(active_controller_guid)
	if update_controller:
		default_controller_guid = config.get_value("controls", "default_controller", "")
		var default_device := find_device(default_controller_guid)
		var joypads := Input.get_connected_joypads()
		if default_device >= 0:
			active_device = default_device
		elif active_device < 0 and not joypads.is_empty():
			active_device = joypads[0]
		if active_device >= 0:
			var _discard := update_active_device(active_device)
	if active_device < 0:
		var active_name: String = config.get_value("controls", "active_controller_name", "")
		return tr("ERR_CONTROLLER_NOT_FOUND") % [active_name]
	var section := controller_section(config, active_controller_guid)
	apply_flight_channels(read_flight_channels(config, section), active_device)
	_load_action_bindings(config, section, active_device)
	restore_keyboard_shortcuts()
	return ""


## The connected controller with that GUID, or -1. If none has exactly that GUID, one that is
## the same controller (see same_controller()) counts.
func find_device(guid: String) -> int:
	if guid.is_empty():
		return -1
	var same := -1
	for device in Input.get_connected_joypads():
		var device_guid := Input.get_joy_guid(device)
		if device_guid == guid:
			return device
		if same < 0 and same_controller(device_guid, guid):
			same = device
	return same


## Whether two GUIDs are the same controller. SDL puts a checksum of the controller's name in
## the GUID (its third and fourth bytes), and Windows does not always give a controller the same
## name: a DJI radio comes as "DJI HID Interface" or just "HID Interface". So that part is left
## out of the comparison.
static func same_controller(guid_a: String, guid_b: String) -> bool:
	if guid_a.is_empty() or guid_b.is_empty():
		return false
	return guid_a == guid_b or _without_name_checksum(guid_a) == _without_name_checksum(guid_b)


static func _without_name_checksum(guid: String) -> String:
	if guid.length() != 32:
		return guid
	return guid.substr(0, 4) + "0000" + guid.substr(8)


## The section of `config` for the controller with that GUID: the one saved under that GUID, else
## one saved under another GUID of the same controller, else the one to create.
static func controller_section(config: ConfigFile, guid: String) -> String:
	var section := "controls_%s" % [guid]
	if config.has_section(section):
		return section
	for other in config.get_sections():
		if other.begins_with("controls_") and same_controller(other.trim_prefix("controls_"), guid):
			return other
	return section


# --- Flight axes ---------------------------------------------------------------------------
# A channel's calibration is {"axis": int, "sign": int, "center": float}: the joypad axis it
# reads, the sign that axis takes with the stick up (throttle, pitch) or right (yaw, roll) and,
# for the centered channels, the value the axis has with the stick let go. In the file they are
# the keys `<channel>_axis`, `<channel>_sign` and `<channel>_center` of the controller's section.
# A calibration saved before the center was measured has no center: it is taken as 0.

## Puts `channels` (channel -> calibration) on the flight actions, for `device` only. A channel
## that is not in `channels` gets the events of the project settings back: Mode 2 on a standard
## gamepad, for any device.
func apply_flight_channels(channels: Dictionary, device: int) -> void:
	flight_channels = channels.duplicate(true)
	flight_device = device
	for channel in FLIGHT_CHANNELS:
		var actions: Array = CHANNEL_ACTIONS[channel]
		for i in actions.size():
			var action: StringName = actions[i]
			InputMap.action_erase_events(action)
			if not channels.has(channel):
				for event in _project_events(action):
					InputMap.action_add_event(action, event)
				continue
			var calibration: Dictionary = channels[channel]
			var event := InputEventJoypadMotion.new()
			event.device = device
			event.axis = int(calibration["axis"]) as JoyAxis
			# The first action is the one of the stick up or right
			event.axis_value = float(calibration["sign"]) * (1.0 if i == 0 else -1.0)
			InputMap.action_add_event(action, event)


## The calibration saved in `section` of `config`. Channels never calibrated are left out.
func read_flight_channels(config: ConfigFile, section: String) -> Dictionary:
	var channels := {}
	for channel in FLIGHT_CHANNELS:
		var axis_key := "%s_axis" % [channel]
		var sign_key := "%s_sign" % [channel]
		if config.has_section_key(section, axis_key) and config.has_section_key(section, sign_key):
			channels[channel] = {
				"axis": int(config.get_value(section, axis_key)),
				"sign": 1 if int(config.get_value(section, sign_key)) > 0 else -1,
			}
			var center_key := "%s_center" % [channel]
			if config.has_section_key(section, center_key):
				channels[channel]["center"] = float(config.get_value(section, center_key))
	return channels


## Saves `channels` as the calibration of `device`, which becomes the active controller.
func save_flight_channels(channels: Dictionary, device: int) -> Error:
	var config := ConfigFile.new()
	var err := config.load(input_map_path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		Global.log_error(err, "Could not save calibration data to file.")
		return err
	var connected := Input.get_connected_joypads().has(device)
	active_controller_guid = Input.get_joy_guid(device) if connected else ""
	config.set_value("controls", "active_controller_guid", active_controller_guid)
	config.set_value("controls", "active_controller_name",
			Input.get_joy_name(device) if connected else "")
	var section := controller_section(config, active_controller_guid)
	for channel: StringName in channels:
		var calibration: Dictionary = channels[channel]
		config.set_value(section, "%s_axis" % [channel], int(calibration["axis"]))
		config.set_value(section, "%s_sign" % [channel], int(calibration["sign"]))
		var center_key := "%s_center" % [channel]
		if calibration.has("center"):
			config.set_value(section, center_key, float(calibration["center"]))
		elif config.has_section_key(section, center_key):
			config.erase_section_key(section, center_key)
	err = config.save(input_map_path)
	if err != OK:
		Global.log_error(err, "Could not save calibration data to file.")
	return err


## Where the stick of a flight channel is, from -1 to 1: positive up (throttle, pitch) or right
## (yaw, roll). Everything that flies or shows the sticks reads them through here.
##
## A calibrated channel reads its axis straight from the controller. The centered ones are
## measured from the rest point the calibration found, each side stretched so the end of the
## stick is still 1, with CENTER_DEADBAND around it: a stick that rests a little off the middle
## (a DJI radio rests at -0.05) does not move the drone. Without a calibration it reads the
## actions as they are: the events of the project settings, or what a test presses.
func get_channel(channel: StringName) -> float:
	if not flight_channels.has(channel) or flight_device < 0:
		var actions: Array = CHANNEL_ACTIONS[channel]
		return Input.get_axis(actions[1], actions[0])
	var calibration: Dictionary = flight_channels[channel]
	var axis_sign := float(calibration["sign"])
	var value := Input.get_joy_axis(flight_device, int(calibration["axis"]) as JoyAxis)
	if not CENTERED_CHANNELS.has(channel):
		return clampf(value * axis_sign, -1.0, 1.0)
	var center := float(calibration.get("center", 0.0))
	# Godot gives exactly 0 until the controller sends a first value for the axis, and a radio
	# whose sticks rest still sends none until they move: until then the stick is at rest.
	if value == 0.0:
		value = center
	var travel := 1.0 - center if value > center else 1.0 + center
	var deflection := clampf((value - center) / travel, -1.0, 1.0) if travel > 0.0 else 0.0
	if absf(deflection) <= CENTER_DEADBAND:
		return 0.0
	return signf(deflection) * axis_sign * (absf(deflection) - CENTER_DEADBAND) \
			/ (1.0 - CENTER_DEADBAND)


func _project_events(action: StringName) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	var setting: Variant = ProjectSettings.get_setting("input/%s" % [action])
	if setting is Dictionary:
		for event: InputEvent in (setting as Dictionary).get("events", []):
			events.append(event.duplicate())
	return events


# --- Bindable actions ----------------------------------------------------------------------

func _load_action_bindings(config: ConfigFile, section: String, device: int) -> void:
	for controller_action in action_list:
		var action := controller_action.action_name
		if not config.has_section_key(section, action) or not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		controller_action.bound = true
		controller_action.type = config.get_value(section, action)
		if controller_action.type == ControllerAction.Type.BUTTON:
			controller_action.button = config.get_value(section, action + "_button", -1)
			if controller_action.button >= 0:
				var event := InputEventJoypadButton.new()
				event.device = device
				event.button_index = controller_action.button as JoyButton
				InputMap.action_add_event(action, event)
		elif controller_action.type == ControllerAction.Type.AXIS:
			# Axis bindings have no event: RadioController turns the axis into the action
			controller_action.axis = config.get_value(section, action + "_axis", -1)
			controller_action.axis_min = config.get_value(section, action + "_min", 0.0)
			controller_action.axis_max = config.get_value(section, action + "_max", 1.0)


func create_action_list() -> void:
	var actions := [["arm", "CTRL_ACTION_ARM_HOLD"],
			["toggle_arm", "CTRL_ACTION_ARM_TOGGLE"],
			["respawn", "CTRL_ACTION_RESPAWN"],
			["cycle_flight_modes", "CTRL_ACTION_CYCLE_MODES"],
			["mode_horizon", "CTRL_ACTION_MODE_HORIZON"],
			["mode_angle", "CTRL_ACTION_MODE_ANGLE"],
			["mode_speed", "CTRL_ACTION_MODE_SPEED"],
			["mode_position", "CTRL_ACTION_MODE_POSITION"],
			["mode_cine", "CTRL_ACTION_MODE_CINE"],
			["mode_turtle", "CTRL_ACTION_MODE_TURTLE"],
			["mode_launch", "CTRL_ACTION_MODE_LAUNCH"],
			["altitude_hold", "CTRL_ACTION_ALTITUDE_HOLD"]]
	for action: Array in actions:
		action_list.append(ControllerAction.new())
		action_list[-1].init(action[0], action[1])


## Forgets the bindings and calibration of the active controller and restores the
## default input map from the project settings.
func reset_controller_bindings() -> void:
	var config := ConfigFile.new()
	var err := config.load(input_map_path)
	var section := controller_section(config, active_controller_guid)
	if err == OK and config.has_section(section):
		config.erase_section(section)
		err = config.save(input_map_path)
		if err != OK:
			Global.log_error(err, "Error while resetting controller bindings.")
	InputMap.load_from_project_settings()
	flight_channels = {}
	flight_device = -1
	for action in action_list:
		action.unbind()
	restore_keyboard_shortcuts()


## Loading the bindings of a controller erases every event of the bound actions. This puts
## back the keyboard keys those actions have in the project settings, so the drone can always
## be armed, respawned, etc. from the keyboard (a radio transmitter may have no buttons).
func restore_keyboard_shortcuts() -> void:
	for controller_action in action_list:
		var action := controller_action.action_name
		var setting: Variant = ProjectSettings.get_setting("input/%s" % [action])
		if not setting is Dictionary or not InputMap.has_action(action):
			continue
		for event: InputEvent in (setting as Dictionary).get("events", []):
			if event is InputEventKey and not InputMap.action_has_event(action, event):
				InputMap.action_add_event(action, event)
