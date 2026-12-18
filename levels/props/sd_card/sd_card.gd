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

## En cooperativo el anfitrión confirma la recogida antes de quitarla del mundo.
signal pickup_requested(by: Node3D)

var card_id := ""
## En los interiores el fondo claro pide una silueta con contactos en lugar del destello.
var high_contrast := false

var _look: Node3D = null


func _ready() -> void:
	_build()
	if Engine.is_editor_hint():
		set_process(false)
		return
	add_to_group(Mission.CARDS)


func _process(delta: float) -> void:
	_look.rotate_y(SPIN * delta)


func _on_interacted(by: Node3D) -> void:
	if pickup_requested.has_connections():
		pickup_requested.emit(by)
		return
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
	if high_contrast:
		_look.scale = Vector3.ONE * 1.75
		material.emission_enabled = false
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("#192338")
		var contacts := StandardMaterial3D.new()
		contacts.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		contacts.albedo_color = Color("#ffbe46")
		for i in 5:
			_contact(Vector3(-0.065 + i * 0.039, 0.095, 0), Vector3(0.024, 0.105, 0.035), contacts)
		_contact(Vector3(0, -0.075, 0), Vector3(0.215, 0.105, 0.035), contacts)
	if Engine.is_editor_hint():
		return
	var light := OmniLight3D.new()
	light.light_color = UIPalette.ACCENT
	light.omni_range = 3.0
	light.light_intensity_lumens = 8.0 if high_contrast else 3800.0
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


func _contact(at: Vector3, dimensions: Vector3, finish: Material) -> void:
	var box := BoxMesh.new()
	box.size = dimensions
	box.material = finish
	var mesh := MeshInstance3D.new()
	mesh.layers = FieldCamera.MARKS
	mesh.mesh = box
	mesh.position = at
	_look.add_child(mesh)
