@tool
extends StaticBody3D
## Objetos de cada dirección. Las piezas pequeñas comparten malla y no atrapan ruedas.
const Geo := preload("res://levels/urban/urban_geometry.gd")
const WOOD := Color("#775342")
const PALE := Color("#dfcbac")
const TEAL := Color("#366766")
const STEEL := Color("#333c40")
const RUST := Color("#994937")
const DUST := Color("#af9d88")
const TAPE := Color("#f8b35b")
const INK := Color("#303439")
@export_enum("Casa", "Parada", "Escuela") var place := 0
var g: Geo


func _ready() -> void:
	collision_layer = Layers.TERRAIN
	collision_mask = 0
	g = Geo.new(self)
	match place:
		0: _home()
		1: _bus()
		2: _school()
	g.build()
	g = null


func _case(at: Vector3, color: Color, yaw: float) -> void:
	var rot := Basis(Vector3.UP, yaw)
	g.solid(at + Vector3.UP * 0.26, Vector3(0.72, 0.52, 0.32), color, Geo.MASONRY, rot)
	for side: float in [-1, 1]:
		g.box(at + rot * Vector3(side * 0.22, 0.26, 0), Vector3(0.052, 0.54, 0.335), WOOD, Geo.MASONRY, rot)
		g.box(at + rot * Vector3(side * 0.09, 0.56, 0), Vector3(0.03, 0.09, 0.03), STEEL, Geo.METAL, rot)
	g.box(at + rot * Vector3(0, 0.6, 0), Vector3(0.21, 0.03, 0.035), STEEL, Geo.METAL, rot)
	g.box(at + rot * Vector3(0.15, 0.38, 0.166), Vector3(0.17, 0.1, 0.015), PALE, Geo.MASONRY, rot)


func _plaque(at: Vector3, title: String) -> void:
	g.box(at, Vector3(3.5, 0.71, 0.12), TEAL, Geo.METAL)
	g.box(at + Vector3(0, -0.345, 0.061), Vector3(3.5, 0.03, 0.02), PALE)
	var label := Label3D.new()
	label.position = at + Vector3.BACK * 0.075
	label.font = preload(UIPalette.FONT_TITLE)
	label.font_size = 62
	label.pixel_size = 0.006
	label.text = title
	label.modulate = PALE
	label.outline_size = 1
	add_child(label, false, Node.INTERNAL_MODE_BACK)


func _home() -> void:
	# Persiana detenida a media altura y aberturas de la casa del fondo.
	g.solid(Vector3(0, 3.38, -11), Vector3(12.2, 3.84, 0.32), STEEL, Geo.METAL)
	for i in 24:
		g.box(Vector3(0, 1.53 + 0.15 * i, -11), Vector3(12.1, 0.106, 0.39), TEAL, Geo.METAL)
	g.box(Vector3(0, 1.53, -11), Vector3(12.2, 0.095, 0.41), TAPE)
	_plaque(Vector3(0, 3.05, -10.73), "DOOR_NUMBER")
	_case(Vector3(-2.2, 0, -4.8), TEAL, -0.45)
	_case(Vector3(-2.96, 0, -4.7), WOOD, 0.22)
	for z: float in [-5.4, -18, -23]:
		for j in 12:
			var a := Vector3(j - 6, 5.25 - sin(PI * j / 12.0) * 1.25, z)
			var b := Vector3(j - 5, 5.25 - sin(PI * (j + 1) / 12.0) * 1.25, z)
			g.tube(a, b, Vector2.ONE * 0.014, STEEL)
			if (j + int(z)) % 3 == 0:
				g.box((a + b) * 0.5 - Vector3.UP * 0.47, Vector3(0.83, 0.95, 0.036),
						[PALE, TEAL, RUST][j % 3], Geo.MASONRY, Basis(Vector3.BACK, atan(b.y - a.y)))
	# Una mesa puesta para tres. Quedó una silla en el suelo.
	var table := Vector3(-3.5, 0, -16.5)
	g.solid(table + Vector3.UP * 0.8, Vector3(1.6, 0.095, 1.1), WOOD)
	for x: float in [-0.68, 0.68]:
		for z: float in [-0.43, 0.43]:
			g.box(table + Vector3(x, 0.38, z), Vector3(0.085, 0.76, 0.085), WOOD)
	for spot: Vector3 in [Vector3(-0.5, 0.85, 0.12), Vector3(0.05, 0.85, -0.27), Vector3(0.5, 0.85, 0.12)]:
		g.tube(table + spot, table + spot + Vector3.UP * 0.034, Vector2.ONE * 0.16, PALE, 1.1, 16)
	# Junto a la silla quedaron dos llaves con una etiqueta del patio.
	var key := table + Vector3(0.08, 0.86, 0.36)
	g.box(key, Vector3(0.18, 0.02, 0.09), TAPE)
	for side: float in [-1, 1]:
		var turn := Basis(Vector3.UP, side * 0.24)
		g.box(key + turn * Vector3(0.16, 0, 0), Vector3(0.16, 0.014, 0.03), PALE, Geo.METAL, turn)
		g.box(key + turn * Vector3(0.22, 0, 0.02), Vector3(0.035, 0.014, 0.05), PALE, Geo.METAL, turn)
	g.box(table + Vector3(0, 0.28, 1.18), Vector3(0.54, 0.52, 0.06), TEAL)
	g.box(table + Vector3(0, 0.05, 1.61), Vector3(0.54, 0.06, 0.92), TEAL)
	for side: float in [-1, 1]:
		for y: float in [0.07, 0.48]:
			g.box(table + Vector3(0.22 * side, y, 0.96), Vector3(0.056, 0.055, 0.48), WOOD)


