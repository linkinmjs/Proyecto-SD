@tool
extends RefCounted
## Casas de piedra y revoque del casco viejo. El daño deja a la vista la planta
## alta, las escaleras perdidas y los hierros. Los huecos entre pilares son reales.

const Geometry := preload("res://levels/urban/urban_geometry.gd")
const JAMB_WIDTH := 0.35
const WALL := [Color("#bdae94"), Color("#b98c6b"), Color("#aea387"), Color("#e1caa1")]
const STONE := Color("#d8bc8d")
const BASALT := Color("#665749")
const ASH := Color("#655c52")
const SOOT := Color("#372f2a")
const WOOD := Color("#674536")
const GREEN := Color("#35615f")
const IRON := Color("#533d32")
const SHADE := Color("#242123")
const SUN := Color("#fcb862")

var g: Geometry
var rng: RandomNumberGenerator


func build(mesh: Geometry, random: RandomNumberGenerator, s: Vector3, finish: int, loss: float) -> void:
	g = mesh
	rng = random
	var count := clampi(roundi(s.x / 3.6), 1, 18)
	var floors := clampi(roundi(s.y / 3.25), 1, 10)
	var width := s.x / count
	var h := s.y / floors
	var center := rng.randf_range(0.0, float(count))
	var tint: Color = WALL[finish]
	for i in count:
		var x := (i + 0.5) * width - s.x * 0.5
		var distance := absf(i + 0.5 - center) / count
		var severity := loss * clampf(1.12 - distance + rng.randf_range(-0.23, 0.25), 0.24, 1.3)
		var remaining := maxi(1, floors - roundi(severity * (floors - 1)))
		var open := severity > 0.40 and (remaining > 1 or severity > 0.84)
		var closed := remaining - int(open)
		var roof := closed * h
		var color := tint.darkened(rng.randf_range(0.0, 0.13) + 0.10 * severity)
		var bay := Vector3(x, 0, 0)
		if closed > 0:
			var center_wall := bay + Vector3.UP * (roof * 0.5)
			var volume := Vector3(width, roof, s.z)
			if open:
				g.solid(center_wall, volume, color)
			else:
				g.trimmed_solid(center_wall, volume, color, STONE, 0.22, Vector2(0, 0.115))
			for edge: float in [-1.0, 1.0]:
				if (i == 0 and edge < 0.0) or (i == count - 1 and edge > 0.0):
					_side_wall(s, closed, h, edge)
			for j in closed:
				for side: float in [-1.0, 1.0]:
					var at := Vector3(x, h * j, side * s.z * 0.5)
					if j == 0:
						_door(at, width, h, side, severity, i)
					else:
						_window(at, width, h, side, severity, (j + i) % 3 == 0)
					if severity > 0.26 and rng.randf() < 0.68:
						_fracture(at, width, h, side)
		if open:
			_ruin(bay + Vector3.UP * roof, width, h, s.z, color, severity)
		else:
			for side: float in [-1.0, 1.0]:
				g.solid(Vector3(x, roof + 0.24, (s.z * 0.5 - 0.09) * side), Vector3(width, 0.48, 0.18), color)
			if rng.randf() > 0.66:
				_tank(Vector3(x, roof, 0), minf(0.55, s.z * 0.26))


