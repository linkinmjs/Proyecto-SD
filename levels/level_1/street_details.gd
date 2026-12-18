@tool
extends Node3D
## Restos de la vida del barrio. Una malla compartida. Sólo los grandes bloques de hormigón son sólidos.

const Geometry := preload("res://levels/urban/urban_geometry.gd")
const WIRE := Color("#292d2e")
const RUBBLE := [Color("#675c4f"), Color("#a88e73"), Color("#ad9f8a"), Color("#733c2b"), Color("#554b44")]
const RUST := Color("#67412a")
const LAUNDRY := [Color("#c4bca7"), Color("#80635c"), Color("#637e83")]


func _ready() -> void:
	var body := StaticBody3D.new()
	body.name = "Derrumbes"
	body.collision_layer = Layers.TERRAIN
	body.collision_mask = 0
	add_child(body, false, Node.INTERNAL_MODE_BACK)
	var mesh := Geometry.new(body)
	for top: Vector3 in [Vector3(-10, 9.13, -12.4), Vector3(10, 8.62, -12.4),
			Vector3(-6.1, 8.0, -31), Vector3(7, 10.4, -37), Vector3(16, 7.3, -40.4),
			Vector3(41.2, 6.4, -40.4), Vector3(-24.4, 7.4, -25), Vector3(-15, 7.4, -20)]:
		mesh.box(top - Vector3.UP * top.y * 0.5, Vector3(0.13, top.y, 0.13), WIRE, Geometry.METAL)
		mesh.box(top - Vector3.UP * 0.25, Vector3(0.6, 0.08, 0.11), RUST, Geometry.METAL)
	_span(mesh, Vector3(-10, 8.9, -12.4), Vector3(10, 8.4, -12.4), 1.7, true)
	_span(mesh, Vector3(-10, 8.6, -12.3), Vector3(10, 8.2, -12.3), 2.4, false)
	_span(mesh, Vector3(-6.1, 7.8, -31), Vector3(7, 10.2, -37), 1.1, false)
	_span(mesh, Vector3(16, 7.1, -40.4), Vector3(41.2, 6.2, -40.4), 1.8, true)
	_span(mesh, Vector3(-24.4, 7.2, -25), Vector3(-15, 7.2, -20), 1.2, true)
	# Viseras de chapa y tuberías de una parada clausurada.
	for i in 4:
		mesh.box(Vector3(-21.7 + i * 0.38, 0.38, -29.45), Vector3(0.26, 0.76, 0.18), WIRE)
		mesh.box(Vector3(-21.7 + i * 0.38, 0.81, -29.45), Vector3(0.23, 0.1, 0.14), LAUNDRY[i % 3])
	_market(mesh)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42717
	# X, Z, escala y giro. Los derrumbes quedan en los márgenes del camino.
	for pile: Vector4 in [
			Vector4(6.55, -10.8, 1.24, -0.36), Vector4(-6.1, -11.8, 1.34, 0.35),
			Vector4(-14.4, -21.9, 1.12, 0.15), Vector4(-6, -20.7, 0.68, -1.83),
			Vector4(-29.8, -29.5, 1.32, 0.4), Vector4(-22.4, -36, 0.65, 1.54),
			Vector4(-36.8, -17.1, 0.96, 0.28), Vector4(-42.6, -26, 1.26, -2.93),
			Vector4(-54.1, -18.7, 1.14, 1.11), Vector4(-47, -12.6, 0.67, -0.83),
			Vector4(-55.3, -38.5, 1.36, 0.25), Vector4(-43.2, -47, 0.8, 0.03),
			Vector4(-48.7, -65, 1.45, 1.13), Vector4(-26.2, -59.8, 1.08, 1.37),
			Vector4(13.1, -31.1, 0.95, 0.45), Vector4(14, -8.1, 1.36, 0.52),
			Vector4(-6.7, -39.4, 1.02, -0.37), Vector4(11.1, -55.8, 1.23, 0.18),
			Vector4(32.4, -40.1, 0.95, -0.21), Vector4(23.3, 6.8, 1.2, -0.68),
			Vector4(-31.1, -0.3, 1.26, -0.27), Vector4(-32.5, -12.7, 1.12, 0.3)]:
		_collapse(mesh, rng, Vector3(pile.x, 0, pile.y), pile.z, Basis(Vector3.UP, pile.w))
	_case(mesh, Vector3(3.8, 0, -20.6), -0.61, LAUNDRY[1])
	_case(mesh, Vector3(-44, 0, -16.69), 0.34, LAUNDRY[2])
	_case(mesh, Vector3(-18.6, 0, -22.8), 1.04, LAUNDRY[2])
	_case(mesh, Vector3(-21.9, 0, -67.8), 0.19, LAUNDRY[1])
	_case(mesh, Vector3(-23.3, 0, -67.2), -0.52, LAUNDRY[0])
	mesh.build()


