@tool
class_name PracticeTrack
extends StaticBody3D
## Cada pista se puede mover o girar como una pieza. Las puertas usan el mismo
## sistema local que sus sólidos. El cronómetro y los intentos viven en Practice.

enum Layout {REACH, PRECISION, SLALOM, STREET, DOWNHILL, FLIGHT, LOOP, ORBIT, RELAY, STEALTH}
const RELAY_PAD := Vector3(0, 0.10, -39)
var handoff := -1
const Geo := preload("res://levels/urban/urban_geometry.gd")
const TITLE := preload(UIPalette.FONT_TITLE)
const FOG := Color("#657276")
const INK := Color("#293338")
const CHALK := Color("#e5e2d0")
const FOOT := Color("#efae57")
const BOARD := Color("#64c6aa")
const AIR := Color("#83bce4")
const NEXT := Color("#ffc257")
const DONE := Color("#6cc9a9")

@export var layout: Layout
var gates: Array[CourseGate] = []
var start := Vector3.ZERO
var flight := false
var skate := false
var tint: Color
var _g: Geo


func _ready() -> void:
	collision_layer = Layers.TERRAIN
	collision_mask = 0
	_g = Geo.new(self)
	flight = layout >= Layout.FLIGHT and layout <= Layout.ORBIT
	skate = (layout >= Layout.SLALOM and layout <= Layout.DOWNHILL) or layout == Layout.RELAY
	tint = AIR if flight else (BOARD if skate else FOOT)
	match layout:
		Layout.REACH, Layout.PRECISION: _columns()
		Layout.SLALOM: _slalom()
		Layout.STREET: _street()
		Layout.DOWNHILL: _downhill()
		Layout.FLIGHT: _flight()
		Layout.LOOP: _loop()
		Layout.ORBIT: _orbit()
		Layout.RELAY: _relay()
		Layout.STEALTH: _stealth()
	_grid()
	if layout == Layout.FLIGHT:
		_apron()
	_g.build()
	_g = null
	highlight(-1)


func key() -> String:
	return "PRACTICE_" + Layout.keys()[layout]


func highlight(index: int) -> void:
	for i in gates.size():
		var paint := gates[i].marker.material_override as StandardMaterial3D
		var active := i == index
		paint.albedo_color = NEXT if active else (DONE if i < index else tint.darkened(0.3))
		paint.emission = paint.albedo_color
		paint.emission_energy_multiplier = 1.4 if active else 0.035


func _label(at: Vector3, title: String, scale_px: float, turn := Basis.IDENTITY) -> void:
	var sign := Label3D.new()
	sign.transform = Transform3D(turn, at)
	sign.text = title
	sign.font = TITLE
	sign.font_size = 72
	sign.outline_size = 7
	sign.pixel_size = scale_px / 72.0
	sign.visibility_range_end = 90.0
	sign.modulate = CHALK
	add_child(sign, false, Node.INTERNAL_MODE_BACK)


func _marker(goal: CourseGate, model: Mesh, pose: Transform3D) -> void:
	var paint := StandardMaterial3D.new()
	paint.emission_enabled = true
	var light := MeshInstance3D.new()
	light.mesh = model
	light.transform = pose
	light.material_override = paint
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(light, false, Node.INTERNAL_MODE_BACK)
	goal.marker = light
	gates.append(goal)


func _grid() -> void:
	var sign := start + Vector3(-5.2, 1.68, -6.2)
	_g.solid(sign - Vector3.UP * sign.y * 0.5, Vector3(0.09, sign.y, 0.1), INK, Geo.METAL)
	_g.box(sign, Vector3(3.4, 1.7, 0.11), INK)
	_g.box(sign + Vector3.UP * 0.83, Vector3(3.4, 0.07, 0.13), tint)
	var shortcut := "F4" if layout == Layout.STEALTH else "%02d" % (layout + 1)
	_label(sign + Vector3(0, 0.27, 0.06), "SD    /    " + shortcut, 0.48)
	_label(sign + Vector3(0, -0.33, 0.06), key(), 0.32)
	# Corte de salida, flechas en el piso y bordes de pista.
	var runway := start + Vector3(0, 0.013, -1.4)
	_g.box(runway, Vector3(3.5, 0.012, 0.12), CHALK)
	for side: float in [-1.0, 1.0]:
		_g.box(runway + Vector3(side * 0.35, 0, -1.15), Vector3(0.88, 0.013, 0.13),
				tint, Geo.METAL, Basis(Vector3.UP, -side * 0.55))
		for i in 19:
			_g.box(Vector3(side * 13.0, 0.012, 3 - i * 5), Vector3(0.12, 0.012, 3.8), tint)
	if flight:
		_pad(Vector3(0, 0, -2.7), 1.5)


