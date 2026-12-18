class_name InventoryHud
extends CanvasLayer
## Lo que el jugador lleva encima: la patineta, el dron y la piedra, cada uno en un casillero
## abajo a la derecha. El casillero dice si lo tiene a mano, si lo está usando o cuánto falta
## para que vuelva.
##
## Solo dibuja: quien lleva cada cosa le pasa su estado en cada cuadro con `show_item`. Es una
## capa propia, así se ve igual desde los ojos del jugador y desde la cámara del dron.

enum Item {BOARD, DRONE, STONE}
## READY: lo lleva encima. IN_USE: lo está usando (arriba de la patineta, dron en el aire o en el piso).
## COOLDOWN: no lo tiene, vuelve solo cuando termina la cuenta.
enum State {READY, IN_USE, COOLDOWN}

## Medidas en la pantalla de 1920x1080
const SLOT_SIZE := 72.0
const ICON_SIZE := 48.0
const GAP := 10.0
## Del borde derecho al último casillero: el mismo margen que las lecturas de vuelo del dron
const MARGIN_RIGHT := 56.0
## Del borde de abajo a los casilleros. El rincón lo ocupan el estado del jugador (a pie,
## patinando) y la tabla de RPM del dron: los casilleros van arriba de los dos.
const MARGIN_BOTTOM := 144.0
const CORNER_RADIUS := 6
const COUNT_FONT_SIZE := 28
const COUNT_OUTLINE := 10

## Bastante tapado: sobre el cielo el casillero tiene que quedar más oscuro que el ícono apagado
const BOX_COLOR := Color(0, 0, 0, 0.62)
## Los íconos van opacos: con transparencia se notarían los lugares donde se cruzan sus partes.
## En la recarga, aun la parte llena queda bastante más oscura que la cuenta que va encima.
const ICON_READY := Color(1, 1, 1)
const ICON_OFF := Color(0.42, 0.42, 0.42)
const ICON_FILLED := Color(0.66, 0.66, 0.66)
const FILL_COLOR := Color(1, 1, 1, 0.12)
const BORDER_COLOR := Color(1, 1, 1, 0.14)
const AMBER := Color("#FFD23F")
const COUNT_OUTLINE_COLOR := Color(0, 0, 0, 0.85)
## Pliegues de la piedra, sobre el color del ícono
const CREASE_COLOR := Color(0, 0, 0, 0.45)
const POP_SCALE := 1.18
const POP_SECONDS := 0.2

## Los íconos están dibujados en un cuadrado de este lado, con el centro en el origen, y se
## escalan a ICON_SIZE
const DESIGN_SIZE := 48.0

var _states: Array[int] = []
## Alto de la parte llena de la recarga y segundos que se muestran: lo que ya está dibujado
var _fill_heights: Array[float] = []
var _counts: Array[int] = []
var _health_pixels := -1

## Por casillero: el fondo con el ícono, la parte llena (recorta su dibujo a su propio
## rectángulo) y encima el borde con la cuenta
var _slots: Array[Control] = []
var _fills: Array[Control] = []
var _fronts: Array[Control] = []
var _pops: Array[Tween] = []

var _box_style: StyleBoxFlat
var _fill_style: StyleBoxFlat
var _border_styles: Array[StyleBoxFlat] = []


func _init() -> void:
	# Arriba del video análogo del dron (capa 1) y de la ayuda de teclas (2)
	layer = 3
	_build()


## Se llama en cada cuadro: solo redibuja lo que cambió a la vista.
## `progress` va de 0 (recién perdido) a 1 (listo); `time_left`, en segundos.
func show_item(item: Item, state: State, progress := 1.0, time_left := 0.0) -> void:
	var previous := _states[item]
	if state != previous:
		_states[item] = state
		_slots[item].queue_redraw()
		_fronts[item].queue_redraw()
		_fills[item].visible = state == State.COOLDOWN
		if previous == State.COOLDOWN and state == State.READY:
			_pop(item)
	if state != State.COOLDOWN:
		return
	var height := roundf(clampf(progress, 0.0, 1.0) * SLOT_SIZE)
	if height != _fill_heights[item]:
		_fill_heights[item] = height
		var fill := _fills[item]
		fill.position.y = SLOT_SIZE - height
		fill.size.y = height
		fill.queue_redraw()
	var count := maxi(ceili(time_left), 0)
	if count != _counts[item]:
		_counts[item] = count
		_fronts[item].queue_redraw()


