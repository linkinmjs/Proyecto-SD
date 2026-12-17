class_name StoneThrower
extends RefCounted
## Tirar piedras: una por vez, y hay que esperar `STONE_COOLDOWN` para la siguiente. Se puede a pie y
## en patineta. Hasta `STONE_AIM_RANGE` pega donde se está mirando; más lejos, se queda corta.

const THROW := preload("res://assets/audio/game/stone_throw.wav")
## Dónde sale, desde la cámara (m): a un costado de la cara, para verla irse
const HAND := Vector3(0.18, -0.12, -0.45)

var cooldown := Cooldown.new()

var _player: Player


func _init(player: Player) -> void:
	_player = player


func update(delta: float) -> void:
	var _ready_now := cooldown.tick(delta)
	# Con el panel de debug abierto el clic es del panel
	if _player.action_just_pressed(&"throw") and not DebugTools.is_panel_open():
		var _stone := throw()


## Tira una piedra. Devuelve null si todavía no tiene otra.
func throw() -> Stone:
	if cooldown.is_running():
		return null
	cooldown.start(_player.STONE_COOLDOWN)
	var view := _player.camera.global_transform
	var from := view * HAND
	var stone := Stone.new()
	_player.get_parent().add_child(stone)
	# Contra una pared no puede nacer del otro lado
	if not _first_hit(view.origin, from, Layers.TERRAIN).is_empty():
		from = view.origin
	stone.global_position = from
	var target := view * Vector3(0.0, 0.0, -_player.STONE_AIM_RANGE)
	var hit := _first_hit(view.origin, target, Layers.TERRAIN | Layers.ENEMY)
	if not hit.is_empty():
		target = hit.position
	# De la velocidad del jugador suma solo la que va para ese lado: de costado la desviaría
	var speed := _player.STONE_SPEED + maxf(_player.velocity.dot(-view.basis.z), 0.0)
	stone.linear_velocity = _aim(target - from, speed) * speed
	stone.angular_velocity = Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0))
	Sfx.play(_player, THROW)
	return stone


func _first_hit(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	return _player.get_world_3d().direct_space_state.intersect_ray(query)


## Para dónde hay que tirar, a esa velocidad, para que la caída la lleve justo hasta `offset`. Si no
## llega, es a 45°.
static func _aim(offset: Vector3, speed: float) -> Vector3:
	var flat := Vector3(offset.x, 0.0, offset.z)
	var away := flat.length()
	if away < 0.5:
		return offset.normalized()
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	var square := speed * speed
	var reach := square * square - gravity * (gravity * away * away + 2.0 * offset.y * square)
	var slope := (square - sqrt(reach)) / (gravity * away) if reach >= 0.0 else 1.0
	return (flat / away + Vector3.UP * slope).normalized()