func _apron() -> void:
	# Desde la entrada se ve el eje de los aros. La calle transversal une las pistas.
	for side: float in [-1.0, 1.0]:
		for i in 19:
			var stripe := Vector3(side * 3.8, 0.016, 24.0 - 1.25 * i)
			_g.box(stripe, Vector3(0.13, 0.02, 1.1), AIR, Geo.METAL)
			if i % 4 == 0:
				_g.box(stripe + Vector3(side * 0.35, 0, 0), Vector3(0.55, 0.02, 0.12), CHALK)
		var post := Vector3(4.5 * side, 2.4, 5.5)
		_g.solid(post, Vector3(0.35, 4.8, 0.42), INK, Geo.METAL)
		for j in 3:
			_g.box(post + Vector3(0, j * 0.29 - 1.7, 0), Vector3(0.37, 0.12, 0.44), FOOT)
	_g.solid(Vector3(0, 4.8, 5.5), Vector3(9.4, 0.86, 0.47), INK, Geo.METAL)
	_g.box(Vector3(0, 4.34, 5.5), Vector3(9.4, 0.07, 0.46), AIR)
	_label(Vector3(0, 4.79, 5.75), "SD    /    SANDBOX", 0.64)
	_label(Vector3(0, 0.025, 9), "06    /    ACRO", 0.77, Basis(Vector3.RIGHT, -PI * 0.5))


func _pad(at: Vector3, radius: float) -> void:
	_g.box(at + Vector3.UP * 0.012, Vector3(radius * 2.1, 0.012, radius * 2.1), INK)
	for i in 32:
		var turn := Basis(Vector3.UP, TAU * i / 32.0)
		_g.box(at + turn * Vector3(0, 0.025, radius * 0.88),
				Vector3(radius * 0.168, 0.01, 0.08), tint, Geo.METAL, turn)


func _line(at: Vector3, width: float, kind := CourseGate.Kind.PASS, height := 2.2, depth := 1.0) -> CourseGate:
	var gate := CourseGate.new(kind, at + Vector3.UP * height * 0.5, Vector3(width, height, depth) * 0.5)
	var strip := BoxMesh.new()
	strip.size = Vector3(width, 0.025, 0.16)
	_marker(gate, strip, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.026))
	if kind == CourseGate.Kind.LAND:
		return gate
	for side: float in [-1.0, 1.0]:
		var foot := at + Vector3.RIGHT * side * (width * 0.5 + 0.10)
		_g.solid(foot + Vector3.UP * 0.7, Vector3(0.16, 1.4, 0.16), INK, Geo.METAL)
		_g.box(foot + Vector3.UP * 1.27, Vector3(0.175, 0.22, 0.175), tint)
		_g.box(foot + Vector3.UP * 0.75, Vector3(0.175, 0.06, 0.175), CHALK)
	return gate


func _columns() -> void:
	var precision := layout == Layout.PRECISION
	var gaps := [1.4, 2.0, 2.6, 3.0, 2.5, 3.3] if precision else [1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.25]
	var heights := [2.85, 3.5, 4.2, 3.75, 4.5, 4.5]
	var offsets := [-1.2, 1.1, 2.6, 0.0, -1.8, 0.0]
	start.y = 2.2
	_platform(Vector3(0, start.y, -3.0), 5.0, 12.0)
	var edge := -9.0
	for i in gaps.size():
		var dist: float = gaps[i]
		var width := 2.6 if precision else 4.4
		var length := 5.2 if precision else 6.5
		var top := Vector3(offsets[i] if precision else 0.0, heights[i] if precision else start.y,
				edge - dist - length * 0.5)
		_platform(top, width, length)
		var gate := _line(top, width, CourseGate.Kind.LAND, 0.3, length)
		gate.caption = "%.2f m" % dist
		_label(top + Vector3(0, -0.48, length * 0.5 + 0.015), gate.caption, 0.45)
		_label(top + Vector3(0, 0.02, 1.1), "%02d    /    %s" % [i + 1, gate.caption],
				0.31, Basis(Vector3.RIGHT, -PI * 0.5))
		edge = top.z - length * 0.5


func _platform(top: Vector3, width: float, length: float) -> void:
	_g.trimmed_solid(top - Vector3.UP * top.y * 0.5, Vector3(width, top.y, length),
			FOG, INK, 0.19, Vector2.ZERO)
	for side: float in [-1.0, 1.0]:
		_g.box(top + Vector3(side * (width * 0.5 - 0.09), 0.01, 0), Vector3(0.09, 0.01, length), tint)
	_g.box(top - Vector3(0, -0.01, length * 0.5 - 0.08), Vector3(width, 0.012, 0.14), CHALK)


