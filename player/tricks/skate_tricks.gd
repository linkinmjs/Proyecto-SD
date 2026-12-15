class_name SkateTricks
## Los trucos de skate que el juego reconoce, y cómo gira la tabla en los que son de aire.


## Truco de aire: la tabla da una vuelta completa mientras el jugador vuela.
class Flip:
	extends Trick

	## Giro sobre el eje largo de la tabla: positivo, kickflip; negativo, heelflip
	var roll_deg: float
	## Giro sobre el eje vertical (shove-it)
	var yaw_deg: float
	## Segundos que tarda. Aterrizar antes es una caída
	var duration: float

	func _init(p_id: StringName, p_name_key: String, p_points: int, p_roll_deg: float,
			p_yaw_deg: float, p_duration: float) -> void:
		super(p_id, p_name_key, p_points)
		roll_deg = p_roll_deg
		yaw_deg = p_yaw_deg
		duration = p_duration


static var OLLIE := Trick.new(&"ollie", "TRICK_OLLIE", 50)
static var BIG_AIR := Trick.new(&"big_air", "TRICK_BIG_AIR", 250)

static var KICKFLIP := Flip.new(&"kickflip", "TRICK_KICKFLIP", 100, 360.0, 0.0, 0.4)
static var HEELFLIP := Flip.new(&"heelflip", "TRICK_HEELFLIP", 100, -360.0, 0.0, 0.4)
static var POP_SHOVE_IT := Flip.new(&"pop_shove_it", "TRICK_POP_SHOVE_IT", 100, 0.0, 180.0, 0.4)
static var TRE_FLIP := Flip.new(&"tre_flip", "TRICK_TRE_FLIP", 300, 360.0, 360.0, 0.6)

static var FIFTY_FIFTY := Trick.new(&"fifty_fifty", "TRICK_FIFTY_FIFTY", 100, 100.0)
static var BOARDSLIDE := Trick.new(&"boardslide", "TRICK_BOARDSLIDE", 150, 120.0)
static var WALLRIDE := Trick.new(&"wallride", "TRICK_WALLRIDE", 150, 100.0)


## Qué truco de aire sale según la dirección que se mantiene al apretar saltar.
## `side`: -1 izquierda, 1 derecha. `forward`: -1 atrás, 1 adelante. El costado manda.
static func pick_flip(side: float, forward: float) -> Flip:
	if side > 0.5:
		return HEELFLIP
	if side < -0.5:
		return POP_SHOVE_IT
	if forward < -0.5:
		return TRE_FLIP
	return KICKFLIP
