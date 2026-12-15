extends RigidBody3D

@onready var pickup_area: Area3D = $Area3D

@export var auto_return_timeout: float = 20.0
@export var blink_start: float = 5.0

var player_owner: Player = null
var _outline_material: ShaderMaterial
var _elapsed: float = 0.0

func _ready() -> void:
	add_to_group("world_board")
	# Conectar las señales del área
	if pickup_area:
		pickup_area.body_entered.connect(_on_body_entered)
		pickup_area.body_exited.connect(_on_body_exited)

	# Outline en todos los meshes
	var shader := load("res://assets/shaders/outline.gdshader") as Shader
	if shader:
		_outline_material = ShaderMaterial.new()
		_outline_material.shader = shader
		_apply_outline_to_meshes(self)

func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		player_owner = body
		# acá podrías mostrar una interfaz "E para agarrar patineta"

func _on_body_exited(body: Node3D) -> void:
	if body == player_owner:
		player_owner = null
		# ocultar interfaz de interacción si lo tenías

func _process(delta: float) -> void:
	if player_owner and player_owner.action_just_pressed("interact"):
		_pickup()
		return

	# Auto-retorno
	_elapsed += delta
	var time_left := auto_return_timeout - _elapsed

	# Parpadeo en los últimos segundos
	if time_left <= blink_start:
		var blink := fmod(time_left, 0.6) < 0.3
		_set_outline_visible(blink)

	# Timeout: devolver al player y desaparecer
	if _elapsed >= auto_return_timeout:
		_auto_return()

func _pickup() -> void:
	if player_owner and player_owner.has_method("obtain_world_board"):
		player_owner.obtain_world_board()
	queue_free()


func _auto_return() -> void:
	# Buscar al player en la escena
	var player := _find_player()
	if player and player.has_method("obtain_world_board"):
		player.obtain_world_board()
	queue_free()


func _find_player() -> Player:
	# Si el player está cerca, ya lo tenemos
	if player_owner:
		return player_owner
	# Si no, buscar en el árbol
	var nodes := get_tree().get_nodes_in_group("player")
	if not nodes.is_empty() and nodes[0] is Player:
		return nodes[0] as Player
	# Fallback: recorrer por clase
	for node in get_tree().current_scene.find_children("*", "Player", true, false):
		if node is Player:
			return node as Player
	return null


func _set_outline_visible(vis: bool) -> void:
	if _outline_material:
		_outline_material.set_shader_parameter("outline_color",
			Color(1.0, 0.85, 0.0, 1.0) if vis else Color(1.0, 0.85, 0.0, 0.0))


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
