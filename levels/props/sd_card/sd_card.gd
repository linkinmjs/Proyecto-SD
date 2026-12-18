@tool
class_name SdCard
extends Node3D
## Una memoria SD tirada en el nivel. La agarra un jugador con `interact`, nunca el dron.
##
## Las del nivel las cuenta Mission, que les pone `card_id`; la que aparece al revisar un SearchSpot
## lleva el de ese lugar.

const PICKUP := preload("res://assets/audio/game/sd_pickup.wav")
## Bastante más grande que una de verdad: hay que verla de lejos
const SIZE := Vector3(0.26, 0.34, 0.03)
const REACH := 0.4
const SPIN := 1.2

var card_id := ""

var _look: Node3D = null


func _ready() -> void:
	_build()
	if Engine.is_editor_hint():
		set_process(false)
		return
	add_to_group(Mission.CARDS)


func _process(delta: float) -> void:
	_look.rotate_y(SPIN * delta)


func _on_interacted(_by: Node3D) -> void:
	Sfx.play(get_parent(), PICKUP)
	var mission := Mission.of(self)
	if mission:
		mission.collect(card_id)
	queue_free()


## Lo que ocupa, para el panel de piezas del editor.
func piece_bounds() -> AABB:
	return AABB(Vector3(-SIZE.x * 0.5, 0.0, -SIZE.x * 0.5), Vector3(SIZE.x, 0.9, SIZE.x))


func _build() -> void:
	_look = Node3D.new()
	_look.position.y = 0.6
	add_child(_look, false, Node.INTERNAL_MODE_BACK)
	# El cuerpo con la esquina cortada, como la tarjeta de los menús
	var outline := PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5),
			Vector2(-0.2, 0.5), Vector2(-0.5, 0.25)])
	var body := CSGPolygon3D.new()
	for i in outline.size():
		outline[i] *= Vector2(SIZE.x, SIZE.y)
	body.layers = FieldCamera.MARKS
	body.polygon = outline
	body.depth = SIZE.z
	body.position.z = SIZE.z * 0.5
	var material := StandardMaterial3D.new()
	material.albedo_color = UIPalette.ACCENT
	material.emission_enabled = true
	material.emission = UIPalette.ACCENT
	material.emission_energy_multiplier = 65.0
	body.material = material
	_look.add_child(body)
	if Engine.is_editor_hint():
		return
	var light := OmniLight3D.new()
	light.light_color = UIPalette.ACCENT
	light.omni_range = 3.0
	light.light_intensity_lumens = 3800.0
	light.light_energy = 6.0
	_look.add_child(light)

	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = REACH
	shape.shape = ball
	var interactable := Interactable.new()
	interactable.name = "Interactable"
	interactable.prompt_key = &"PROMPT_SD_PICK_UP"
	interactable.position.y = 0.6
	interactable.add_child(shape)
	interactable.interacted.connect(_on_interacted)
	add_child(interactable)