# El friso y la piedra bicolor enmarcan el paso sin reducir la luz útil.
func gateway(mesh: Geometry, random: RandomNumberGenerator, s: Vector3, gap: Vector2,
		center: Vector3, length: float, broken: float, loss: float) -> void:
	g = mesh
	rng = random
	var w := (s.x - gap.x) * 0.5
	var lintel := s.y - gap.y
	var cut := center + Vector3.RIGHT * length * broken * 0.5
	for face: float in [-1.0, 1.0]:
		var out := Vector3.BACK * face
		for side: float in [-1.0, 1.0]:
			var base := out * s.z * 0.5 + Vector3.RIGHT * (gap.x + w) * side * 0.5
			var high := s.y - (loss * lintel if side == broken else 0.0)
			var course := minf(gap.y, high - 0.25) / 11.0
			for i in 11:
				if i > 1 and rng.randf() < loss * 0.55:
					continue
				var block := base + Vector3.UP * (i + 0.5) * course
				block.x -= side * (w - JAMB_WIDTH) * 0.5
				g.box(block + out * 0.0875, Vector3(JAMB_WIDTH, course - 0.018, 0.175),
						STONE if i % 2 == 0 else BASALT)
			g.box(base + out * 0.125 + Vector3.UP * (high - 0.13), Vector3(w, 0.24, 0.25), ASH)
			if loss > 0.22 and w > 1.1:
				_fracture(base, w, high, face)
		var band := center + out * (s.z * 0.5 + 0.07)
		g.box(band, Vector3(length, lintel * 0.45, 0.14), GREEN)
		var cap := minf(0.24, lintel * 0.24)
		g.box(band + out * 0.055 + Vector3.UP * ((lintel - cap) * 0.5), Vector3(length, cap, 0.25), ASH)
		var step := minf(0.57, lintel * 0.44)
		for i in floori(length / step):
			if rng.randf() < loss * 0.53:
				continue
			var diamond := band + out * 0.082 + Vector3.RIGHT * broken * ((i + 0.5) * step - length * 0.5)
			var tilt := Basis(Vector3.BACK, PI * 0.25)
			g.box(diamond, Vector3(step * 0.62, step * 0.62, 0.04), STONE, Geometry.MASONRY, tilt)
			g.box(diamond + out * 0.024, Vector3(step * 0.36, step * 0.36, 0.04), BASALT, Geometry.MASONRY, tilt)
	if loss < 0.12:
		return
	# Hormigón desgranado y varillas torcidas en el extremo del dintel.
	for i in 9:
		var at := cut + Vector3.BACK * s.z * (i - 4.0) / 9.0
		var exposed := minf(gap.x - length, rng.randf_range(0.33, 1.12))
		var tilt := Basis(Vector3.BACK, -broken * rng.randf_range(-0.12, 0.51))
		var stub := tilt.x * broken * exposed
		g.box(at + stub * 0.18, Vector3(exposed * 0.48, lintel * rng.randf_range(0.24, 0.69), s.z / 9 + 0.04),
				ASH, Geometry.MASONRY, tilt)
		g.box(at + stub * 0.5, Vector3(exposed, 0.04, 0.04), IRON, Geometry.METAL, tilt)


func _side_wall(s: Vector3, floors: int, h: float, side: float) -> void:
	var wall := Vector3.RIGHT * side * (s.x * 0.5 + 0.025)
	for j in floors:
		var at := wall + Vector3.UP * h * (j + 1)
		g.box(at - Vector3.UP * 0.19, Vector3(0.08, 0.17, s.z - 0.08), BASALT)
		if j == 0:
			continue
		for k in floori(s.z / 3.0):
			var sill := at + Vector3(0.035 * side, -h * 0.46, (k + 0.5) * 3.0 - s.z * 0.5)
			g.box(sill, Vector3(0.08, 0.92, 0.69), SHADE)
			for offset: float in [-0.17, 0.0, 0.17]:
				g.box(sill + Vector3(0.065 * side, 0, offset), Vector3(0.05, 0.92, 0.048), WOOD)
			g.box(sill + Vector3.DOWN * 0.49, Vector3(0.3, 0.12, 0.95), STONE)
	var pipe := wall + Vector3(side * 0.08, 0, s.z * 0.32)
	g.tube(pipe, pipe + Vector3.UP * floors * h, Vector2.ONE * 0.085, IRON, 1.0, 6, Geometry.METAL)


func _door(at: Vector3, span: float, h: float, side: float, severity: float, index: int) -> void:
	var out := Vector3.BACK * side
	var r := minf(span * 0.29, h * 0.235)
	var spring := h * 0.54
	var port := at + Vector3.UP * spring
	var timber := GREEN if index % 3 == 0 else WOOD
	var base_h := minf(0.66, h * 0.14 + span * 0.012)
	g.box(at + out * 0.02 + Vector3.UP * (base_h * 0.5), Vector3(span, base_h, 0.04), BASALT)
	g.box(port + out * 0.06 - Vector3.UP * spring * 0.5, Vector3(2 * r, spring, 0.045), SHADE)
	# Dovelas de piedra clara y oscura sobre el vano.
	for i in 11:
		var a := PI * i / 11.0
		var b := PI * (i + 1) / 11.0
		var u := Vector3(cos(a), sin(a), 0)
		var v := Vector3(cos(b), sin(b), 0)
		var c := port + out * 0.08
		g.panel([c, c + u * r, c + v * r], side, SHADE)
		if severity < 0.36 or rng.randf() > severity * 0.25:
			g.panel([c + u * r, c + u * (r + 0.19), c + v * (r + 0.19), c + v * r],
					side, STONE if i % 2 == 0 else BASALT)
	for edge: float in [-1.0, 1.0]:
		g.box(port + out * 0.07 + Vector3(edge * (r + 0.095), -spring * 0.5, 0),
				Vector3(0.19, spring, 0.16), STONE)
		if rng.randf() > severity * 0.54:
			var leaf := port + out * 0.10 + Vector3(edge * r * 0.5, -spring * 0.5, 0)
			g.box(leaf, Vector3(r * 0.94, spring * 0.98, 0.06), timber)
			for offset: float in [0.22, -0.25]:
				g.box(leaf + out * 0.045 + Vector3.UP * spring * offset, Vector3(r * 0.94, 0.06, 0.03), IRON)
	if index % 3 == 1 and h > 2.7:
		for i in 7:
			if rng.randf() < severity * 0.55:
				continue
			var tilt := Basis(Vector3.RIGHT, side * (0.18 + severity * rng.randf_range(0.0, 0.6)))
			var hinge := at + Vector3((i - 3) * span * 0.121, h * 0.9, 0)
			g.box(hinge + tilt * out * 0.54, Vector3(span * 0.121, 0.044, 1.08),
					STONE if i % 2 == 0 else Color("#944e39"), Geometry.MASONRY, tilt)


