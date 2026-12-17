class_name Blast
extends Node3D
## Una explosión: alcanza a todo lo que está cerca y no tiene una pared de por medio, y después se
## borra sola.
##
## Lo que se puede alcanzar está en el grupo TARGETS y tiene `on_blast(blast)` y
## `get_sight_points()`. Cada uno decide qué le hace: el jugador muere, su dron se rompe (salvo en
## medio de un flip), otro dron enemigo explota también.

const TARGETS := &"blast_target"
const SOUND := preload("res://assets/audio/enemies/explosion.wav")
const SHOW_SECONDS := 0.45
const COLOR := Color(1.0, 0.62, 0.25)

var radius := 3.5


static func explode(parent: Node, at: Vector3, p_radius: float) -> Blast:
	var blast := Blast.new()
	blast.radius = p_radius
	parent.add_child(blast)
	blast.global_position = at
	blast._reach_targets()
	blast._show()
	return blast


func _reach_targets() -> void:
	for node in get_tree().get_nodes_in_group(TARGETS):
		var target := node as Node3D
		if target == null or not target.is_inside_tree():
			continue
		var point := Sight.visible_point(get_world_3d(), global_position, target)
		if point.is_finite() and point.distance_to(global_position) <= radius:
			target.call(&"on_blast", self)


func _show() -> void:
	Sfx.play_at(get_parent(), SOUND, global_position, 30.0, 4.0)
	var ball := SphereMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = COLOR
	ball.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = ball
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.scale = Vector3.ONE * 0.2
	add_child(mesh)
	var light := OmniLight3D.new()
	light.light_color = COLOR
	light.light_energy = 8.0
	light.omni_range = radius * 3.0
	add_child(light)
	# La bola crece hasta donde de verdad alcanza: así se aprende cuánto hay que alejarse
	var tween := create_tween().set_parallel()
	tween.tween_property(mesh, ^"scale", Vector3.ONE * radius * 2.0, SHOW_SECONDS) \
			.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, ^"albedo_color:a", 0.0, SHOW_SECONDS).set_ease(Tween.EASE_IN)
	tween.tween_property(light, ^"light_energy", 0.0, SHOW_SECONDS)
	tween.chain().tween_callback(queue_free)
