@tool
extends Node3D
## Civil adulto caído. Pieza ambiental sin objetivo, colisión ni máscara de interacción.
## La misma figura sirve de representación para SearchSpot cuando tiene una memoria.

const Geometry := preload("res://levels/urban/urban_geometry.gd")
const MASK := preload("res://levels/props/civilian/face_mask.gdshader")
const ASH_SOLE := Color("#4c453d")
const BOOT := Color("#322f2c")
const HAND := Color("#a17a63")
const LINEN := Color("#ac9f87")

@export_enum("Brazo extendido", "De costado", "Brazos bajos") var pose := 0:
	set(value):
		pose = value
		_refresh()
@export var coat := Color("#725648"):
	set(value):
		coat = value
		_refresh()
@export var trousers := Color("#41464b"):
	set(value):
		trousers = value
		_refresh()

var _body: MeshInstance3D


func piece_bounds() -> AABB:
	return AABB(Vector3(-0.52, 0, -0.97), Vector3(1.04, 0.36, 1.94))


func _ready() -> void:
	_body = MeshInstance3D.new()
	add_child(_body, false, Node.INTERNAL_MODE_BACK)
	var head := MeshInstance3D.new()
	head.name = "Mosaico"
	var shape := SphereMesh.new()
	shape.radius = 0.126
	shape.height = 0.28
	shape.radial_segments = 12
	shape.rings = 7
	head.mesh = shape
	var mask := ShaderMaterial.new()
	mask.shader = MASK
	head.material_override = mask
	head.position = Vector3(-0.024, 0.143, -0.745)
	head.rotation.x = PI * 0.5
	add_child(head, false, Node.INTERNAL_MODE_BACK)
	_refresh()


func _refresh() -> void:
	if not is_instance_valid(_body):
		return
	var g := Geometry.new()
	var chest := Vector3(0.0, 0.153, -0.48)
	var waist := Vector3(0.0, 0.105, -0.012)
	var side := pose == 1
	g.tube(chest + Vector3.FORWARD * 0.15, chest, Vector2(0.073, 0.076), HAND)
	g.tube(chest + Vector3.FORWARD * 0.09, chest, Vector2(0.118, 0.119), LINEN, 1.6)
	g.tube(chest, waist, Vector2(0.18 if side else 0.224, 0.142), coat, 0.78)
	g.tube(waist - Vector3.BACK * 0.07, waist + Vector3.BACK * 0.10, Vector2(0.178, 0.106), coat.darkened(0.14))
	g.box(Vector3(0, 0.239, -0.279), Vector3(0.026, 0.022, 0.42), coat.darkened(0.28),
			Geometry.MASONRY, Basis(Vector3.RIGHT, 0.19))
	for hand: float in [-1.0, 1.0]:
		var shoulder := chest + Vector3(hand * 0.15, 0, 0.04)
		var elbow := Vector3(hand * 0.315, 0.08, -0.22)
		var wrist := Vector3(hand * 0.26, 0.058, 0.027)
		if pose == 0 and hand < 0:
			elbow = Vector3(-0.36, 0.08, -0.55)
			wrist = Vector3(-0.44, 0.06, -0.78)
		if side and hand > 0:
			elbow = Vector3(0.23, 0.17, -0.19)
			wrist = Vector3(0.02, 0.285, -0.27)
		g.tube(shoulder, elbow, Vector2(0.093, 0.09), coat, 0.77)
		g.tube(elbow, wrist, Vector2(0.075, 0.072), coat, 0.74)
		g.tube(wrist, wrist + (wrist - elbow).normalized() * 0.115, Vector2(0.048, 0.034), HAND, 0.85)
		var hip := waist + Vector3(hand * 0.079, 0.002, 0.041)
		var knee := Vector3(hand * 0.106, 0.089, 0.436)
		var ankle := Vector3(hand * 0.151, 0.075, 0.82)
		if side or (pose == 0 and hand > 0):
			knee.x += 0.19 * (1.0 if not side else -1.0)
			knee.z -= 0.07
			ankle.z -= 0.12
			ankle.x += 0.09 if not side else 0.0
		g.tube(hip, knee, Vector2(0.105, 0.116), trousers, 0.78)
		g.tube(knee, ankle, Vector2(0.086, 0.087), trousers.darkened(0.12), 0.72)
		var foot := ankle + Vector3(hand * 0.056, 0.062, 0.042)
		var turn := Basis(Vector3.FORWARD, hand * 0.63)
		g.box(foot, Vector3(0.113, 0.231, 0.145), BOOT, Geometry.MASONRY, turn)
		g.box(foot + Vector3.BACK * 0.076, Vector3(0.116, 0.238, 0.026), ASH_SOLE, Geometry.MASONRY, turn)
	_body.mesh = g.mesh()
