class_name GrindBalanceMeter
extends Control
## Medidor del minijuego de equilibrio en el grind: un arco apenas debajo de la mira, con la
## zona segura en el medio, los extremos en rojo y un marcador que muestra hacia dónde se está
## yendo el jugador. A los costados, las teclas para corregir.
##
## Solo dibuja: el valor y la dificultad se los pasa quien lleva el equilibrio. Se agrega por
## código a un Control de pantalla completa y él mismo se ubica.

## Tamaño del medidor (en la pantalla de 1920x1080)
const METER_SIZE := Vector2(600, 112)
## Del centro de la pantalla al borde de arriba del medidor: deja libres la mira y el cartel
## de interacción, que va justo debajo de ella
const BELOW_CENTER := 84.0

## Radio del arco y cuánto se abre hacia cada lado (un arco abombado: los extremos caen)
const ARC_RADIUS := 640.0
const ARC_HALF_SPAN := PI / 9.0
## Altura de la parte más alta del arco dentro del medidor
const ARC_TOP := 34.0
const TRACK_WIDTH := 10.0

## Media zona segura (en unidades de `value`) sin dificultad y con la dificultad al máximo
const SAFE_HALF_EASY := 0.34
const SAFE_HALF_HARD := 0.12
## Desde dónde los extremos van en rojo
const DANGER_FROM := 0.74

const RED := Color("#FF4A3D")
const YELLOW := Color("#FFD23F")

## -1: se cae a la izquierda, 0: centrado, 1: se cae a la derecha
var value := 0.0
## 0..1: cuánto creció la inestabilidad
var difficulty := 0.0


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -METER_SIZE.x / 2.0
	offset_right = METER_SIZE.x / 2.0
	offset_top = BELOW_CENTER
	offset_bottom = BELOW_CENTER + METER_SIZE.y
	grow_horizontal = Control.GROW_DIRECTION_BOTH


func show_balance(new_value: float, new_difficulty: float) -> void:
	value = clampf(new_value, -1.0, 1.0)
	difficulty = clampf(new_difficulty, 0.0, 1.0)
	visible = true
	queue_redraw()


func hide_balance() -> void:
	visible = false


func _draw() -> void:
	var center := Vector2(size.x / 2.0, ARC_TOP + ARC_RADIUS)
	var safe_half := lerpf(SAFE_HALF_EASY, SAFE_HALF_HARD, difficulty)

	# Pista: borde y fondo oscuros (se lee sobre cielo y sobre piso), extremos rojos y la zona
	# segura en el medio
	_track(center, -1.0, 1.0, Color(0, 0, 0, 0.3), TRACK_WIDTH + 6.0)
	_track(center, -1.0, 1.0, Color(0, 0, 0, 0.4), TRACK_WIDTH)
	_track(center, -1.0, -DANGER_FROM, Color(RED, 0.95), TRACK_WIDTH)
	_track(center, DANGER_FROM, 1.0, Color(RED, 0.95), TRACK_WIDTH)
	# Con la dificultad la zona segura se achica y se pone amarilla
	_track(center, -safe_half, safe_half, HUDDraw.WHITE.lerp(YELLOW, difficulty * 0.6), TRACK_WIDTH)
	# Filete claro en los dos bordes: separa la pista de un fondo del mismo color que el rojo
	_track(center, -1.0, 1.0, Color(1, 1, 1, 0.6), 1.5, TRACK_WIDTH / 2.0 + 0.75)
	_track(center, -1.0, 1.0, Color(1, 1, 1, 0.6), 1.5, -TRACK_WIDTH / 2.0 - 0.75)

	# Muesca del centro y topes de los extremos
	_radial_tick(center, 0.0, 9.0, 9.0, 2.0, Color(0.1, 0.1, 0.1, 0.8))
	_radial_tick(center, -1.0, 11.0, 11.0, 3.0, HUDDraw.WHITE)
	_radial_tick(center, 1.0, 11.0, 11.0, 3.0, HUDDraw.WHITE)

	_draw_keys(center)
	_draw_marker(center)


