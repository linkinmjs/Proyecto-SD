@tool
class_name UrbanAsset
extends StaticBody3D
## Urban Asset Factory. El origen está en el piso, la fachada mira a +Z.
## Sólo se guarda la receta. Las piezas generadas son internas y se pueden reconstruir.

enum Kind {HOUSING, PASSAGE, SCREEN, SHELTER, LEDGE, BANK, LIGHT, GOAL}
enum Finish {CEMENT, TERRACOTTA, VERDIGRIS, BONE}

const Geometry := preload("res://levels/urban/urban_geometry.gd")
const Quarter := preload("res://levels/urban/quarter_front.gd")
const WALLS := [Color("#928f84"), Color("#a76b51"), Color("#61817e"), Color("#c3b699")]
const MIN_SIZES := [
	Vector3(3, 3, 2), Vector3(5, 3.5, 1), Vector3(4, 3, 0.2), Vector3(3, 2.6, 1.4),
	Vector3(1, 0.24, 0.4), Vector3(1, 0.1, 1), Vector3(0.2, 2.2, 0.6), Vector3(3, 2.1, 0.7),
]
const SLAB := Color("#aaa699")
const BASE := Color("#555957")
const IRON := Color("#343c3e")
const RUST := Color("#894d38")
const GLASS := Color("#243136")
const LIGHT := Color("#ffc271")
const CHALK := Color("#d6caa4")

@export var kind := Kind.HOUSING:
	set(value):
		kind = value
		notify_property_list_changed()
		size = size.max(minimum_size())
		_queue_build()
@export var size := Vector3(12, 10, 8):
	set(value):
		size = value.max(minimum_size())
		_queue_build()
@export var finish := Finish.CEMENT:
	set(value):
		finish = value
		_queue_build()
## Una semilla fija conserva la silueta al reabrir el nivel.
@export var variation := 1:
	set(value):
		variation = value
		_queue_build()
## Fracción de derrumbe inicial. Cambia la silueta y las colisiones.
@export_range(0.0, 1.0, 0.01) var destruction := 0.0:
	set(value):
		destruction = clampf(value, 0.0, 1.0)
		_queue_build()
## Fábrica de piedra clara, portones de arco y pisos abiertos por el derrumbe.
@export var old_quarter := false:
	set(value):
		old_quarter = value
		_queue_build()
## Panel de control militar. La concertina remata los muros de más de 1 m sin riel.
@export var checkpoint := false:
	set(value):
		checkpoint = value
		_queue_build()
@export_group("Juego")
## Sólo la cara del frente y la de atrás.
@export var wallride := false:
	set(value):
		wallride = value
		_queue_build()
## Canto de un banco o borde de una rampa. El tramo se achica con el derrumbe.
@export var grind := false:
	set(value):
		grind = value
		_queue_build()
## Abertura del pasaje o la ventana, limitada por las medidas exteriores.
@export var opening := Vector2(4.8, 3.2):
	set(value):
		opening = value
		_queue_build()
## Luz de referencia en la luminaria.
@export var glow := Color("#ffb25c"):
	set(value):
		glow = value
		_queue_build()

var _generated: Array[Node] = []
var _pending := false
var _rng := RandomNumberGenerator.new()
var _g: Geometry
var _paint: Color


## El inspector muestra sólo los controles que sirven en la receta elegida.
func _validate_property(property: Dictionary) -> void:
	match property.name:
		&"old_quarter":
			if kind not in [Kind.HOUSING, Kind.PASSAGE]:
				property.usage &= ~PROPERTY_USAGE_EDITOR
		&"checkpoint":
			if kind != Kind.LEDGE:
				property.usage &= ~PROPERTY_USAGE_EDITOR
		&"grind":
			if kind != Kind.LEDGE and kind != Kind.BANK:
				property.usage &= ~PROPERTY_USAGE_EDITOR
		&"opening":
			if kind != Kind.PASSAGE and kind != Kind.SCREEN:
				property.usage &= ~PROPERTY_USAGE_EDITOR
		&"glow":
			if kind != Kind.LIGHT and kind != Kind.SHELTER:
				property.usage &= ~PROPERTY_USAGE_EDITOR