func _bus() -> void:
	_plaque(Vector3(0, 4.35, -48.28), "BUS_SIGN")
	var bags := [Vector2(4.6, -5.2), Vector2(5.14, -5.86), Vector2(5.68, -4.95),
			Vector2(-6, -12), Vector2(-5.85, -13.1), Vector2(6.48, -16.4), Vector2(5.78, -16.95)]
	for i in bags.size():
		_case(Vector3(bags[i].x, 0, bags[i].y), [TEAL, WOOD, RUST][i % 3], sin(i * 3.4))
	_case(Vector3(-1.85, 2, -47.05), RUST, 0.18)
	_case(Vector3(1.75, 2, -47.1), TEAL, -0.2)
	for i in 8:
		var z := -19.0 - i * 1.16
		g.box(Vector3(0, 2.015, z), Vector3(0.11, 0.015, 0.6), PALE)
		g.solid(Vector3(-2.1, 2.22, z), Vector3(0.08, 0.44, 0.08), STEEL, Geo.METAL)
	g.solid(Vector3(-2.1, 2.46, -23.1), Vector3(0.1, 0.07, 8.5), TAPE, Geo.METAL)
	g.rail(Vector3(-2.1, 2.5, -18.85), Vector3(-2.1, 2.5, -27.35))
	for at: float in [-28.82, -35.18]:
		g.box(Vector3(0, 2.015, at), Vector3(5.5, 0.019, 0.16), TAPE)


func _school() -> void:
	_plaque(Vector3(0, 4.8, -31.3), "SCHOOL_SIGN")
	for i in 6:
		# Cuadernos, hojas y pupitres fuera del edificio.
		var p := Vector3(-12.8 + sin(i * 5.0), 0, -3.8 * i)
		g.solid(p + Vector3.UP * 0.68, Vector3(1.3, 0.09, 0.64), WOOD)
		for x: float in [-0.5, 0.5]:
			g.box(p + Vector3(x, 0.33, 0), Vector3(0.1, 0.64, 0.47), TEAL)
		g.box(p + Vector3(0.25, 0.753, 0), Vector3(0.31, 0.045, 0.41), RUST, Geo.MASONRY, Basis(Vector3.UP, i))
		for j in 4:
			g.box(p + Vector3(j * 0.88, 0.01, cos(i + j)), Vector3(0.21, 0.009, 0.3), PALE,
					Geo.MASONRY, Basis(Vector3.UP, i + j))