## Un indicador discreto en las dos vistas. Desaparece al completar la reparación.
func show_drone_health(health: float) -> void:
	var pixels := roundi((SLOT_SIZE - 12.0) * health) if health < 1.0 else -1
	if pixels != _health_pixels:
		_health_pixels = pixels
		_fronts[Item.DRONE].queue_redraw()


func _pop(item: int) -> void:
	if not is_inside_tree():
		return
	if _pops[item]:
		_pops[item].kill()
	var slot := _slots[item]
	slot.scale = Vector2.ONE * POP_SCALE
	_pops[item] = create_tween()
	_pops[item].tween_property(slot, ^"scale", Vector2.ONE, POP_SECONDS) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Dibujo ------------------------------------------------------------------------------------

func _draw_slot(item: int) -> void:
	var slot := _slots[item]
	slot.draw_style_box(_box_style, Rect2(Vector2.ZERO, slot.size))
	var color := ICON_READY
	match _states[item]:
		State.IN_USE:
			color = AMBER
		State.COOLDOWN:
			color = ICON_OFF
	_draw_icon(slot, item, slot.size / 2.0, color)


## La parte llena se dibuja como si fuera el casillero entero: el recorte deja ver solo la
## franja de abajo.
func _draw_fill(item: int) -> void:
	var fill := _fills[item]
	var slot_rect := Rect2(-fill.position, _slots[item].size)
	fill.draw_style_box(_fill_style, slot_rect)
	_draw_icon(fill, item, slot_rect.get_center(), ICON_FILLED)


func _draw_front(item: int) -> void:
	var front := _fronts[item]
	var state := _states[item]
	front.draw_style_box(_border_styles[state], Rect2(Vector2.ZERO, front.size))
	if item == Item.DRONE and state != State.COOLDOWN and _health_pixels >= 0:
		var bar := Rect2(6, SLOT_SIZE - 9, SLOT_SIZE - 12, 4)
		front.draw_rect(bar, ICON_OFF)
		bar.size.x = _health_pixels
		front.draw_rect(bar, AMBER if _health_pixels > 20 else Color("#ff694e"))
	if state != State.COOLDOWN or _counts[item] <= 0:
		return
	var text := str(_counts[item])
	var font := HUDDraw.font_bold()
	# Los números quedan centrados: la línea de base va media altura de cifra debajo del centro
	var baseline := Vector2(0.0, front.size.y / 2.0 + COUNT_FONT_SIZE * 0.36)
	front.draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_CENTER, front.size.x,
			COUNT_FONT_SIZE, COUNT_OUTLINE, COUNT_OUTLINE_COLOR)
	front.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_CENTER, front.size.x,
			COUNT_FONT_SIZE, HUDDraw.WHITE)


static func _draw_icon(ci: CanvasItem, item: int, center: Vector2, color: Color) -> void:
	ci.draw_set_transform(center, 0.0, Vector2.ONE * ICON_SIZE / DESIGN_SIZE)
	match item:
		Item.BOARD:
			_draw_board(ci, color)
		Item.DRONE:
			_draw_drone(ci, color)
		Item.STONE:
			_draw_stone(ci, color)
	ci.draw_set_transform(Vector2.ZERO)


## De perfil: la tabla con la cola y la punta levantadas, los dos ejes y las dos ruedas
static func _draw_board(ci: CanvasItem, color: Color) -> void:
	var half_thickness := 2.25
	var deck := PackedVector2Array([Vector2(-22, -8.5), Vector2(-15.5, -3.5), Vector2(15.5, -3.5),
			Vector2(22, -8.5)])
	_fill_polygon(ci, _stroke(deck, half_thickness), color)
	ci.draw_circle(deck[0], half_thickness, color, true, -1.0, true)
	ci.draw_circle(deck[-1], half_thickness, color, true, -1.0, true)
	for side: float in [-1.0, 1.0]:
		var x := 11.5 * side
		_fill_polygon(ci, PackedVector2Array([Vector2(x - 3.5, -1.5), Vector2(x + 3.5, -1.5),
				Vector2(x + 2.0, 2.5), Vector2(x - 2.0, 2.5)]), color)
		ci.draw_circle(Vector2(x, 6.0), 4.75, color, true, -1.0, true)


## Visto de arriba: el cuerpo, los cuatro brazos en X y una hélice con su motor en cada punta
static func _draw_drone(ci: CanvasItem, color: Color) -> void:
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var motor := corner * 12.5
		ci.draw_line(Vector2.ZERO, motor, color, 4.5, true)
		ci.draw_arc(motor, 9.0, 0.0, TAU, 32, color, 2.75, true)
		ci.draw_circle(motor, 3.0, color, true, -1.0, true)
	ci.draw_rect(Rect2(-5.5, -7.5, 11.0, 15.0), color)