func minimum_size() -> Vector3:
	return MIN_SIZES[kind]


func _ready() -> void:
	_rebuild()


func _queue_build() -> void:
	if is_node_ready() and not _pending:
		_pending = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	if not is_inside_tree():
		return
	for node in _generated:
		node.free()
	_generated.clear()
	collision_layer = Layers.TERRAIN | (Layers.WALLRIDE if wallride else 0)
	collision_mask = 0
	_generate(self)
	_generated = _g.build()
	_g = null
	update_gizmos()


func surface_layers_at(normal: Vector3) -> int:
	var front := absf(normal.dot(global_basis.z.normalized())) > 0.95
	return Layers.TERRAIN | (Layers.WALLRIDE if front and wallride else 0)


## Vista previa del panel, incluso antes de entrar en el árbol.
func preview_mesh() -> Mesh:
	_generate(null)
	var result := _g.mesh()
	_g = null
	return result


func _generate(body: StaticBody3D) -> void:
	_rng.seed = variation
	_paint = WALLS[finish]
	_g = Geometry.new(body)
	var extent := size.max(minimum_size())
	match kind:
		Kind.HOUSING:
			if old_quarter:
				Quarter.new().build(_g, _rng, extent, finish, destruction)
			else:
				_housing(extent)
		Kind.PASSAGE, Kind.SCREEN:
			_portal(extent)
		Kind.SHELTER:
			_shelter(extent)
		Kind.LEDGE, Kind.BANK:
			_skate(extent)
		Kind.LIGHT:
			_lamp(extent)
		Kind.GOAL:
			_goal(extent)


## Una crujía por columna, con el derrumbe concentrado hacia un extremo.
func _housing(s: Vector3) -> void:
	var bays := clampi(roundi(s.x / 3.3), 1, 12)
	var floors := clampi(roundi(s.y / 3.1), 1, 12)
	var width := s.x / bays
	var height := s.y / floors
	var side := _sign()
	for i in bays:
		var x := (i + 0.5) * width - s.x * 0.5
		var loss := destruction * (0.45 + x * side / s.x + _rng.randf_range(0.0, 0.35))
		var count := maxi(1, floors - roundi(loss * floors))
		var top := height * count
		if count < floors or floors == 1:
			top -= height * 0.42 * clampf(loss, 0.0, 1.0)
		var color := _paint.darkened(_rng.randf_range(0.0, 0.13))
		var center := Vector3(x, top * 0.5, 0)
		var volume := Vector3(width, top, s.z)
		if count < floors:
			_g.solid(center, volume, color)
		else:
			_g.trimmed_solid(center, volume, color, BASE, 0.24, Vector2(0, 0.08))
		for j in count:
			var y := j * height
			var h := minf(height, top - y)
			for z: float in [-1.0, 1.0]:
				var at := Vector3(x, y, z * s.z * 0.5)
				if j < count - 1 or count < floors:
					_g.box(at + Vector3(0, h - 0.16, z * 0.025), Vector3(width, 0.19, 0.05), SLAB)
				_facade(at, width, h, z, j == 0, i)
		if count < floors:
			_rebar(Vector3(x, top, s.z * 0.32), width * 0.7, 0.75)
		# Retorno de la fachada en las medianeras.
		if i == 0 or i == bays - 1:
			var edge := -1.0 if i == 0 else 1.0
			for j in count:
				var y := minf((j + 1) * height, top) - 0.18
				_g.box(Vector3(edge * (s.x * 0.5 + 0.02), y, 0), Vector3(0.04, 0.2, s.z), BASE)
				_g.box(Vector3(edge * (s.x * 0.5 + 0.025), y - 1.15, 0), Vector3(0.05, 1.3, s.z * 0.34), GLASS)