func _window(at: Vector3, w: float, h: float, side: float, severity: float, screen: bool) -> void:
	var out := Vector3.BACK * side
	var c := at + Vector3.UP * h * 0.5
	var width := w * 0.5
	var height := h * 0.51
	g.box(at + out * 0.07, Vector3(w, 0.17, 0.14), BASALT)
	var lit := rng.randf() < 0.14 * (1.0 - severity)
	g.box(c + out * 0.035, Vector3(width, height, 0.07), SUN if lit else SHADE,
			Geometry.LIT if lit else Geometry.MASONRY)
	g.box(c + out * 0.14 - Vector3.UP * (height * 0.5 + 0.065), Vector3(width + 0.36, 0.13, 0.28), STONE)
	if screen:
		for i in 7:
			if rng.randf() > severity * 0.36:
				g.box(c + out * 0.12 + Vector3.RIGHT * width * (i / 6.0 - 0.5), Vector3(0.065, height, 0.08), WOOD)
		for i in 5:
			g.box(c + out * 0.16 + Vector3.UP * (i * 0.24 - 0.48) * height, Vector3(width + 0.15, 0.07, 0.09), WOOD)
	else:
		g.box(c + out * 0.12, Vector3(0.063, height, 0.1), WOOD)
		for edge: float in [-1.0, 1.0]:
			if rng.randf() > severity:
				g.box(c + out * 0.11 + Vector3.RIGHT * (width * 0.64 * edge),
						Vector3(width * 0.27, height, 0.13), GREEN)


func _fracture(at: Vector3, w: float, h: float, side: float) -> void:
	var point := at + Vector3(w * 0.37, h - 0.1, side * 0.045)
	for i in 5:
		var next := point + Vector3(rng.randf_range(-0.25, 0.16), -h * 0.15, 0)
		g.panel([point, next, point + Vector3.RIGHT * rng.randf_range(0.025, 0.105)], side, SOOT)
		point = next
	# Huellas de cascotes y del revoque perdido.
	for i in 7:
		var d := rng.randf_range(0.05, 0.24)
		var spot := at + Vector3(-w * rng.randf_range(0.32, 0.48), rng.randf_range(0.34, h - 0.13), side * 0.024)
		g.box(spot, Vector3(d, d * 0.75, 0.045), ASH, Geometry.MASONRY,
				Basis(Vector3.FORWARD, rng.randf_range(-0.75, 0.7)))


