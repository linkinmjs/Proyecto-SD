@tool
class_name BlockKit
extends Node3D
## Piezas compartidas por la sala y los dos extremos idénticos del pasillo.
## Las texturas se repiten en metros para no estirar el píxel al alargar una pieza.

const TILE := preload("res://assets/kenney/liminal/pool_tiles.png")
const RIM := preload("res://assets/kenney/liminal/pool_side.png")
const POOL := preload("res://assets/kenney/liminal/pool_wall.png")
const TRACK := preload("res://assets/kenney/liminal/pool_tiles_line.png")
const WATER := preload("res://assets/kenney/liminal/pool_water_tiles.png")
const BLUE := preload("res://assets/kenney/liminal/wall_blue_stripes_panel.png")
const YELLOW := preload("res://assets/kenney/liminal/wall_yellow_pattern_panel.png")
const CONCRETE := preload("res://assets/kenney/liminal/wall_concrete.png")
const CARPET := preload("res://assets/kenney/liminal/carpet_red_detail.png")
const METAL := preload("res://assets/kenney/liminal/metal_structure_bolts.png")
const DOOR := preload("res://assets/kenney/liminal/door_elevator.png")
const TAPE := preload("res://assets/kenney/liminal/door_elevator_tape.png")
const CEILING := preload("res://assets/kenney/liminal/ceiling_large.png")
const LIGHT := preload("res://assets/kenney/liminal/ceiling_large_light_on.png")
const STONE := preload("res://assets/kenney/fantasy/wall_brick_stone_center.png")
const SAND := preload("res://assets/kenney/fantasy/wall_brick_sand_center.png")
const BANNER := preload("res://assets/kenney/fantasy/wall_brick_stone_center_banner.png")
const WINDOW := preload("res://assets/kenney/fantasy/window_tall_rounded_lit.png")
const WOOD := preload("res://assets/kenney/fantasy/floor_wood_planks_wide.png")
const BLOCK := preload("res://assets/kenney/fantasy/timber_square_planks_cross.png")
const TILES := preload("res://assets/kenney/fantasy/floor_tiles_blue_large.png")
const FLOOR := preload("res://assets/kenney/fantasy/floor_stone.png")
const PATTERN := preload("res://assets/kenney/fantasy/floor_stone_pattern.png")
const GATE := preload("res://assets/kenney/fantasy/door_metal_gate.png")
const SLIME := preload("res://assets/kenney/fantasy/floor_ground_water_green.png")

const MINT := Color("#55ffe0")
const GOLD := Color("#ffbc50")
const RED := Color("#ff536b")
const INK := Color("#172339")
const WHITE := Color("#fff6d7")
const LENGTH := 48.0
const HALL := 10.0
const PORTAL := Vector3(7, 5, 0.42)
const FRAME_DEPTH := 0.5
const HALL_THICKNESS := 0.5
const HALL_OUTER_WIDTH := PORTAL.x + 2.0 * HALL_THICKNESS
const GATE_SOUND := preload("res://assets/audio/game/gate_open.wav")

var _materials := {}


func material(tile: Texture2D, repeat := 2.0, tint := Color.WHITE) -> StandardMaterial3D:
	var key := [tile, repeat, tint]
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		mat.albedo_texture = tile
		mat.albedo_color = tint
		mat.roughness = 0.91
		if tile == null or tile == LIGHT or tile == WINDOW:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if repeat > 0:
			mat.uv1_triplanar = true
			mat.uv1_scale = Vector3.ONE / repeat
		elif tile != null:
			# BoxMesh distribuye sus seis caras en una grilla de 3 × 2.
			mat.uv1_scale = Vector3(3, 2, 1)
		_materials[key] = mat
	return _materials[key]