func _slalom() -> void:
	var route := [0.0, -1.6, 1.9, -2.1, 2.1, 0.0]
	for i in route.size():
		var at := Vector3(route[i], 0.0, -8.0 - 9.0 * i)
		_line(at, 4.0 - i * 0.14)
		if i > 0:
			_dash_line(at, Vector3(route[i - 1], 0, at.z + 9))
	_stop_box(-65.0)


func _dash_line(to: Vector3, from: Vector3) -> void:
	var turn := Basis.looking_at(to - from, Vector3.UP)
	for j in range(1, 6):
		_g.box(from.lerp(to, float(j) / 6.0) + Vector3.UP * 0.01, Vector3(0.1, 0.01, 0.7), CHALK, Geo.METAL, turn)


func _stop_box(z: float) -> void:
	_line(Vector3(0, 0, z), 5.0, CourseGate.Kind.STOP, 0.35, 5.5)
	for side: float in [-1.0, 1.0]:
		_g.box(Vector3(0, 0.02, z + side * 2.75), Vector3(5.0, 0.02, 0.15), CHALK)
		_g.box(Vector3(side * 2.5, 0.02, z), Vector3(0.15, 0.025, 5.5), CHALK)
	_label(Vector3(0, 0.04, z + 1.0), "STOP", 0.72, Basis(Vector3.RIGHT, -PI * 0.5))


func _street() -> void:
	_line(Vector3(0, 0, -11), 5.0, CourseGate.Kind.PASS, 3.5)
	_g.trimmed_solid(Vector3(0, 0.2, -11), Vector3(4.8, 0.4, 0.55), FOG, tint, 0.08, Vector2.ZERO)
	for i in 5:
		_g.solid(Vector3(0, 0.215, -25 - 3 * i), Vector3(0.09, 0.43, 0.09), INK, Geo.METAL)
	_g.solid(Vector3(0, 0.48, -31), Vector3(0.11, 0.10, 12.0), tint, Geo.METAL)
	_g.rail(Vector3(0, 0.53, -25), Vector3(0, 0.53, -37))
	_line(Vector3(0, 0, -31), 2.6, CourseGate.Kind.GRIND, 1.0, 11.0)
	_line(Vector3(0, 0, -46), 4.6)
	_low_bar(-55.0)
	_stop_box(-68.0)


func _low_bar(z: float) -> void:
	_line(Vector3(0, 0, z), 5.0, CourseGate.Kind.CROUCH, 1.42)
	_g.solid(Vector3(0, 1.54, z), Vector3(5.4, 0.24, 0.4), INK, Geo.METAL)
	for i in range(-5, 6):
		_g.box(Vector3(i * 0.46, 1.54, z + 0.202), Vector3(0.21, 0.21, 0.01), FOOT,
				Geo.METAL, Basis(Vector3.BACK, 0.25))


func _downhill() -> void:
	start.y = 7.0
	_platform(Vector3(0, start.y, -2), 7.0, 10.0)
	var ramp := preload("res://levels/blocks/ramp.tscn").instantiate() as Ramp
	ramp.size = Vector3(7, 7, 26)
	ramp.position = Vector3(0, 3.5, -20)
	ramp.rotation.y = PI
	ramp.color = Block.GridColor.DARK
	add_child(ramp, false, Node.INTERNAL_MODE_BACK)
	_low_bar(-40.0)
	var left := Vector3(-2.9, 0, -53)
	var right := Vector3(2.9, 0, -65)
	_line(left, 4.8)
	_line(right, 4.5)
	_dash_line(left, Vector3(0, 0, -40))
	_dash_line(right, left)
	_dash_line(Vector3(0, 0, -79), right)
	_stop_box(-79.0)


func _flight() -> void:
	for at: Vector3 in [Vector3(0, 2.7, -10), Vector3(0, 3.3, -20), Vector3(-2.2, 4.8, -31),
			Vector3(0.0, 6.0, -42), Vector3(3.0, 4.2, -53), Vector3(1.0, 2.6, -65), Vector3(0, 2, -77)]:
		_ring(at, 2.2 - gates.size() * 0.16)


