@tool
class_name EnemyDrone
extends CharacterBody3D
## Lo común a los drones enemigos: cómo se ven, la mecha y la explosión.
##
## No se los derriba: se los hace explotar lejos. Los detona una piedra (`hit_by_stone`), otra
## explosión, o el dron de un jugador que los toque (que se pierde, salvo en medio de un flip).
##
## Las capas y el modo de movimiento van en la escena de cada uno: puestos desde acá, cada nivel los
## guardaría de nuevo.

signal exploded
signal triggered

const HUM := preload("res://assets/audio/enemies/drone_loop.wav")
const FUSE_BEEP := preload("res://assets/audio/enemies/fuse_beep.wav")
const BODY_RADIUS := 0.3
## A esta distancia, el dron de un jugador lo toca (m)
const TOUCH_DISTANCE := 0.75
## Lo que tarda en explotar cuando lo alcanza otra explosión
const CHAIN_SECONDS := 0.12
const FUSE_BEEP_EVERY := 0.09
const LIGHT_ENERGY := 4.0

@export_group("Detonación")
@export var reacts_to_drone := true
@export var chain_reaction := true

## A esta distancia de un jugador enciende la mecha
@export_range(0.5, 15.0, 0.1, "suffix:m") var trigger_distance := 1.8:
	set(value):
		trigger_distance = value
		update_gizmos()
## De la mecha a la explosión
@export_range(0.0, 3.0, 0.05, "suffix:s") var fuse_seconds := 0.35
@export_range(0.5, 20.0, 0.1, "suffix:m") var blast_radius := 3.5:
	set(value):
		blast_radius = value
		update_gizmos()

## Cuánto le queda a la mecha. INF: apagada.
var fuse_left := INF

var _gone := false
var _beep_in := 0.0
var _light: StandardMaterial3D = null


func _ready() -> void:
	_build_body()
	set_physics_process(not Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		add_to_group(Blast.TARGETS)


func _physics_process(delta: float) -> void:
	if reacts_to_drone:
		for drone in Sight.drones(get_tree()):
			if drone.global_position.distance_to(global_position) < TOUCH_DISTANCE \
					and Sight.clear(get_world_3d(), global_position, drone.global_position):
				explode()
				return
	if not is_fuse_lit():
		return
	fuse_left -= delta
	_beep_in -= delta
	if _beep_in <= 0.0:
		_beep_in = FUSE_BEEP_EVERY
		Sfx.play_at(get_parent(), FUSE_BEEP, global_position, 12.0)
		set_light(_light.emission_energy_multiplier <= 0.0)
	if fuse_left <= 0.0:
		explode()


func is_fuse_lit() -> bool:
	return is_finite(fuse_left)


func light_fuse(seconds := fuse_seconds) -> void:
	var was_lit := is_fuse_lit()
	fuse_left = minf(fuse_left, seconds)
	if not was_lit:
		triggered.emit()


func explode() -> void:
	if _gone:
		return
	_gone = true
	remove_from_group(Blast.TARGETS)
	Blast.explode(get_parent(), global_position, blast_radius)
	exploded.emit()
	queue_free()


## Lo llama la piedra que lo golpea (ver Stone).
func hit_by_stone() -> void:
	explode()


func on_blast(_blast: Blast) -> void:
	if chain_reaction:
		light_fuse(CHAIN_SECONDS)


func get_sight_points() -> Array[Vector3]:
	return [global_position]


## Lo que ocupa, para el panel de piezas del editor.
func piece_bounds() -> AABB:
	return AABB(Vector3(-BODY_RADIUS, -BODY_RADIUS, -BODY_RADIUS), Vector3.ONE * BODY_RADIUS * 2.0)


## La luz roja de abajo.
func set_light(on: bool) -> void:
	_light.emission_energy_multiplier = LIGHT_ENERGY if on else 0.0


# --- Armado ------------------------------------------------------------------------------------

## Un cuerpo oscuro con cuatro hélices. Es provisorio.
func _build_body() -> void:
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = BODY_RADIUS
	shape.shape = ball
	add_child(shape, false, Node.INTERNAL_MODE_BACK)

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.09, 0.1)
	var blur := StandardMaterial3D.new()
	blur.albedo_color = Color(0.3, 0.3, 0.32, 0.35)
	blur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_light = StandardMaterial3D.new()
	_light.albedo_color = Color(0.4, 0.02, 0.02)
	_light.emission = Color(1.0, 0.1, 0.05)
	_light.emission_energy_multiplier = LIGHT_ENERGY
	_light.emission_enabled = true

	var hull := BoxMesh.new()
	hull.size = Vector3(0.24, 0.1, 0.34)
	_add_mesh(hull, dark, Vector3.ZERO)
	var arm := BoxMesh.new()
	arm.size = Vector3(0.62, 0.025, 0.04)
	_add_mesh(arm, dark, Vector3.ZERO, deg_to_rad(45.0))
	_add_mesh(arm, dark, Vector3.ZERO, deg_to_rad(-45.0))
	var rotor := CylinderMesh.new()
	rotor.top_radius = 0.13
	rotor.bottom_radius = 0.13
	rotor.height = 0.01
	for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		_add_mesh(rotor, blur, Vector3(corner.x * 0.21, 0.04, corner.y * 0.21))
	var bulb := SphereMesh.new()
	bulb.radius = 0.04
	bulb.height = 0.08
	_add_mesh(bulb, _light, Vector3(0.0, -0.07, 0.0))


func _add_mesh(mesh: Mesh, material: Material, at: Vector3, yaw := 0.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.rotation.y = yaw
	add_child(instance, false, Node.INTERNAL_MODE_BACK)
	return instance


## Un sonido que sigue al dron mientras existe.
func _add_loop(stream: AudioStream, reach: float, volume_db := 0.0) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.unit_size = reach
	player.volume_db = volume_db
	add_child(player, false, Node.INTERNAL_MODE_BACK)
	player.play()
	return player