func _facade(at: Vector3, width: float, h: float, side: float, shop: bool, index: int) -> void:
	var out := Vector3.BACK * side
	var sill := at + Vector3.UP * h * 0.49
	if shop:
		var door := index % 3 == 1
		var w := width * (0.42 if door else 0.8)
		var center := at + out * 0.03 + Vector3.UP * h * 0.39
		_g.box(center, Vector3(w, h * 0.78, 0.06), IRON, Geometry.METAL)
		if door:
			_g.box(center + out * 0.04, Vector3(w - 0.18, h * 0.7, 0.035), RUST, Geometry.METAL)
			_g.box(center + out * 0.07 + Vector3.UP * 0.28, Vector3(w * 0.68, h * 0.29, 0.04), GLASS)
		else:
			for i in 6:
				_g.box(center + out * 0.05 + Vector3.UP * (i - 2.5) * h * 0.12,
						Vector3(w - 0.1, h * 0.106, 0.06), BASE, Geometry.METAL)
		_g.box(at + Vector3.UP * h * 0.81 + out * 0.11, Vector3(width * 0.95, 0.19, 0.24), RUST)
		return
	var frame := Vector3(width * 0.69, h * 0.45, 0.06)
	_g.box(sill + out * 0.035, frame, IRON)
	for pane in [-1, 1]:
		if _rng.randf() < destruction * 0.75:
			continue
		var lit := _rng.randf() < 0.09
		var tint := LIGHT if lit else GLASS.lightened(_rng.randf_range(0.01, 0.18))
		_g.box(sill + out * 0.07 + Vector3.RIGHT * frame.x * pane * 0.24,
				Vector3(frame.x * 0.43, frame.y * 0.86, 0.025), tint, Geometry.LIT if lit else Geometry.METAL)
	var ledge := sill - Vector3.UP * frame.y * 0.5
	_g.box(ledge + out * 0.09, Vector3(frame.x + 0.18, 0.1, 0.21), SLAB)
	if index % 3 == 0 and _rng.randf() > destruction:
		# Ropa colgada de la baranda de un balcón.
		_g.box(ledge + out * 0.2 + Vector3.UP * 0.38, Vector3(frame.x, 0.05, 0.05), IRON)
		for k in 4:
			_g.box(ledge + out * 0.2 + Vector3.RIGHT * frame.x * (k / 3.0 - 0.5) + Vector3.UP * 0.19,
					Vector3(0.035, 0.38, 0.035), IRON)
		var cloth := CHALK if _rng.randf() > 0.45 else RUST
		_g.box(ledge + out * 0.24 + Vector3.UP * 0.12, Vector3(frame.x * 0.36, 0.56, 0.04), cloth)


func _sign() -> float:
	return -1.0 if _rng.randf() < 0.5 else 1.0


func _rebar(base: Vector3, span: float, height: float) -> void:
	for i in 4:
		var h := height * _rng.randf_range(0.4, 1.0)
		var turn := Basis(Vector3.FORWARD, _rng.randf_range(-0.38, 0.38))
		var at := base + Vector3.RIGHT * span * (i / 3.0 - 0.5)
		_g.box(at + turn.y * (h * 0.5), Vector3(0.032, h, 0.032), RUST, Geometry.METAL, turn)


