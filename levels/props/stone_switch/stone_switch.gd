@tool
class_name StoneSwitch
extends StaticBody3D
## Un blanco que se acciona de una pedrada. Al accionarse llama a `activate()` de todo lo que esté
## en `opens` (una Gate, por ejemplo) y emite `activated`.

signal activated

const IDLE_COLOR := Color(0.85, 0.75, 0.3)
const DONE_COLOR := Color(0.35, 0.75, 0.4)
const RADIUS := 0.4

## Lo que se abre
@export var opens: Array[Node3D] = []

var done := false

var _material: StandardMaterial3D = null


func _ready() -> void:
	_material = StandardMaterial3D.new()
	_material.albedo_color = IDLE_COLOR
	# Un disco que mira al frente (+Z)
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS
	disc.bottom_radius = RADIUS
	disc.height = 0.12
	disc.material = _material
	var mesh := MeshInstance3D.new()
	mesh.mesh = disc
	mesh.rotation.x = PI / 2.0
	add_child(mesh, false, Node.INTERNAL_MODE_BACK)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(RADIUS * 2.0, RADIUS * 2.0, 0.12)
	shape.shape = box
	add_child(shape, false, Node.INTERNAL_MODE_BACK)


## Lo llama la piedra que lo golpea (ver Stone).
func hit_by_stone() -> void:
	if done:
		return
	done = true
	_material.albedo_color = DONE_COLOR
	for node in opens:
		if is_instance_valid(node) and node.has_method(&"activate"):
			node.call(&"activate")
	activated.emit()


## Lo que ocupa, para el panel de piezas del editor.
func piece_bounds() -> AABB:
	return AABB(Vector3(-RADIUS, -RADIUS, -0.06), Vector3(RADIUS * 2.0, RADIUS * 2.0, 0.12))
