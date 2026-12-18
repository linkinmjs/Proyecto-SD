class_name Stone
extends RigidBody3D
## Una piedra en el aire. Al primer golpe le avisa a lo que tocó, si tiene `hit_by_stone()`: un dron
## enemigo explota, una cámara queda ciega, un StoneSwitch se acciona.

const HIT := preload("res://assets/audio/game/stone_hit.wav")
const RADIUS := 0.07
const LIFE_SECONDS := 6.0
## Más despacio que esto ya no suena al rebotar (m/s)
const QUIET_SPEED := 2.0

var _spent := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.TERRAIN | Layers.ENEMY
	mass = 0.3
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	var ball := SphereShape3D.new()
	ball.radius = RADIUS
	var shape := CollisionShape3D.new()
	shape.shape = ball
	add_child(shape)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.45, 0.44, 0.42)
	var look := SphereMesh.new()
	look.radius = RADIUS
	look.height = RADIUS * 1.6
	look.radial_segments = 7
	look.rings = 3
	look.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = look
	add_child(mesh)
	var _discard := body_entered.connect(_on_body_entered)
	_discard = get_tree().create_timer(LIFE_SECONDS, false, true).timeout.connect(queue_free)


func _on_body_entered(body: Node) -> void:
	if linear_velocity.length() > QUIET_SPEED or not _spent:
		Sfx.play_at(get_parent(), HIT, global_position, 8.0)
	if _spent:
		return
	_spent = true
	get_tree().call_group(&"sound_watch", &"hear_stone", global_position)
	if body.has_method(&"hit_by_stone"):
		body.call(&"hit_by_stone")
