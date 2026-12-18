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


func _plaque(at: Vector3, title: String, scale_factor := 1.0) -> void:
	g.box(at, Vector3(3.5 * scale_factor, 0.71 * scale_factor, 0.12), TEAL, Geo.METAL)
	g.box(at + Vector3(0, -0.345 * scale_factor, 0.061), Vector3(3.5 * scale_factor, 0.03, 0.02), PALE)
	var label := Label3D.new()
	label.position = at + Vector3.BACK * 0.075
	label.font = preload(UIPalette.FONT_TITLE)
	label.font_size = 62
	label.pixel_size = 0.006 * scale_factor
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
	_plaque(Vector3(0, 4.8, -31.3), "SCHOOL_SIGN", 1.68)
	_schoolyard()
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
	_refuge()
	# Dos líneas de protección, con un paso central libre y espacio para la órbita.
	for line: Vector3 in [Vector3(-3.0, 0, -7.4), Vector3(3.1, 0, -5.8)]:
		for i in 4:
			var block := line + Vector3(i - 1.5, 0, 0)
			var h := [1.65, 2.16, 2.13, 1.47][i] as float
			g.solid(block + Vector3.UP * h * 0.5, Vector3(0.99, h, 0.4), DUST.darkened(i * 0.05))
			g.box(block + Vector3.UP * 0.38, Vector3(1, 0.22, 0.41), TEAL)
			for j in 3:
				g.tube(block + Vector3(0.28 * j - 0.27, h, 0),
						block + Vector3(0.22 * j - 0.21, h + 0.08 + 0.06 * j, 0),
						Vector2.ONE * 0.014, RUST, 1.0, 5, Geo.METAL)
	# Rayuela que desemboca en el paso de vuelta.
	for i in 6:
		var z := -3.3 - 0.67 * i
		var w := 0.64 if i % 2 == 0 else 1.28
		for d: float in [-1, 1]:
			g.box(Vector3(w * 0.5 * d, 0.009, z), Vector3(0.025, 0.005, 0.65), PALE)
			g.box(Vector3(0, 0.009, z + 0.325 * d), Vector3(w, 0.005, 0.025), PALE)
		if w > 1.0:
			g.box(Vector3(0, 0.009, z), Vector3(0.025, 0.005, 0.65), PALE)


func _refuge() -> void:
	var base := Vector3(12.95, 0, -18.6)
	# La lona cuelga de una estructura fuera de la ruta de vuelo asistida.
	for side: float in [-1, 1]:
		for end: float in [-1, 1]:
			var pole := base + Vector3(side * 1.98, 0, end * 3.85)
			g.solid(pole + Vector3.UP * 1.33, Vector3(0.075, 2.66, 0.075), STEEL, Geo.METAL)
			g.box(pole + Vector3.UP * 1.34, Vector3(0.08, 0.28, 0.08), TAPE)
		var slope := Basis(Vector3.BACK, -side * 0.27)
		g.solid(base + Vector3(side, 2.89, 0), Vector3(2.13, 0.045, 8.04), TEAL, Geo.MASONRY, slope)
		for i in 9:
			g.box(base + Vector3(side, 2.9, i - 4), Vector3(2.13, 0.047, 0.05), DUST, Geo.MASONRY, slope)
	g.box(base + Vector3(1.96, 1.58, 0), Vector3(0.04, 2.1, 7.75), DUST)
	for i in 4:
		var cot := base + Vector3(0.4, 0, -2.76 + 1.79 * i)
		var cloth: Color = [RUST, TEAL, WOOD, DUST][i]
		g.solid(cot + Vector3.UP * 0.18, Vector3(2.22, 0.36, 0.9), PALE)
		g.box(cot + Vector3(-0.32, 0.38, 0), Vector3(1.35, 0.1, 0.94), cloth)
		for j in 3:
			g.box(cot + Vector3(-0.79 + j * 0.12, 0.433, 0), Vector3(0.04, 0.008, 0.94), TAPE)
		g.box(cot + Vector3(0.79, 0.44, 0), Vector3(0.49, 0.16, 0.75), PALE.lightened(0.2))
		_case(cot + Vector3(-0.89, 0, 0.73), cloth, 0.27 * i)
	var hook := base + Vector3(-1.95, 2.55, -3.85)
	for i in 9:
		var a := hook + Vector3(0, -0.31 * sin(PI * i / 9), 7.7 * i / 9)
		var b := hook + Vector3(0, -0.31 * sin(PI * (i + 1) / 9), 7.7 * (i + 1) / 9)
		g.tube(a, b, Vector2.ONE * 0.014, STEEL)
		if i in [1, 2, 5, 7]:
			var h := 0.61 + i * 0.079
			g.box((a + b) * 0.5 - Vector3.UP * h * 0.47, Vector3(0.035, h, 0.6), PALE if i % 2 else RUST,
					Geo.MASONRY, Basis(Vector3.RIGHT, 0.09 * cos(i)))
	for i in 3:
		var can := base + Vector3(-1.62, 0, 1.93 + 0.41 * i)
		g.solid(can + Vector3.UP * 0.23, Vector3(0.27, 0.46, 0.36), DUST if i else TAPE)
		g.box(can + Vector3.UP * 0.48, Vector3(0.12, 0.07, 0.19), TEAL)
	var bulb := OmniLight3D.new()
	bulb.position = base + Vector3(0, 2.32, 0)
	bulb.light_color = Color("#ffbd75")
	bulb.light_intensity_lumens = 25000.0
	bulb.light_energy = 4.2
	g.tube(base + Vector3.UP * 3.0, bulb.position, Vector2.ONE * 0.018, INK)
	g.box(bulb.position, Vector3(0.7, 0.06, 0.13), TAPE, Geo.LIT)
	bulb.omni_range = 6.6
	add_child(bulb, false, Node.INTERNAL_MODE_BACK)