func _collapse(g: Geometry, rng: RandomNumberGenerator, at: Vector3, s: float, turn: Basis) -> void:
	# Una masa estable para la tabla, piedras y astillas sin colisiones individuales.
	var slab := turn * Basis(Vector3.BACK, rng.randf_range(-0.54, -0.28))
	g.solid(at + Vector3.UP * 0.32 * s, Vector3(2.04, 0.64, 1.06) * s, RUBBLE[0], Geometry.MASONRY, turn)
	var top := at + Vector3.UP * s * 0.65
	g.solid(top, Vector3(2.42, 0.25, 1.42) * s, RUBBLE[2], Geometry.MASONRY, slab)
	for i in 5:
		var start := top + slab * Vector3(-1.12, 0, -0.58 + 0.28 * i) * s
		var rod := slab * Basis(Vector3.BACK, rng.randf_range(-0.93, 0.34))
		var length := rng.randf_range(0.45, 1.18) * s
		g.box(start - rod.x * length * 0.5, Vector3(length, 0.032, 0.032), RUST, Geometry.METAL, rod)
	for i in 72:
		var radius := sqrt(rng.randf())
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.22, 0.82) * (1.06 - radius * 0.84)
		var offset := Vector3(cos(a) * radius * 2.68, 0, sin(a) * radius * 1.85)
		offset.y = maxf(0.0, 0.68 - radius * 1.08) + d * 0.14
		var spin := Basis.from_euler(Vector3(a * 0.31, a, a * 0.63))
		g.box(at + turn * offset * s, Vector3(d * 1.65, d * 0.56, d) * s, RUBBLE[i % RUBBLE.size()],
				Geometry.MASONRY, spin)


func _market(g: Geometry) -> void:
	# Lonas que todavía cuelgan entre las casas, por encima del paso del dron.
	var dir := Vector3(-0.39, 0, -0.921).normalized()
	var across := dir.cross(Vector3.UP)
	var tints := [Color("#8b4931"), Color("#ceb083"), Color("#7c392c")]
	for i in 14:
		if i in [5, 11]:
			continue
		var start := Vector3(-39.6, 5.9, -16.4) + across * ((i - 7) * 0.61)
		var prev := start
		for j in range(1, 9):
			if i in [1, 6, 10] and j in [4, 5]:
				continue
			var t := j / 8.0
			var y := -4.0 * t * (1.0 - t) * (1.13 + 0.17 * sin(i * 1.71))
			if i in [1, 6, 10] and j in [3, 6]:
				y -= 1.25
			var point := start + dir * (t * 12.0) + Vector3.UP * y
			if j != 6 or i not in [1, 6, 10]:
				g.box((point + prev) * 0.5, Vector3(0.61, 0.032, point.distance_to(prev) + 0.008),
						tints[i % 3], Geometry.MASONRY, Basis.looking_at(point - prev))
			prev = point
	for i in 2:
		var anchor := Vector3(-39.6, 5.92, -16.4) + dir * (i * 12.0)
		g.box(anchor, Vector3(9.6, 0.15, 0.15), WIRE, Geometry.METAL, Basis.looking_at(dir))
		for side: float in [-1.0, 1.0]:
			g.box(anchor + across * side * 4.62 + Vector3.DOWN * 2.96, Vector3(0.15, 6.04, 0.15), WIRE)
	_span(g, Vector3(-54, 6.6, -17.9), Vector3(-42, 6.0, -14.4), 1.2, true)


func _case(g: Geometry, floor_at: Vector3, angle: float, tint: Color) -> void:
	var turn := Basis(Vector3.UP, angle)
	g.box(floor_at + Vector3.UP * 0.11, Vector3(0.64, 0.22, 0.43), tint, Geometry.MASONRY, turn)
	for x: float in [-0.21, 0.21]:
		g.box(floor_at + turn * Vector3(x, 0.11, 0), Vector3(0.042, 0.232, 0.45), WIRE, Geometry.MASONRY, turn)
	for x: float in [-0.085, 0.085]:
		g.box(floor_at + turn * Vector3(x, 0.12, 0.24), Vector3(0.023, 0.023, 0.074), WIRE, Geometry.METAL, turn)
	g.box(floor_at + turn * Vector3(0, 0.12, 0.27), Vector3(0.19, 0.028, 0.027), WIRE, Geometry.METAL, turn)


func _span(mesh: Geometry, start: Vector3, end: Vector3, sag: float, hanging: bool) -> void:
	var prev := start
	for i in range(1, 21):
		var t := i * 0.05
		var point := start.lerp(end, t) + Vector3.DOWN * (4.0 * sag * t * (1.0 - t))
		var middle := (prev + point) * 0.5
		var orientation := Basis.looking_at(point - prev)
		mesh.box(middle, Vector3(0.032, 0.032, prev.distance_to(point) + 0.01), WIRE, Geometry.METAL, orientation)
		if hanging and i in [4, 5, 7, 14, 15, 16]:
			var h := 0.6 + (i % 4) * 0.14
			var cloth := orientation * Basis(Vector3.FORWARD, PI * 0.5 + sin(i) * 0.08)
			mesh.box(middle + Vector3.DOWN * h * 0.5, Vector3(h, 0.04, minf(prev.distance_to(point) * 0.93, 0.82)),
					LAUNDRY[i % 3], Geometry.MASONRY, cloth)
		prev = point
