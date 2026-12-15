class_name SkateTrickDetector
extends Node
## Reconoce los trucos del jugador mirando sus estados y señales, y los suma a su cadena.
##
## - Trucos de aire (kickflip, etc.): al terminar el giro de la tabla.
## - Ollie y big air: al aterrizar, según cómo salió y cuánto voló.
## - Grind (50-50, boardslide) y wallride: al empezar, y suman mientras duran.
##
## Caerse pierde la cadena; bajarse de la patineta la cobra.

## Menos que esto en el aire es un saltito, no un ollie
const OLLIE_MIN_AIR := 0.25
## Un salto cargado al máximo en plano dura 1,3 s: más que eso pide una rampa o una altura
const BIG_AIR_MIN_AIR := 1.5
## Sobre el muro menos que esto es un roce
const WALLRIDE_MIN_TIME := 0.2
## Cortes más breves que esto no parten un wallride en dos
const WALLRIDE_GAP := 0.2

@export var player: Player
@export var chain: TrickChain

var _airborne := false
var _air_time := 0.0
# Salió del piso con un salto (no cayó de un borde ni viene de un riel)
var _popped := false
var _flipped := false
var _left_grind := false
var _grind: TrickChain.Entry = null
var _wallride: TrickChain.Entry = null
var _wall_time := 0.0
var _wall_gap := 0.0


func _ready() -> void:
	player.jumped.connect(_on_jumped)
	player.flip_finished.connect(_on_flip_finished)
	player.grind_started.connect(_on_grind_started)
	player.grind_ended.connect(_on_grind_ended)
	player.player_state_machine.transitioned.connect(_on_state_changed)


func _physics_process(delta: float) -> void:
	if _airborne:
		_air_time += delta
	if _grind != null:
		chain.sustain(_grind, delta)
	_update_wallride(delta)
	chain.held = _airborne


func _update_wallride(delta: float) -> void:
	if player.on_board and not player.grinding and player.wallride_weight > 0.5:
		_wall_gap = 0.0
		_wall_time += delta
		if _wallride != null:
			chain.sustain(_wallride, delta)
		elif _wall_time >= WALLRIDE_MIN_TIME:
			_wallride = chain.add(SkateTricks.WALLRIDE)
	elif _wall_time > 0.0:
		_wall_gap += delta
		if _wall_gap > WALLRIDE_GAP:
			_wall_time = 0.0
			_wallride = null


func _on_jumped() -> void:
	_popped = true


func _on_flip_finished(flip: SkateTricks.Flip) -> void:
	_flipped = true
	chain.add(flip)


func _on_grind_started(_rail: GrindRail) -> void:
	_end_air()
	_grind = chain.add(SkateTricks.BOARDSLIDE if player.grind_sideways else SkateTricks.FIFTY_FIFTY)


func _on_grind_ended() -> void:
	_grind = null
	_left_grind = true


func _on_state_changed(state: String) -> void:
	match state:
		"InAir":
			_airborne = player.on_board
			_air_time = 0.0
			_flipped = false
			# El salto desde el riel es parte del grind: no cuenta como ollie
			if _left_grind:
				_popped = false
		"Fallen":
			_end_air()
			chain.drop()
		"Grind":
			pass   # lo maneja grind_started
		_:
			if player.on_board and _airborne:
				_land()
			_end_air()
			if state in ["Idle", "Walk", "Sprint"]:
				chain.bank()
	_left_grind = false


func _land() -> void:
	# Cayó sobre un muro: es la entrada del wallride
	if player.wallride_active:
		return
	if _air_time >= BIG_AIR_MIN_AIR:
		chain.add(SkateTricks.BIG_AIR)
	elif _popped and not _flipped and _air_time >= OLLIE_MIN_AIR:
		chain.add(SkateTricks.OLLIE)


func _end_air() -> void:
	_airborne = false
	_air_time = 0.0
	_popped = false
	_flipped = false
