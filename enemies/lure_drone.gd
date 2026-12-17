@tool
class_name LureDrone
extends EnemyDrone
## El dron bebé: está tirado en el piso y repite la grabación del llanto de un bebé. Explota si un
## jugador se acerca demasiado.
##
## Se lo descubre de lejos (el llanto se repite siempre igual y suena a parlante) o mandando el dron
## a mirar, y se lo detona con una piedra.

const CRY := preload("res://assets/audio/enemies/baby_cry.wav")

## Hasta dónde se oye fuerte el llanto
@export_range(1.0, 40.0, 0.5, "suffix:m") var cry_reach := 7.0


func _ready() -> void:
	super()
	_build_blanket()
	set_light(false)
	if not Engine.is_editor_hint():
		_add_loop(CRY, cry_reach)


func _physics_process(delta: float) -> void:
	super(delta)
	if _gone or is_fuse_lit():
		return
	for player in Sight.players(get_tree()):
		# Del otro lado de una pared no lo siente
		var point := Sight.visible_point(get_world_3d(), global_position, player)
		if point.is_finite() and player.global_position.distance_to(global_position) <= trigger_distance:
			light_fuse()
			return


## Envuelto en una manta: de lejos no se ve qué es.
func _build_blanket() -> void:
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.55, 0.5, 0.45)
	var bundle := CapsuleMesh.new()
	bundle.radius = 0.2
	bundle.height = 0.62
	var mesh := _add_mesh(bundle, cloth, Vector3(0.0, 0.02, 0.0))
	mesh.rotation = Vector3(PI / 2.0, 0.0, 0.0)
