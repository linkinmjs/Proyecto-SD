class_name BlockSentry
extends StaticBody3D
## Guardián de la galería. Su campo devuelve al piloto al inicio, una
## piedra lo desactiva para todo el equipo.

signal struck
const REACH := 3.2


func _ready() -> void:
	collision_layer = Layers.ENEMY
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.92
	shape.shape = ball
	add_child(shape)
	var face := Sprite3D.new()
	face.texture = Creature.frame(Vector3i(2, 2, 0), false, 0, true)
	face.pixel_size = 0.096
	face.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	face.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	add_child(face)
	var hover := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	hover.tween_property(face, "position:y", 0.16, 0.7)
	hover.tween_property(face, "position:y", -0.16, 0.7)


func hit_by_stone() -> void:
	if visible:
		struck.emit()