## La abertura se conserva incluso con daño máximo. Ceden el dintel y el antepecho.
func _portal(s: Vector3) -> void:
	var window := kind == Kind.SCREEN
	var stone_frame := old_quarter and not window
	var jamb := Quarter.JAMB_WIDTH if stone_frame else 0.17
	var gap := opening.clamp(Vector2(1.6, 1.4) if window else Vector2(3.2, 2.5),
			Vector2(s.x - 0.8, s.y - (1.0 if window else 0.4)))
	var w := (s.x - gap.x) * 0.5
	var sill := (s.y - gap.y) * 0.52 if window else 0.0
	var z := s.z * 0.5
	var broken := _sign()
	for side: float in [-1.0, 1.0]:
		var x := (s.x - w) * 0.5 * side
		var h := s.y - (destruction * (s.y - sill - gap.y) if side == broken else 0.0)
		_g.solid(Vector3(x, h * 0.5, 0), Vector3(w, h, s.z), _paint)
		for face: float in [-1.0, 1.0]:
			var border := Vector3(x + side * jamb * 0.5, 0, z * face)
			_g.box(border + Vector3(0, 0.36, 0.01 * face), Vector3(w - jamb, 0.72, 0.02), BASE)
			_g.box(border + Vector3(0, 0.82, 0.0125 * face), Vector3(w - jamb, 0.095, 0.025), CHALK)
			if not stone_frame:
				_g.box(Vector3(side * (gap.x + jamb) * 0.5, gap.y * 0.5 + sill, (z + 0.025) * face),
						Vector3(jamb, gap.y, 0.05), RUST, Geometry.METAL)
	if window:
		var height := sill * (1.0 - destruction * 0.78)
		_g.trimmed_solid(Vector3(0, height * 0.5, 0), Vector3(gap.x, height, s.z),
				BASE, SLAB, 0.08, Vector2(0, 0.04))
	var lintel := s.y - sill - gap.y
	var length := gap.x * (1.0 - destruction * 0.94)
	var center := Vector3((length - gap.x) * 0.5 * broken, s.y - lintel * 0.5, 0)
	_g.trimmed_solid(center, Vector3(length, lintel, s.z), _paint, BASE,
			minf(0.16, lintel * 0.24), Vector2(0, 0.04), true)
	if destruction > 0.2:
		_rebar(Vector3(broken * (gap.x + w) * 0.5, s.y - destruction * lintel, z * 0.6), w * 0.75, 0.5)
	if stone_frame:
		Quarter.new().gateway(_g, _rng, s, gap, center, length, broken, destruction)


func _shelter(s: Vector3) -> void:
	var back := -s.z * 0.5 + 0.1
	var span := s.x * (1.0 - destruction * 0.55)
	var x := (s.x - span) * _sign() * 0.5
	for side: float in [-1.0, 1.0]:
		var post := x + side * (span * 0.5 - 0.12)
		var height := s.y - 0.16
		_g.solid(Vector3(post, height * 0.5, back), Vector3(0.15, height, 0.15), IRON, Geometry.METAL)
	_g.solid(Vector3(x, s.y - 0.08, 0), Vector3(span, 0.16, s.z), _paint, Geometry.METAL)
	_g.box(Vector3(x, s.y - 0.15, s.z * 0.5 + 0.03), Vector3(span, 0.28, 0.06), RUST)
	_g.box(Vector3(x, s.y - 0.19, 0), Vector3(span * 0.75, 0.065, 0.08), glow, Geometry.LIT)
	_g.solid(Vector3(x, 0.48, back + 0.3), Vector3(span - 0.26, 0.12, 0.48), SLAB)
	for side: float in [-1.0, 1.0]:
		_g.solid(Vector3(x + side * span * 0.32, 0.21, back + 0.3), Vector3(0.12, 0.42, 0.34), BASE)
	if destruction < 0.65:
		_g.solid(Vector3(x, 1.28, back), Vector3(span - 0.39, 1.32, 0.07), _paint.darkened(0.28))
		_g.box(Vector3(x, 1.35, back + 0.045), Vector3(span * 0.37, 0.9, 0.025), CHALK)


func _skate(s: Vector3) -> void:
	var width := s.x * (1.0 - destruction * 0.58)
	var x := (s.x - width) * 0.5 * _sign()
	var edge := Vector3(x, s.y, s.z * 0.5)
	if kind == Kind.BANK:
		_g.wedge(x, Vector3(width, s.y, s.z), _paint)
		edge.z = -edge.z
		var tilt := Basis(Vector3.RIGHT, atan2(s.y, s.z))
		for side: float in [-1.0, 1.0]:
			_g.box(Vector3(x + side * width * 0.44, s.y * 0.5, 0), Vector3(0.06, 0.018, Vector2(s.y, s.z).length()),
					CHALK, Geometry.MASONRY, tilt)
	else:
		_g.trimmed_solid(Vector3(x, s.y * 0.5, 0), Vector3(width, s.y, s.z),
				_paint, BASE, s.y * 0.36, Vector2.ZERO, true)
		if checkpoint:
			_checkpoint(Vector3(x, 0, 0), Vector3(width, s.y, s.z))
	if grind:
		var half := Vector3.RIGHT * width * 0.5
		_g.rail(edge - half, edge + half)
		_g.box(edge, Vector3(width + 0.04, 0.049, 0.055), CHALK, Geometry.METAL)