## Punto del arco que corresponde a un valor, a `radius_offset` px por fuera (+) o por dentro (-)
func _point(center: Vector2, at_value: float, radius_offset := 0.0) -> Vector2:
	var angle := at_value * ARC_HALF_SPAN
	return center + Vector2(sin(angle), -cos(angle)) * (ARC_RADIUS + radius_offset)


func _track(center: Vector2, from_value: float, to_value: float, color: Color, width: float,
		radius_offset := 0.0) -> void:
	var start := -PI / 2.0 + from_value * ARC_HALF_SPAN
	var end := -PI / 2.0 + to_value * ARC_HALF_SPAN
	var segments := maxi(4, ceili(absf(to_value - from_value) * 24.0))
	draw_arc(center, ARC_RADIUS + radius_offset, start, end, segments, color, width, true)


func _radial_tick(center: Vector2, at_value: float, outside: float, inside: float, width: float,
		color: Color) -> void:
	HUDDraw.line(self, _point(center, at_value, outside), _point(center, at_value, -inside), width, color)


func _marker_color() -> Color:
	var t := absf(value)
	if t < 0.5:
		return HUDDraw.WHITE.lerp(YELLOW, t / 0.5)
	return YELLOW.lerp(RED, (t - 0.5) / 0.5)


## Un triángulo que apunta a la pista desde arriba y una barra que la cruza
func _draw_marker(center: Vector2) -> void:
	var color := _marker_color()
	var angle := value * ARC_HALF_SPAN
	var outward := Vector2(sin(angle), -cos(angle))
	var along := Vector2(cos(angle), sin(angle))
	var tip := _point(center, value, TRACK_WIDTH / 2.0 + 3.0)
	var base := tip + outward * 26.0
	var triangle := PackedVector2Array([tip, base + along * 14.0, base - along * 14.0])
	var shadow := PackedVector2Array([tip - outward * 3.0, base + along * 17.5 + outward * 2.5,
			base - along * 17.5 + outward * 2.5])
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
	draw_colored_polygon(triangle, color)
	HUDDraw.line(self, _point(center, value, TRACK_WIDTH / 2.0 + 2.0),
			_point(center, value, -TRACK_WIDTH / 2.0 - 8.0), 5.0, color)


## "A" a la izquierda y "D" a la derecha. La que corrige la caída se marca más.
func _draw_keys(center: Vector2) -> void:
	var left_end := _point(center, -1.0)
	var right_end := _point(center, 1.0)
	var key_size := 36.0
	var gap := 22.0
	var lean := clampf((absf(value) - 0.25) / 0.5, 0.0, 1.0)
	var a_emphasis := lean if value > 0.0 else 0.0
	var d_emphasis := lean if value < 0.0 else 0.0
	_key(Vector2(left_end.x - gap - key_size, left_end.y - key_size / 2.0), key_size, "A", a_emphasis)
	_key(Vector2(right_end.x + gap, right_end.y - key_size / 2.0), key_size, "D", d_emphasis)


func _key(top_left: Vector2, key_size: float, letter: String, emphasis: float) -> void:
	var alpha := lerpf(0.55, 1.0, emphasis)
	var box := Rect2(top_left, Vector2(key_size, key_size))
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(8)
	style.anti_aliasing = true
	style.bg_color = Color(1, 1, 1, 0.22 * emphasis)
	style.set_border_width_all(2)
	style.draw_center = false
	style.border_color = Color(HUDDraw.SHADOW, HUDDraw.SHADOW.a * alpha)
	draw_style_box(style, box.grow(1.5))
	style.draw_center = emphasis > 0.0
	style.border_color = Color(HUDDraw.WHITE, alpha)
	draw_style_box(style, box)
	HUDDraw.text(self, HUDDraw.font_bold(), Vector2(box.position.x, box.position.y + 26.0), letter, 22,
			HORIZONTAL_ALIGNMENT_CENTER, box.size.x, Color(HUDDraw.WHITE, alpha))