func _schoolyard() -> void:
	# Restos de una fiesta en el patio. Dos hilos, uno cortado en la mitad.
	for row in 2:
		var z := -26.75 - row * 3.52
		for i in 30:
			if row == 1 and i > 12 and i < 24:
				continue
			var t := i / 30.0
			var a := Vector3(-15.45 + 30.9 * t, 8.0 - 1.96 * sin(PI * t), z)
			var b := Vector3(a.x + 1.03, 8.0 - 1.96 * sin(PI * (t + 1.0 / 30)), z)
			if row == 1 and i < 13:
				a.y -= 0.075 * i
				b.y -= 0.075 * (i + 1)
			g.tube(a, b, Vector2.ONE * 0.025, INK, 1.0, 5)
			if row == 0 and i % 5 != 1:
				var dye: Color = [TAPE, RUST, PALE, TEAL][i % 4]
				var flap := Basis(Vector3.RIGHT, 0.36 * sin(i * 3.61))
				for k in 5:
					var offset := flap * Vector3(0, -0.05 - k * 0.098, 0)
					g.box(a.lerp(b, 0.5) + offset, Vector3(0.48 - 0.09 * k, 0.101, 0.014), dye, Geo.MASONRY, flap)
	# Media red del arco y un balón que quedó contra el poste.
	for j in 18:
		var x := -3.1 + 0.35 * j
		var loose := 0.36 * sin(j) + 0.43 if j > 10 else 0.0
		g.tube(Vector3(x, 2.57, -27.6), Vector3(x, 0.06 + loose, -28.21), Vector2.ONE * 0.015, PALE, 1, 4)
	for j in 8:
		var a := Vector3(-3.1, 0.1 + 0.34 * j, -28.2 + j * 0.08)
		g.tube(a, a + Vector3.RIGHT * (3.5 if j < 3 else 5.95), Vector2.ONE * 0.013, PALE, 1, 4)
	var ball := SphereMesh.new()
	ball.radius = 0.128
	ball.height = 0.256
	ball.radial_segments = 12
	ball.rings = 6
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = RUST.lightened(0.12)
	ball.material = rubber
	var obj := MeshInstance3D.new()
	obj.mesh = ball
	obj.position = Vector3(2.88, 0.124, -27.13)
	add_child(obj, false, Node.INTERNAL_MODE_BACK)
	# Dos jardineras con hierbas y el pizarrón que salió del aula.
	for side: float in [-1, 1]:
		var at := Vector3(11.2 * side, 0, -27.55)
		g.solid(at + Vector3.UP * 0.45, Vector3(4.1, 0.9, 1.95), DUST)
		g.box(at + Vector3.UP * 0.91, Vector3(3.81, 0.02, 1.72), WOOD)
		for i in 72:
			var shoot := at + Vector3(1.76 * sin(i * 8.26), 0.9, 0.76 * cos(i * 5.73))
			var end := shoot + Vector3(0.21 * sin(i), 0.45 + 0.29 * cos(i * 3.76), 0.12 * cos(i))
			g.tube(shoot, end, Vector2(0.051, 0.027), Color("#777759").darkened(0.16 * cos(i)), 0.04, 4)
	var board := Vector3(-12.92, 1.36, -15.96)
	var turn := Basis(Vector3.UP, 0.95)
	g.solid(board, Vector3(2.4, 1.3, 0.12), WOOD, Geo.MASONRY, turn)
	g.box(board + turn.z * 0.07, Vector3(2.27, 1.17, 0.05), Color("#27423d"), Geo.MASONRY, turn)
	for side: float in [-1, 1]:
		g.box(board + turn.x * side - Vector3.UP * 0.9, Vector3(0.095, 0.96, 0.08), WOOD)
	var chalk := Label3D.new()
	chalk.font = preload(UIPalette.FONT_HAND)
	chalk.text = "SCHOOL_MONDAY"
	chalk.font_size = 64
	chalk.pixel_size = 0.0036
	chalk.outline_size = 0
	chalk.modulate = PALE
	chalk.transform = Transform3D(turn, board + turn.z * 0.11)
	add_child(chalk, false, Node.INTERNAL_MODE_BACK)