func _loop() -> void:
	# Una pasada por debajo del travesaño, vuelta por arriba y picado al patio.
	_ring(Vector3(0, 2.4, -12), 1.85)
	for side: float in [-1.0, 1.0]:
		_g.solid(Vector3(3.2 * side, 2.55, -24), Vector3(0.66, 5.1, 1.3), FOG)
	_g.trimmed_solid(Vector3(0, 5.45, -24), Vector3(7.1, 0.7, 1.3), INK, tint, 0.16, Vector2.ZERO)
	_ring(Vector3(0, 2.5, -24), 2.13)
	_ring(Vector3(0, 9.3, -24), 2.6, Vector3.FORWARD)
	_ring(Vector3(0, 6.2, -6), 2.5, Vector3.UP)
	_ring(Vector3(0, 2.5, 6), 1.8, Vector3.FORWARD)


func _orbit() -> void:
	var tower := Vector3(0, 0, -24)
	_g.solid(tower + Vector3.UP * 3.5, Vector3(4.4, 7, 4.4), FOG)
	for floor_id in 3:
		for side in 4:
			var rot := Basis(Vector3.UP, side * PI * 0.5)
			_g.box(tower + rot * Vector3(0, 1.2 + floor_id * 2.3, 2.21),
					Vector3(3.7, 0.55, 0.05), INK, Geo.METAL, rot)
	_g.box(tower + Vector3.UP * 7, Vector3(4.6, 0.15, 4.6), tint)
	_ring(Vector3(0, 4, -12), 1.8)
	for i in range(1, 9):
		var rot := Basis(Vector3.UP, float(i) * TAU / 8.0)
		_ring(tower + rot * Vector3(0, 4.0, 8.0), 1.65, rot * Vector3.LEFT)
	_pad(Vector3(6, 0, -6), 2.0)
	_line(Vector3(6, 0, -6), 3.6, CourseGate.Kind.TOUCHDOWN, 0.24, 3.6)


## El mismo radio define el hueco físico y el paso medido. La tolerancia deja
## lugar al protector de las hélices. La normal también admite puertas de picado.
func _ring(at: Vector3, radius: float, normal := Vector3.BACK) -> void:
	var gate := CourseGate.new(CourseGate.Kind.RING, at, Vector3.ONE * (radius - 0.12), normal)
	var face := gate.frame.basis
	var rim := TorusMesh.new()
	rim.inner_radius = radius
	rim.outer_radius = radius + 0.18
	rim.rings = 48
	rim.ring_segments = 8
	_marker(gate, rim, Transform3D(face * Basis(Vector3.RIGHT, PI * 0.5), at))
	for i in 24:
		var turn := face * Basis(Vector3.BACK, TAU * i / 24.0)
		var p := at + turn.y * (radius + 0.09)
		_g.box_collider(p, Vector3((radius + 0.18) * 0.27, 0.18, 0.18), turn)
		if i % 6 == 0:
			_g.box(p + turn.y * 0.12, Vector3(0.36, 0.12, 0.16), CHALK, Geo.METAL, turn)
	if absf(normal.y) < 0.5:
		var height := at.y - radius - 0.14
		if height > 0.12 and not (layout == Layout.LOOP and at.y > 8.0):
			_g.solid(Vector3(at.x, height * 0.5, at.z), Vector3(0.085, height, 0.085), INK, Geo.METAL)
		_label(at + Vector3.UP * (radius + 0.51), "%02d" % gates.size(), 0.43, face)


func _relay() -> void:
	var previous := Vector3.ZERO
	for point: Vector3 in [Vector3(-1, 0, -8), Vector3(1.6, 0, -18), Vector3(0, 0, -26)]:
		_dash_line(point, previous)
		_line(point, 4.3)
		previous = point
	_stop_box(-34)
	handoff = gates.size()
	_pad(RELAY_PAD * Vector3(1, 0, 1), 1.55)
	_ring(Vector3(0, 2.6, -47), 2.15)
	_ring(Vector3(1.5, 4.3, -57), 2.05)
	_ring(Vector3(-1, 3.6, -68), 1.92)
	_ring(Vector3(0, 2.2, -77), 1.8)
	_pad(Vector3(0, 0, -86), 2.6)
	_line(Vector3(0, 0, -86), 4.5, CourseGate.Kind.TOUCHDOWN, 0.32, 4.5)


func _stealth() -> void:
	for i in 4:
		var side := 1.0 if i % 2 else -1.0
		var z := -6.0 - 7.0 * i
		_line(Vector3(side * 2.5, 0, z), 4.5)
		_g.trimmed_solid(Vector3(-side * 2.7, 1.45, z), Vector3(5.4, 2.9, 0.63), FOG, CHALK, 0.08, Vector2.ZERO)
		_g.solid(Vector3(side * 5.3, 0.94, z - 2.4), Vector3(1.6, 1.88, 2.4), INK)
	_line(Vector3(0, 0, -34), 8.0)
	_pad(Vector3(0, 0, -34), 2.4)
