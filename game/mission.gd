class_name Mission
extends Node
## La partida de un nivel: conseguir todas las memorias SD y sacarlas antes de que se acabe el
## tiempo. Un nivel sin este nodo se recorre sin objetivo (el sandbox).
##
## Reglas:
## - Extraer con algunas las pone a salvo y empieza otra salida, con el reloj entero, por las que
##   faltan.
## - Morir, también porque se acabó el tiempo, pierde todas, hasta las que ya estaban a salvo.
## - Con todas afuera, el nivel está completo.
##
## Level la arranca (`begin`) y hace lo que se ve: el corte de señal, volver a cargar el nivel.

signal card_collected(id: String)
## `complete`: ya no falta ninguna
signal extracted(complete: bool)

const GROUP := &"mission"
## Los lugares donde hay una memoria (SdCard, SearchSpot). Cada uno recibe su `card_id`; si la suya ya
## está a salvo se lo saca, o se le avisa con `empty_out()` si lo tiene
const CARDS := &"sd_card_source"

@export_range(10.0, 3600.0, 5.0, "suffix:s") var time_limit := 240.0

## Desactivar para mostrar la búsqueda y la extracción sólo con señales visuales.
@export var show_objective_text := true
@export var needs_photo := false

var roll := PhotoRoll.new()

## Las que están a salvo de salidas anteriores, por nivel (ruta de su escena). Sobrevive a volver a
## cargar el nivel, pero no a cerrar el juego.
static var _secured: Dictionary[String, PackedStringArray] = {}

var time_left := 0.0
## Las que lleva encima en esta salida
var carried := PackedStringArray()
var total := 0
## Cuánto va de la extracción, de 0 a 1
var extracting := 0.0
var running := false

var _player: Player = null
var _level_key := ""


func _ready() -> void:
	add_to_group(GROUP)
	time_left = time_limit


## La partida del nivel donde está ese nodo, o null.
static func of(node: Node) -> Mission:
	return node.get_tree().get_first_node_in_group(GROUP) as Mission


## Olvida lo que estaba a salvo en un nivel: se vuelve a empezar.
static func forget(level_key: String) -> void:
	var _existed := _secured.erase(level_key)


## Cuenta las memorias y pone a correr el reloj.
func begin(level: Node, player: Player) -> void:
	_player = player
	_level_key = level.scene_file_path
	var safe := secured()
	for card in get_tree().get_nodes_in_group(CARDS):
		var id := String(level.get_path_to(card))
		total += 1
		if not safe.has(id):
			card.set(&"card_id", id)
		elif card.has_method(&"empty_out"):
			card.call(&"empty_out")
		else:
			card.queue_free()
	running = true


func secured() -> PackedStringArray:
	return _secured.get(_level_key, PackedStringArray())


## Las que ya consiguió: a salvo y encima.
func count() -> int:
	return secured().size() + carried.size()


func collect(id: String) -> void:
	if not running or carried.has(id):
		return
	var _discard := carried.append(id)
	card_collected.emit(id)


## El jugador murió: se pierde todo.
func fail() -> void:
	roll.pending.clear()
	running = false
	forget(_level_key)


func _physics_process(delta: float) -> void:
	# Durante la pantalla de carga el reloj no corre
	if not running or SceneTransition.is_busy():
		return
	time_left = maxf(time_left - delta, 0.0)
	# Con la opción del panel de debug no muere y puede seguir
	if time_left <= 0.0 and _player.kill(&"time"):
		return
	var zone := _zone_here()
	if zone == null or carried.is_empty() or (needs_photo and not roll.has_evidence()):
		extracting = 0.0
		return
	extracting = minf(extracting + delta / maxf(zone.seconds, 0.01), 1.0)
	if extracting >= 1.0:
		_extract()


func _zone_here() -> ExtractionZone:
	for node in get_tree().get_nodes_in_group(ExtractionZone.GROUP):
		var zone := node as ExtractionZone
		if zone.contains(_player.global_position):
			return zone
	return null


func _extract() -> void:
	running = false
	roll.save(_level_key.get_file().get_basename())
	var safe := secured()
	safe.append_array(carried)
	carried.clear()
	var complete := safe.size() >= total
	if complete:
		forget(_level_key)
	else:
		_secured[_level_key] = safe
	extracted.emit(complete)