func _ruin(at: Vector3, w: float, h: float, depth: float, tint: Color, severity: float) -> void:
	var sign_x := -1.0 if rng.randf() < 0.5 else 1.0
	var end := Vector3.RIGHT * sign_x
	var tall := h * rng.randf_range(0.62, 0.98)
	# Los muros arrancan sobre la losa y el tabique termina contra la medianera.
	const FLOOR := 0.20
	const SIDE := 0.26
	var floor_at := at + Vector3.UP * FLOOR
	g.solid(at + Vector3.UP * (FLOOR * 0.5), Vector3(w, FLOOR, depth), ASH)
	var back_h := tall * 0.96 - FLOOR
	g.solid(floor_at - end * (SIDE * 0.5) + Vector3.UP * (back_h * 0.5),
			Vector3(w - SIDE, back_h, 0.24), tint.darkened(0.36))
	g.solid(floor_at + end * ((w - SIDE) * 0.5) + Vector3.UP * ((tall - FLOOR) * 0.5),
			Vector3(SIDE, tall - FLOOR, depth), tint)
	var length := w * rng.randf_range(0.31, 0.91)
	# La losa gira sobre la medianera que quedó en pie. El sólido acompaña el corte.
	var hinge := at + end * w * 0.5 + Vector3.UP * tall
	var slope := minf(atan2(tall * 0.74, length), (0.08 + 0.68 * severity) * length / w)
	var fall := Basis(Vector3.BACK, sign_x * slope)
	var lip := hinge - fall * end * length * 0.5
	g.box_collider(lip, Vector3(length, 0.23, depth), fall)
	g.box(lip, Vector3(length, 0.23, depth + 0.12), ASH, Geometry.MASONRY, fall)
	# Trozos de la losa y armaduras que sobresalen del corte.
	for i in 5:
		var z := depth * (i / 5.0 - 0.4)
		var cut := lip - fall * end * length * 0.5 + Vector3.BACK * z
		var angle := rng.randf_range(-0.2, 0.42)
		var turn := fall * Basis(Vector3.BACK, angle * sign_x)
		g.box(cut - turn * end * 0.10, Vector3(rng.randf_range(0.25, 0.53), 0.14, depth * 0.20), BASALT, Geometry.MASONRY, turn)
		var exposed := rng.randf_range(0.28, 0.7)
		var tip := cut - turn * end * exposed
		g.box((cut + tip) * 0.5, Vector3(exposed, 0.032, 0.032), IRON, Geometry.METAL, turn)
		if i % 2 == 0:
			var bend := turn * Basis(Vector3.BACK, sign_x * 0.93)
			g.box(tip - bend * end * 0.19, Vector3(0.39, 0.032, 0.032), IRON, Geometry.METAL, bend)
		var shard := cut + fall.y * 0.19 + fall * end * exposed * 0.65
		g.box(shard, Vector3(0.52 * exposed, 0.21, minf(0.68, depth * 0.17)), tint.darkened(0.26),
				Geometry.MASONRY, turn * Basis(Vector3.RIGHT, angle))
	for side: float in [-1.0, 1.0]:
		var front := at + Vector3.BACK * side * (depth * 0.5 - 0.18)
		var post_h := tall - 0.33 * tan(slope) if length > w * 0.6 else tall * 0.55
		var column := front + end * (w * 0.5 - 0.33)
		g.solid(column + Vector3.UP * ((post_h + FLOOR) * 0.5), Vector3(0.33, post_h - FLOOR, 0.34), tint)
		# El perfil de la pared caída es irregular, con una cara lisa para las ruedas.
		for i in 4:
			var height := h * (0.065 + 0.025 * i * i) * rng.randf_range(0.7, 1.42)
			var base := front + end * w * (i / 4.0 - 0.375)
			var trim := SIDE if i == 3 else 0.0
			var top := height + 0.14
			g.solid(base - end * (trim * 0.5) + Vector3.UP * ((top + FLOOR) * 0.5),
					Vector3(w * 0.25 - trim, top - FLOOR, 0.28), tint)
			var turn := Basis(Vector3.BACK, rng.randf_range(-0.37, 0.37))
			g.box(base + Vector3.UP * (height + 0.14), Vector3(w * 0.25, 0.18, 0.32), STONE, Geometry.MASONRY, turn)
			if rng.randf() < severity:
				var height_rod := rng.randf_range(0.18, 0.9)
				g.box(base + Vector3.UP * (height + 0.1) + turn.y * height_rod * 0.5,
						Vector3(0.028, height_rod, 0.028), IRON, Geometry.METAL, turn)
		if severity > 0.62:
			var beam := Basis(Vector3.BACK, sign_x * 0.39)
			var end_point := front - end * w * 0.18 + Vector3(0, w * 0.13 + 0.19, side * 0.22)
			g.box(end_point, Vector3(w * 0.62, 0.21, 0.29), BASALT, Geometry.MASONRY, beam)
			for j in 3:
				var rod := end_point - beam * end * w * 0.19 + Vector3.BACK * (j - 1) * 0.1
				g.box(rod, Vector3(w * 0.47, 0.03, 0.03), IRON, Geometry.METAL, beam)


func _tank(at: Vector3, r: float) -> void:
	g.box_collider(at + Vector3.UP * 0.56, Vector3(r * 1.43, 1.12, r * 1.43))
	g.tube(at, at + Vector3.UP * 1.13, Vector2.ONE * r, SOOT, 0.97, 10)
	for y: float in [0.14, 0.95]:
		g.tube(at + Vector3.UP * y, at + Vector3.UP * (y + 0.052), Vector2.ONE * (r + 0.019), ASH, 1.0, 10, Geometry.METAL)
	g.tube(at + Vector3.UP * 1.13, at + Vector3.UP * 1.23, Vector2.ONE * r, SOOT, 0.55, 10)