func _checkpoint(at: Vector3, s: Vector3) -> void:
	var band := minf(0.38, s.y * 0.34)
	for side: float in [-1.0, 1.0]:
		var stripe := at + Vector3(0, s.y * 0.75, (s.z * 0.5 + 0.015) * side)
		_g.box(stripe, Vector3(s.x, band, 0.03), IRON)
		var count := maxi(1, floori(s.x / 0.48))
		for i in count:
			var x := (float(i + 0.5) / count - 0.5) * s.x
			_g.box(stripe + Vector3(x, 0, side * 0.022), Vector3(0.16, band * 0.95, 0.012),
					Color("#cfa353"), Geometry.MASONRY, Basis(Vector3.BACK, -0.46))
		var cap := at + Vector3((s.x * 0.5 + 0.01) * side, s.y * 0.75, 0)
		_g.box(cap, Vector3(0.025, band, s.z + 0.05), IRON)
		_g.box(cap + Vector3.RIGHT * 0.022 * side, Vector3(0.025, band * 0.46, s.z * 0.64), RUST)
	if grind or s.y <= 1.0:
		return
	var loops := maxi(1, roundi(s.x * 2.1))
	var radius := minf(0.24, s.z * 0.43)
	var start := at + Vector3(-s.x * 0.5, s.y + radius, 0)
	var last := start + Vector3.BACK * radius
	for i in range(1, loops * 10 + 1):
		var angle := TAU * i / 10.0
		var point := start + Vector3(s.x * i / (loops * 10), sin(angle) * radius, cos(angle) * radius)
		_g.box((last + point) * 0.5, Vector3(0.025, 0.025, last.distance_to(point) + 0.01),
				IRON, Geometry.METAL, Basis.looking_at(point - last))
		last = point


func _lamp(s: Vector3) -> void:
	var h := s.y * (1.0 - destruction * 0.55)
	var z := -s.z * 0.5 + 0.1
	var shaft := h - 0.8 - (0.16 if destruction < 0.75 else 0.0)
	_g.box_collider(Vector3(0, h * 0.5, z), Vector3(s.x * 0.46, h, 0.16))
	_g.box(Vector3(0, 0.8 + shaft * 0.5, z), Vector3(s.x * 0.46, shaft, 0.16), IRON, Geometry.METAL)
	_g.box(Vector3(0, 0.4, z), Vector3(s.x, 0.8, 0.22), BASE)
	if destruction < 0.75:
		_g.solid(Vector3(0, h - 0.08, 0), Vector3(s.x, 0.16, s.z), _paint, Geometry.METAL)
		_g.light(Vector3(0, h - 0.46, s.z * 0.23), glow)
		_g.box(Vector3(0, h - 0.18, s.z * 0.23), Vector3(s.x * 0.88, 0.08, s.z * 0.5), glow, Geometry.LIT)
	else:
		_rebar(Vector3(0, h, z), s.x * 0.4, 0.28)


func _goal(s: Vector3) -> void:
	var side := _sign()
	for end: float in [-1.0, 1.0]:
		var h := s.y * (1.0 - destruction * 0.5 if side == end else 1.0)
		var x := end * (s.x * 0.5 - 0.065)
		_g.solid(Vector3(x, h * 0.5, s.z * 0.5 - 0.065), Vector3(0.13, h, 0.13), _paint, Geometry.METAL)
		_g.solid(Vector3(x, 0.05, -0.065), Vector3(0.1, 0.1, s.z - 0.13), RUST)
		for i in 3:
			if 0.35 + i * 0.42 > h:
				break
			_g.box(Vector3(x, 0.25 + i * 0.42, s.z * 0.5 - 0.065), Vector3(0.14, 0.2, 0.14), RUST)
	var width := (s.x - 0.26) * (1.0 - destruction * 0.8)
	_g.solid(Vector3((width - s.x + 0.26) * side * 0.5, s.y - 0.065, s.z * 0.5 - 0.065),
			Vector3(width, 0.13, 0.13), _paint, Geometry.METAL)
