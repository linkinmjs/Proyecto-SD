class_name WorldBoard
extends RigidBody3D
## La patineta suelta en el mundo después de una caída.
##
## Pertenece al jugador que la perdió (`board_owner`): solo él la puede levantar con
## `interact`, y si no va a buscarla vuelve sola a los `auto_return_timeout` segundos
## (parpadea en los últimos `blink_start`).

const OUTLINE_SHADER := preload("res://assets/shaders/outline.gdshader")
const OUTLINE_COLOR := Color(1.0, 0.85, 0.0)

@export var auto_return_timeout: float = 20.0
@export var blink_start: float = 5.0

## Lo asigna el jugador al soltarla (Player.spawn_world_board)
var board_owner: Player = null

var _outline_material: ShaderMaterial
var _elapsed: float = 0.0

@onready var interactable: Interactable = $Interactable


func _ready() -> void:
	add_to_group("world_board")
	interactable.filter = func(by: Node3D) -> bool: return by == board_owner
	interactable.interacted.connect(_on_interacted)

	_outline_material = ShaderMaterial.new()
	_outline_material.shader = OUTLINE_SHADER
	_apply_outline_to_meshes(self)


func _process(delta: float) -> void:
	_elapsed += delta
	var time_left := auto_return_timeout - _elapsed
	if time_left <= blink_start:
		_set_outline_visible(fmod(time_left, 0.6) < 0.3)
	if time_left <= 0.0:
		_return_to_owner()


func _on_interacted(_by: Node3D) -> void:
	_return_to_owner()


func _return_to_owner() -> void:
	if is_instance_valid(board_owner):
		# El jugador la recupera y descarta este nodo
		board_owner.obtain_world_board()
	else:
		queue_free()


func _set_outline_visible(vis: bool) -> void:
	_outline_material.set_shader_parameter("outline_color", Color(OUTLINE_COLOR, 1.0 if vis else 0.0))


func _apply_outline_to_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var surface_count := mi.mesh.get_surface_count() if mi.mesh else 0
		for i in surface_count:
			var mat := mi.get_active_material(i)
			if mat:
				# Duplicar para no afectar el material del skate del jugador
				var unique_mat := mat.duplicate() as Material
				unique_mat.next_pass = _outline_material
				mi.set_surface_override_material(i, unique_mat)
	for child in node.get_children():
		_apply_outline_to_meshes(child)
