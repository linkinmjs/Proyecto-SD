extends Level
## El patio conserva el cielo elegido en Opciones. El ambiente es propio de esta escena.

@onready var _bulbs: Node3D = $LucesSalida


func _ready() -> void:
	var world := $WorldEnvironment as WorldEnvironment
	world.environment = world.environment.duplicate()
	# La misma exposición fija que en FPV. Las ventanas no cambian de brillo al entrar al túnel.
	world.camera_attributes = CameraAttributesPractical.new()
	super()
	var environment := world.environment
	environment.fog_enabled = true
	environment.fog_light_color = Color("#b69c83")
	environment.fog_light_energy = 0.38
	environment.fog_density = 0.0125
	environment.fog_sky_affect = 0.55
	environment.fog_aerial_perspective = 0.06
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 0.84
	environment.adjustment_contrast = 1.12
	environment.adjustment_brightness = 0.99
	local_rig.player.get_node("CanvasLayer/Debug").hide()
	_hint.hide()
	# Tres testigos, visibles desde la calle y al volver con una extracción parcial.
	mission.card_collected.connect(_show_progress)
	_show_progress("")


func _apply_sky() -> void:
	super()
	var environment := ($WorldEnvironment as WorldEnvironment).environment
	environment.ambient_light_energy = 0.87
	# Mantener el color de las prendas incluso bajo los toldos y las galerías.
	environment.ambient_light_sky_contribution = minf(environment.ambient_light_sky_contribution, 0.61)
	environment.background_energy_multiplier *= 0.72


func _show_progress(_id: String) -> void:
	for i in _bulbs.get_child_count():
		var bulb := _bulbs.get_child(i) as MeshInstance3D
		var paint := StandardMaterial3D.new()
		var on := i < mission.count()
		paint.albedo_color = UIPalette.ACCENT if on else Color("#343b3d")
		paint.emission_enabled = on
		paint.emission = UIPalette.ACCENT
		paint.emission_energy_multiplier = 48.0
		bulb.material_override = paint