func visual(at: Vector3, dimensions: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = dimensions
	box.material = mat
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position = at
	parent.add_child(mesh)
	return mesh


func solid(at: Vector3, dimensions: Vector3, mat: Material, parent: Node3D = self) -> StaticBody3D:
	var body := terrain_body(at, dimensions, parent)
	visual(Vector3.ZERO, dimensions, mat, body)
	return body


func terrain_body(at: Vector3, dimensions: Vector3, parent: Node3D = self) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.TERRAIN
	body.collision_mask = 0
	body.position = at
	parent.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	body.add_child(shape)
	return body


func stripe(at: Vector3, dimensions: Vector3, color: Color, parent: Node3D = self) -> MeshInstance3D:
	return visual(at, dimensions, material(null, 0, color), parent)


func sign_at(at: Vector3, title: String, color: Color, height: float, follow := false) -> Label3D:
	var label := Label3D.new()
	label.text = title
	label.position = at
	label.modulate = color
	label.outline_modulate = INK
	label.font = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	label.font_size = 96
	label.outline_size = 18
	label.pixel_size = height / 96.0
	if follow:
		label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	add_child(label)
	return label


func lamp(at: Vector3, color: Color, reach: float, lumens: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.omni_range = reach
	light.light_intensity_lumens = lumens
	add_child(light)


func ring(at: Vector3, radius: float, color: Color, horizontal := false) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.075
	torus.outer_radius = radius + 0.075
	torus.rings = 36
	torus.ring_segments = 8
	torus.material = material(null, 0, color)
	var mesh := MeshInstance3D.new()
	mesh.mesh = torus
	mesh.position = at
	if not horizontal:
		mesh.rotation.x = PI * 0.5
	add_child(mesh)
	return mesh


func shutter(z: float, tile: Texture2D) -> StaticBody3D:
	var door := solid(Vector3(0, PORTAL.y * 0.5, z), PORTAL, material(tile, 0))
	# El marco sobresale del revestimiento interior del pasillo.
	const TRIM := 0.12
	const INSET := 0.02
	var jamb_x := (PORTAL.x + TRIM) * 0.5 - INSET
	for side in [-1, 1]:
		stripe(Vector3(side * jamb_x, PORTAL.y * 0.5 - INSET, z), Vector3(TRIM, PORTAL.y, FRAME_DEPTH), MINT)
	stripe(Vector3(0, PORTAL.y - INSET + TRIM * 0.5, z), Vector3(2 * jamb_x + TRIM, TRIM, FRAME_DEPTH), MINT)
	return door


func set_open(door: StaticBody3D, opened: bool, instant := false) -> void:
	var target := 7.6 if opened else 2.5
	if instant:
		door.position.y = target
		return
	Sfx.play(self, GATE_SOUND)
	var tween := door.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(door, "position:y", target, 0.48)


## Hay una copia a cada lado de la sala. Se cambia de una a otra con las dos
## puertas cerradas y se mantiene la misma posición relativa a la entrada.
func hallway(front: float) -> void:
	var z := front + HALL / 2.0
	var slab := Vector3(HALL_OUTER_WIDTH, HALL_THICKNESS, HALL)
	solid(Vector3(0, -HALL_THICKNESS * 0.5, z), slab, material(METAL))
	solid(Vector3(0, PORTAL.y + HALL_THICKNESS * 0.5, z), slab, material(CEILING))
	var wall_x := (PORTAL.x + HALL_THICKNESS) * 0.5
	for side in [-1, 1]:
		solid(Vector3(side * wall_x, PORTAL.y * 0.5, z), Vector3(HALL_THICKNESS, PORTAL.y, HALL), material(BLUE, 5))
		stripe(Vector3(side * 3.46, 0.2, z), Vector3(0.05, 0.08, HALL), MINT)
		stripe(Vector3(side * 2, 4.99, z), Vector3(0.16, 0.04, HALL - FRAME_DEPTH), WHITE)
		for i in range(1, 5):
			var arrow := stripe(Vector3(side * 0.4, 0.015, front + i * 2), Vector3(1, 0.016, 0.13), MINT)
			arrow.rotation.y = -side * 0.55
	lamp(Vector3(0, 4, z), Color("#9ce4ff"), 8, 60)