## Un canto anguloso y torcido, más ancho que alto, con la punta corrida a la izquierda: muy
## redondo parece un pan. Una arista baja de la punta y otra corta marca una cara a la derecha
## (si se juntaran en una Y parecería un cubo).
static func _draw_stone(ci: CanvasItem, color: Color) -> void:
	_fill_polygon(ci, PackedVector2Array([Vector2(-21, 11), Vector2(-20, 2), Vector2(-14, -6),
			Vector2(-6, -13), Vector2(4, -12), Vector2(12, -6), Vector2(19, -4), Vector2(22, 5),
			Vector2(18, 12), Vector2(3, 13.5)]), color)
	ci.draw_polyline(PackedVector2Array([Vector2(-6, -13), Vector2(-1, -2), Vector2(-4, 13)]),
			CREASE_COLOR, 2.5, true)
	ci.draw_line(Vector2(9, -1), Vector2(16, 3), CREASE_COLOR, 2.5, true)


## Un polígono con el borde suavizado (draw_colored_polygon no lo suaviza)
static func _fill_polygon(ci: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	ci.draw_colored_polygon(points, color)
	var closed := points.duplicate()
	closed.append(points[0])
	ci.draw_polyline(closed, color, 1.0, true)


## El contorno de una línea quebrada de grosor 2 * `half_width`, con las esquinas en inglete
static func _stroke(points: PackedVector2Array, half_width: float) -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var last := points.size() - 1
	for i in points.size():
		var before := (points[i] - points[maxi(i - 1, 0)]).orthogonal().normalized()
		var after := (points[mini(i + 1, last)] - points[i]).orthogonal().normalized()
		if i == 0:
			before = after
		elif i == last:
			after = before
		var normal := (before + after).normalized()
		normal /= maxf(normal.dot(before), 0.3)
		left.append(points[i] + normal * half_width)
		right.append(points[i] - normal * half_width)
	right.reverse()
	left.append_array(right)
	return left


# --- Armado ------------------------------------------------------------------------------------

func _build() -> void:
	_box_style = _make_style(BOX_COLOR)
	_fill_style = _make_style(FILL_COLOR)
	for state: int in State.values():
		var border := _make_style(Color.TRANSPARENT)
		border.draw_center = false
		border.set_border_width_all(2 if state == State.IN_USE else 1)
		border.border_color = AMBER if state == State.IN_USE else BORDER_COLOR
		_border_styles.append(border)

	var count := Item.size()
	var row := _make_control(self, "Items", Rect2())
	row.anchor_left = 1.0
	row.anchor_right = 1.0
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = -MARGIN_RIGHT - SLOT_SIZE * count - GAP * (count - 1)
	row.offset_right = -MARGIN_RIGHT
	row.offset_top = -MARGIN_BOTTOM - SLOT_SIZE
	row.offset_bottom = -MARGIN_BOTTOM
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var square := Vector2(SLOT_SIZE, SLOT_SIZE)
	for item: int in Item.values():
		var slot_name := (Item.keys()[item] as String).capitalize()
		var slot := _make_control(row, slot_name, Rect2(Vector2(item * (SLOT_SIZE + GAP), 0.0), square))
		slot.pivot_offset = square / 2.0
		var _discard := slot.draw.connect(_draw_slot.bind(item))
		var fill := _make_control(slot, "Fill", Rect2(Vector2(0.0, SLOT_SIZE), Vector2(SLOT_SIZE, 0.0)))
		fill.clip_contents = true
		fill.visible = false
		_discard = fill.draw.connect(_draw_fill.bind(item))
		var front := _make_control(slot, "Front", Rect2(Vector2.ZERO, square))
		_discard = front.draw.connect(_draw_front.bind(item))
		_slots.append(slot)
		_fills.append(fill)
		_fronts.append(front)
		_pops.append(null)
		_states.append(State.READY)
		_fill_heights.append(-1.0)
		_counts.append(-1)


func _make_control(parent: Node, control_name: String, rect: Rect2) -> Control:
	var control := Control.new()
	control.name = control_name
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.position = rect.position
	control.size = rect.size
	parent.add_child(control)
	return control


func _make_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(CORNER_RADIUS)
	style.anti_aliasing = true
	return style
