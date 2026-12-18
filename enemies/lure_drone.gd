@tool
class_name LureDrone
extends EnemyDrone
## El dron bebé: está tirado en el piso y repite la grabación del llanto de un bebé. Explota si un
## jugador se acerca demasiado.
##
## Se lo descubre de lejos (el llanto se repite siempre igual y suena a parlante) o mandando el dron
## a mirar, y se lo detona con una piedra.

const CRY := preload("res://assets/audio/enemies/baby_cry.wav")

@export_group("Señuelo")
## El audio debe estar en bucle. Vacío para una trampa silenciosa.
@export var recording: AudioStream = CRY
@export_range(-40.0, 6.0, 1.0, "suffix:dB") var volume_db := 0.0
@export var blanket_color := Color(0.55, 0.5, 0.45):
	set(value):
		blanket_color = value
		if _cloth:
			_cloth.albedo_color = value
var _cloth: StandardMaterial3D

## Hasta dónde se oye fuerte el llanto
@export_range(1.0, 40.0, 0.5, "suffix:m") var cry_reach := 7.0


func _ready() -> void:
	super()
	_build_blanket()
	set_light(false)
	if not Engine.is_editor_hint() and recording:
		_add_loop(recording, cry_reach, volume_db)


func _physics_process(delta: float) -> void:
	super(delta)
	if _gone or is_fuse_lit():
		return
	for player in Sight.players(get_tree()):
		# Del otro lado de una pared no lo siente
		if player.global_position.distance_to(global_position) <= trigger_distance \
				and Sight.visible_point(get_world_3d(), global_position, player).is_finite():
			light_fuse()
			return


## Envuelto en una manta: de lejos no se ve qué es.
func _build_blanket() -> void:
	_cloth = StandardMaterial3D.new()
	_cloth.albedo_color = blanket_color
	var bundle := CapsuleMesh.new()
	bundle.radius = 0.2
	bundle.height = 0.62
	var mesh := _add_mesh(bundle, _cloth, Vector3(0.0, 0.02, 0.0))
	mesh.rotation = Vector3(PI / 2.0, 0.0, 0.0)
